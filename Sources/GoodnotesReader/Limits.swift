enum Limits {
    static let page = 1...1_000_000
    static let offset = 0...1_000_000
    static let searchResults = 1...100
    static let notebooks = 1...200

    static func clamp(_ value: Int?, default fallback: Int, to range: ClosedRange<Int>) -> Int {
        min(max(value ?? fallback, range.lowerBound), range.upperBound)
    }
}
