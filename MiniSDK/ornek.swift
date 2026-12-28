final class Sayac: ZipaEkran {
    private var dokunuslar: [Int] = []

    override func hazirla() {
        yaziGoster("Merhaba! Beni Swift ile iPhone derledi.")
        dugme("Dokun") { [unowned self] in
            dokunuslar.append(dokunuslar.count + 1)
            let toplam = dokunuslar.reduce(0, +)
            yaziGoster("\(dokunuslar.count) kez dokundun\nSayıların toplamı: \(toplam)")
        }
    }
}

ZipaBaslat { Sayac() }
