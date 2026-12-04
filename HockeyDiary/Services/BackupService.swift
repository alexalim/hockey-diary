import Foundation
import SwiftData
import SQLite3
import HockeyCore

/// 백업 파일 만들기·불러오기 예약. 파일 모양과 바꿔 넣기 규칙은 HockeyCore(BackupArchive·BackupRestore)에 있다.
/// 여기서는 SwiftData 저장소에서 한 시점의 사본을 뜨고, 고른 파일을 앱 안으로 가져오는 일만 한다.
@MainActor
enum BackupService {
    enum Failure: LocalizedError {
        case noStoreFile
        case snapshot

        var errorDescription: String? {
            switch self {
            case .noStoreFile: return "기록 저장소를 찾지 못했어요."
            case .snapshot: return "기록을 복사하지 못했어요. 잠시 뒤 다시 해 주세요."
            }
        }
    }

    static var appBuild: Int {
        Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0
    }

    static func counts(_ context: ModelContext) -> [String: Int] {
        [
            "활동": (try? context.fetchCount(FetchDescriptor<Session>())) ?? 0,
            "일기": (try? context.fetchCount(FetchDescriptor<DailyJournal>())) ?? 0,
            "사진": (try? context.fetchCount(FetchDescriptor<PhotoAsset>())) ?? 0,
        ]
    }

    /// "활동 12개 · 일기 3개 · 사진 5장"
    static func countsText(_ c: [String: Int]) -> String {
        "활동 \(c["활동"] ?? 0)개 · 일기 \(c["일기"] ?? 0)개 · 사진 \(c["사진"] ?? 0)장"
    }

    /// 백업 파일을 임시 폴더에 만든다. 사용자가 공유 시트로 원하는 곳에 저장한다.
    static func makeBackup(container: ModelContainer, now: Date = Date()) throws -> (URL, BackupArchive.Manifest) {
        let context = container.mainContext
        try context.save()
        guard let store = container.configurations.first?.url, FileManager.default.fileExists(atPath: store.path) else {
            throw Failure.noStoreFile
        }
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("Backup", isDirectory: true)
        if fm.fileExists(atPath: base.path) { try fm.removeItem(at: base) }   // 지난번 만든 파일은 치운다
        let work = base.appendingPathComponent("work", isDirectory: true)
        let storeCopy = work.appendingPathComponent(BackupArchive.storeFilePath)
        try fm.createDirectory(at: storeCopy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try snapshot(store: store, to: storeCopy)
        // 큰 사진은 저장소 옆 숨은 폴더에 따로 있다(저장소 사본에는 이름만 들어 있다).
        let restore = BackupRestore(storeURL: store)
        let support = store.deletingLastPathComponent().appendingPathComponent(restore.supportFolderName)
        if fm.fileExists(atPath: support.path) {
            try fm.copyItem(at: support, to: work.appendingPathComponent(BackupArchive.externalFolderPath))
        }
        if let id = Bundle.main.bundleIdentifier, let all = UserDefaults.standard.persistentDomain(forName: id) {
            let data = try PropertyListSerialization.data(fromPropertyList: BackupSettings.portable(all), format: .binary, options: 0)
            try data.write(to: work.appendingPathComponent(BackupArchive.settingsPath))
        }
        let manifest = BackupArchive.Manifest(createdAt: now, appBuild: appBuild, counts: counts(context))
        let day = now.formatted(.iso8601.year().month().day())
        let file = base.appendingPathComponent("마하다 백업 \(day).\(BackupArchive.fileExtension)")
        try BackupArchive.pack(directory: work, manifest: manifest, to: file)
        try fm.removeItem(at: work)
        return (file, manifest)
    }

    /// 쓰기 중이어도 한 시점의 일관된 사본 한 파일을 만든다. 살아 있는 파일을 -wal 과 함께 복사하면
    /// 아직 본 파일에 안 들어간 쓰기가 빠지거나 어긋날 수 있다.
    static func snapshot(store: URL, to dst: URL) throws {
        var db: OpaquePointer?
        guard sqlite3_open_v2(store.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
            sqlite3_close(db)
            throw Failure.snapshot
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 5000)
        let target = dst.path.replacingOccurrences(of: "'", with: "''")
        guard sqlite3_exec(db, "VACUUM INTO '\(target)'", nil, nil, nil) == SQLITE_OK else { throw Failure.snapshot }
    }

    /// 고른 파일(파일 앱·iCloud Drive일 수 있다)을 앱 안으로 복사하고 날짜·개수만 먼저 읽는다.
    /// 앱 밖 파일은 접근을 열어야 읽힌다(시뮬레이터는 없어도 되지만 실기기는 막힌다).
    static func inspect(picked: URL) throws -> (URL, BackupArchive.Manifest) {
        let scoped = picked.startAccessingSecurityScopedResource()
        defer { if scoped { picked.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        let local = fm.temporaryDirectory.appendingPathComponent("picked.\(BackupArchive.fileExtension)")
        if fm.fileExists(atPath: local.path) { try fm.removeItem(at: local) }
        try fm.copyItem(at: picked, to: local)
        return (local, try BackupArchive.readManifest(local))
    }

    static var restore: BackupRestore { BackupRestore(storeURL: AppSchema.storeURL) }

    /// 예약만 한다. 앱을 완전히 닫았다 다시 열면 바꿔 넣는다.
    static func stage(_ local: URL) throws {
        try restore.stage(archive: local, appBuild: appBuild)
        try? FileManager.default.removeItem(at: local)
    }

    static func message(for error: Error) -> String {
        switch error as? BackupArchive.Failure {
        case .notBackup?: return "마하다 백업 파일이 아니에요."
        case .truncated?: return "파일이 중간에 끊겼어요. 백업 파일을 다시 받아 주세요."
        case .newerFormat?, .newerApp?: return "더 새 버전의 마하다로 만든 백업이에요. 앱을 업데이트한 뒤 불러와 주세요."
        case .badPath?: return "알 수 없는 내용이 들어 있어 불러오지 않았어요."
        case nil: return (error as? LocalizedError)?.errorDescription ?? "백업 파일을 다루지 못했어요."
        }
    }
}
