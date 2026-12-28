import SwiftUI
import WidgetKit

struct Kayit: TimelineEntry { let date: Date }

struct Saglayici: TimelineProvider {
    func placeholder(in context: Context) -> Kayit { Kayit(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (Kayit) -> Void) { completion(Kayit(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Kayit>) -> Void) {
        completion(Timeline(entries: (0..<8).map { Kayit(date: .now.addingTimeInterval(Double($0) * 900)) }, policy: .atEnd))
    }
}

@main
struct SaatParcasi: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "saat", provider: Saglayici()) { k in
            let gun = Gun(tarih: k.date)
            Gauge(value: gun.oran) { Text("Gün") } currentValueLabel: { Text(gun.yuzde) }
                .gaugeStyle(.accessoryCircular).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Gün")
        .supportedFamilies([.systemSmall])
    }
}
