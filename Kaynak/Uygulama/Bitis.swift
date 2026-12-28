import Foundation

/// Bitiş tarihlerinden hangisinin gösterileceği. Yenilenen bir imza ya da anahtar için eski tarih uyarı vermeye devam etmemeli.
enum Bitis {
    /// Uyarı 30 gün kala başlar; o günden sonra imzalanan uygulama eski sertifikayla değil yenisiyle imzalanır.
    static let yenileme: TimeInterval = 31 * 86400
    /// Süresi geçmemiş olanların en erkeni. Hepsi geçmişse en son biten: imza gerçekten bitmiş demektir.
    static func secilen(_ t: [Date], simdi: Date = Date()) -> Date? { t.filter { $0 > simdi }.min() ?? t.max() }

    enum Degisim: Equatable { case ayni, sil, yeni(Date) }
    /// GitHub süreli anahtarın bitişini her yanıtta bildirir. Başarılı yanıtta yoksa anahtar süresizdir, eski anahtarın tarihi silinir.
    /// Dosya indirme ve yükleme sunucuları tarihi hiç bildirmediği için onlara bakılmaz.
    static func github(baslik: String?, kod: Int, sunucu: String?) -> Degisim {
        guard let baslik else { return (200..<300).contains(kod) && sunucu == "api.github.com" ? .sil : .ayni }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        for b in ["yyyy-MM-dd HH:mm:ss Z", "yyyy-MM-dd HH:mm:ss zzz"] { f.dateFormat = b; if let d = f.date(from: baslik) { return .yeni(d) } }
        return .ayni
    }
}
