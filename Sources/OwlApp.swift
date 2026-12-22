import SwiftUI
import AppKit
import Darwin
import ServiceManagement

@main
enum OwlMain {
    static func main() {
        if let command = OwlCommand.parse(CommandLine.arguments) { exit(CommandLineTool.run(command)) }
        let defaults = UserDefaults.standard
        defaults.set(Duration.saved(minutes: defaults.object(forKey: "durationMinutes") as? Int,
                                    oldPosition: defaults.object(forKey: "durationPosition") as? Double),
                     forKey: "durationMinutes")
        OwlApp.main()
    }
}

struct OwlApp: App {
    @StateObject private var model = OwlModel()

    var body: some Scene {
        MenuBarExtra {
            OwlPanel(model: model)
        } label: {
            Image(nsImage: OwlIcon.image(active: model.active))
                .help(model.active ? "Owl — keeping Mac awake" : "Owl — normal sleep")
        }
        .menuBarExtraStyle(.window)
    }
}

struct OwlPanel: View {
    @ObservedObject var model: OwlModel
    @State private var quitHovered = false
    @AppStorage("durationMinutes") private var selectedMinutes = Duration.standard
    @State private var durationDraft: String?
    private var sliderPosition: Binding<Double> {
        Binding(get: { Duration.position(of: selectedMinutes) },
                set: { selectedMinutes = Duration.snapped($0); durationDraft = nil })
    }

    // False when the typed text is not a duration; the field then stays open.
    private func commitDuration() -> Bool {
        guard let draft = durationDraft else { return true }
        if draft.trimmingCharacters(in: .whitespaces).isEmpty {
            durationDraft = nil // Nothing typed: keep the current selection.
            return true
        }
        guard let minutes = Duration.parse(draft) else { return false }
        selectedMinutes = minutes
        durationDraft = nil
        return true
    }

    var body: some View {
        VStack(spacing: 16) {
            if model.active {
                TimelineView(.periodic(from: .now, by: 60)) { _ in
                    Text(model.remainingTime)
                    .font(.system(size: 24, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .padding(.top, 4)
                }
                Button("Turn Off") { model.stop() }
                    .buttonStyle(SessionButtonStyle())
                    .frame(maxWidth: .infinity)
                    .disabled(model.busy)
            } else {
                VStack(spacing: 8) {
                    HStack {
                        Text("Keep awake").fontWeight(.medium)
                        Spacer()
                        DurationField(minutes: selectedMinutes, draft: $durationDraft) { _ = commitDuration() }
                            .frame(height: 20)
                            .disabled(model.busy)
                    }
                    Slider(value: sliderPosition, in: 0...Double(Duration.labels.count - 1))
                        .accessibilityLabel("Keep awake duration")
                        .accessibilityValue(selectedMinutes == Duration.unlimited ? "Unlimited" : Duration.label(selectedMinutes))
                        .accessibilityAdjustableAction { direction in
                            selectedMinutes = direction == .increment
                                ? Duration.next(after: selectedMinutes) : Duration.previous(before: selectedMinutes)
                            durationDraft = nil
                        }
                    HStack(spacing: 0) {
                        ForEach(Array(Duration.labels.enumerated()), id: \.offset) { index, minutes in
                            if index > 0 { Spacer(minLength: 0) }
                            Text(Duration.shortLabel(minutes))
                                .foregroundStyle(minutes == selectedMinutes ? Color.primary : Color.secondary)
                                .fixedSize()
                                .frame(width: 16, alignment: index == 0 ? .leading : .center)
                        }
                    }
                    .font(.caption)
                }
                Button { if commitDuration() { model.start(minutes: selectedMinutes) } } label: {
                    Text(model.busy ? "Starting…" : "Start")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SessionButtonStyle())
                .disabled(model.busy)
            }
            Divider()
            Toggle(isOn: $model.keepAwakeOnBattery) {
                Text("Keep Awake on Battery")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(HoverRowToggleStyle())
            .disabled(model.active || model.busy)
            Toggle(isOn: $model.sleepOnLowBattery) {
                Text("Sleep at 10% Battery")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(HoverRowToggleStyle())
            .disabled(model.active || model.busy)
            BackupWiFiRow(selection: $model.backupWiFi, networks: model.savedNetworks)
                .disabled(model.active || model.busy)
            Toggle(isOn: Binding(
                get: { model.launchAtLogin },
                set: { model.setLaunchAtLogin($0) }
            )) {
                Text("Launch at Login")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(HoverRowToggleStyle())
            .disabled(model.active || model.busy)
            Divider()
            Button { NSApp.terminate(nil) } label: {
                Text("Quit Owl")
                    .foregroundStyle(quitHovered ? Color.primary : Color.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
                    .background {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.primary.opacity(quitHovered ? 0.10 : 0))
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { quitHovered = $0 }
            .keyboardShortcut("q")
        }
        .controlSize(.small)
        .tint(.orange)
        .padding(18)
        .frame(width: 300)
        .background(PanelFocusDismissal())
        .onAppear {
            durationDraft = nil
            model.panelOpened()
        }
    }
}

// Shows the selected duration; clicking it allows typing any other length.
private struct DurationField: View {
    let minutes: Int
    @Binding var draft: String?
    let commit: () -> Void
    @FocusState private var focused: Bool
    @State private var hovering = false

    var body: some View {
        if let text = draft {
            TextField("1h 30m", text: Binding(get: { text }, set: { draft = $0 }))
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(Duration.parse(text) == nil && !text.isEmpty ? Color.red : Color.primary)
                .frame(width: 80)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.primary.opacity(0.10))
                }
                .focused($focused)
                .onAppear { focused = true }
                .onSubmit(commit)
                .onExitCommand { draft = nil }
                .accessibilityLabel("Keep awake duration")
                .help("1 minute to 24 hours, such as 90m or 1h 30m")
        } else {
            Button {
                hovering = false
                draft = minutes == Duration.unlimited ? "" : Duration.label(minutes)
            } label: {
                HStack(spacing: 4) {
                    Text(Duration.label(minutes)).monospacedDigit()
                    Image(systemName: "pencil").imageScale(.small)
                }
                    .foregroundStyle(hovering ? Color.primary : Color.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(Color.primary.opacity(hovering ? 0.12 : 0.06))
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help("Click to type a duration")
        }
    }
}

// MenuBarExtra windows can remain visible when Cmd+Tab activates another app.
// Dismiss only the panel; the model and keep-awake session keep running.
private struct PanelFocusDismissal: NSViewRepresentable {
    func makeNSView(context: Context) -> FocusView { FocusView() }
    func updateNSView(_ nsView: FocusView, context: Context) {}

    final class FocusView: NSView {
        private var activationObserver: NSObjectProtocol?

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
            ) { [weak self] notification in
                guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
                self?.window?.orderOut(nil)
            }
        }

        convenience init() { self.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        deinit {
            if let activationObserver {
                NSWorkspace.shared.notificationCenter.removeObserver(activationObserver)
            }
        }
    }
}

private struct HoverRowToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverToggleRow(configuration: configuration)
    }
}

private struct HoverToggleRow: View {
    let configuration: ToggleStyle.Configuration
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        Button { configuration.isOn.toggle() } label: {
            HStack {
                configuration.label
                    .frame(maxWidth: .infinity, alignment: .leading)
                Toggle("", isOn: .constant(configuration.isOn))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.primary.opacity(hovering && isEnabled ? 0.10 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
        .onHover { hovering = $0 }
    }
}

private struct BackupWiFiRow: View {
    @Binding var selection: String
    let networks: [String]
    @Environment(\.isEnabled) private var isEnabled

    // Keep a chosen network listed even when it is not saved on this Mac anymore.
    private var choices: [String] {
        selection.isEmpty || networks.contains(selection) ? networks : [selection] + networks
    }

    var body: some View {
        HStack {
            Text("Backup Wi-Fi")
                .opacity(isEnabled ? 1 : 0.5)
            Spacer(minLength: 12)
            Picker("Backup Wi-Fi", selection: $selection) {
                Text("None").tag("")
                ForEach(choices, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: 150)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .help("If the internet is down for about a minute during a session, Owl joins this saved network, such as your phone's hotspot.")
    }
}

private struct SessionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SessionButtonSurface(configuration: configuration)
    }
}

private struct SessionButtonSurface: View {
    let configuration: ButtonStyle.Configuration
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.primary)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.24 : (hovering && isEnabled ? 0.18 : 0.10)))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.primary.opacity(hovering && isEnabled ? 0.38 : 0.22), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 8))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .opacity(isEnabled ? 1 : 0.5)
            .onHover { hovering = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovering)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

@MainActor
final class OwlModel: ObservableObject {
    @Published var active = false
    @Published var busy = false
    @Published var keepAwakeOnBattery = UserDefaults.standard.bool(forKey: "keepAwakeOnBattery") {
        didSet { UserDefaults.standard.set(keepAwakeOnBattery, forKey: "keepAwakeOnBattery") }
    }
    @Published var sleepOnLowBattery = UserDefaults.standard.object(forKey: "sleepOnLowBattery") as? Bool ?? true {
        didSet { UserDefaults.standard.set(sleepOnLowBattery, forKey: "sleepOnLowBattery") }
    }
    @Published var backupWiFi = UserDefaults.standard.string(forKey: "backupWiFi") ?? "" {
        didSet { UserDefaults.standard.set(backupWiFi, forKey: "backupWiFi") }
    }
    @Published private(set) var savedNetworks: [String] = []
    private let backup = BackupWiFi()
    @Published private(set) var deadline: TimeInterval?
    var remainingTime: String {
        guard active else { return "00:00 left" }
        return Duration.remaining(until: deadline, now: Date().timeIntervalSince1970)
    }
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    private var request: Request?
    private var stoppingID: UUID?
    private var statusEvents: FileEvents?
    private var helperExit: DispatchSourceProcess?
    private var helperPID: Int32?
    private var confirmationTimeout: DispatchWorkItem?
    private var confirmationPending = false
    private var lastError: String?
    private var lockFD: Int32 = -1

    init() {
        NSApp.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: AppInstance.directory, withIntermediateDirectories: true)
        lockFD = open(AppInstance.lockPath, O_CREAT | O_RDWR, 0o600)
        guard lockFD >= 0, flock(lockFD, LOCK_EX | LOCK_NB) == 0 else { exit(0) }
        AppInstance.record(pid: getpid(), in: lockFD)
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            // The helper also restores sleep if this process is force-quit.
            try? HelperClient.clearRequest()
        }
        observeStatus()
        refreshStatus()
    }

    private var helperReady: Bool { HelperClient.isReady }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
                if SMAppService.mainApp.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            showError("Could not change Launch at Login. " + error.localizedDescription)
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func start(minutes: Int) {
        guard !busy, !active else { return }
        busy = true
        Task {
            do {
                if !helperReady {
                    guard let resources = Bundle.main.resourceURL else { throw OwlError.message("Owl's helper is missing. Rebuild the app.") }
                    let quote: (String) -> String = { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }
                    let command = "/bin/bash " + quote(resources.appendingPathComponent("install-helper.sh").path) + " " +
                        quote(resources.appendingPathComponent(owlLabel).path) + " \(getuid())"
                    let script = "do shell script \"" + command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\" with administrator privileges with prompt \"Owl needs a helper to keep your Mac awake with the lid closed.\""
                    let result = await Task.detached { () -> (Int32, String) in
                        let p = Process(); let pipe = Pipe()
                        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                        p.arguments = ["-e", script]; p.standardError = pipe
                        do {
                            try p.run()
                            let data = pipe.fileHandleForReading.readDataToEndOfFile()
                            p.waitUntilExit()
                            return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
                        } catch { return (1, error.localizedDescription) }
                    }.value
                    if result.0 != 0 {
                        busy = false
                        if !result.1.contains("-128") { showError("Helper setup failed. " + result.1) }
                        return
                    }
                    observeStatus()
                    await waitForHelper()
                    guard helperReady else { throw OwlError.message("The helper did not start. Please try again.") }
                }
                let r = Request(id: UUID(), minutes: minutes, pid: getpid(),
                                keepAwakeOnBattery: keepAwakeOnBattery, sleepOnLowBattery: sleepOnLowBattery)
                observeStatus()
                request = r
                armConfirmationTimeout()
                try HelperClient.send(r)
                lastError = nil
            } catch {
                confirmationTimeout?.cancel()
                confirmationPending = false
                request = nil
                busy = false
                showError(error.localizedDescription)
            }
        }
    }

    func stop() {
        do {
            stoppingID = HelperClient.readStatus()?.id
            try HelperClient.clearRequest()
            request = nil
            busy = true
            armConfirmationTimeout()
            refreshStatus()
        } catch { showError(error.localizedDescription) }
    }

    func panelOpened() {
        refreshStatus()
        Task {
            let networks = await Task.detached { NetworkSetup.savedNetworks() }.value
            savedNetworks = networks
        }
    }

    // The picker is locked during a session, so the network chosen at Start stays in use.
    private func updateBackupWiFi() {
        if active, !backupWiFi.isEmpty { backup.start(network: backupWiFi) } else { backup.stop() }
    }

    private func observeStatus() {
        statusEvents = FileEvents(directory: owlRoot) { [weak self] in
            Task { @MainActor in self?.refreshStatus() }
        }
    }

    private func waitForHelper() async {
        if helperReady { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            var watcher: FileEvents?
            var timeout: DispatchWorkItem?
            var finished = false
            let finish: () -> Void = {
                guard !finished else { return }
                finished = true
                watcher = nil
                timeout?.cancel()
                continuation.resume()
            }
            watcher = FileEvents(directory: owlRoot) { [weak self] in
                Task { @MainActor in
                    if self?.helperReady == true { finish() }
                }
            }
            let work = DispatchWorkItem { finish() }
            timeout = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: work)
            if helperReady { finish() }
            _ = watcher
        }
    }

    private func armConfirmationTimeout() {
        confirmationPending = true
        confirmationTimeout?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.busy else { return }
            // Remove an unconfirmed start so it cannot become active later.
            if let request = self.request { HelperClient.withdraw(request.id) }
            self.request = nil
            self.confirmationPending = false
            self.busy = false
            self.showError("The helper did not confirm the change. Please try again.")
        }
        confirmationTimeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: work)
    }

    private func refreshStatus() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
        guard let status = HelperClient.readStatus() else { return }
        if helperPID != status.helperPID {
            helperExit?.cancel()
            helperExit = nil
            helperPID = status.helperPID
            if let pid = status.helperPID {
                let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
                source.setEventHandler { [weak self] in
                    Task { @MainActor in
                        guard let self, self.helperPID == pid else { return }
                        self.request = nil
                        self.confirmationTimeout?.cancel()
                        self.busy = false
                        // Keep the last confirmed state until launchd's recovery reports normal sleep.
                        if self.active { self.showError("Owl's helper is restarting and restoring normal sleep.") }
                    }
                }
                source.resume()
                helperExit = source
            }
        }
        active = status.active
        deadline = status.deadline
        updateBackupWiFi()
        if let message = status.error {
            // The `owl` command reports its own failed starts.
            let failedElsewhere = !status.active && status.id != nil && status.id != request?.id
            request = nil; busy = false
            confirmationTimeout?.cancel()
            if !failedElsewhere { showError(message) }
        }
        if let r = request, status.id == r.id {
            busy = false
            confirmationTimeout?.cancel()
            if !status.active { request = nil }
        } else if status.active && (request != nil || busy && status.id != stoppingID) {
            // The `owl` command started another session in place of the one started or stopped here.
            request = nil; busy = false
            confirmationTimeout?.cancel()
        } else if request == nil && !status.active && confirmationPending {
            busy = false
            confirmationTimeout?.cancel()
        }
        if !busy { confirmationPending = false }
    }

    private func showError(_ message: String) {
        guard lastError != message else { return }
        lastError = message
        // Running the alert from the run loop, not the main queue, lets status updates continue behind it.
        RunLoop.main.perform {
            MainActor.assumeIsolated {
                let alert = NSAlert(); alert.messageText = "Owl"; alert.informativeText = message
                alert.addButton(withTitle: "OK")
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
            }
        }
    }
}

enum OwlError: LocalizedError {
    case message(String)
    var errorDescription: String? { switch self { case .message(let message): return message } }
}
