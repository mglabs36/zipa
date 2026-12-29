// Telefonun kilidi ile Mac'in kilidi birbirini açıyor mu, izin seçimi doğru mu
import Foundation
let a = CommandLine.arguments
if a[1] == "anahtar" { print(MacKilidi.yeniAnahtar().base64EncodedString()); exit(0) }
let k = Data(base64Encoded: ProcessInfo.processInfo.environment["ZIPA_ANAHTAR"]!)!, v = try Data(contentsOf: URL(fileURLWithPath: a[2]))
if a[1] == "kilitle" { try MacKilidi.kilitle(v, k, dosya: URL(fileURLWithPath: a[3])) } else { try MacKilidi.ac(v, k).write(to: URL(fileURLWithPath: a[3])) }
let p: [String: Any] = ["g": ["g1"], "keychain-access-groups": ["T.*"], "s": "T.com.a"]
let r = Yetkiler.sec(istenen: ["g": ["g1", "g2"], "keychain-access-groups": ["$(AppIdentifierPrefix)com.x"], "s": "$(TeamIdentifierPrefix)com.a", "yok": true], profil: p, takim: "T")
let z = Yetkiler.sec(istenen: ["keychain-access-groups": ["$(AppIdentifierPrefix)com.mglabs.zipa", "$(AppIdentifierPrefix)*", "T.com.x"]], profil: p, takim: "T")
guard z.olan["keychain-access-groups"] as? [String] == ["T.com.x"], z.eksik == ["keychain-access-groups"], Yetkiler.zipaninKimligi("com.mglabs.zipa"), !Yetkiler.zipaninKimligi("com.mglabs.zipa.zar") else { print("HATA Zipa'nın Keychain'i", z); exit(1) }
guard r.olan["g"] as? [String] == ["g1"], r.olan["keychain-access-groups"] as? [String] == ["T.com.x"], r.olan["s"] as? String == "T.com.a", r.eksik == ["g", "yok"] else { print("HATA izinler", r); exit(1) }
