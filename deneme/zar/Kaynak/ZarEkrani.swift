final class ZarEkrani: ZipaEkran {
    private var zarlar = [Zar(), Zar()]
    private let kayit = Istatistik()

    override func hazirla() {
        yaziGoster("İki zar at")
        dugme("At") { [unowned self] in at() }
    }

    private func at() {
        for i in zarlar.indices { zarlar[i].at() }
        let toplam = zarlar.reduce(0) { $0 + $1.ustteki }
        kayit.ekle(toplam)
        let sekiller = zarlar.map(\.sekil).joined(separator: " ")
        yaziGoster("\(sekiller)  \(toplam)\n\(kayit.adet). atış, en yüksek \(kayit.enYuksek)")
    }
}
