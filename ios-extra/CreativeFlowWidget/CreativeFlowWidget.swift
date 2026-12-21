import WidgetKit
import SwiftUI

// CreativeFlow Home Screen and Lock Screen widget: the next video and its stage, today's daily
// tasks and the streak. The app writes a small JSON summary into the shared App Group
// (CFWidgetPlugin); this reads it. Taps open the app on that video or on Daily Tasks.

private let appGroup = "group.com.creativeminds.creativeflow"
private let scheme = "com.creativeminds.creativeflow://widget/"

private let ground = Color(red: 0x0E / 255, green: 0x0F / 255, blue: 0x13 / 255)
private let violet = Color(red: 0x83 / 255, green: 0x58 / 255, blue: 0xFF / 255)
private let ink = Color(red: 0xF4 / 255, green: 0xF1 / 255, blue: 0xF8 / 255)
private let soft = ink.opacity(0.7)
private let dim = ink.opacity(0.15)
private let flameColor = Color(red: 1, green: 0x8A / 255, blue: 0x3D / 255)

struct WVideo: Codable { let id: String; let name: String; let upload: String?; let stages: [String]; let now: Int }
struct WItem: Codable { let text: String; let done: Bool }
struct WTasks: Codable { let total: Int; let done: Int; let items: [WItem] }
struct WData: Codable { let day: String; let streak: Int; let video: WVideo?; let tasks: WTasks?; let goals: [String]? }

// Days as "YYYY-MM-DD" in the phone's own time zone, the same as the app's.
private func dayKey(_ date: Date) -> String {
    let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
}
private func dateOf(_ key: String) -> Date? {
    let p = key.split(separator: "-").compactMap { Int($0) }
    guard p.count == 3 else { return nil }
    return Calendar.current.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
}

struct CFEntry: TimelineEntry {
    let date: Date
    let data: WData?

    var isToday: Bool { data?.day == dayKey(date) }
    var wasYesterday: Bool {
        guard let d = data, let y = Calendar.current.date(byAdding: .day, value: -1, to: date) else { return false }
        return d.day == dayKey(y)
    }
    // After midnight the old summary still counts for the streak if yesterday's tasks were all done.
    var streak: Int {
        guard let d = data else { return 0 }
        if isToday { return d.streak }
        if wasYesterday, let t = d.tasks, t.total > 0, t.done >= t.total { return d.streak }
        return 0
    }
    var tasks: WTasks? { isToday ? data?.tasks : nil }
    var uploadText: String? {
        guard let key = data?.video?.upload, let day = dateOf(key) else { return nil }
        let cal = Calendar.current
        let n = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: day)).day ?? 0
        if n < 0 { return nil }
        if n == 0 { return "Upload today" }
        if n == 1 { return "Upload tomorrow" }
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate(n < 7 ? "EEE" : "MMM d")
        return "Upload " + f.string(from: day)
    }
}

struct CFProvider: TimelineProvider {
    func read() -> WData? {
        guard let json = UserDefaults(suiteName: appGroup)?.string(forKey: "widget"), let raw = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(WData.self, from: raw)
    }
    func placeholder(in context: Context) -> CFEntry { CFEntry(date: Date(), data: CFProvider.sample) }
    func getSnapshot(in context: Context, completion: @escaping (CFEntry) -> Void) {
        completion(CFEntry(date: Date(), data: context.isPreview ? (read() ?? CFProvider.sample) : read()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<CFEntry>) -> Void) {
        let now = Date(), data = read()
        let midnight = Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now).addingTimeInterval(1)
        let entries = [CFEntry(date: now, data: data), CFEntry(date: midnight, data: data)]
        completion(Timeline(entries: entries, policy: .after(midnight.addingTimeInterval(6 * 3600))))
    }
    static let sample = WData(day: dayKey(Date()), streak: 12,
        video: WVideo(id: "", name: "My Morning Routine", upload: dayKey(Date().addingTimeInterval(3 * 86400)), stages: ["Idea", "Script", "Thumbnail", "Publish"], now: 1),
        tasks: WTasks(total: 3, done: 1, items: [WItem(text: "Edit punch-ins", done: true), WItem(text: "Film a hook", done: false), WItem(text: "Photo for thumbnail", done: false)]),
        goals: ["Reach 1,000 subscribers by June", "Upload every Friday", "Get one video to 10k views"])
}

// MARK: - Parts

struct Strip: View {
    let video: WVideo
    let height: CGFloat
    let labels: Bool
    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(Array(video.stages.enumerated()), id: \.offset) { i, name in
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: min(6, height / 2))
                        .fill(i < video.now ? violet : (i == video.now ? violet.opacity(0.3) : dim))
                        .overlay(RoundedRectangle(cornerRadius: min(6, height / 2)).stroke(i == video.now ? violet : .clear, lineWidth: 2))
                        .frame(height: height)
                        .accessibilityLabel(name + (i < video.now ? ", done" : i == video.now ? ", in progress" : ", to do"))
                    if labels {
                        Text(name).font(.system(size: 13, weight: i == video.now ? .semibold : .regular))
                            .foregroundStyle(i <= video.now ? ink : soft).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
            }
        }
    }
}

struct Flame: View {
    let days: Int
    let size: CGFloat
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "flame.fill").font(.system(size: size)).foregroundStyle(flameColor)
            Text("\(days) day\(days == 1 ? "" : "s")").font(.system(size: size, weight: .semibold)).foregroundStyle(ink)
                .monospacedDigit().contentTransition(.numericText())
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(days)-day streak")
    }
}

struct TaskRow: View {
    let item: WItem
    let size: CGFloat
    let lines: Int
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 18)).foregroundStyle(item.done ? violet : soft)
            Text(item.text).font(.system(size: size, weight: item.done ? .regular : .semibold))
                .foregroundStyle(item.done ? soft : ink).lineLimit(lines).frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel((item.done ? "Done, " : "Not done, ") + item.text)
    }
}

struct Title: View {
    let entry: CFEntry
    let size: CGFloat
    let meta: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.data?.video?.name ?? "No video planned").font(.system(size: size, weight: .bold)).foregroundStyle(ink)
                .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            if let meta { Text(meta).font(.system(size: 13)).foregroundStyle(soft).lineLimit(1) }
        }
    }
}

// MARK: - Families

struct CFWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: CFEntry

    var tasksLine: String {
        guard let t = entry.tasks else { return "New tasks today" }
        return t.done >= t.total ? "All \(t.total) tasks done" : "\(t.done) of \(t.total) tasks done"
    }
    var meta: String? {
        guard let v = entry.data?.video else { return entry.data == nil ? "Open CreativeFlow" : "Tap to plan one" }
        let stage = v.now < v.stages.count ? v.stages[v.now] : "Ready"
        if let up = entry.uploadText { return up + " · " + stage }
        return "Next: " + stage
    }
    var videoURL: URL { URL(string: scheme + (entry.data?.video.map { "project/" + $0.id } ?? "plan"))! }
    var tasksURL: URL { URL(string: scheme + "tasks")! }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline: Text("\(entry.streak)-day streak · " + tasksLine)
        case .systemMedium: medium
        case .systemLarge: large
        default: small
        }
    }

    var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            Title(entry: entry, size: 15, meta: entry.uploadText ?? meta)
            Spacer(minLength: 6)
            if let v = entry.data?.video { Strip(video: v, height: 12, labels: false) }
            Spacer(minLength: 8)
            HStack {
                Flame(days: entry.streak, size: 13)
                Spacer(minLength: 4)
                Text(entry.tasks.map { "\($0.done)/\($0.total)" } ?? "0/3").font(.system(size: 13, weight: .semibold)).foregroundStyle(soft)
                    .accessibilityLabel(tasksLine)
            }
        }
        .widgetURL(videoURL)
    }

    var medium: some View {
        HStack(alignment: .top, spacing: 16) {
            Link(destination: videoURL) {
                VStack(alignment: .leading, spacing: 0) {
                    Title(entry: entry, size: 15, meta: entry.uploadText)
                    Spacer(minLength: 6)
                    if let v = entry.data?.video { Strip(video: v, height: 20, labels: false) }
                    Spacer(minLength: 8)
                    Flame(days: entry.streak, size: 15)
                }
                .frame(width: 140)
            }
            Link(destination: tasksURL) { taskList(size: 13, lines: 2, rowHeight: 38, max: 3) }
        }
    }

    var large: some View {
        VStack(alignment: .leading, spacing: 0) {
            Link(destination: videoURL) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: 12) {
                        Title(entry: entry, size: 20, meta: meta)
                        Flame(days: entry.streak, size: 17)
                    }
                    if let v = entry.data?.video { Strip(video: v, height: 28, labels: true) }
                }
            }
            Spacer(minLength: 16)
            Link(destination: tasksURL) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Today's tasks · " + tasksLine).font(.system(size: 13)).foregroundStyle(soft)
                    taskList(size: 15, lines: 2, rowHeight: 46, max: 3)
                }
            }
        }
    }

    @ViewBuilder func taskList(size: CGFloat, lines: Int, rowHeight: CGFloat, max: Int) -> some View {
        if let t = entry.tasks, !t.items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(t.items.prefix(max).enumerated()), id: \.offset) { _, item in
                    TaskRow(item: item, size: size, lines: lines).frame(height: rowHeight)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "checklist").font(.system(size: 20)).foregroundStyle(violet)
                Text("Open CreativeFlow to see today's tasks").font(.system(size: size)).foregroundStyle(soft).lineLimit(3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    var circular: some View {
        let t = entry.tasks
        return Gauge(value: Double(t?.done ?? 0), in: 0...Double(max(t?.total ?? 3, 1))) {
            Image(systemName: "checklist")
        } currentValueLabel: {
            Text("\(t?.done ?? 0)")
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .accessibilityLabel(tasksLine)
        .widgetURL(tasksURL)
    }

    var rectangular: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Next up").font(.system(size: 15, weight: .semibold)).lineLimit(1)
            Text(entry.data?.video?.name ?? "No video planned").font(.system(size: 15)).lineLimit(1).minimumScaleFactor(0.7)
            Text("\(entry.streak)-day streak · " + (entry.tasks.map { "\($0.done)/\($0.total) tasks" } ?? "new tasks"))
                .font(.system(size: 15)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(videoURL)
    }
}

struct CreativeFlowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CreativeFlowWidget", provider: CFProvider()) { entry in
            CFWidgetView(entry: entry)
                .containerBackground(for: .widget) { ground }
                .environment(\.colorScheme, .dark)
        }
        .configurationDisplayName("CreativeFlow")
        .description("Your next video, today's tasks and your streak.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Goal widget: the creator's own channel goals, as a daily reminder of what they're working towards.

struct GoalWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: CFEntry

    var goals: [String] { (entry.data?.goals ?? []).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
    var goalsURL: URL { URL(string: scheme + "goals")! }

    var body: some View {
        Group {
            switch family {
            case .accessoryRectangular: rectangular
            case .accessoryInline: Text(goals.first.map { "🎯 " + $0 } ?? "🎯 Set your channel goal")
            case .systemMedium: medium
            default: small
            }
        }
        .widgetURL(goalsURL)
    }

    var label: some View {
        HStack(spacing: 5) {
            Image(systemName: "target").font(.system(size: 13, weight: .semibold))
            Text(goals.count > 1 && family == .systemMedium ? "MY CHANNEL GOALS" : "MY GOAL").font(.system(size: 11, weight: .bold)).tracking(0.6)
        }
        .foregroundStyle(violet)
        .accessibilityHidden(true)
    }

    var empty: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Set your channel goal").font(.system(size: 15, weight: .bold)).foregroundStyle(ink).lineLimit(2)
            Text("Tap to write it in CreativeFlow").font(.system(size: 13)).foregroundStyle(soft).lineLimit(2)
        }
    }

    var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            label
            Spacer(minLength: 6)
            if let g = goals.first {
                Text(g).font(.system(size: 17, weight: .bold)).foregroundStyle(ink)
                    .lineLimit(4).minimumScaleFactor(0.75).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("My goal: " + g)
            } else { empty }
            Spacer(minLength: 6)
            Flame(days: entry.streak, size: 13)
        }
    }

    var medium: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                label
                Spacer(minLength: 8)
                Flame(days: entry.streak, size: 13)
            }
            Spacer(minLength: 8)
            if goals.isEmpty {
                empty
            } else if goals.count == 1 {
                Text(goals[0]).font(.system(size: 20, weight: .bold)).foregroundStyle(ink)
                    .lineLimit(3).minimumScaleFactor(0.75).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(goals.prefix(3).enumerated()), id: \.offset) { i, g in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(i + 1)").font(.system(size: 12, weight: .bold)).foregroundStyle(ground)
                                .frame(width: 18, height: 18).background(Circle().fill(violet))
                            Text(g).font(.system(size: 15, weight: i == 0 ? .bold : .semibold)).foregroundStyle(ink)
                                .lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    var rectangular: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("🎯 My goal").font(.system(size: 15, weight: .semibold)).lineLimit(1)
            Text(goals.first ?? "Tap to set your channel goal").font(.system(size: 15)).lineLimit(2).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CreativeFlowGoalWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CreativeFlowGoalWidget", provider: CFProvider()) { entry in
            GoalWidgetView(entry: entry)
                .containerBackground(for: .widget) { ground }
                .environment(\.colorScheme, .dark)
        }
        .configurationDisplayName("Channel goal")
        .description("Keep your channel goals in sight every day.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

@main
struct CreativeFlowWidgets: WidgetBundle {
    var body: some Widget {
        CreativeFlowWidget()
        CreativeFlowGoalWidget()
    }
}
