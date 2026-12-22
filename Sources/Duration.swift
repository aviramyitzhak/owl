import Foundation

// Session lengths are whole minutes; 0 means until turned off.
enum Duration {
    static let unlimited = 0
    static let maximum = 24 * 60
    static let standard = 9 * 60
    static let step = 30
    static let labels = [30, 180, 360, 540, unlimited]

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

    static func shortLabel(_ minutes: Int) -> String {
        minutes == unlimited ? "∞" : minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h"
    }

    static func remaining(until deadline: TimeInterval?, now: TimeInterval) -> String {
        guard let deadline else { return "Until turned off" }
        let minutes = Int(ceil(min(Double(maximum * 60), max(0, deadline - now)) / 60))
        return String(format: "%02d:%02d left", minutes / 60, minutes % 60)
    }

    // Reads the saved length, or the slider position that Owl 1.5 and earlier saved.
    static func saved(minutes: Int?, oldPosition: Double?) -> Int {
        if let minutes, isValid(minutes) { return minutes }
        let old = [60, 180, 360, 540, unlimited]
        guard let oldPosition, oldPosition.isFinite, (0...4).contains(oldPosition) else { return standard }
        return old[Int(oldPosition.rounded())]
    }

    // The slider's labels are evenly spaced, and its handle snaps to every half hour between them.
    static func position(of minutes: Int) -> Double {
        if minutes == unlimited { return Double(labels.count - 1) }
        // Typed lengths above the last timed label sit between it and unlimited.
        let stops = labels.dropLast() + [maximum + step]
        guard minutes > stops[0] else { return 0 }
        let i = stops.firstIndex { minutes <= $0 } ?? stops.count - 1
        return Double(i - 1) + Double(minutes - stops[i - 1]) / Double(stops[i] - stops[i - 1])
    }

    static func snapped(_ position: Double) -> Int {
        let lastTimed = labels.count - 2
        guard position < Double(lastTimed) else {
            return position < Double(lastTimed) + 0.5 ? labels[lastTimed] : unlimited
        }
        let i = max(0, Int(position))
        let minutes = Double(labels[i]) + max(0, position - Double(i)) * Double(labels[i + 1] - labels[i])
        return Int((minutes / Double(step)).rounded()) * step
    }

    static func next(after minutes: Int) -> Int {
        minutes == unlimited || minutes >= labels[labels.count - 2] ? unlimited : (minutes / step + 1) * step
    }

    static func previous(before minutes: Int) -> Int {
        let lastTimed = labels[labels.count - 2]
        return minutes == unlimited || minutes > lastTimed ? lastTimed : max(step, (minutes - 1) / step * step)
    }
}
