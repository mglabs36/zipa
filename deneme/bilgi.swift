// Info.plist birleştirmesini bilgisayarda dener: bilgi <zipa.json> <proje kökü>
import Foundation
var b = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: Any]
let kok = URL(fileURLWithPath: CommandLine.arguments[2])
func esit(_ a: Any?, _ b: NSObject, _ ne: String) { if (a as? NSObject) != b { print("HATA \(ne): \(String(describing: a))"); exit(1) } }
var p = ProjeBilgi.olustur(b, kok: kok, ad: "Yeni Ad", kimlik: "com.a.b")
esit(p["CFBundleDisplayName"], "Yeni Ad" as NSString, "ad"); esit(p["CFBundleIdentifier"], "com.a.b" as NSString, "kimlik")
esit(p["UISupportedInterfaceOrientations"], ["UIInterfaceOrientationPortrait"] as NSArray, "yön")
b["enDusuk"] = "15.0"; b["ekBilgi"] = ["Surum": "$(MARKETING_VERSION)-${PRODUCT_BUNDLE_IDENTIFIER} $5", "L": ["$(PRODUCT_NAME)", 3], "UIFileSharingEnabled": true, "Bos": NSNull()] as [String: Any]
p = ProjeBilgi.olustur(b, kok: kok, ad: "A", kimlik: "com.a.b")
esit(p["Surum"], "1.0-com.a.b $5" as NSString, "değişken"); esit(p["L"], ["Zar", 3] as NSArray, "liste"); esit(p["UIFileSharingEnabled"], true as NSNumber, "mantık"); esit(p["MinimumOSVersion"], "16.0" as NSString, "en düşük")
_ = try PropertyListSerialization.data(fromPropertyList: p, format: .xml, options: 0)
print("Info.plist birleştirme tamam: \(p.count) anahtar")
