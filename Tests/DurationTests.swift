import Foundation

@main
enum DurationTests {
    static func main() {
        let valid = ["90": 90, "90m": 90, "45 min": 45, "1 minute": 1, "2h": 120, "2 hours": 120, "1h30m": 90,
                     "1h 30m": 90, "1H30": 90, " 24h ": 1440, "1 hr 5 mins": 65, "forever": 0, "∞": 0]
        for (text, minutes) in valid { assert(Duration.parse(text) == minutes, text) }
        for text in ["", "0", "0h", "-5", "1441", "25h", "24h 1m", "1 30", "1.5h", "h", "90s", "abc", "99999999999"] {
            assert(Duration.parse(text) == nil, text)
        }
        for minutes in 0...Duration.maximum { assert(Duration.parse(Duration.label(minutes)) == minutes) }
        assert([0, 1, 60, 90, 540].map(Duration.label) == ["∞", "1 min", "1 hour", "1h 30m", "9 hours"])

        assert(Duration.saved(minutes: 45, oldPosition: 1) == 45)
        assert(Duration.saved(minutes: nil, oldPosition: nil) == 540)
        assert([0, 1, 2, 3, 4].map { Duration.saved(minutes: nil, oldPosition: $0) } == [60, 180, 360, 540, 0])
        for bad in [-1, 9, Double.nan] { assert(Duration.saved(minutes: -1, oldPosition: bad) == 540) }

        for (index, minutes) in Duration.labels.enumerated() { assert(Duration.position(of: minutes) == Double(index)) }
        for minutes in Array(stride(from: 30, through: 540, by: 30)) + [0] {
            assert(Duration.snapped(Duration.position(of: minutes)) == minutes, "Every half hour is a stop")
        }
        var reachable = Set<Int>()
        for i in 0...4000 { reachable.insert(Duration.snapped(Double(i) / 1000)) }
        assert(reachable == Set(stride(from: 0, through: 540, by: 30)))
        assert(Duration.snapped(3.4) == 540 && Duration.snapped(3.6) == 0)
        assert(Duration.position(of: 5) == 0)
        assert(Duration.position(of: Duration.maximum) < 4, "Only an unlimited session sits on the last stop")

        assert([10, 30, 45, 510, 540, 720, 0].map(Duration.next) == [30, 60, 60, 540, 0, 0, 0])
        assert([10, 30, 45, 60, 540, 720, 0].map(Duration.previous) == [30, 30, 30, 30, 510, 540, 540])
        assert(Duration.labels.map(Duration.shortLabel) == ["30m", "3h", "6h", "9h", "∞"])

        assert(Duration.remaining(until: nil, now: 0) == "Until turned off")
        assert(Duration.remaining(until: 5400, now: 0) == "01:30 left")
        assert(Duration.remaining(until: 86400, now: 0) == "24:00 left")
        assert(Duration.remaining(until: 10, now: 20) == "00:00 left")
        print("Passed: typed durations, limits, labels, saved settings, slider snapping, remaining time")
    }
}
