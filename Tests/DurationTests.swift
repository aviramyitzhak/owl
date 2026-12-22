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

        assert(Duration.selected(position: 3, custom: 0) == 540)
        assert(Duration.selected(position: 3, custom: 90) == 90)
        assert(Duration.selected(position: 99, custom: -1) == 0)
        assert(Duration.selected(position: .nan, custom: 0) == 540)
        for (index, minutes) in Duration.presets.enumerated() { assert(Duration.position(of: minutes) == Double(index)) }
        assert(Duration.position(of: 5) == 0)
        assert(Duration.position(of: 120) == 0.5)
        assert(Duration.position(of: Duration.maximum) < 4, "Only an unlimited session sits on the last stop")

        assert(Duration.remaining(until: nil, now: 0) == "Until turned off")
        assert(Duration.remaining(until: 5400, now: 0) == "01:30 left")
        assert(Duration.remaining(until: 86400, now: 0) == "24:00 left")
        assert(Duration.remaining(until: 10, now: 20) == "00:00 left")
        print("Passed: typed durations, limits, labels, slider positions, remaining time")
    }
}
