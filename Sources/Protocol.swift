import Foundation

let owlRoot = "/var/run/com.yonigo.Owl"
let owlLabel = "com.yonigo.Owl.helper"
let owlHelperVersion = 11

struct Request: Codable {
    let id: UUID
    let minutes: Int
    let pid: Int32
    var keepAwakeOnBattery: Bool? = nil
    var sleepOnLowBattery: Bool? = nil
}

struct Status: Codable {
    var helperVersion: Int? = owlHelperVersion
    var id: UUID?
    var active: Bool = false
    var deadline: TimeInterval?
    var error: String?
    var updated: TimeInterval = Date().timeIntervalSince1970
    var lidClosed: Bool?
    var displaySleepRequestedAt: TimeInterval?
    var helperPID: Int32?
    var onACPower: Bool?
}

// The start request is an immutable snapshot. Events may end it, never change it.
// Only a new request, with its own ID, replaces it, without a gap in which the Mac could sleep.
struct SessionGate {
    private(set) var session: Request?
    var id: UUID? { session?.id }
    private(set) var deadline: TimeInterval?
    var finished: UUID?

    mutating func stop() {
        if let session { finished = session.id }
        session = nil
        deadline = nil
    }

    mutating func wantsAwake(_ request: Request?, now: TimeInterval) -> Bool {
        guard let r = request, Duration.isValid(r.minutes), r.pid > 0 else {
            stop()
            return false
        }
        guard r.id != finished else { return false }
        if session?.id != r.id {
            session = r
            deadline = r.minutes == Duration.unlimited ? nil : now + Double(r.minutes * 60)
        }
        if let deadline, now >= deadline {
            stop()
            return false
        }
        return true
    }
}
