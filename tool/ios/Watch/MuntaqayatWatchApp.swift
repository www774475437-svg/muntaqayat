// «منتقيات الشعر» on the Apple Watch: the verse of the day first, then today's picks,
// turned by swiping right and left. The iPhone sends them; the watch keeps the last ones it received.
import SwiftUI
import WatchConnectivity

struct WVerse: Identifiable, Hashable {
    let id: Int
    let a, b, poet, title: String
}

final class Feed: NSObject, ObservableObject, WCSessionDelegate {
    @Published var verses: [WVerse] = []

    override init() {
        super.init()
        load(UserDefaults.standard.string(forKey: "verses") ?? "")
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func load(_ text: String) {
        guard let d = text.data(using: .utf8), let arr = try? JSONSerialization.jsonObject(with: d) as? [[String: String]] else { return }
        let list = arr.enumerated().map { WVerse(id: $0.offset, a: $0.element["a"] ?? "", b: $0.element["b"] ?? "", poet: $0.element["p"] ?? "", title: $0.element["t"] ?? "") }.filter { !$0.a.isEmpty }
        DispatchQueue.main.async { self.verses = list }
    }

    private func take(_ ctx: [String: Any]) {
        guard let t = ctx["verses"] as? String else { return }
        UserDefaults.standard.set(t, forKey: "verses")
        load(t)
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        take(session.receivedApplicationContext)
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        take(applicationContext)
    }
}

let watchAccent = Color(red: 0.85, green: 0.58, blue: 0.44)

struct VersePage: View {
    let v: WVerse
    let place: Int
    let count: Int
    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Text(v.title).font(.system(size: 12, weight: .bold)).foregroundColor(watchAccent)
                Text(v.a).font(.custom("Amiri", size: 17)).multilineTextAlignment(.center).minimumScaleFactor(0.7)
                if !v.b.isEmpty { Text(v.b).font(.custom("Amiri", size: 17)).multilineTextAlignment(.center).minimumScaleFactor(0.7) }
                Text(v.poet).font(.system(size: 12)).foregroundColor(.secondary).padding(.top, 2)
                Text("\(place + 1) / \(count)").font(.system(size: 10)).foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity)
            .environment(\.layoutDirection, .rightToLeft)
        }
    }
}

struct ContentView: View {
    @StateObject var feed = Feed()
    var body: some View {
        if feed.verses.isEmpty {
            VStack(spacing: 8) {
                Text("منتقيات الشعر").font(.headline).foregroundColor(watchAccent)
                Text("افتح التطبيق في الآيفون مرة لتصل أبيات اليوم.").font(.system(size: 13)).multilineTextAlignment(.center).foregroundColor(.secondary)
            }
        } else {
            TabView {
                ForEach(feed.verses) { v in VersePage(v: v, place: v.id, count: feed.verses.count) }
            }
            .tabViewStyle(.page)
            .environment(\.layoutDirection, .rightToLeft)
        }
    }
}

@main
struct MuntaqayatWatchApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}
