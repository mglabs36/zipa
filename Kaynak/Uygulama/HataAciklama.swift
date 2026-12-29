import Foundation

/// Sık görülen derleme hatalarının Türkçe açıklaması ve yapılacak iş
enum HataAciklama {
    private static let liste: [(String, String)] = [
        (#"Android Gradle [Pp]lugin çok eski"#, "Projedeki Android Gradle Plugin sürümünü en az 7.0 yap. build.gradle dosyasında `com.android.application` satırında yazar."),
        (#"Unresolved reference:? '?([A-Za-z0-9_]+)"#, "**$1** tanımlı değil. Adı yanlış yazılmış, `import` satırı eksik ya da kütüphanesi eklenmemiş."),
        (#"error: cannot find symbol[\s\S]{0,300}?symbol:\s+\w+ ([A-Za-z0-9_]+)"#, "**$1** tanımlı değil. Adı yanlış yazılmış ya da `import` satırı eksik."),
        (#"Could not find ([\w.-]+:[\w.-]+:[\w.-]+)"#, "**$1** kütüphanesi bulunamadı. Adını, sürümünü ve settings.gradle'daki depoları (google, mavenCentral) kontrol et."),
        (#"resource ((?:string|drawable|color|style|mipmap|layout)/[\w.]+)[^\n]*not found"#, "**$1** kaynağı projede yok. res klasöründe adı doğru mu bak."),
        (#"uses-sdk:minSdkVersion (\d+) cannot be smaller than version (\d+)"#, "Bir kütüphane en az $2 istiyor. build.gradle'da `minSdk` değerini $2 yap."),
        (#"Namespace not specified"#, "build.gradle dosyasında `namespace` satırı eksik."),
        (#"google-services\.json is missing"#, "**google-services.json** projede yok. Firebase kullanan projede app klasöründe durmalı."),
        (#"OutOfMemoryError|Java heap space"#, "Derleme belleğe sığmadı. Projedeki büyük dosyaları azalt."),
        (#"No such module '([^']+)'"#, "**$1** kütüphanesi bulunamadı. Paket ya da Podfile listesine eklenmiş mi bak. Kendi modülünse adı doğru yazılmış mı kontrol et."),
        (#"cannot find type '([^']+)' in scope"#, "**$1** diye bir tür yok. Tanımlandığı dosya projede eksik ya da adı yanlış yazılmış."),
        (#"cannot find '([^']+)' in scope"#, "**$1** tanımlı değil. Adı yanlış yazılmış ya da tanımlandığı dosya projeye eklenmemiş."),
        (#"value of type '([^']+)' has no member '([^']+)'"#, "**$1** içinde **$2** diye bir şey yok. Adını kontrol et; yeni bir iOS özelliğiyse en düşük iOS sürümünü yükseltmen gerekebilir."),
        (#"'([^']+)' is only available in iOS ([0-9.]+) or newer"#, "**$1** en az iOS $2 istiyor. Projedeki en düşük iOS sürümünü $2 yap ya da bu satırı `if #available(iOS $2, *)` içine al."),
        (#"invalid redeclaration of '([^']+)'"#, "**$1** iki kez tanımlanmış. Aynı dosya projede iki yerde olabilir, birini sil."),
        (#"cannot convert value of type '([^']+)' to (?:expected|specified)[^']*'([^']+)'"#, "**$2** beklenen yere **$1** verilmiş. İkisini aynı türe çevir."),
        (#"missing return in"#, "Bu işlevin sonunda bir değer dönmesi gerekiyor. Eksik olan yola `return` ekle."),
        (#"[Ee]xpected '([^']+)'"#, "Kodda **$1** eksik. Çoğu kez o satırda ya da bir üstünde parantez kapatılmamıştır."),
        (#"extraneous '([^']+)'"#, "Fazladan **$1** var. Açılan ve kapanan parantezleri eşleştir."),
        (#"unable to type-check this expression in reasonable time"#, "Bu satır derleyici için fazla karmaşık. Parçalara bölüp ara değişkenler kullan."),
        (#"actor-isolated|Sendable|data race"#, "Aynı veriye iki yerden birden erişme uyarısı. İlgili sınıfa `@MainActor` eklemek çoğu zaman çözer."),
        (#"Undefined symbols?[^\n]*"#, "Kodun kullandığı bir parça programda yok. Eksik kütüphane ya da projeye eklenmemiş bir dosya olabilir. Adı hatanın altında yazar."),
        (#"[Dd]uplicate symbol"#, "Aynı parça iki kez eklenmiş. Bir kütüphane ya da dosya projede iki yerde duruyor."),
        (#"Multiple commands produce"#, "Aynı dosya iki kez paketlenmeye çalışılıyor. Çoğu kez Info.plist ya da bir kaynak iki yere eklenmiştir."),
        (#"library '([^']+)' not found|framework '([^']+)' not found|framework not found (\S+)"#, "**$1$2$3** kütüphanesi projede yok. Zip'e ya da depoya eklenmemiş olabilir."),
        (#"Build input files? cannot be found: '([^']+)'"#, "Projede adı geçen bir dosya yok: **$1**. Zip'e eklenmemiş ya da adı değişmiş."),
        (#"CocoaPods could not find compatible versions for pod \"([^\"]+)\""#, "**$1** kütüphanesinin istenen sürümü ötekilerle uyuşmuyor. Podfile'daki sürüm numarasını gevşet."),
        (#"npm (?:ERR!|error) (?:code )?ERESOLVE"#, "npm paketlerinin sürümleri birbiriyle uyuşmuyor. package.json'daki sürümleri aynı aileye getir."),
        (#"npm (?:ERR!|error) (?:code )?E404[\s\S]{0,300}?'([^']+)'"#, "**$1** diye bir npm paketi yok. Adını package.json'da kontrol et."),
        (#"Missing script: \"([^\"]+)\""#, "package.json içinde **$1** adında bir komut yok."),
        (#"Because .* depends on [\s\S]{0,400}?version solving failed"#, "Flutter paketlerinin sürümleri uyuşmuyor. pubspec.yaml'daki sürümleri `any` ya da daha yeni yap."),
        (#"requires SDK version|The current Dart SDK version is"#, "Proje başka bir Flutter sürümü istiyor. pubspec.yaml'daki `sdk` aralığını genişlet."),
        (#"SCRIPT ERROR: Parse Error: ([^\n]+)"#, "Godot kodunda yazım hatası var: $1"),
        (#"Database or disk is full|No space left on device"#, "Derleyen makinede yer kalmadı. Projedeki gereksiz büyük dosyaları çıkar."),
        (#"Could not resolve package dependencies|failed to clone repository"#, "Swift paketlerinden biri indirilemedi. Paketin adresi yanlış ya da deposu gizli olabilir."),
        (#"Could not resolve host|timed out|Connection reset"#, "Derleyen makine bir dosyayı internetten indiremedi. Çoğu kez geçicidir, yeniden derle."),
        (#"HATA: (zipa-(?:android-)?(?:once|sonra)\.sh) yarıda kaldı"#, "Projendeki **$1** hazırlık adımı hata verdi. Asıl neden günlükte, bu satırın hemen üstünde."),
    ]

    /// En çok üç açıklama, listedeki sırayla
    static func bul(_ metin: String) -> [String] {
        let m = String(metin.prefix(200_000)); var s: [String] = []
        for (d, a) in liste {
            guard let r = try? NSRegularExpression(pattern: d), let e = r.firstMatch(in: m, range: NSRange(m.startIndex..., in: m)) else { continue }
            var y = a
            for i in 1...3 { y = y.replacingOccurrences(of: "$\(i)", with: i < e.numberOfRanges ? Range(e.range(at: i), in: m).map { String(m[$0].prefix(120)) } ?? "" : "") }
            if !s.contains(y) { s.append(y) }
            if s.count == 3 { break }
        }
        return s
    }
}
