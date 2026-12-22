import AppKit
import Carbon.HIToolbox

// Keep a rolling budget even when macOS briefly reports success before
// another application reverses it. An idle lock schedules no work.
struct RestoreBudget {
    enum Action: Equatable {
        case select, wait(TimeInterval), stop
    }
    private var attempts: [TimeInterval] = []

    mutating func next(at now: TimeInterval) -> Action {
        attempts.removeAll { now - $0 >= 12 }
        guard attempts.count < 9 else { return .stop }
        let recent = attempts.filter { now - $0 < 2 }
        if let last = recent.last {
            let interval = [0.08, 0.16, 0.32, 0.64, 1.2][min(4, recent.count - 1)]
            let delay = interval - (now - last)
            if delay > 0.001 { return .wait(delay) }
        }
        attempts.append(now)
        return .select
    }
}

@MainActor
final class InputLock: NSObject {
    enum State: Equatable {
        case off, locked, restoring, missing, restricted
    }

    private(set) var sources: [InputSource] = []
    private(set) var current: String?
    private(set) var target: String?
    private(set) var state: State = .off
    var showIcon: Bool {
        didSet {
            defaults.set(!showIcon, forKey: "hideIcon")
            stateChanged?()
        }
    }

    var enabled: Bool { target != nil }
    var targetName: String { defaults.string(forKey: "lastName") ?? "所选输入法" }
    var stateChanged: (() -> Void)?

    private let keyboard: Keyboard
    private let defaults: UserDefaults
    private var budget = RestoreBudget()
    private var pending: Task<Void, Never>?
    private var suspended = false
    private var unknownCount = 0

    init(keyboard: Keyboard, defaults: UserDefaults = .standard) {
        self.keyboard = keyboard
        self.defaults = defaults
        showIcon = !defaults.bool(forKey: "hideIcon")
        target = defaults.bool(forKey: "enabled") ? defaults.string(forKey: "lastID") : nil
        super.init()
    }

    func start() {
        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(self, selector: #selector(inputChanged),
            name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil, suspensionBehavior: .deliverImmediately)
        distributed.addObserver(self, selector: #selector(sourcesChanged),
            name: Notification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String),
            object: nil, suspensionBehavior: .deliverImmediately)
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            workspace.addObserver(self, selector: #selector(contextChanged), name: name, object: nil)
        }
        for name in [NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.willSleepNotification] {
            workspace.addObserver(self, selector: #selector(pause), name: name, object: nil)
        }
        for name in [NSWorkspace.sessionDidBecomeActiveNotification, NSWorkspace.didWakeNotification] {
            workspace.addObserver(self, selector: #selector(resume), name: name, object: nil)
        }
        refresh()
    }

    @objc private func pause() {
        suspended = true
        pending?.cancel()
    }

    @objc private func resume() {
        suspended = false
        budget = RestoreBudget()
        refresh()
        if enabled { schedule(after: 0.45, reload: true) }
    }

    @objc private func inputChanged() {
        if enabled { reconcile() }
    }
    @objc private func sourcesChanged() { refresh() }

    @objc private func contextChanged() {
        guard enabled, !suspended else { return }
        // Allow the new document's preferred keyboard to settle first.
        schedule(after: 0.10, reload: state == .missing)
    }

    func refresh() {
        sources = keyboard.reload()
        unknownCount = 0
        reconcile()
    }

    func unlock() {
        defaults.set(false, forKey: "enabled")
        target = nil
        reconcile()
    }

    func choose(_ source: InputSource) {
        guard sources.contains(where: { $0.id == source.id }) else { return }
        defaults.set(source.id, forKey: "lastID")
        defaults.set(source.name, forKey: "lastName")
        defaults.set(true, forKey: "enabled")
        target = source.id
        retry()
    }

    func retry() {
        budget = RestoreBudget()
        refresh()
    }

    private func update(_ newState: State) {
        if state != newState { state = newState }
        stateChanged?()
    }

    private func schedule(after delay: TimeInterval, reload: Bool = false) {
        pending?.cancel()
        pending = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard !Task.isCancelled else { return }
            if reload { self?.refresh() } else { self?.reconcile() }
        }
    }

    func reconcile() {
        pending?.cancel()
        pending = nil
        guard !suspended else { return }
        guard let target else { return update(.off) }
        guard sources.contains(where: { $0.id == target }) else { return update(.missing) }
        current = keyboard.currentID()
        guard let selected = current else {
            unknownCount += 1
            if unknownCount > 3 { return update(.restricted) }
            update(.restoring)
            return schedule(after: 0.2)
        }
        unknownCount = 0
        guard selected != target else { return update(.locked) }

        switch budget.next(at: ProcessInfo.processInfo.systemUptime) {
        case .stop:
            update(.restricted)
        case .wait(let delay):
            update(.restoring)
            schedule(after: delay)
        case .select:
            update(.restoring)
            let accepted = keyboard.select(target)
            // TIS can return success before the IME actually becomes active.
            schedule(after: accepted ? 0.08 : 0.18, reload: !accepted)
        }
    }
}
