import SwiftUI

@main
struct ZipaApp: App {
    @UIApplicationDelegateAdaptor(Haberci.self) private var haberci
    var body: some Scene {
        WindowGroup { AnaEkran().tint(.zipaTuruncu) }
    }
}

extension Color {
    static let zipaTuruncu = Color(red: 0.86, green: 0.37, blue: 0.06)
}
