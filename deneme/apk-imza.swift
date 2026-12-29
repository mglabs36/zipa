// Zipa'nın APK imzasını ve anahtar yedeğini dener: apk-imza <gelen klasör> <çıkan klasör>
import Foundation
func dogru(_ d: Bool, _ ne: String) { if !d { print("YANLIŞ: \(ne)"); exit(1) } }
let a = try ApkAnahtari.uret(); dogru(a.gecerli, "anahtar ile sertifika uyuşmuyor")
let y = try a.yedekle("şifre 12345"); dogru(try ApkAnahtari.yedekten(y, "şifre 12345") == a, "yedek")
dogru((try? ApkAnahtari.yedekten(y, "sifre 12345")) == nil && (try? ApkAnahtari.yedekten(Data("{}".utf8), "a")) == nil, "yanlış parola açtı")
dogru(!String(decoding: y, as: UTF8.self).contains(a.ozel.base64EncodedString().prefix(40)), "anahtar açıkta")
let g = URL(fileURLWithPath: CommandLine.arguments[1]), c = URL(fileURLWithPath: CommandLine.arguments[2])
for f in try FileManager.default.contentsOfDirectory(at: g, includingPropertiesForKeys: nil) where f.pathExtension == "apk" { try ApkImza.imzala(f, c.appendingPathComponent(f.lastPathComponent), a); print("imzalandı: \(f.lastPathComponent)") }
dogru((try? ApkImza.imzala(c.appendingPathComponent("web1.apk"), c.appendingPathComponent("x"), a)) == nil, "imzalı APK yeniden imzalandı"); try? FileManager.default.removeItem(at: c.appendingPathComponent("x"))
try Data(a.parmakIzi.utf8).write(to: c.appendingPathComponent("parmak.txt"))
