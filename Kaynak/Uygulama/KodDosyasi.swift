import Foundation

/// "Tek dosya kod yaz" ekranındaki kodun dosyası. Örnekle aynıysa dosya tutulmaz, böylece örnek değişince yenisi görünür.
struct KodDosyasi {
    let klasor: URL, uzanti: String, ornek: String
    private var yer: URL { klasor.appendingPathComponent("kod." + uzanti) }
    func oku() -> String { (try? String(contentsOf: yer, encoding: .utf8)) ?? ornek }
    func yaz(_ kod: String) throws {
        let fm = FileManager.default
        if kod == ornek { if fm.fileExists(atPath: yer.path) { try fm.removeItem(at: yer) }; return }
        try fm.createDirectory(at: klasor, withIntermediateDirectories: true)
        try Data(kod.utf8).write(to: yer, options: .atomic)
    }
}
