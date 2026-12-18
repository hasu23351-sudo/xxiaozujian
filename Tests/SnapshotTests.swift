import Foundation

@main
struct SnapshotTests {
    static func main() throws {
        let legacy = #"{"readings":{"agy":{"rows":[{"name":"Gemini · 每周","percent":24},{"name":"Gemini · 5 小时","percent":84}],"updated":123}},"failed":["agy"]}"#
        let snapshot = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(legacy.utf8))
        let reading = snapshot.readings["agy"]!
        precondition(reading.quota(for: "gemini-5h")?.percent == 84)
        precondition(reading.quota(for: "gemini-weekly")?.percent == 24)
        let missing = Reading(rows: [Quota(name: "New label", percent: 24, reset: nil, slot: "gemini-weekly")],
                              updated: 123)
        precondition(missing.quota(for: "gemini-5h") == nil)
        precondition(missing.quota(for: "gemini-weekly")?.percent == 24)
        let roundTrip = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(snapshot))
        precondition(roundTrip.readings["agy"]?.updated == 123)
        precondition(roundTrip.failed == ["agy"])
        print("Passed: reordered windows, missing windows, legacy snapshots and timestamp preservation.")
    }
}
