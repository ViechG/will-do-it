import Foundation

enum StoreError: Error, CustomStringConvertible {
    case unreadable(String)
    case malformed(String)

    var description: String {
        switch self {
        case .unreadable(let message): return message
        case .malformed(let message): return message
        }
    }
}

/// Reads and writes `tasks.json` with the same `JSONEncoder` / `JSONDecoder`
/// settings as the installed app: pretty-printed, sorted keys, and dates as
/// Apple reference-date seconds. Empty task and plan arrays still encode with
/// the official key names (`done`, `categoryOverride`, `calendarName`).
enum JSONStore {
    static func fileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base
            .appendingPathComponent("WillDoItPreview", isDirectory: true)
            .appendingPathComponent("tasks.json")
    }

    static func load(from url: URL = fileURL()) throws -> Snapshot {
        guard FileManager.default.fileExists(atPath: url.path) else { return .empty }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw StoreError.unreadable("无法读取 tasks.json：\(error.localizedDescription)")
        }
        return try decode(data)
    }

    static func save(_ snapshot: Snapshot, to url: URL = fileURL()) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        backupOnce(around: url)
        let data = try encode(snapshot)
        if let existing = try? Data(contentsOf: url), existing == data { return }
        try data.write(to: url, options: .atomic)
    }

    static func decode(_ data: Data) throws -> Snapshot {
        let decoder = JSONDecoder()
        if let store = try? decoder.decode(StoreFile.self, from: data) {
            return Snapshot(
                tasks: store.tasks,
                plans: store.plans,
                events: store.feishuEvents ?? [],
                feishuDone: store.feishuDone ?? [],
                migratedLegacyArray: false
            )
        }
        if let legacy = try? decoder.decode([TaskItem].self, from: data) {
            return Snapshot(
                tasks: legacy,
                plans: [],
                events: [],
                feishuDone: [],
                migratedLegacyArray: true
            )
        }
        throw StoreError.malformed("tasks.json 和当前 Will Do It 的数据格式对不上，已停止写入以免覆盖原文件。")
    }

    static func encode(_ snapshot: Snapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(snapshot.file)
    }

    private static func backupOnce(around url: URL) {
        let backup = url.deletingLastPathComponent().appendingPathComponent("tasks.json.preview-backup")
        let files = FileManager.default
        guard files.fileExists(atPath: url.path), !files.fileExists(atPath: backup.path) else { return }
        try? files.copyItem(at: url, to: backup)
    }
}
