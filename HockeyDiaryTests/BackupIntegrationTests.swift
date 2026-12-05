// 테스트 계층: Integration — 실제 파일 SwiftData 저장소로 백업 파일을 만들고, 다른 폴더(새 폰 역할)에 바꿔 넣어 다시 연다. Mock 없음.
import XCTest
import SwiftData
import HockeyCore
@testable import HockeyDiary

@MainActor
final class BackupIntegrationTests: XCTestCase {
    private var tmp: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        tmp = fm.temporaryDirectory.appendingPathComponent("backup-it-\(UUID().uuidString)")
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? fm.removeItem(at: tmp) }

    private func listing(_ dir: URL) -> String {
        (fm.enumerator(atPath: dir.path)?.allObjects as? [String] ?? []).sorted().joined(separator: ", ")
    }

    func testBackupCarriesRecordsLinksAndLargePhotosToAnotherPhone() throws {
        // 큰 사진(약 1MB)은 저장소 밖 숨은 폴더에 따로 저장된다. 작은 사진으로 시험하면 그 폴더를 빠뜨려도 통과한다.
        var photo = Data(count: 1_000_000)
        for i in photo.indices { photo[i] = UInt8.random(in: 0...255) }

        // 지금 폰: 기록·배운 기술 연결·큰 사진.
        let oldDir = tmp.appendingPathComponent("OldPhone")
        try fm.createDirectory(at: oldDir, withIntermediateDirectories: true)
        let oldStore = oldDir.appendingPathComponent("default.store")
        let file: URL
        do {
            let c = try AppSchema.container(url: oldStore)
            let ctx = c.mainContext
            let s = Session(type: .lesson, startsAt: Date(timeIntervalSince1970: 1_800_000_000), minutes: 75)
            s.wentWell = "크로스오버 바깥 발"
            ctx.insert(s)
            let skill = Skill(name: "백 크로스오버", category: "스케이팅")
            ctx.insert(skill)
            let l = SkillLearning()
            ctx.insert(l)
            l.session = s; l.skill = skill; l.feedback = "무릎을 더 굽히기"
            let p = PhotoAsset(imageData: photo)
            ctx.insert(p)
            p.session = s
            try ctx.save()   // 저장 직후라 쓰기가 아직 -wal 에만 있을 수 있다. 사본은 그것까지 담아야 한다.

            let (made, manifest) = try BackupService.makeBackup(container: c)
            XCTAssertEqual(manifest.counts["활동"], 1)
            XCTAssertEqual(manifest.counts["사진"], 1)
            XCTAssertTrue(fm.fileExists(atPath: oldDir.appendingPathComponent(BackupRestore(storeURL: oldStore).supportFolderName).path),
                          "큰 사진 폴더 이름이 짐작과 다르다: \(listing(oldDir))")
            file = tmp.appendingPathComponent("saved.mahada")
            try fm.copyItem(at: made, to: file)
        }

        // 새 폰: 이미 다른 기록이 조금 있다(설치 직후 기본 기술 등).
        let newDir = tmp.appendingPathComponent("NewPhone")
        try fm.createDirectory(at: newDir, withIntermediateDirectories: true)
        let newStore = newDir.appendingPathComponent("default.store")
        do {
            let c = try AppSchema.container(url: newStore)
            c.mainContext.insert(Session(type: .freePractice))
            try c.mainContext.save()
        }

        let restore = BackupRestore(storeURL: newStore)
        try restore.stage(archive: file, appBuild: 0)
        XCTAssertNotNil(try restore.applyPending())

        let c = try AppSchema.container(url: newStore)
        let ctx = c.mainContext
        let sessions = try ctx.fetch(FetchDescriptor<Session>())
        XCTAssertEqual(sessions.count, 1, "새 폰에 있던 기록은 백업으로 바뀐다(합치지 않는다)")
        let s = try XCTUnwrap(sessions.first)
        XCTAssertEqual(s.wentWell, "크로스오버 바깥 발")
        XCTAssertEqual(s.minutes, 75)
        XCTAssertEqual(s.learnings.first?.skill?.name, "백 크로스오버", "기록↔기술 연결이 그대로")
        XCTAssertEqual(s.learnings.first?.feedback, "무릎을 더 굽히기")
        XCTAssertEqual(s.photos.first?.imageData, photo, "큰 사진의 바이트가 그대로: \(listing(newDir))")
        XCTAssertTrue(fm.fileExists(atPath: restore.previousDir.appendingPathComponent("default.store").path), "바꾸기 전 기록 한 벌")
    }

    func testUndoBringsBackTheRecordsFromBeforeTheRestore() throws {
        // 앱과 같은 순서: 바꿔 넣기·되돌리기는 저장소를 열기 전에만 한다(열린 저장소 밑에서 파일을 바꾸지 않는다).
        let oldStore = tmp.appendingPathComponent("OldPhone/default.store")
        try fm.createDirectory(at: oldStore.deletingLastPathComponent(), withIntermediateDirectories: true)
        let file: URL
        do {
            let c = try AppSchema.container(url: oldStore)
            c.mainContext.insert(Session(type: .lesson))
            try c.mainContext.save()
            file = tmp.appendingPathComponent("saved.mahada")
            try fm.copyItem(at: try BackupService.makeBackup(container: c).0, to: file)
        }
        // 새 폰 저장소는 다른 폴더에서 만든 뒤 '복사'해 둔다. 앱은 다시 열 때(새 프로세스) 바꾸므로, 이 시험 안에서
        // 아직 살아 있을 수 있는 컨테이너가 연 파일을 되돌리기로 다시 열지 않게 한다.
        let seed = tmp.appendingPathComponent("Seed/default.store")
        try fm.createDirectory(at: seed.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let c = try AppSchema.container(url: seed)
            c.mainContext.insert(Session(type: .freePractice))
            try c.mainContext.save()
        }
        let newStore = tmp.appendingPathComponent("NewPhone/default.store")
        try fm.copyItem(at: seed.deletingLastPathComponent(), to: newStore.deletingLastPathComponent())
        let restore = BackupRestore(storeURL: newStore)
        try restore.stage(archive: file, appBuild: 0)
        XCTAssertEqual(try restore.applyPending()?.isUndo, false)
        try restore.stageUndo()
        XCTAssertEqual(try restore.applyPending()?.isUndo, true)

        // 컨테이너를 변수로 붙잡는다. 한 줄로 `container(...).mainContext.fetch` 하면 컨텍스트가 컨테이너를 붙잡지 않아
        // 읽는 도중 컨테이너가 풀려 시험 프로세스가 죽었다(빌드 확인 2회 크래시의 원인).
        let reopened = try AppSchema.container(url: newStore)
        let sessions = try reopened.mainContext.fetch(FetchDescriptor<Session>())
        XCTAssertEqual(sessions.map(\.type), [.freePractice], "불러오기 전 기록(새 폰의 자유 연습)으로 돌아온다")
    }
}
