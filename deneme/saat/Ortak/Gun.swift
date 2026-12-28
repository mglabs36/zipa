import Foundation

/// Günün ne kadarının geçtiği
struct Gun {
    let tarih: Date
    var oran: Double {
        let bas = Calendar.current.startOfDay(for: tarih)
        return tarih.timeIntervalSince(bas) / 86_400
    }
    var yuzde: String { oran.formatted(.percent.precision(.fractionLength(0))) }
}
