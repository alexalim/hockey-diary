import XCTest
import HockeyCore

// 테스트 계층: Unit — 백업 파일 묶기·풀기와 다음 실행 때 저장소 바꿔 넣기(임시 폴더의 실제 파일로).
// 기록은 이 아이폰에만 있어서 앱을 지우거나 새 폰으로 옮기면 사라졌다. 백업 파일 한 개로 저장소 한 벌을 옮긴다.
final class BackupTests: XCTestCase {
    private var tmp: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        tmp = fm.temporaryDirectory.appendingPathComponent("backup-tests-\(UUID().uuidString)")
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? fm.removeItem(at: tmp) }

    private func write(_ text: String, _ path: String, in root: URL) throws {
        let url = root.appendingPathComponent(path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func read(_ path: String, in root: URL) -> String? {
        (try? Data(contentsOf: root.appendingPathComponent(path))).map { String(decoding: $0, as: UTF8.self) }
    }

    private func manifest(build: Int = 140) -> BackupArchive.Manifest {
        BackupArchive.Manifest(createdAt: Date(timeIntervalSince1970: 1_800_000_000), appBuild: build, counts: ["활동": 3])
    }

    /// 백업 파일 안의 모양 그대로 폴더를 만든다(저장소 한 파일 + 큰 사진 폴더 + 설정).
    private func makeBackupFolder(store: String = "백업 저장소", photo: String = "백업 사진") throws -> URL {
        let src = tmp.appendingPathComponent("src")
        try write(store, BackupArchive.storeFilePath, in: src)
        try write(photo, BackupArchive.externalFolderPath + "/_EXTERNAL_DATA/ABC", in: src)
        return src
    }

    // MARK: 묶기·풀기

    func testPackThenUnpackGivesBackEveryFileIncludingHiddenFolders() throws {
        // 큰 사진은 저장소 옆 숨은 폴더(.이름_SUPPORT)에 따로 있다. 숨은 폴더를 빠뜨리면 사진만 사라진다.
        let src = try makeBackupFolder()
        try write("설정", "settings.plist", in: src)
        let file = tmp.appendingPathComponent("b.mahada")
        try BackupArchive.pack(directory: src, manifest: manifest(), to: file)

        let out = tmp.appendingPathComponent("out")
        let m = try BackupArchive.unpack(file, into: out)
        XCTAssertEqual(m, manifest())
        XCTAssertEqual(read(BackupArchive.storeFilePath, in: out), "백업 저장소")
        XCTAssertEqual(read(BackupArchive.externalFolderPath + "/_EXTERNAL_DATA/ABC", in: out), "백업 사진")
        XCTAssertEqual(read("settings.plist", in: out), "설정")
        XCTAssertEqual(try BackupArchive.readManifest(file), manifest(), "고르기 전에 날짜·개수만 먼저 읽는다")
    }

    func testRefusesFilesThatAreNotBackups() throws {
        let file = tmp.appendingPathComponent("photo.jpg")
        try Data("그냥 사진".utf8).write(to: file)
        XCTAssertThrowsError(try BackupArchive.readManifest(file)) { e in
            XCTAssertEqual(e as? BackupArchive.Failure, .notBackup)
        }
    }

    func testRefusesCutOffFiles() throws {
        // 보내다 끊긴 파일을 반쯤 풀어 넣으면 안 된다.
        let src = try makeBackupFolder()
        let file = tmp.appendingPathComponent("b.mahada")
        try BackupArchive.pack(directory: src, manifest: manifest(), to: file)
        let whole = try Data(contentsOf: file)
        try whole.prefix(whole.count - 3).write(to: file)
        XCTAssertThrowsError(try BackupArchive.unpack(file, into: tmp.appendingPathComponent("out"))) { e in
            XCTAssertEqual(e as? BackupArchive.Failure, .truncated)
        }
    }

    func testRefusesPathsThatEscapeTheFolder() {
        // 남이 만든 파일이 '../' 로 앱 폴더 밖을 덮어쓰지 못하게.
        XCTAssertFalse(BackupArchive.isSafe(path: "../Preferences/x.plist"))
        XCTAssertFalse(BackupArchive.isSafe(path: "store/../../x"))
        XCTAssertFalse(BackupArchive.isSafe(path: "/etc/x"))
        XCTAssertFalse(BackupArchive.isSafe(path: ""))
        XCTAssertTrue(BackupArchive.isSafe(path: "store/.store_SUPPORT/_EXTERNAL_DATA/ABC"))
    }

    func testRefusesBackupsFromANewerFormat() throws {
        var m = manifest()
        m.formatVersion = BackupArchive.formatVersion + 1
        let file = tmp.appendingPathComponent("b.mahada")
        try BackupArchive.pack(directory: try makeBackupFolder(), manifest: m, to: file)
        XCTAssertThrowsError(try BackupArchive.readManifest(file)) { e in
            XCTAssertEqual(e as? BackupArchive.Failure, .newerFormat)
        }
    }

    // MARK: 다음 실행 때 바꿔 넣기

    private func liveStore() throws -> (BackupRestore, URL) {
        let dir = tmp.appendingPathComponent("AppSupport")
        try write("지금 저장소", "default.store", in: dir)
        try write("남은 쓰기 기록", "default.store-wal", in: dir)
        try write("남은 공유 메모리", "default.store-shm", in: dir)
        try write("지금 사진", ".default_SUPPORT/_EXTERNAL_DATA/OLD", in: dir)
        return (BackupRestore(storeURL: dir.appendingPathComponent("default.store")), dir)
    }

    private func backupFile(build: Int = 140) throws -> URL {
        let file = tmp.appendingPathComponent("b.mahada")
        try BackupArchive.pack(directory: try makeBackupFolder(), manifest: manifest(build: build), to: file)
        return file
    }

    func testStagingDoesNotTouchTheLiveStore() throws {
        // 고른 뒤에는 예약만 한다. 열려 있는 저장소를 건드리면 지금 화면의 기록이 깨진다.
        let (r, dir) = try liveStore()
        XCTAssertFalse(r.hasPending)
        _ = try r.stage(archive: try backupFile(), appBuild: 142)
        XCTAssertTrue(r.hasPending)
        XCTAssertEqual(read("default.store", in: dir), "지금 저장소")
        XCTAssertEqual(read("default.store-wal", in: dir), "남은 쓰기 기록")
        // 다시 열기 전에 마음이 바뀌면 취소한다. 그러면 다음 실행 때 아무것도 안 바뀐다.
        try r.cancelPending()
        XCTAssertFalse(r.hasPending)
        XCTAssertNil(try r.applyPending())
        XCTAssertEqual(read("default.store", in: dir), "지금 저장소")
    }

    func testRefusesBackupsMadeByANewerApp() throws {
        // 새 빌드가 만든 저장소는 옛 빌드가 못 연다. 예약하지 않는다.
        let (r, _) = try liveStore()
        XCTAssertThrowsError(try r.stage(archive: try backupFile(build: 150), appBuild: 142)) { e in
            XCTAssertEqual(e as? BackupArchive.Failure, .newerApp)
        }
        XCTAssertFalse(r.hasPending)
        XCTAssertNoThrow(try r.stage(archive: try backupFile(build: 150), appBuild: 0), "빌드 번호를 모르면(개발 빌드) 막지 않는다")
    }

    func testApplyReplacesTheStoreAndKeepsTheOldOneAside() throws {
        let (r, dir) = try liveStore()
        _ = try r.stage(archive: try backupFile(), appBuild: 142)
        let applied = try r.applyPending()
        XCTAssertEqual(applied?.manifest, manifest())
        XCTAssertEqual(read("default.store", in: dir), "백업 저장소")
        XCTAssertEqual(read(".default_SUPPORT/_EXTERNAL_DATA/ABC", in: dir), "백업 사진")
        XCTAssertNil(read(".default_SUPPORT/_EXTERNAL_DATA/OLD", in: dir), "옛 사진이 새 저장소 폴더에 섞이지 않는다")
        // 옛 -wal·-shm 이 새 저장소 옆에 남으면 SQLite가 옛 쓰기 기록을 새 파일에 덮어 써 저장소가 깨진다.
        XCTAssertFalse(fm.fileExists(atPath: dir.appendingPathComponent("default.store-wal").path))
        XCTAssertFalse(fm.fileExists(atPath: dir.appendingPathComponent("default.store-shm").path))
        XCTAssertFalse(r.hasPending, "한 번만 바꿔 넣는다")
        XCTAssertNil(try r.applyPending(), "예약이 없으면 아무것도 안 한다")
        // 바꾸기 전 기록은 한 벌 남긴다.
        XCTAssertEqual(read("BeforeRestore/default.store", in: dir), "지금 저장소")
        XCTAssertEqual(read("BeforeRestore/default.store-wal", in: dir), "남은 쓰기 기록")
        XCTAssertEqual(read("BeforeRestore/.default_SUPPORT/_EXTERNAL_DATA/OLD", in: dir), "지금 사진")
    }

    func testRollbackPutsTheOldStoreBackWhenTheRestoredOneWillNotOpen() throws {
        // 바꿔 넣은 저장소가 안 열리면 빈 앱(임시 저장소)으로 띄우지 말고 원래 기록으로 되돌린다.
        let (r, dir) = try liveStore()
        _ = try r.stage(archive: try backupFile(), appBuild: 142)
        _ = try r.applyPending()
        try r.rollback()
        XCTAssertEqual(read("default.store", in: dir), "지금 저장소")
        XCTAssertEqual(read("default.store-wal", in: dir), "남은 쓰기 기록")
        XCTAssertEqual(read(".default_SUPPORT/_EXTERNAL_DATA/OLD", in: dir), "지금 사진")
        XCTAssertNil(read(".default_SUPPORT/_EXTERNAL_DATA/ABC", in: dir))
    }

    func testApplyWorksOnAFreshInstallWithNoStoreYet() throws {
        // 새 폰: 저장소가 아직 없을 수 있다.
        let dir = tmp.appendingPathComponent("Fresh")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let r = BackupRestore(storeURL: dir.appendingPathComponent("default.store"))
        _ = try r.stage(archive: try backupFile(), appBuild: 142)
        XCTAssertNotNil(try r.applyPending())
        XCTAssertEqual(read("default.store", in: dir), "백업 저장소")
    }

    func testAppliedSettingsComeBackFromTheFile() throws {
        let (r, _) = try liveStore()
        let src = try makeBackupFolder()
        let plist = try PropertyListSerialization.data(fromPropertyList: ["myNickname": "하키왕"], format: .binary, options: 0)
        try plist.write(to: src.appendingPathComponent(BackupArchive.settingsPath))
        let file = tmp.appendingPathComponent("s.mahada")
        try BackupArchive.pack(directory: src, manifest: manifest(), to: file)
        _ = try r.stage(archive: file, appBuild: 142)
        XCTAssertEqual(try r.applyPending()?.settings?["myNickname"] as? String, "하키왕")
    }

    // MARK: 불러오기 되돌리기 — BeforeRestore 한 벌로 돌아간다(되돌리기도 다시 되돌릴 수 있다)

    func testUndoPutsTheRecordsAndChoicesFromBeforeTheRestoreBack() throws {
        let (r, dir) = try liveStore()
        XCTAssertFalse(r.canUndo, "불러온 적이 없으면 되돌릴 것도 없다")
        _ = try r.stage(archive: try backupFile(), appBuild: 142)
        let applied = try r.applyPending(currentSettings: ["myNickname": "지금 이름"])
        XCTAssertFalse(applied?.isUndo ?? true)
        XCTAssertTrue(r.canUndo)

        try r.stageUndo()
        XCTAssertTrue(r.hasPendingUndo)
        XCTAssertEqual(read("default.store", in: dir), "백업 저장소", "되돌리기도 예약만 한다(열린 저장소는 못 바꾼다)")

        let undone = try XCTUnwrap(try r.applyPending(currentSettings: ["myNickname": "백업 이름"]))
        XCTAssertTrue(undone.isUndo)
        XCTAssertNil(undone.manifest)
        XCTAssertEqual(undone.settings?["myNickname"] as? String, "지금 이름", "불러오기 전 설정도 돌아온다")
        XCTAssertEqual(read("default.store", in: dir), "지금 저장소")
        XCTAssertEqual(read("default.store-wal", in: dir), "남은 쓰기 기록", "쓰기 기록까지 같이 돌아와야 마지막 기록이 안 빠진다")
        XCTAssertEqual(read(".default_SUPPORT/_EXTERNAL_DATA/OLD", in: dir), "지금 사진")
        XCTAssertNil(read(".default_SUPPORT/_EXTERNAL_DATA/ABC", in: dir))
        XCTAssertFalse(r.hasPendingUndo, "한 번만")
        // 되돌리기도 다시 되돌릴 수 있게 백업 쪽이 BeforeRestore 에 남는다.
        XCTAssertTrue(r.canUndo)
        XCTAssertEqual(read("BeforeRestore/default.store", in: dir), "백업 저장소")
    }

    func testUndoNeedsSomethingToUndo() throws {
        let (r, _) = try liveStore()
        XCTAssertThrowsError(try r.stageUndo()) { XCTAssertEqual($0 as? BackupArchive.Failure, .nothingToUndo) }
        XCTAssertFalse(r.hasPendingUndo)
    }

    func testStagingOneCancelsTheOther() throws {
        let (r, _) = try liveStore()
        _ = try r.stage(archive: try backupFile(), appBuild: 142)
        _ = try r.applyPending()
        _ = try r.stage(archive: try backupFile(), appBuild: 142)
        try r.stageUndo()
        XCTAssertFalse(r.hasPending, "되돌리기를 고르면 고른 백업 예약은 취소")
        _ = try r.stage(archive: try backupFile(), appBuild: 142)
        XCTAssertFalse(r.hasPendingUndo, "백업을 고르면 되돌리기 예약은 취소")
        try r.cancelPending()
        XCTAssertFalse(r.hasPending)
        try r.stageUndo()
        try r.cancelUndo()
        XCTAssertFalse(r.hasPendingUndo)
        XCTAssertNil(try r.applyPending(), "취소했으면 다음 실행에 아무것도 바꾸지 않는다")
    }

    func testFailedUndoSwapsBackWithoutDeletingEitherSet() throws {
        // 되돌린 저장소가 안 열리면 원래(백업) 쪽으로 다시 바꾼다. rollback 처럼 지금 것을 지우면 원래 기록이 사라진다.
        let (r, dir) = try liveStore()
        _ = try r.stage(archive: try backupFile(), appBuild: 142)
        _ = try r.applyPending()
        try r.stageUndo()
        let undone = try XCTUnwrap(try r.applyPending())
        try r.swapBack(settings: undone.settings)
        XCTAssertEqual(read("default.store", in: dir), "백업 저장소")
        XCTAssertEqual(read("BeforeRestore/default.store", in: dir), "지금 저장소")
        XCTAssertEqual(read("BeforeRestore/default.store-wal", in: dir), "남은 쓰기 기록")
    }

    /// 불러오기까지 마친 상태: 앱 폴더 = 백업, BeforeRestore = 지금 저장소 + 그때 설정("지금 이름").
    private func restored() throws -> (BackupRestore, URL) {
        let (r, dir) = try liveStore()
        _ = try r.stage(archive: try backupFile(), appBuild: 142)
        _ = try r.applyPending(currentSettings: ["myNickname": "지금 이름"])
        return (r, dir)
    }

    func testUndoOfASetLeftByAnOlderBuildLeavesTheChoicesAlone() throws {
        // 빌드 146 이전에 불러온 한 벌에는 설정 파일이 없다. 빈 설정으로 되돌리면 첫 화면 답·이름이 모두 지워진다.
        let (r, dir) = try restored()
        try fm.removeItem(at: dir.appendingPathComponent("BeforeRestore/settings.plist"))
        try r.stageUndo()
        let undone = try XCTUnwrap(try r.applyPending(currentSettings: ["myNickname": "백업 이름"]))
        XCTAssertEqual(read("default.store", in: dir), "지금 저장소", "기록은 되돌린다")
        XCTAssertNil(undone.settings, "그때 설정을 모르면 지금 설정을 건드리지 않는다")
    }

    func testUndoThatFailsHalfwayPutsBothSetsBackItself() throws {
        // 맞바꾼 뒤 설정 기록이 실패하면 스스로 다시 맞바꾼다. 앱이 rollback 하면 지금 앱 폴더의 원래 기록이 지워진다.
        let (r, dir) = try restored()
        let settings = dir.appendingPathComponent("BeforeRestore/settings.plist")
        try fm.removeItem(at: settings)
        try fm.createDirectory(at: settings, withIntermediateDirectories: true)   // 그 자리에 쓸 수 없게
        try r.stageUndo()
        XCTAssertThrowsError(try r.applyPending(currentSettings: ["myNickname": "백업 이름"]))
        XCTAssertEqual(read("default.store", in: dir), "백업 저장소", "되돌리기 전 그대로")
        XCTAssertEqual(read("BeforeRestore/default.store", in: dir), "지금 저장소")
        XCTAssertEqual(read("BeforeRestore/default.store-wal", in: dir), "남은 쓰기 기록")
        XCTAssertTrue(r.canUndo, "다시 해 볼 수 있다")
    }

    func testSwapBackAlsoPutsTheMatchingChoicesBack() throws {
        // 되돌린 저장소가 안 열려 다시 맞바꾸면, 불러오기 전 기록 옆에 그 기록의 설정이 다시 놓여야 한다.
        let (r, _) = try restored()
        try r.stageUndo()
        let undone = try XCTUnwrap(try r.applyPending(currentSettings: ["myNickname": "백업 이름"]))
        try r.swapBack(settings: undone.settings)
        try r.stageUndo()
        let again = try XCTUnwrap(try r.applyPending(currentSettings: ["myNickname": "백업 이름"]))
        XCTAssertEqual(again.settings?["myNickname"] as? String, "지금 이름", "백업 쪽 설정과 짝지어지면 원래 이름을 잃는다")
    }

    func testSwapBackOfASetWithoutChoicesLeavesNoChoicesBeside() throws {
        let (r, dir) = try restored()
        try fm.removeItem(at: dir.appendingPathComponent("BeforeRestore/settings.plist"))
        try r.stageUndo()
        let undone = try XCTUnwrap(try r.applyPending(currentSettings: ["myNickname": "백업 이름"]))
        try r.swapBack(settings: undone.settings)
        XCTAssertFalse(fm.fileExists(atPath: dir.appendingPathComponent("BeforeRestore/settings.plist").path),
                       "원래 없던 설정 파일이 백업 쪽 설정으로 생기면 안 된다")
    }

    func testALeftoverSwapFolderIsNeverDeleted() throws {
        // 맞바꾸던 중 앱이 죽으면 한쪽 기록이 임시 폴더에 남는다. 다음 맞바꾸기가 그 폴더를 지우면 그 기록이 사라진다.
        let (r, dir) = try restored()
        try write("남은 기록", "SwapRestore.tmp/default.store", in: dir)
        try r.stageUndo()
        XCTAssertThrowsError(try r.applyPending())
        XCTAssertEqual(read("SwapRestore.tmp/default.store", in: dir), "남은 기록")
        XCTAssertEqual(read("default.store", in: dir), "백업 저장소")
        XCTAssertEqual(read("BeforeRestore/default.store", in: dir), "지금 저장소")
    }

    func testASwapCutOffAtTheLastStepIsFinishedOnTheNextLaunch() throws {
        // 두 번 옮기기를 마치고 마지막 이름 바꾸기 전에 죽은 경우: 임시 폴더만 있고 BeforeRestore 가 없다. 어느 쪽인지 분명하니 마무리한다.
        let (r, dir) = try restored()
        try fm.moveItem(at: dir.appendingPathComponent("BeforeRestore"), to: dir.appendingPathComponent("SwapRestore.tmp"))
        XCTAssertNil(try r.applyPending())
        XCTAssertEqual(read("BeforeRestore/default.store", in: dir), "지금 저장소")
        XCTAssertTrue(r.canUndo)
        XCTAssertFalse(fm.fileExists(atPath: dir.appendingPathComponent("SwapRestore.tmp").path))
    }

    func testABrokenBookingChangesNothingAndKeepsTheEarlierSet() throws {
        // 예약 정보가 망가져 옮기기 전에 실패하면 아무것도 바뀌지 않아야 한다(앱은 이제 rollback 하지 않는다).
        let (r, dir) = try restored()
        _ = try r.stage(archive: try backupFile(), appBuild: 142)
        try write("망가짐", "PendingRestore/manifest.json", in: dir)
        XCTAssertThrowsError(try r.applyPending())
        XCTAssertEqual(read("default.store", in: dir), "백업 저장소")
        XCTAssertEqual(read("BeforeRestore/default.store", in: dir), "지금 저장소")
    }

    func testPickingABrokenFileKeepsTheUndoThatWasBooked() throws {
        let (r, _) = try restored()
        try r.stageUndo()
        try write("백업 아님", "broken.mahada", in: tmp)
        XCTAssertThrowsError(try r.stage(archive: tmp.appendingPathComponent("broken.mahada"), appBuild: 142))
        XCTAssertTrue(r.hasPendingUndo, "고른 파일이 잘못돼 실패하면 되돌리기 예약은 그대로")
    }

    // MARK: 설정

    func testOnlyChoicesTheUserMadeTravelNotPermissionsOfThisPhone() {
        // 건강 앱 권한·알림 권한은 기기마다 따로다. '켜짐'을 옮기면 권한 없이 켜진 척만 한다.
        let all: [String: Any] = ["myNickname": "하키왕", "useMode": "hockey", "healthEnabled": true,
                                  "cycleEnabled": true, "teamReminder": true, "workoutNudgeSkipped": ["a"], "AppleLanguages": ["ko"]]
        let picked = BackupSettings.portable(all)
        XCTAssertEqual(Set(picked.keys), ["myNickname", "useMode"])
    }
}
