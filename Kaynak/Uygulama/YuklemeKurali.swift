import Foundation

enum YuklemeKurali {
    /// Araçların yeniden ürettiği klasörler depoya girmez
    static func artik(_ y: String) -> Bool { y.split(separator: "/").dropLast().contains { ["node_modules", ".godot", "DerivedData", ".dart_tool", "Pods", ".build", "xcuserdata"].contains($0) } }
    /// Anahtar ve sertifikalar hiçbir depoya gönderilmez
    static func gizli(_ y: String, _ v: Data) -> Bool {
        let ad = (y as NSString).lastPathComponent.lowercased()
        if ["p8", "p12", "mobileprovision", "jks", "keystore", "pfx"].contains((ad as NSString).pathExtension) || ad == "zipa-apk-anahtari.json" || ad == ".env" || ad.hasPrefix(".env.") && ad != ".env.example" { return true }
        if ad.hasSuffix(".json"), v.count < 1 << 16, v.range(of: Data("\"apk-anahtari\"".utf8)) != nil { return true }
        guard v.count < 1 << 20, let m = String(data: v, encoding: .utf8) else { return false }
        return m.range(of: #"github_pat_[A-Za-z0-9_]{30,}|gh[pousr]_[A-Za-z0-9]{30,}|-----BEGIN [A-Z ]*PRIVATE KEY-----\s+[A-Za-z0-9+/=]{20,}"#, options: .regularExpression) != nil
    }
}
