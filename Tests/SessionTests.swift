import Foundation

@main
enum SessionTests {
    static func main() {
        func request(_ minutes: Int, id: UUID = UUID(), battery: Bool = true, low: Bool = true) -> Request {
            Request(id: id, minutes: minutes, pid: 123, keepAwakeOnBattery: battery, sleepOnLowBattery: low)
        }
        for minutes in [1, 60, 90, 540, 1440] {
            var gate = SessionGate()
            let r = request(minutes)
            assert(gate.wantsAwake(r, now: 100))
            let expiry = 100 + Double(minutes * 60)
            assert(gate.deadline == expiry)
            assert(gate.wantsAwake(r, now: expiry - 1), "No heartbeat is needed")
            assert(!gate.wantsAwake(r, now: expiry))
            assert(!gate.wantsAwake(r, now: expiry + 1), "Expired requests cannot restart")
        }
        var immutable = SessionGate()
        let original = request(180)
        assert(immutable.wantsAwake(original, now: 100))
        assert(immutable.wantsAwake(request(0, id: original.id, battery: false, low: false), now: 1000))
        assert(immutable.session?.minutes == 180)
        assert(immutable.session?.keepAwakeOnBattery == true)
        assert(immutable.session?.sleepOnLowBattery == true)
        assert(immutable.deadline == 10900)
        let replacement = request(90, battery: false)
        assert(immutable.wantsAwake(replacement, now: 2000), "A new request replaces the session without a gap")
        assert(immutable.id == replacement.id && immutable.deadline == 2000 + 90 * 60)
        assert(immutable.session?.keepAwakeOnBattery == false)
        immutable.stop() // Process exit, low battery, stop and expiry share this path.
        assert(!immutable.wantsAwake(replacement, now: 2001))
        assert(immutable.session == nil && immutable.deadline == nil)
        assert(immutable.wantsAwake(request(360), now: 2002))
        var unlimited = SessionGate()
        let forever = request(0)
        assert(unlimited.wantsAwake(forever, now: 100))
        assert(unlimited.wantsAwake(forever, now: 1_000_000))
        assert(unlimited.deadline == nil)
        let data = try! JSONEncoder().encode(forever)
        assert(!String(decoding: data, as: UTF8.self).contains("heartbeat"))
        assert((try! JSONDecoder().decode(Request.self, from: data)).id == forever.id)
        assert(!unlimited.wantsAwake(nil, now: 1_000_001))
        assert(!unlimited.wantsAwake(forever, now: 1_000_002))
        for minutes in [-1, 1441, Int.max] {
            var gate = SessionGate()
            assert(!gate.wantsAwake(request(minutes), now: 100))
        }
        var recovered = SessionGate()
        recovered.finished = forever.id
        assert(!recovered.wantsAwake(forever, now: 200), "Helper restart must not replay a request")
        print("Passed: immutable settings, replacement, no heartbeat, timed expiry, indefinite sessions, stop/process-exit replay protection, restart recovery")
    }
}
