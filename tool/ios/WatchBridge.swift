// Sends the verse of the day and today's picks to the watch, whenever the app goes to the background
// (by then the app has written them in the shared box for the widgets).
import Foundation
import UIKit
import WatchConnectivity

final class WatchBridge: NSObject, WCSessionDelegate {
    static let shared = WatchBridge()

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
        NotificationCenter.default.addObserver(self, selector: #selector(send), name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(sendSoon), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    @objc private func sendSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { self.send() }
    }

    @objc func send() {
        let s = WCSession.default
        guard s.activationState == .activated, s.isPaired, s.isWatchAppInstalled else { return }
        let box = UserDefaults(suiteName: "group.com.muntaqayat.muntaqayat")
        var all: [[String: String]] = []
        if let a = box?.string(forKey: "vA"), !a.isEmpty {
            all.append(["a": a, "b": box?.string(forKey: "vB") ?? "", "p": box?.string(forKey: "poet") ?? "", "t": "بيت اليوم"])
        }
        if let j = box?.string(forKey: "picks"), let d = j.data(using: .utf8),
           let arr = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] {
            for x in arr { all.append(["a": "\(x["a"] ?? "")", "b": "\(x["b"] ?? "")", "p": "\(x["p"] ?? "")", "t": "من منتقيات اليوم"]) }
        }
        guard !all.isEmpty, let data = try? JSONSerialization.data(withJSONObject: all), let text = String(data: data, encoding: .utf8) else { return }
        try? s.updateApplicationContext(["verses": text])
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if activationState == .activated { DispatchQueue.main.async { self.send() } }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }
}
