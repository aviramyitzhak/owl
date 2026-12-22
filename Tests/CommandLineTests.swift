import Foundation

@main
enum CommandLineTests {
    static func main() {
        let app = "/Applications/Owl.app/Contents/MacOS/Owl"
        assert(OwlCommand.parse([app]) == nil, "Finder starts the app")
        assert(OwlCommand.parse([app, "-psn_0_1"]) == nil)
        assert(OwlCommand.parse([app, "status"]) == .status)
        assert(OwlCommand.parse(["/usr/local/bin/owl"]) == .help)
        assert(OwlCommand.parse(["owl", "--help"]) == .help)
        assert(OwlCommand.parse(["owl", "on"]) == .on(minutes: nil))
        assert(OwlCommand.parse(["owl", "on", "1h", "30m"]) == .on(minutes: 90))
        assert(OwlCommand.parse(["owl", "on", "forever"]) == .on(minutes: 0))
        assert(OwlCommand.parse(["owl", "off"]) == .off)
        for words in [["on", "soon"], ["on", "0"], ["off", "now"], ["sleep"], ["--wat"]] {
            guard case .invalid = OwlCommand.parse(["owl"] + words) else { fatalError("Must reject \(words)") }
        }
        assert(CommandLineTool.describe(nil) == "Normal sleep")
        var status = Status(active: true, helperPID: getpid())
        assert(CommandLineTool.describe(status) == "Awake until turned off")
        status.deadline = Date().timeIntervalSince1970 + 5400
        assert(CommandLineTool.describe(status) == "Awake, 01:30 left")
        status.helperPID = nil
        assert(CommandLineTool.describe(status) == "Normal sleep", "A dead helper's last status is stale")
        print("Passed: app launch detection, commands, durations, status text")
    }
}
