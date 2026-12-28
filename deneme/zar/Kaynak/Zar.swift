struct Zar {
    private(set) var ustteki = 1

    mutating func at() { ustteki = Int.random(in: 1...6) }
    var sekil: String { ["⚀", "⚁", "⚂", "⚃", "⚄", "⚅"][ustteki - 1] }
}
