import SwiftUI

@main
struct ZipaApp: App {
    var body: some Scene {
        WindowGroup { AnaEkran().tint(.zipaTuruncu) }
    }
}

extension Color {
    static let zipaTuruncu = Color("Turuncu")
}
