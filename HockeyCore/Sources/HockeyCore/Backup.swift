import Foundation

/// 백업 파일 한 개(.mahada). 기록 저장소 한 벌·큰 사진 폴더·설정을 묶는다.
public enum BackupArchive {
    public static let formatVersion = 1
    public static let fileExtension = "mahada"
    public static let storeFilePath = "store/store.sqlite"
    public static let externalFolderPath = "store/external"
    public static let settingsPath = "settings.plist"

    public struct Manifest: Codable, Equatable, Sendable {
        public var formatVersion: Int
        public var createdAt: Date
        public var appBuild: Int
        public var counts: [String: Int]

        public init(formatVersion: Int = BackupArchive.formatVersion, createdAt: Date, appBuild: Int, counts: [String: Int]) {
            self.formatVersion = formatVersion
            self.createdAt = createdAt
            self.appBuild = appBuild
            self.counts = counts
        }
    }

    public enum Failure: Error, Equatable {
        case notBackup, truncated, newerFormat, newerApp, badPath
    }

    public static func isSafe(path: String) -> Bool { true }

    public static func pack(directory: URL, manifest: Manifest, to file: URL) throws {}

    public static func readManifest(_ file: URL) throws -> Manifest { throw Failure.notBackup }

    public static func unpack(_ file: URL, into dir: URL) throws -> Manifest { throw Failure.notBackup }
}

/// 고른 백업을 예약해 두었다가 다음 실행 때 저장소를 열기 전에 바꿔 넣는다.
public struct BackupRestore {
    public let storeURL: URL

    public init(storeURL: URL) { self.storeURL = storeURL }

    public struct Applied {
        public let manifest: BackupArchive.Manifest
        public let settings: [String: Any]
    }

    public var hasPending: Bool { false }

    public func stage(archive: URL, appBuild: Int) throws -> BackupArchive.Manifest { throw BackupArchive.Failure.notBackup }

    public func applyPending() throws -> Applied? { nil }

    public func rollback() throws {}
}

/// 백업에 실을 설정.
public enum BackupSettings {
    public static func portable(_ all: [String: Any]) -> [String: Any] { all }
}
