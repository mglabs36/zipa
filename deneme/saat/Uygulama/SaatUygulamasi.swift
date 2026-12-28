import SwiftUI

@main
struct SaatUygulamasi: App {
    var body: some Scene { WindowGroup { SaatEkrani() } }
}

struct SaatEkrani: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { an in
            let gun = Gun(tarih: an.date)
            VStack(spacing: 28) {
                Text(an.date, format: .dateTime.hour().minute().second())
                    .font(.system(size: 56, weight: .bold, design: .rounded)).monospacedDigit()
                Gauge(value: gun.oran) { Text("Günün \(gun.yuzde) kadarı geçti") }.tint(Color("Vurgu"))
            }
            .padding(32)
        }
    }
}
