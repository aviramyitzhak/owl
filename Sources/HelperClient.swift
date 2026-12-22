import Foundation
import Darwin

// How the app and the `owl` command talk to the helper. The helper's status file is the
// single source of truth, so both always show the same session.
enum HelperClient {
    static let requestPath = owlRoot + "/requests/request.json"

    static func readStatus() -> Status? {
        guard let data = FileManager.default.contents(atPath: owlRoot + "/status.json") else { return nil }
        return try? JSONDecoder().decode(Status.self, from: data)
    }

    static func isRunning(_ status: Status) -> Bool {
        status.helperPID.map { kill($0, 0) == 0 || errno == EPERM } == true
    }

    static var isReady: Bool {
        guard let status = readStatus() else { return false }
        return status.helperVersion == owlHelperVersion && isRunning(status) &&
            FileManager.default.isWritableFile(atPath: owlRoot + "/requests")
    }

    static func send(_ request: Request) throws {
        try JSONEncoder().encode(request).write(to: URL(fileURLWithPath: requestPath), options: .atomic)
    }

    static func clearRequest() throws {
        if FileManager.default.fileExists(atPath: requestPath) { try FileManager.default.removeItem(atPath: requestPath) }
    }

    // Takes back an unconfirmed start, but never a request that has replaced it since.
    static func withdraw(_ id: UUID) {
        guard let data = FileManager.default.contents(atPath: requestPath),
              (try? JSONDecoder().decode(Request.self, from: data))?.id == id else { return }
        try? clearRequest()
    }
}

// The app holds this file's lock while it runs and records its process ID in it.
enum AppInstance {
    static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Owl")
    static let lockPath = directory.appendingPathComponent("instance.lock").path

    static func record(pid: Int32, in fd: Int32) {
        let text = Array(String(pid).utf8)
        ftruncate(fd, 0)
        _ = pwrite(fd, text, text.count, 0)
    }

    static func runningPID() -> Int32? {
        guard let data = FileManager.default.contents(atPath: lockPath),
              let pid = Int32(String(decoding: data, as: UTF8.self)), pid > 0 else { return nil }
        // The process ID may have been reused since Owl quit, so check what it runs.
        var buffer = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0,
              String(cString: buffer).hasSuffix("/Contents/MacOS/Owl") else { return nil }
        return pid
    }
}
