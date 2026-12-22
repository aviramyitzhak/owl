import Foundation

// Session lengths are whole minutes; 0 means until turned off.
enum Duration {
    static let unlimited = 0
    static let maximum = 24 * 60
    static let presets = [60, 180, 360, 540, unlimited]
    static let defaultPosition = 3.0

    static func isValid(_ minutes: Int) -> Bool { (0...maximum).contains(minutes) }

    // Accepts "90", "90m", "2h", "1h 30m" and "forever". A plain number is minutes.
    static func parse(_ text: String) -> Int? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if ["∞", "forever", "unlimited"].contains(text) { return unlimited }
        let pattern = #"^(?:([0-9]{1,4})\s*h(?:(?:ou)?rs?)?)?\s*(?:([0-9]{1,4})\s*(?:m(?:in(?:ute)?s?)?)?)?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        func number(_ group: Int) -> Int {
            Range(match.range(at: group), in: text).flatMap { Int(text[$0]) } ?? 0
        }
        let minutes = number(1) * 60 + number(2)
        return (1...maximum).contains(minutes) ? minutes : nil
    }

    static func label(_ minutes: Int) -> String {
        let (h, m) = (minutes / 60, minutes % 60)
        if minutes == unlimited { return "∞" }
        if h == 0 { return "\(m) min" }
        if m == 0 { return "\(h) \(h == 1 ? "hour" : "hours")" }
        return "\(h)h \(m)m"
    }

    static func remaining(until deadline: TimeInterval?, now: TimeInterval) -> String {
        guard let deadline else { return "Until turned off" }
        let minutes = Int(ceil(min(Double(maximum * 60), max(0, deadline - now)) / 60))
        return String(format: "%02d:%02d left", minutes / 60, minutes % 60)
    }

    // The app saves a slider position, plus a typed length that overrides it when above 0.
    static func selected(position: Double, custom: Int) -> Int {
        if custom > 0, isValid(custom) { return custom }
        return presets[presetIndex(position)]
    }

    static func presetIndex(_ position: Double) -> Int {
        guard position.isFinite else { return Int(defaultPosition) }
        return Int(min(Double(presets.count - 1), max(0, position)).rounded())
    }

    // Where a typed length sits between the slider's stops.
    static func position(of minutes: Int) -> Double {
        if minutes == unlimited { return Double(presets.count - 1) }
        let stops = presets.dropLast() + [maximum + 60]
        guard minutes > stops[0] else { return 0 }
        for i in 1..<stops.count where minutes <= stops[i] {
            return Double(i - 1) + Double(minutes - stops[i - 1]) / Double(stops[i] - stops[i - 1])
        }
        return Double(presets.count - 1)
    }
}
