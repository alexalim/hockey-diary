import Foundation

/// 백업 파일 한 개(.mahada). 기록 저장소 한 벌·큰 사진 폴더·설정을 묶는다.
/// 기록은 이 아이폰에만 있어서(서버·iCloud로 보내지 않는다) 앱을 지우거나 새 폰으로 옮기면 사라졌다.
/// 사용자가 고른 곳(파일 앱·에어드롭 등)에만 저장된다.
///
/// 모양: 머리 글자 8바이트 · 설명(JSON) 길이·내용 · 파일 수 · [경로 길이·경로·내용 길이·내용]…
/// 숫자는 모두 빅 엔디언. 압축은 하지 않는다(사진은 이미 압축돼 있고, 풀 때 다른 도구가 필요 없게).
public enum BackupArchive {
    public static let formatVersion = 1
    public static let fileExtension = "mahada"
    /// 파일 안의 고정 이름. 앱의 실제 저장소 이름이 바뀌어도 백업은 그대로 읽힌다.
    public static let storeFilePath = "store/store.sqlite"
    public static let externalFolderPath = "store/external"
    public static let settingsPath = "settings.plist"
    static let magic = Data("MAHADABK".utf8)

    public struct Manifest: Codable, Equatable, Sendable {
        public var formatVersion: Int
        public var createdAt: Date
        /// 만든 앱의 빌드 번호. 더 새 빌드가 만든 저장소는 옛 빌드가 못 연다.
        public var appBuild: Int
        /// 확인 창에 보여 줄 개수(예: "활동": 12).
        public var counts: [String: Int]

        public init(formatVersion: Int = BackupArchive.formatVersion, createdAt: Date, appBuild: Int, counts: [String: Int]) {
            self.formatVersion = formatVersion
            self.createdAt = createdAt
            self.appBuild = appBuild
            self.counts = counts
        }
    }

    public enum Failure: Error, Equatable {
        /// 마하다 백업 파일이 아니다.
        case notBackup
        /// 보내다 끊겼거나 망가졌다.
        case truncated
        /// 더 새 앱이 만든 형식이다.
        case newerFormat
        /// 더 새 빌드가 만든 저장소다(앱을 업데이트해야 한다).
        case newerApp
        /// 폴더 밖을 가리키는 경로가 들어 있다.
        case badPath
        /// 되돌릴 '불러오기 전 기록'이 없다.
        case nothingToUndo
        /// 지난번 맞바꾸기가 중간에 끊겨 한쪽 기록이 임시 폴더에 남아 있다(지우지 않고 멈춘다).
        case interruptedSwap
    }

    /// 상대 경로이고 위로 올라가지 않을 때만. 남이 만든 파일이 앱 폴더 밖을 덮어쓰지 못하게.
    public static func isSafe(path: String) -> Bool {
        guard !path.isEmpty, !path.hasPrefix("/"), !path.contains("\0"), !path.contains("\\") else { return false }
        return path.split(separator: "/", omittingEmptySubsequences: false).allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
    }

    // MARK: 묶기

    public static func pack(directory: URL, manifest: Manifest, to file: URL) throws {
        let fm = FileManager.default
        let files = try relativeFiles(in: directory).sorted()
        if fm.fileExists(atPath: file.path) { try fm.removeItem(at: file) }
        guard fm.createFile(atPath: file.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let out = try FileHandle(forWritingTo: file)
        defer { try? out.close() }
        let head = try JSONEncoder().encode(manifest)
        var buf = magic
        buf.append(be32(head.count)); buf.append(head)
        buf.append(be32(files.count))
        try out.write(contentsOf: buf)
        for path in files {
            let data = try Data(contentsOf: directory.appendingPathComponent(path), options: .mappedIfSafe)
            let name = Data(path.utf8)
            var entry = be32(name.count); entry.append(name); entry.append(be64(data.count))
            try out.write(contentsOf: entry)
            try out.write(contentsOf: data)
        }
    }

    /// 숨은 폴더(.이름_SUPPORT)까지 모두. 큰 사진이 거기 있다.
    static func relativeFiles(in root: URL, prefix: String = "") throws -> [String] {
        let fm = FileManager.default
        var result: [String] = []
        for name in try fm.contentsOfDirectory(atPath: root.path) {
            let url = root.appendingPathComponent(name)
            let rel = prefix.isEmpty ? name : prefix + "/" + name
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue { result += try relativeFiles(in: url, prefix: rel) } else { result.append(rel) }
        }
        return result
    }

    // MARK: 읽기

    public static func readManifest(_ file: URL) throws -> Manifest {
        var r = Reader(data: try Data(contentsOf: file, options: .mappedIfSafe))
        return try r.header()
    }

    /// 전부 읽고 검사한 뒤에야 쓴다. 중간에 끊긴 파일을 반쯤 풀어 넣지 않는다.
    public static func unpack(_ file: URL, into dir: URL) throws -> Manifest {
        var r = Reader(data: try Data(contentsOf: file, options: .mappedIfSafe))
        let manifest = try r.header()
        let count = try r.int32()
        var entries: [(String, Range<Int>)] = []
        for _ in 0..<count {
            let nameLen = try r.int32()
            guard let path = String(data: try r.bytes(nameLen), encoding: .utf8) else { throw Failure.badPath }
            guard isSafe(path: path) else { throw Failure.badPath }
            let len = try r.int64()
            entries.append((path, try r.range(len)))
        }
        guard r.atEnd else { throw Failure.truncated }
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        for (path, range) in entries {
            let url = dir.appendingPathComponent(path)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try r.data[range].write(to: url)
        }
        return manifest
    }

    struct Reader {
        let data: Data
        var at: Int

        init(data: Data) { self.data = data; self.at = data.startIndex }

        var atEnd: Bool { at == data.endIndex }

        mutating func range(_ n: Int) throws -> Range<Int> {
            guard n >= 0, data.endIndex - at >= n else { throw Failure.truncated }
            defer { at += n }
            return at..<(at + n)
        }

        mutating func bytes(_ n: Int) throws -> Data { data[try range(n)] }

        mutating func int32() throws -> Int { Int(try bytes(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) }) }

        mutating func int64() throws -> Int {
            let v = try bytes(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
            guard v <= UInt64(Int.max) else { throw Failure.truncated }
            return Int(v)
        }

        mutating func header() throws -> Manifest {
            guard data.count >= magic.count, data.prefix(magic.count) == magic else { throw Failure.notBackup }
            at += magic.count
            let head = try bytes(try int32())
            // 판 번호부터 본다. 새 형식은 나머지 칸 모양이 다를 수 있다.
            struct Version: Decodable { let formatVersion: Int }
            guard let v = try? JSONDecoder().decode(Version.self, from: head) else { throw Failure.notBackup }
            guard v.formatVersion <= formatVersion else { throw Failure.newerFormat }
            guard let m = try? JSONDecoder().decode(Manifest.self, from: head) else { throw Failure.notBackup }
            return m
        }
    }

    static func be32(_ n: Int) -> Data { withUnsafeBytes(of: UInt32(n).bigEndian) { Data($0) } }
    static func be64(_ n: Int) -> Data { withUnsafeBytes(of: UInt64(n).bigEndian) { Data($0) } }
}

/// 고른 백업을 예약해 두었다가 다음 실행 때 저장소를 열기 전에 바꿔 넣는다.
/// 열려 있는 저장소는 덮어쓸 수 없어서(지금 화면의 기록이 깨진다) 바꾸기는 꼭 앱을 다시 열 때 한다.
public struct BackupRestore {
    public let storeURL: URL

    public init(storeURL: URL) { self.storeURL = storeURL }

    public struct Applied {
        /// 백업을 불러왔으면 그 백업의 정보. 되돌리기였으면 nil.
        public let manifest: BackupArchive.Manifest?
        /// 바꿔 넣을 설정. nil 이면 그때 설정을 모른다(예전 빌드가 남긴 한 벌) — 지금 설정을 건드리지 않는다.
        public let settings: [String: Any]?
        public let isUndo: Bool
    }

    var dir: URL { storeURL.deletingLastPathComponent() }
    var pendingDir: URL { dir.appendingPathComponent("PendingRestore") }
    /// 바꾸기 전 기록 한 벌. 다음 불러오기 때 새로 덮인다.
    public var previousDir: URL { dir.appendingPathComponent("BeforeRestore") }

    /// 저장소 한 벌을 이루는 것: 저장소 파일, 쓰기 기록(-wal)·공유 메모리(-shm), 큰 사진 폴더(.이름_SUPPORT).
    var liveItems: [String] {
        let name = storeURL.lastPathComponent
        let stem = storeURL.deletingPathExtension().lastPathComponent
        return [name, name + "-wal", name + "-shm", "." + stem + "_SUPPORT"]
    }
    /// 큰 사진 폴더 이름(저장소 옆 숨은 폴더).
    public var supportFolderName: String { liveItems[3] }

    public var hasPending: Bool {
        FileManager.default.fileExists(atPath: pendingDir.appendingPathComponent(BackupArchive.storeFilePath).path)
    }

    /// 백업을 풀어 예약만 한다. 지금 저장소는 건드리지 않는다.
    /// - Parameter appBuild: 이 앱의 빌드 번호. 0이면(개발 빌드) 빌드 비교를 하지 않는다.
    @discardableResult
    public func stage(archive: URL, appBuild: Int) throws -> BackupArchive.Manifest {
        let fm = FileManager.default
        let m = try BackupArchive.readManifest(archive)
        if appBuild > 0, m.appBuild > appBuild { throw BackupArchive.Failure.newerApp }
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let tmp = dir.appendingPathComponent("PendingRestore.tmp")
        if fm.fileExists(atPath: tmp.path) { try fm.removeItem(at: tmp) }
        do {
            _ = try BackupArchive.unpack(archive, into: tmp)
            guard fm.fileExists(atPath: tmp.appendingPathComponent(BackupArchive.storeFilePath).path) else {
                throw BackupArchive.Failure.notBackup
            }
            try JSONEncoder().encode(m).write(to: tmp.appendingPathComponent("manifest.json"))
        } catch {
            try? fm.removeItem(at: tmp)
            throw error
        }
        // 둘 중 하나만. 고른 파일이 멀쩡할 때만 되돌리기 예약을 취소한다(잘못 고르면 예약이 그대로 남게).
        if hasPendingUndo { try fm.removeItem(at: undoMarker) }
        if fm.fileExists(atPath: pendingDir.path) { try fm.removeItem(at: pendingDir) }
        try fm.moveItem(at: tmp, to: pendingDir)
        return m
    }

    /// 고른 뒤 마음이 바뀌었을 때(앱을 다시 열기 전).
    public func cancelPending() throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: pendingDir.path) { try fm.removeItem(at: pendingDir) }
    }

    /// 예약이 있으면 지금 저장소를 BeforeRestore로 옮기고 백업을 그 자리에 놓는다. 저장소를 열기 전에만 부른다.
    var undoMarker: URL { dir.appendingPathComponent("PendingUndo") }
    var previousSettings: URL { previousDir.appendingPathComponent("settings.plist") }

    /// 불러오기 전 기록 한 벌이 있으면 되돌릴 수 있다.
    public var canUndo: Bool {
        FileManager.default.fileExists(atPath: previousDir.appendingPathComponent(storeURL.lastPathComponent).path)
    }
    public var hasPendingUndo: Bool { FileManager.default.fileExists(atPath: undoMarker.path) }

    /// 다음 실행 때 불러오기 전 기록으로 되돌린다. 고른 백업 예약은 취소한다(둘 중 하나만).
    public func stageUndo() throws {
        guard canUndo else { throw BackupArchive.Failure.nothingToUndo }
        try cancelPending()
        try Data().write(to: undoMarker)
    }

    /// 되돌리기 예약 취소(앱을 다시 열기 전).
    public func cancelUndo() throws {
        if hasPendingUndo { try FileManager.default.removeItem(at: undoMarker) }
    }

    var swapHold: URL { dir.appendingPathComponent("SwapRestore.tmp") }

    /// 지금 한 벌과 BeforeRestore 한 벌을 맞바꾼다. 어느 쪽도 지우지 않는다.
    /// 설정 파일(settings.plist)은 옮기지 않는다 — 늘 BeforeRestore 쪽에 남고, 부르는 쪽이 짝에 맞게 다시 쓴다.
    func swapSets() throws {
        let fm = FileManager.default
        let hold = swapHold
        // 남은 임시 폴더는 지난번 맞바꾸기가 끊긴 흔적이라 한쪽 기록이 들어 있을 수 있다. 지우지 않고 멈춘다.
        if fm.fileExists(atPath: hold.path) { throw BackupArchive.Failure.interruptedSwap }
        try fm.createDirectory(at: hold, withIntermediateDirectories: true)
        for item in liveItems where fm.fileExists(atPath: dir.appendingPathComponent(item).path) {
            try fm.moveItem(at: dir.appendingPathComponent(item), to: hold.appendingPathComponent(item))
        }
        for item in liveItems where fm.fileExists(atPath: previousDir.appendingPathComponent(item).path) {
            try fm.moveItem(at: previousDir.appendingPathComponent(item), to: dir.appendingPathComponent(item))
        }
        let heldSettings = hold.appendingPathComponent("settings.plist")
        if fm.fileExists(atPath: previousSettings.path) { try fm.moveItem(at: previousSettings, to: heldSettings) }
        try fm.removeItem(at: previousDir)
        try fm.moveItem(at: hold, to: previousDir)
    }

    /// 되돌린 저장소가 안 열릴 때: 다시 맞바꾼다. rollback 처럼 지금 것을 지우면 그게 원래 기록이라 사라진다.
    /// - Parameter settings: 되돌리기 때 받은 `Applied.settings`(그 한 벌과 짝인 설정을 제자리에 둔다).
    public func swapBack(settings: [String: Any]?) throws {
        try swapSets()
        try putPreviousSettings(settings)
    }

    /// 불러오기 전 기록 옆 설정을 정한다. nil 이면 원래 없던 것이라 지운다.
    private func putPreviousSettings(_ settings: [String: Any]?) throws {
        if let settings { try writeSettings(settings, to: previousSettings) }
        else if FileManager.default.fileExists(atPath: previousSettings.path) { try FileManager.default.removeItem(at: previousSettings) }
    }

    /// 맞바꾸기의 마지막 단계(임시 폴더 → BeforeRestore 이름 바꾸기) 직전에 끊긴 경우만 마무리한다.
    /// 그때는 BeforeRestore 가 이미 없어 어느 쪽인지 분명하다. 둘 다 있으면 손대지 않는다(swapSets 가 멈춘다).
    private func finishInterruptedSwap() throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: swapHold.path), !fm.fileExists(atPath: previousDir.path) {
            try fm.moveItem(at: swapHold, to: previousDir)
        }
    }

    private func writeSettings(_ settings: [String: Any], to url: URL) throws {
        let data = try PropertyListSerialization.data(fromPropertyList: settings, format: .binary, options: 0)
        try data.write(to: url)
    }

    /// 없거나 읽을 수 없으면 nil(그때 설정을 모른다).
    private func readSettings(_ url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        return dict
    }

    /// - Parameter currentSettings: 지금 설정(되돌릴 때 돌려줄 것). 불러오기 전 기록 옆에 함께 남긴다.
    public func applyPending(currentSettings: [String: Any] = [:]) throws -> Applied? {
        let fm = FileManager.default
        try finishInterruptedSwap()
        if hasPendingUndo {
            try fm.removeItem(at: undoMarker)
            guard canUndo else { return nil }
            let back = readSettings(previousSettings)
            try swapSets()
            do { try writeSettings(currentSettings, to: previousSettings) } catch {
                // 스스로 다시 맞바꿔 되돌리기 전으로. 부르는 쪽은 rollback 하면 안 된다(지금 앱 폴더의 원래 기록이 지워진다).
                try? swapSets()
                throw error
            }
            return Applied(manifest: nil, settings: back, isUndo: true)
        }
        guard hasPending else { return nil }
        let manifest = try JSONDecoder().decode(BackupArchive.Manifest.self,
                                                from: Data(contentsOf: pendingDir.appendingPathComponent("manifest.json")))
        if fm.fileExists(atPath: previousDir.path) { try fm.removeItem(at: previousDir) }
        try fm.createDirectory(at: previousDir, withIntermediateDirectories: true)
        // 여기서부터 지금 기록을 옮긴다. 중간에 실패하면 스스로 제자리로 돌려놓는다(부르는 쪽은 rollback 하지 않는다 —
        // 옮기기 전에 실패했을 때 rollback 하면 지금 기록을 지우고 옛 BeforeRestore 를 가져온다).
        do {
            // 옛 -wal·-shm 까지 모두 치운다. 새 저장소 옆에 남으면 SQLite가 옛 쓰기 기록을 새 파일에 덮어 써 깨진다.
            for item in liveItems where fm.fileExists(atPath: dir.appendingPathComponent(item).path) {
                try fm.moveItem(at: dir.appendingPathComponent(item), to: previousDir.appendingPathComponent(item))
            }
            try fm.moveItem(at: pendingDir.appendingPathComponent(BackupArchive.storeFilePath), to: storeURL)
            let external = pendingDir.appendingPathComponent(BackupArchive.externalFolderPath)
            if fm.fileExists(atPath: external.path) {
                try fm.moveItem(at: external, to: dir.appendingPathComponent(supportFolderName))
            }
            try writeSettings(currentSettings, to: previousSettings)
        } catch {
            try? rollback()
            throw error
        }
        var settings: [String: Any] = [:]
        if let data = try? Data(contentsOf: pendingDir.appendingPathComponent(BackupArchive.settingsPath)),
           let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            settings = dict
        }
        try fm.removeItem(at: pendingDir)
        return Applied(manifest: manifest, settings: settings, isUndo: false)
    }

    /// 바꿔 넣은 저장소가 안 열릴 때: 원래 기록을 제자리로.
    public func rollback() throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: previousDir.path) else { return }
        for item in liveItems where fm.fileExists(atPath: dir.appendingPathComponent(item).path) {
            try fm.removeItem(at: dir.appendingPathComponent(item))
        }
        for item in liveItems where fm.fileExists(atPath: previousDir.appendingPathComponent(item).path) {
            try fm.moveItem(at: previousDir.appendingPathComponent(item), to: dir.appendingPathComponent(item))
        }
        try fm.removeItem(at: previousDir)
    }
}

/// 백업에 실을 설정: 사용자가 고른 것만. 건강 앱·알림 권한은 기기마다 따로라서
/// '켜짐'을 옮기면 권한 없이 켜진 척만 한다(새 폰에서 다시 켜면 권한을 묻는다).
public enum BackupSettings {
    public static let portableKeys: Set<String> = [
        // 첫 화면 답·나
        "useMode", "onboarding.done", "myNickname", "profile.startYear", "profile.frequency",
        "player.level", "record.mode", "cycle.feature", "maxHeartRate",
        // 쉼·퀘스트·첫 빙판
        "restRanges", "quest.monthTargets", "quest.monthlyTarget", "firstIce.done", "prestarter", "starterGear.ready",
        // 화면 배치·고른 것
        "homeBlocks", "homeHidden", "lockerOpen", "lineupAsRink", "practiceVoice", "selectedTeamID",
        "scoreboard.landscape", "rink.removed", "aiSummaryIncludeNotes", "outdoor.region",
    ]

    public static func portable(_ all: [String: Any]) -> [String: Any] {
        all.filter { portableKeys.contains($0.key) }
    }
}
