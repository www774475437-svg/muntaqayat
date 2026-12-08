// «منتقيات الشعر» on the iPhone home screen and lock screen.
// The app writes what they show into the shared box (App Group); they only read it.
import SwiftUI
import WidgetKit
#if canImport(AppIntents)
import AppIntents
#endif

let groupId = "group.com.muntaqayat.muntaqayat"
let box = UserDefaults(suiteName: groupId)

struct Verse: Hashable {
    var a: String
    var b: String
    var poet: String
    var id: String
    var by: String = ""
}

/// What the app wrote: the verse of the day, then today's thirty picks, or the newest quotes of «قوافي».
enum Store {
    static func day() -> Verse? {
        guard let a = box?.string(forKey: "vA"), !a.isEmpty else { return nil }
        return Verse(a: a, b: box?.string(forKey: "vB") ?? "", poet: box?.string(forKey: "poet") ?? "", id: box?.string(forKey: "pid") ?? "")
    }

    static func list(_ key: String) -> [Verse] {
        guard let s = box?.string(forKey: key), let d = s.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] else { return [] }
        return arr.compactMap { x in
            let a = "\(x["a"] ?? "")"
            if a.isEmpty { return nil }
            let id: String = { if let n = x["id"] as? Int { return "\(n)" }; return "\(x["id"] ?? "")" }()
            return Verse(a: a, b: "\(x["b"] ?? "")", poet: "\(x["p"] ?? "")", id: id, by: "\(x["n"] ?? "")")
        }
    }

    static func verses(_ kind: String) -> [Verse] {
        if kind == "QawafiWidget" { return list("qawafi") }
        let picks = list("picks")
        if kind == "PicksWidget" { return picks }
        return (day().map { [$0] } ?? []) + picks
    }

    /// Where the reader turned this widget to (by the arrows); a new day starts again from the first.
    static func index(_ kind: String) -> Int {
        let today = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        if box?.integer(forKey: "w:\(kind):day") != today {
            box?.set(today, forKey: "w:\(kind):day")
            box?.set(0, forKey: "w:\(kind):i")
        }
        return box?.integer(forKey: "w:\(kind):i") ?? 0
    }

    static func turn(_ kind: String, _ step: Int) {
        let n = max(verses(kind).count, 1)
        let i = ((index(kind) + step) % n + n) % n
        box?.set(i, forKey: "w:\(kind):i")
    }
}

#if canImport(AppIntents)
@available(iOS 17.0, *)
struct TurnVerse: AppIntent {
    static var title: LocalizedStringResource = "بيت آخر"
    @Parameter(title: "الأداة") var kind: String
    @Parameter(title: "الخطوة") var step: Int
    init() {}
    init(kind: String, step: Int) {
        self.kind = kind
        self.step = step
    }

    func perform() async throws -> some IntentResult {
        Store.turn(kind, step)
        return .result()
    }
}
#endif

struct Entry: TimelineEntry {
    let date: Date
    let verse: Verse?
    let place: Int
    let count: Int
}

struct Provider: TimelineProvider {
    let kind: String
    func placeholder(in context: Context) -> Entry {
        Entry(date: Date(), verse: Verse(a: "صَبَرتُ عَنكَ فَلَم أَلفِظكَ مِن شِبَعٍ", b: "لَكِن أَرى الصَبرَ أَولى بي مِنَ الجَزَعِ", poet: "الشريف الرضي", id: ""), place: 0, count: 30)
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(make() ?? placeholder(in: context))
    }

    func make(_ shift: Int = 0) -> Entry? {
        let all = Store.verses(kind)
        if all.isEmpty { return Entry(date: Date(), verse: nil, place: 0, count: 0) }
        let i = ((Store.index(kind) + shift) % all.count + all.count) % all.count
        return Entry(date: Date(), verse: all[i], place: i, count: all.count)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        // the verse stays until the reader turns it or the app writes a new day
        let tomorrow = Calendar.current.startOfDay(for: Date().addingTimeInterval(86400))
        completion(Timeline(entries: [make() ?? placeholder(in: context)], policy: .after(tomorrow)))
    }
}

let accent = Color(red: 0.55, green: 0.29, blue: 0.18)
let accentNight = Color(red: 0.85, green: 0.58, blue: 0.44)

func digits(_ n: Int) -> String {
    let f = NumberFormatter()
    f.locale = Locale(identifier: "ar")
    return f.string(from: NSNumber(value: n)) ?? "\(n)"
}

struct Card: View {
    let kind: String
    let title: String
    let entry: Entry
    @Environment(\.widgetFamily) var family
    @Environment(\.colorScheme) var scheme

    var size: CGFloat {
        switch family {
        case .systemSmall: return 14
        case .systemLarge: return 22
        default: return 18
        }
    }

    var link: URL {
        if kind == "QawafiWidget" { return URL(string: "muntaqayat://q?homeWidget")! }
        return URL(string: "muntaqayat://p/\(entry.verse?.id ?? "")?homeWidget")!
    }

    var body: some View {
        let ink = scheme == .dark ? accentNight : accent
        VStack(spacing: family == .systemSmall ? 4 : 6) {
            if family != .systemSmall {
                HStack {
                    Text(entry.place == 0 && kind == "VerseWidget" ? "بيت اليوم" : title).font(.system(size: 12, weight: .bold)).foregroundColor(ink)
                    Spacer()
                    if entry.count > 1 { Text("\(digits(entry.place + 1)) / \(digits(entry.count))").font(.system(size: 11)).foregroundColor(.secondary) }
                }
            }
            Spacer(minLength: 0)
            if let v = entry.verse {
                Text(v.a).font(.custom("Amiri", size: size)).multilineTextAlignment(.center).lineLimit(family == .systemSmall ? 3 : 2).minimumScaleFactor(0.7)
                if !v.b.isEmpty {
                    Text(v.b).font(.custom("Amiri", size: size)).multilineTextAlignment(.center).lineLimit(family == .systemSmall ? 3 : 2).minimumScaleFactor(0.7)
                }
                Text(v.by.isEmpty ? v.poet : "\(v.poet) · اقتبسه \(v.by)").font(.system(size: family == .systemSmall ? 10 : 12)).foregroundColor(.secondary).lineLimit(1).padding(.top, 2)
            } else {
                Text(kind == "QawafiWidget" ? "افتح «قوافي» في التطبيق مرة لتظهر هنا" : "افتح التطبيق لترى بيت اليوم").font(.system(size: 14)).multilineTextAlignment(.center).foregroundColor(.secondary)
            }
            Spacer(minLength: 0)
            if family != .systemSmall && entry.count > 1 { arrows(ink) }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .widgetURL(link)
    }

    @ViewBuilder func arrows(_ ink: Color) -> some View {
        #if canImport(AppIntents)
        if #available(iOS 17.0, *) {
            HStack {
                Button(intent: TurnVerse(kind: kind, step: -1)) { Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).frame(width: 30, height: 30) }
                Spacer()
                Button(intent: TurnVerse(kind: kind, step: 1)) { Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold)).frame(width: 30, height: 30) }
            }
            .buttonStyle(.plain)
            .foregroundColor(ink)
        }
        #endif
    }
}

/// The lock screen: one line, or the verse in a small box.
@available(iOS 16.0, *)
struct Lock: View {
    let entry: Entry
    @Environment(\.widgetFamily) var family
    var body: some View {
        if let v = entry.verse {
            if family == .accessoryInline {
                Text(v.a)
            } else {
                VStack(alignment: .center, spacing: 1) {
                    Text(v.a).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(v.b).font(.system(size: 13)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(v.poet).font(.system(size: 10)).foregroundColor(.secondary).lineLimit(1)
                }
                .environment(\.layoutDirection, .rightToLeft)
            }
        } else {
            Text("منتقيات الشعر")
        }
    }
}

extension View {
    @ViewBuilder func cardBackground() -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) { Color(UIColor.systemBackground) }
        } else {
            self.padding(14).background(Color(UIColor.systemBackground))
        }
    }
}

struct VerseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "VerseWidget", provider: Provider(kind: "VerseWidget")) { e in
            Group {
                if #available(iOS 16.0, *) { Shape(kind: "VerseWidget", entry: e) } else { Card(kind: "VerseWidget", title: "من منتقيات اليوم", entry: e) }
            }.cardBackground()
        }
        .configurationDisplayName("بيت اليوم")
        .description("بيت اليوم، وتقلّب أبيات اليوم بالسهمين.")
        .supportedFamilies(families)
    }

    var families: [WidgetFamily] {
        if #available(iOS 16.0, *) { return [.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline] }
        return [.systemSmall, .systemMedium, .systemLarge]
    }
}

/// Home screen sizes draw the card; lock screen sizes the short form.
@available(iOS 16.0, *)
struct Shape: View {
    let kind: String
    let entry: Entry
    @Environment(\.widgetFamily) var family
    var body: some View {
        switch family {
        case .accessoryRectangular, .accessoryInline: Lock(entry: entry)
        default: Card(kind: kind, title: "من منتقيات اليوم", entry: entry)
        }
    }
}

struct PicksWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PicksWidget", provider: Provider(kind: "PicksWidget")) { e in
            Card(kind: "PicksWidget", title: "منتقيات تُقلَّب", entry: e).cardBackground()
        }
        .configurationDisplayName("منتقيات تُقلَّب")
        .description("ثلاثون بيتاً كل يوم، تقلّبها بالسهمين.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct QawafiWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QawafiWidget", provider: Provider(kind: "QawafiWidget")) { e in
            Card(kind: "QawafiWidget", title: "قوافي", entry: e).cardBackground()
        }
        .configurationDisplayName("قوافي")
        .description("أحدث اقتباسات «قوافي»، تقلّبها بالسهمين.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

@main
struct MuntaqayatWidgets: WidgetBundle {
    var body: some Widget {
        VerseWidget()
        PicksWidget()
        QawafiWidget()
    }
}
