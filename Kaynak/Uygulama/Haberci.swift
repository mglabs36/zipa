import BackgroundTasks
import SwiftUI
import UserNotifications

/// Mac'teki derleme bitince haber verir. Zipa arka plandayken iOS'un tanıdığı aralıklarla GitHub'a bakar.
final class Haberci: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, URLSessionDataDelegate, URLSessionDownloadDelegate {
    static let bakis = "com.mglabs.zipa.bak"
    private static let onEk = "macisi|"
    static var acik: Bool { UserDefaults.standard.object(forKey: "derlemeBildirimi") as? Bool ?? true }
    /// Bildirime dokununca açılacak proje
    static var acilacak: ((String) -> Void)? { didSet { if let b = bekleyenAcilis { bekleyenAcilis = nil; acilacak?(b) } } }
    private static var bekleyenAcilis: String?
    private var bitince: (() -> Void)?
    private lazy var oturum: URLSession = {
        let c = URLSessionConfiguration.background(withIdentifier: Self.bakis); c.sessionSendsLaunchEvents = true; c.isDiscretionary = false; c.timeoutIntervalForResource = 3600
        return URLSession(configuration: c, delegate: self, delegateQueue: .main)
    }()
    static weak var ortak: Haberci?

    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Self.ortak = self; UNUserNotificationCenter.current().delegate = self
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.bakis, using: .main) { [weak self] t in
            let is_ = Task { @MainActor in await self?.simdiBak(); self?.arkaPlanda(); t.setTaskCompleted(success: true) }
            t.expirationHandler = { is_.cancel(); t.setTaskCompleted(success: false) }
        }
        return true
    }
    /// İlk Mac derlemesinde bir kez izin istenir
    static func izinIste() { if acik { Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) } } }

    private static var isler: [(proje: String, no: Int)] {
        UserDefaults.standard.dictionaryRepresentation().compactMap { k, v in k.hasPrefix(onEk) ? (v as? Int).map { (String(k.dropFirst(onEk.count)), $0) } : nil }
    }
    private static func istek(_ no: Int, _ m: MacHesabi) -> URLRequest? {
        guard let u = URL(string: "https://api.github.com/repos/\(m.depo)/releases/\(no)") else { return nil }
        var r = URLRequest(url: u); r.setValue("Bearer " + m.jeton, forHTTPHeaderField: "Authorization"); r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept"); r.setValue("zipa", forHTTPHeaderField: "User-Agent"); r.cachePolicy = .reloadIgnoringLocalCacheData
        return r
    }

    /// Zipa arka plana geçerken süren her iş için sıradaki bakışı kurar
    @MainActor func arkaPlanda() {
        guard Self.acik, let m = MacDeposu.ortak.hesap else { return }
        let l = Self.isler.filter { !UserDefaults.standard.bool(forKey: "haber|\($0.no)") }; guard !l.isEmpty else { return }
        for i in l { sirala(i.proje, i.no, m, 60) }
        let r = BGAppRefreshTaskRequest(identifier: Self.bakis); r.earliestBeginDate = Date(timeIntervalSinceNow: 240); try? BGTaskScheduler.shared.submit(r)
    }
    private func sirala(_ proje: String, _ no: Int, _ m: MacHesabi, _ sn: TimeInterval) {
        guard let r = Self.istek(no, m) else { return }
        let t = oturum.downloadTask(with: r); t.taskDescription = "\(proje)|\(no)"; t.earliestBeginDate = Date(timeIntervalSinceNow: sn); t.countOfBytesClientExpectsToSend = 500; t.countOfBytesClientExpectsToReceive = 6000; t.resume()
    }
    /// Zipa öne gelince bakışlar durur, eski bildirimler kalkar
    func onde() {
        oturum.getAllTasks { $0.forEach { $0.cancel() } }
        UNUserNotificationCenter.current().getDeliveredNotifications { l in UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: l.map(\.request.identifier).filter { $0.hasPrefix("derleme.") }) }
    }
    @MainActor private func simdiBak() async {
        guard Self.acik, let m = MacDeposu.ortak.hesap else { return }
        for i in Self.isler { if let r = Self.istek(i.no, m), let (d, y) = try? await URLSession.shared.data(for: r) { _ = bak(d, (y as? HTTPURLResponse)?.statusCode ?? 0, i.proje, i.no) } }
    }
    /// İş bittiyse haber verir. Dönen: bitti mi?
    private func bak(_ d: Data, _ kod: Int, _ proje: String, _ no: Int) -> Bool {
        if kod == 404 { return true }
        guard kod == 200, let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return false }
        let a = Set((j["assets"] as? [[String: Any]] ?? []).filter { $0["state"] as? String == "uploaded" }.compactMap { $0["name"] as? String }), govde = j["body"] as? String ?? ""
        let oldu = a.contains("sonuc"), hata = a.contains("hata") || !["bekliyor", "derleniyor", ""].contains(govde)
        guard oldu || hata else { return false }
        Self.haberVer(proje, no, oldu: oldu); return true
    }
    /// Her iş için bir kez
    static func haberVer(_ proje: String, _ no: Int, oldu: Bool) {
        let k = "haber|\(no)"; guard acik, !UserDefaults.standard.bool(forKey: k) else { return }
        UserDefaults.standard.set(true, forKey: k)
        let c = UNMutableNotificationContent(), ad = UserDefaults.standard.string(forKey: "macad|" + proje) ?? "Uygulaman"
        c.title = oldu ? "\(ad) derlendi" : "\(ad) derlenemedi"; c.body = oldu ? proje.hasSuffix(Proje.apkEki) ? "APK'yı almak için dokun." : "İmzalayıp kurmak için dokun." : "Nedenini görmek için dokun."; c.sound = .default; c.userInfo = ["proje": proje]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "derleme.\(no)", content: c, trigger: nil))
    }

    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo u: URL) {
        guard let p = t.taskDescription?.split(separator: "|"), p.count == 2, let no = Int(p[1]) else { return }
        let bitti = bak((try? Data(contentsOf: u)) ?? Data(), (t.response as? HTTPURLResponse)?.statusCode ?? 0, String(p[0]), no)
        if !bitti, let m = MainActor.assumeIsolated({ UIApplication.shared.applicationState == .active ? nil : MacDeposu.ortak.hesap }) { sirala(String(p[0]), no, m, 90) }
    }
    func application(_ a: UIApplication, handleEventsForBackgroundURLSession k: String, completionHandler h: @escaping () -> Void) { bitince = h; _ = oturum }
    func urlSessionDidFinishEvents(forBackgroundURLSession s: URLSession) { bitince?(); bitince = nil }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler k: @escaping () -> Void) {
        if let p = r.notification.request.content.userInfo["proje"] as? String { if let a = Self.acilacak { a(p) } else { Self.bekleyenAcilis = p } }
        k()
    }
}
