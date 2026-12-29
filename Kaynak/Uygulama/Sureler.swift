import SwiftUI
import UserNotifications

/// Apple sertifikası ve GitHub erişim anahtarının bitiş tarihleri
enum Sureler {
    private static let appleAnahtari = "bitis.apple", githubAnahtari = "bitis.github"
    static var apple: Date? { AppleBaglantisi.enErkenBitis() ?? UserDefaults.standard.object(forKey: appleAnahtari) as? Date }
    static var github: Date? { UserDefaults.standard.object(forKey: githubAnahtari) as? Date }
    static func appleBitis(_ d: Date) { UserDefaults.standard.set(d, forKey: appleAnahtari) }
    /// GitHub, anahtarın bitişini her yanıtın başlığında bildirir
    static func githubBitis(_ y: HTTPURLResponse?) {
        guard let y else { return }
        switch Bitis.github(baslik: y.value(forHTTPHeaderField: "github-authentication-token-expiration"), kod: y.statusCode, sunucu: y.url?.host) {
        case .ayni: break
        case .sil: UserDefaults.standard.removeObject(forKey: githubAnahtari)
        case .yeni(let d): UserDefaults.standard.set(d, forKey: githubAnahtari)
        }
    }
    static func gun(_ d: Date) -> Int { Calendar.current.dateComponents([.day], from: Date(), to: d).day ?? 0 }

    struct Uyari: Identifiable { let id: String, baslik: String, metin: String }
    static func uyarilar(apple a: Bool, github g: Bool) -> [Uyari] {
        var l: [Uyari] = []
        if a, let d = apple, gun(d) <= 30 { l.append(Uyari(id: "apple", baslik: d < Date() ? "Apple imzasının süresi doldu" : "Apple imzası \(gun(d)) gün sonra bitiyor", metin: "Kurduğun Ad Hoc uygulamalar o gün açılmaz olur. Apple üyeliğin sürüyorsa projelerini yeniden derleyip kur ya da yayınla.")) }
        if g, let d = github, gun(d) <= 30 { l.append(Uyari(id: "github", baslik: d < Date() ? "GitHub erişim anahtarının süresi doldu" : "GitHub erişim anahtarı \(gun(d)) gün sonra bitiyor", metin: "Ayarlar'dan GitHub'da derleme bağlantısını kaldırıp yeni anahtarla yeniden kur.")) }
        return l
    }

    /// Zipa hiç açılmasa da haber gelsin diye bitişten 30 gün öncesine bildirim kurar
    static func bildirimleriKur() async {
        let m = UNUserNotificationCenter.current()
        m.removePendingNotificationRequests(withIdentifiers: ["bitis.apple", "bitis.github"])
        guard UserDefaults.standard.bool(forKey: "sureBildirimi"), await m.notificationSettings().authorizationStatus == .authorized else { return }
        for (id, d, ad) in [("bitis.apple", apple, "Apple imzanın"), ("bitis.github", github, "GitHub erişim anahtarının")] {
            guard let d, let t = Calendar.current.date(byAdding: .day, value: -30, to: d), t > Date() else { continue }
            let i = UNMutableNotificationContent(); i.title = "Zipa"; i.body = "\(ad) süresi 30 gün sonra bitiyor. Ne yapacağın Zipa'da yazıyor."
            var c = Calendar.current.dateComponents([.year, .month, .day], from: t); c.hour = 12
            try? await m.add(UNNotificationRequest(identifier: id, content: i, trigger: UNCalendarNotificationTrigger(dateMatching: c, repeats: false)))
        }
    }
}

struct SureKarti: View {
    let uyari: Sureler.Uyari
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(uyari.baslik, systemImage: "clock.badge.exclamationmark.fill").font(.headline).foregroundStyle(.orange)
            Text(uyari.metin).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}
