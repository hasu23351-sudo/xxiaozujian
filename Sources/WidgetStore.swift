import Foundation

struct Quota: Codable {
    let name: String
    let percent: Double
    let reset: Double?
    var slot: String? = nil
}

struct Reading: Codable {
    let rows: [Quota]
    let updated: Double

    func quota(for slot: String) -> Quota? {
        let legacyNames = [
            "codex-5h": "5 小时", "codex-weekly": "每周",
            "gemini-5h": "Gemini · 5 小时", "gemini-weekly": "Gemini · 每周",
            "3p-5h": "Claude / GPT · 5 小时", "3p-weekly": "Claude / GPT · 每周"
        ]
        return rows.first { $0.slot == slot } ??
            rows.first { $0.slot == nil && $0.name == legacyNames[slot] }
    }
}

struct WidgetSnapshot: Codable {
    let readings: [String: Reading]
    let failed: Set<String>
}

enum WidgetStore {
    static let kind = "local.agent-quota-card.widget"
    static var url: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support", isDirectory: true)
            .appendingPathComponent("AgentQuotaWidget", isDirectory: true)
            .appendingPathComponent("quota-snapshot.json")
    }

    private static var hostURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Containers/local.agent-quota-native.widget/Data", isDirectory: true)
            .appendingPathComponent("Library/Application Support/AgentQuotaWidget", isDirectory: true)
            .appendingPathComponent("quota-snapshot.json")
    }

    static func read() -> WidgetSnapshot? { read(from: url) }

    static func readForHost() -> WidgetSnapshot? { read(from: hostURL) }

    private static func read(from url: URL) -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    static func write(_ snapshot: WidgetSnapshot) throws {
        let url = hostURL
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
    }
}
