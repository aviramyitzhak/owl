import Foundation
import Darwin

// The app's executable doubles as the `owl` command, usually through a symlink on PATH.
enum OwlCommand: Equatable {
    case on(minutes: Int?)
    case off
    case status
    case help
    case invalid(String)

    // nil means a normal app launch.
    static func parse(_ arguments: [String]) -> OwlCommand? {
        let name = arguments.first.map { ($0 as NSString).lastPathComponent }
        let words = Array(arguments.dropFirst())
        guard name == "owl" || words.first.map({ !$0.hasPrefix("-") }) == true else { return nil }
        switch words.first {
        case nil, "help", "-h", "--help": return .help
        case "on":
            guard words.count > 1 else { return .on(minutes: nil) }
            let text = words.dropFirst().joined(separator: " ")
            guard let minutes = Duration.parse(text) else {
                return .invalid("\"\(text)\" is not a duration. Use 1 minute to 24 hours, such as 90m or 1h30m, or forever.")
            }
            return .on(minutes: minutes)
        case "off" where words.count == 1: return .off
        case "status" where words.count == 1: return .status
        default: return .invalid("Unknown command: \(words.joined(separator: " "))")
        }
    }
}

enum CommandLineTool {
    static let usage = """
    Usage:
      owl on             keep the Mac awake for the duration selected in the app
      owl on <duration>  90m, 2h, 1h30m or forever; replaces a running session
      owl off            restore normal sleep
      owl status         show the current session
    """
    static let appID = "com.yonigo.Owl" as CFString

    static func run(_ command: OwlCommand) -> Int32 {
        do {
            switch command {
            case .help: print(usage)
            case .invalid(let message): throw Failure(message: message)
            case .status: print(describe(HelperClient.readStatus()))
            case .on(let minutes): try turnOn(minutes: minutes ?? selectedMinutes())
            case .off: try turnOff()
            }
            return 0
        } catch {
            report(error.localizedDescription)
            return 1
        }
    }

    private static func report(_ message: String) {
        FileHandle.standardError.write(Data("owl: \(message)\n".utf8))
    }

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func describe(_ status: Status?) -> String {
        guard let status, status.active, HelperClient.isRunning(status) else { return "Normal sleep" }
        let remaining = Duration.remaining(until: status.deadline, now: Date().timeIntervalSince1970)
        return status.deadline == nil ? "Awake until turned off" : "Awake, \(remaining)"
    }

    private static func turnOn(minutes: Int) throws {
        guard HelperClient.isReady else {
            throw Failure(message: "Owl's helper needs to be installed or updated. Open Owl and click Start once.")
        }
        // The session belongs to the app, so it outlives this terminal and ends when Owl quits.
        let request = Request(id: UUID(), minutes: minutes, pid: try appPID(),
                              keepAwakeOnBattery: preference("keepAwakeOnBattery") as? Bool ?? false,
                              sleepOnLowBattery: preference("sleepOnLowBattery") as? Bool ?? true)
        try HelperClient.send(request)
        guard let status = wait(until: { $0.id == request.id }) else {
            HelperClient.withdraw(request.id)
            throw Failure(message: "The helper did not confirm the change. Please try again.")
        }
        guard status.active else {
            throw Failure(message: status.error ?? "The battery settings in Owl ended the session right away.")
        }
        print(describe(status))
        // The session runs, but something else failed, such as turning the display off.
        if let error = status.error { report(error) }
    }

    private static func turnOff() throws {
        try HelperClient.clearRequest()
        if let status = HelperClient.readStatus(), status.active, HelperClient.isRunning(status) {
            guard wait(until: { !$0.active }) != nil else {
                throw Failure(message: HelperClient.readStatus()?.error ?? "The helper did not confirm the change. Please try again.")
            }
        }
        print("Normal sleep")
    }

    private static func appPID() throws -> Int32 {
        if let pid = AppInstance.runningPID() { return pid }
        guard let executable = Bundle.main.executableURL?.resolvingSymlinksInPath() else {
            throw Failure(message: "Could not find Owl.app.")
        }
        let app = executable.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-g", app.path]
        try p.run()
        p.waitUntilExit()
        guard let pid = poll({ AppInstance.runningPID() }) else {
            throw Failure(message: "Could not open Owl. Open it yourself and try again.")
        }
        return pid
    }

    private static func selectedMinutes() -> Int {
        Duration.saved(minutes: preference("durationMinutes") as? Int,
                       oldPosition: preference("durationPosition") as? Double)
    }

    private static func preference(_ key: String) -> Any? {
        CFPreferencesCopyAppValue(key as CFString, appID)
    }

    private static func wait(until matches: (Status) -> Bool) -> Status? {
        poll { HelperClient.readStatus().flatMap { matches($0) ? $0 : nil } }
    }

    private static func poll<T>(_ read: () -> T?) -> T? {
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline {
            if let value = read() { return value }
            usleep(50_000)
        }
        return nil
    }
}
