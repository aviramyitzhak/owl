import Foundation
import os

// Backup Wi-Fi joins one saved Wi-Fi network, such as a phone hotspot, when the Mac loses
// its internet connection during a keep-awake session. It runs in the app as the signed-in
// user; the root helper never joins networks. Checks run only while a session is active and
// a backup network is chosen, so an idle Owl makes no network calls.
enum BackupWiFiPolicy {
    static let checkInterval: TimeInterval = 30
    static let failuresBeforeJoin = 2
    static let retryInterval: TimeInterval = 300
    static let probeURL = URL(string: "https://captive.apple.com/hotspot-detect.html")!

    static func shouldJoin(failures: Int, now: TimeInterval, lastAttempt: TimeInterval?) -> Bool {
        guard failures >= failuresBeforeJoin else { return false }
        guard let lastAttempt else { return true }
        return now - lastAttempt >= retryInterval
    }

    // Apple's captive-portal check answers 200 with a "Success" page. A captive portal fails
    // the TLS handshake or answers with its own page, which counts as no internet.
    static func isOnline(status: Int?, body: String?) -> Bool {
        status == 200 && body?.contains("<TITLE>Success</TITLE>") == true
    }

    // `networksetup -listpreferredwirelessnetworks <device>` prints a header line, then one
    // tab-indented network name per line. Errors print without the tab.
    static func preferredNetworks(fromListing output: String) -> [String] {
        var seen = Set<String>()
        return output.split(separator: "\n").compactMap { line in
            guard line.hasPrefix("\t") else { return nil }
            let name = String(line.dropFirst())
            guard !name.isEmpty, seen.insert(name).inserted else { return nil }
            return name
        }
    }

    // `networksetup -listallhardwareports` prints "Hardware Port: Wi-Fi" then "Device: en0".
    static func wifiDevice(fromHardwarePorts output: String) -> String? {
        let lines = output.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let port = lines.firstIndex(of: "Hardware Port: Wi-Fi"), port + 1 < lines.count,
              lines[port + 1].hasPrefix("Device: ") else { return nil }
        let device = String(lines[port + 1].dropFirst("Device: ".count))
        return device.isEmpty ? nil : device
    }
}

enum NetworkSetup {
    static func run(_ arguments: [String]) -> (status: Int32, output: String) {
        let p = Process(); let pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/networksetup")
        p.arguments = arguments
        p.standardOutput = pipe; p.standardError = pipe
        do {
            try p.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
        } catch { return (-1, error.localizedDescription) }
    }

    static func wifiDevice() -> String? {
        BackupWiFiPolicy.wifiDevice(fromHardwarePorts: run(["-listallhardwareports"]).output)
    }

    // Reading saved network names needs no Location Services permission; reading the
    // current network's name does, so Owl never reads it.
    static func savedNetworks() -> [String] {
        guard let device = wifiDevice() else { return [] }
        return BackupWiFiPolicy.preferredNetworks(fromListing: run(["-listpreferredwirelessnetworks", device]).output)
    }
}

@MainActor
final class BackupWiFi {
    private let log = Logger(subsystem: "com.yonigo.Owl", category: "backup-wifi")
    private var network: String?
    private var timer: DispatchSourceTimer?
    private var activity: NSObjectProtocol?
    private var failures = 0
    private var lastAttempt: TimeInterval?
    private var checking = false

    func start(network: String) {
        guard self.network != network else { return }
        stop()
        self.network = network
        // App Nap delays timers in a menu bar app whose panel is closed. The helper, not
        // this activity, keeps the Mac awake.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Owl checks the internet for Backup Wi-Fi")
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + BackupWiFiPolicy.checkInterval,
                   repeating: BackupWiFiPolicy.checkInterval, leeway: .seconds(5))
        t.setEventHandler { [weak self] in Task { @MainActor in await self?.check() } }
        t.resume()
        timer = t
        log.notice("Watching the internet connection; backup network: \(network, privacy: .public)")
    }

    func stop() {
        guard network != nil else { return }
        timer?.cancel(); timer = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        network = nil; failures = 0; lastAttempt = nil
        log.notice("Stopped watching the internet connection")
    }

    private func check() async {
        guard let network, !checking else { return }
        checking = true
        defer { checking = false }
        let online = await Self.online()
        guard self.network == network else { return }
        if online {
            if failures > 0 { log.notice("Internet is back after \(self.failures) failed checks") }
            failures = 0
            return
        }
        failures += 1
        log.notice("No internet: \(self.failures) failed checks in a row")
        let now = Date().timeIntervalSince1970
        guard BackupWiFiPolicy.shouldJoin(failures: failures, now: now, lastAttempt: lastAttempt) else { return }
        lastAttempt = now
        log.notice("Joining \(network, privacy: .public)")
        let result = await Task.detached { () -> (status: Int32, output: String) in
            guard let device = NetworkSetup.wifiDevice() else { return (-1, "No Wi-Fi interface found") }
            return NetworkSetup.run(["-setairportnetwork", device, network])
        }.value
        // networksetup can print a failure and still exit 0; the next check decides.
        let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        log.notice("networksetup exited \(result.status): \(output.isEmpty ? "no output" : output, privacy: .public)")
    }

    nonisolated static func online() async -> Bool {
        let request = URLRequest(url: BackupWiFiPolicy.probeURL,
                                 cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 10)
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(for: request)
            return BackupWiFiPolicy.isOnline(status: (response as? HTTPURLResponse)?.statusCode,
                                             body: String(data: data, encoding: .utf8))
        } catch { return false }
    }
}
