// Observe real window changes; debounce and serialize the JXA helper.
// No polling, and no focus callbacks discarded while a helper is running.
import AppKit
import ApplicationServices
import Darwin

private func windowChanged(
    _ observer: AXObserver, _ element: AXUIElement,
    _ notification: CFString, _ context: UnsafeMutableRawPointer?
) {
    guard let context else { return }
    Unmanaged<WindowEvents>.fromOpaque(context).takeUnretainedValue().schedule()
}

final class WindowEvents {
    let helper: String
    let cache: String
    var observer: AXObserver?
    var observedPID: pid_t?
    var observedWindows: [AXUIElement] = []
    var pending: DispatchWorkItem?
    var child: Process?
    var queued = false
    var shouldProbe = false
    var signals: [DispatchSourceSignal] = []
    var notifications: [NSObjectProtocol] = []

    init(helper: String, cache: String) {
        self.helper = helper
        self.cache = cache
    }

    func start() {
        guard AXIsProcessTrusted() else {
            fputs("Window observer needs Accessibility permission.\n", stderr)
            exit(77)
        }
        let center = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didWakeNotification,
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
        ] {
            notifications.append(center.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] _ in self?.schedule() })
        }
        notifications.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in self?.schedule() })
        signal(SIGUSR1, SIG_IGN)
        let focus = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        focus.setEventHandler { [weak self] in self?.schedule(probe: true) }
        focus.resume()
        signals.append(focus)
        schedule(probe: true)
    }

    func observeWindows() {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return }
        let app = AXUIElementCreateApplication(pid)
        let context = Unmanaged.passUnretained(self).toOpaque()
        if observedPID != pid {
            if let observer {
                CFRunLoopRemoveSource(
                    CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes
                )
            }
            observer = nil
            observedWindows = []
            observedPID = pid
            var created: AXObserver?
            guard AXObserverCreate(pid, windowChanged, &created) == .success,
                  let created else { return }
            observer = created
            CFRunLoopAddSource(
                CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes
            )
            for name in [kAXFocusedWindowChangedNotification, kAXWindowCreatedNotification] {
                AXObserverAddNotification(created, app, name as CFString, context)
            }
        }
        guard let observer else { return }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let windows = value as? [AXUIElement] else { return }
        for window in windows where !observedWindows.contains(where: { CFEqual($0, window) }) {
            for name in [
                kAXMovedNotification, kAXResizedNotification, kAXUIElementDestroyedNotification,
            ] {
                AXObserverAddNotification(observer, window, name as CFString, context)
            }
        }
        observedWindows = windows
    }

    func schedule(probe: Bool = false) {
        shouldProbe = shouldProbe || probe
        queued = true
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.update() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    func update() {
        observeWindows()
        guard child == nil, queued else { return }
        queued = false
        let probe = shouldProbe
        shouldProbe = false
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = [
            "-l", "JavaScript", helper, cache + "/windows.json",
            probe ? "focus" : "event",
        ]
        process.standardOutput = FileHandle.nullDevice
        process.terminationHandler = { [weak self] finished in
            DispatchQueue.main.async {
                guard let self else { return }
                self.child = nil
                if finished.terminationStatus != 0 {
                    fputs("Centering helper exited \(finished.terminationStatus).\n", stderr)
                }
                if self.queued { self.schedule() }
            }
        }
        child = process
        do {
            try process.run()
        } catch {
            child = nil
            fputs("Could not run centering helper: \(error)\n", stderr)
        }
    }
}

guard CommandLine.arguments.count == 3 else { exit(64) }
let cache = CommandLine.arguments[2]
let lock = open(cache + "/events.lock", O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
guard lock >= 0, flock(lock, LOCK_EX | LOCK_NB) == 0 else { exit(0) }
// Keep the lock descriptor open for the lifetime of this process.
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let events = WindowEvents(helper: CommandLine.arguments[1], cache: cache)
events.start()
// Publish the PID only after the focus-signal handler is installed.
try String(getpid()).write(
    toFile: cache + "/events.pid", atomically: true, encoding: .utf8
)
RunLoop.main.run()
