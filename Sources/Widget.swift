import AppKit
import Foundation
import SwiftUI
import WidgetKit

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> QuotaEntry {
        QuotaEntry(date: .now, snapshot: nil, preview: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (QuotaEntry) -> Void) {
        completion(QuotaEntry(date: .now, snapshot: WidgetStore.read(), preview: context.isPreview))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuotaEntry>) -> Void) {
        let now = Date()
        let snapshot = WidgetStore.read()
        let horizon = now.addingTimeInterval(30 * 60)
        var dates: Set<Date> = [now]
        for reading in snapshot?.readings.values.map({ $0 }) ?? [] {
            for row in reading.rows {
                guard let reset = row.reset else { continue }
                let resetDate = Date(timeIntervalSince1970: reset)
                var change = max(now, resetDate.addingTimeInterval(-86_400))
                if change == now {
                    let remaining = resetDate.timeIntervalSince(now)
                    guard remaining > 0 else { continue }
                    change = resetDate.addingTimeInterval(-60 * (ceil(remaining / 60) - 1))
                } else {
                    let hours = floor(resetDate.timeIntervalSince(now) / 3600)
                    let nextHour = resetDate.addingTimeInterval(1 - 3600 * hours)
                    if nextHour < change && nextHour <= horizon { dates.insert(nextHour) }
                }
                while change <= horizon && change <= resetDate {
                    dates.insert(change)
                    change = change.addingTimeInterval(60)
                }
            }
        }
        let entries = dates.sorted().map { QuotaEntry(date: $0, snapshot: snapshot, preview: false) }
        completion(Timeline(entries: entries, policy: .after(horizon)))
    }
}

struct QuotaEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    let preview: Bool
}

struct WidgetCard: View {
    let entry: QuotaEntry
    @Environment(\.widgetFamily) private var family
    private let instrumentBlue = Color(red: 91.0 / 255, green: 171.0 / 255, blue: 1)

    var body: some View {
        let expanded = family == .systemExtraLarge
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Agent 额度", systemImage: "gauge.with.dots.needle.50percent")
                    .font(.system(size: 11, weight: .semibold))
                Spacer()
                if let snapshot = entry.snapshot {
                    if !snapshot.failed.isEmpty {
                        Text("部分额度更新失败")
                    } else if let oldest = snapshot.readings.values.map(\.updated).min() {
                        Text(Date(timeIntervalSince1970: oldest), style: .time)
                    }
                }
                Link(destination: URL(string: "agent-quota-native://refresh")!) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .semibold))
                }
                .accessibilityLabel("立即刷新额度")
            }
            .font(.system(size: 9)).foregroundStyle(.white.opacity(0.68))

            HStack(spacing: 8) {
                group("Codex", key: "codex", slots: ["codex-5h", "codex-weekly"], labels: ["5 小时", "每周"], tint: instrumentBlue,
                      marks: [["codex"], ["codex"]])
                Rectangle().fill(.white.opacity(0.15)).frame(width: 1, height: 72)
                group("Antigravity", key: "agy",
                      slots: expanded ? ["gemini-5h", "gemini-weekly", "3p-5h", "3p-weekly"] :
                          ["gemini-5h", "gemini-weekly"],
                      labels: expanded ? ["Gemini 5 小时", "Gemini 每周", "Claude / GPT 5 小时", "Claude / GPT 每周"] :
                          ["Gemini 5 小时", "Gemini 每周"],
                      tint: instrumentBlue, marks: [["gemini-color"], ["gemini-color"], ["claude-color", "openai"], ["claude-color", "openai"]])
            }
            if entry.snapshot == nil && !entry.preview {
                Text("等待本机额度同步").font(.system(size: 9)).foregroundStyle(.white.opacity(0.58))
            }
        }
        .padding(.horizontal, 5)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.14, green: 0.20, blue: 0.29), Color(red: 0.08, green: 0.12, blue: 0.19)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private func group(_ name: String, key: String, slots: [String], labels: [String], tint: Color, marks: [[String]]) -> some View {
        let reading = entry.snapshot?.readings[key]
        return VStack(spacing: 6) {
            Text(name).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.66))
            HStack(spacing: 4) {
                ForEach(labels.indices, id: \.self) { index in
                    let row = reading?.quota(for: slots[index])
                    let sample = [78.0, 58, 100, 79]
                    ring(label: labels[index], percent: row?.percent ?? (entry.preview ? sample[index] : nil),
                         reset: row?.reset, tint: tint, marks: marks[index])
                }
            }
        }
        .opacity(entry.snapshot?.failed.contains(key) == true ? 0.58 : 1)
    }

    private func ring(label: String, percent: Double?, reset: Double?, tint: Color, marks: [String]) -> some View {
        let color: Color
        switch percent ?? 100 {
        case ...20:
            color = Color(red: 242.0 / 255, green: 139.0 / 255, blue: 105.0 / 255)
        case ..<50:
            color = Color(red: 180.0 / 255, green: 161.0 / 255, blue: 233.0 / 255)
        default:
            color = tint
        }
        return VStack(spacing: 3) {
            ZStack {
                Circle().stroke(.white.opacity(0.15), lineWidth: 5.5)
                Circle().trim(from: 0, to: min(1, max(0, (percent ?? 0) / 100)))
                    .stroke(color, style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                HStack(spacing: 1) {
                    ForEach(marks, id: \.self) { name in
                        if let url = Bundle.main.url(forResource: name, withExtension: "png"),
                           let image = NSImage(contentsOf: url) {
                            Image(nsImage: image)
                                .renderingMode(.template)
                                .resizable().scaledToFit()
                                .foregroundStyle(tint)
                                .frame(width: marks.count == 1 ? 22 : 12,
                                       height: marks.count == 1 ? 22 : 12)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
            .frame(width: 36, height: 36).padding(.vertical, 2)
            Text(percent.map { $0.formatted(.number.precision(.fractionLength(0...1))) + "%" } ?? "—")
                .font(.system(size: 21, weight: .bold, design: .rounded))
            Text(label).font(.system(size: 9, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
            Text(countdown(reset))
            .font(.system(size: 9, design: .monospaced))
            .foregroundStyle(.white.opacity(0.66))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
    }
    private func countdown(_ reset: Double?) -> String {
        guard let reset else { return "—" }
        let seconds = reset - entry.date.timeIntervalSince1970
        guard seconds > 0 else { return "待同步" }
        if seconds > 86_400 {
            let hours = Int(seconds / 3600)
            return "\(hours / 24)天\(hours % 24)小时"
        }
        let minutes = Int(ceil(seconds / 60))
        return "\(minutes / 60)小时\(minutes % 60)分钟"
    }

}

@main
struct AgentQuotaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetStore.kind, provider: Provider()) { entry in
            WidgetCard(entry: entry)
        }
        .configurationDisplayName("Agent 额度")
        .description("同时查看 Codex 和 Google Antigravity 的剩余额度和重置倒计时。")
        .supportedFamilies([.systemMedium, .systemExtraLarge])
    }
}
