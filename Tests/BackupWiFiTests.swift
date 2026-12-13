import Foundation

@main
enum BackupWiFiTests {
    static func main() {
        let p = BackupWiFiPolicy.self
        // One failed check is not enough: a single dropped request must not switch networks.
        assert(!p.shouldJoin(failures: 0, now: 1_000, lastAttempt: nil))
        assert(!p.shouldJoin(failures: 1, now: 1_000, lastAttempt: nil))
        assert(p.shouldJoin(failures: 2, now: 1_000, lastAttempt: nil))
        assert(p.shouldJoin(failures: 9, now: 1_000, lastAttempt: nil))
        // After an attempt, wait five minutes before the next one.
        assert(!p.shouldJoin(failures: 4, now: 1_000 + 299, lastAttempt: 1_000))
        assert(p.shouldJoin(failures: 4, now: 1_000 + 300, lastAttempt: 1_000))
        assert(!p.shouldJoin(failures: 1, now: 1_000 + 900, lastAttempt: 1_000))

        let success = "<HTML><HEAD><TITLE>Success</TITLE></HEAD><BODY>Success</BODY></HTML>"
        assert(p.isOnline(status: 200, body: success))
        assert(!p.isOnline(status: 200, body: "<html><title>Hotel sign-in</title></html>"))
        assert(!p.isOnline(status: 302, body: success))
        assert(!p.isOnline(status: nil, body: nil))
        assert(!p.isOnline(status: 200, body: nil))

        let listing = "Preferred networks on en0:\n\tHome\n\tMy iPhone\n\t  Spaced  \n\tHome\n"
        assert(p.preferredNetworks(fromListing: listing) == ["Home", "My iPhone", "  Spaced  "])
        assert(p.preferredNetworks(fromListing: "en1 is not a Wi-Fi interface.\n").isEmpty)
        assert(p.preferredNetworks(fromListing: "").isEmpty)

        let ports = "\nHardware Port: Ethernet\nDevice: en5\nEthernet Address: 00:00:00:00:00:01\n\n" +
            "Hardware Port: Wi-Fi\nDevice: en0\nEthernet Address: 00:00:00:00:00:02\n"
        assert(p.wifiDevice(fromHardwarePorts: ports) == "en0")
        assert(p.wifiDevice(fromHardwarePorts: "Hardware Port: Ethernet\nDevice: en5\n") == nil)
        assert(p.wifiDevice(fromHardwarePorts: "Hardware Port: Wi-Fi\n") == nil)
        assert(p.wifiDevice(fromHardwarePorts: "Hardware Port: Wi-Fi\nDevice: \n") == nil)

        print("Live Wi-Fi device:", NetworkSetup.wifiDevice() ?? "none")
        print("Live saved networks:", NetworkSetup.savedNetworks().count)
        print("Passed: join threshold, retry spacing, probe answers, saved-network and Wi-Fi device parsing")
    }
}
