import XCTest
@testable import Pin

private final class Preferences: UserDefaults {
    private var values = [String: Any]()
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func set(_ value: Bool, forKey key: String) { values[key] = value }
    override func string(forKey key: String) -> String? { values[key] as? String }
    override func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
}

@MainActor
private final class TestKeyboard: Keyboard {
    let first = InputSource(id: "one", name: "U.S.")
    let second = InputSource(id: "two", name: "微信输入法")
    lazy var enabled = [first, second]
    var selected: String? = "one"
    var requests: [String] = []
    var reject = false

    func reload() -> [InputSource] { enabled }
    func currentID() -> String? { selected }
    func select(_ id: String) -> Bool {
        requests.append(id)
        if !reject { selected = id }
        return !reject
    }
}

final class PinTests: XCTestCase {
    @MainActor func testInitialStateAndLockCurrent() async {
        let keyboard = TestKeyboard()
        let lock = InputLock(keyboard: keyboard, defaults: Preferences())
        lock.refresh()
        XCTAssertTrue(lock.showIcon)
        XCTAssertFalse(lock.enabled)
        keyboard.selected = keyboard.second.id
        lock.reconcile()
        lock.setEnabled(true)
        XCTAssertEqual(lock.target, keyboard.second.id)
        XCTAssertEqual(lock.state, .locked)
        XCTAssertEqual(keyboard.requests, [])
    }

    @MainActor func testExternalChangeAndSelfNotifications() async {
        let keyboard = TestKeyboard()
        let lock = InputLock(keyboard: keyboard, defaults: Preferences())
        lock.refresh()
        lock.choose(keyboard.first)
        keyboard.selected = keyboard.second.id
        lock.reconcile()
        for _ in 0..<50 { lock.reconcile() }
        XCTAssertEqual(keyboard.requests, ["one"])
        XCTAssertEqual(lock.state, .locked)
        lock.setEnabled(false)
        keyboard.selected = keyboard.second.id
        lock.reconcile()
        XCTAssertEqual(keyboard.requests, ["one"])
        XCTAssertEqual(lock.state, .off)
    }

    @MainActor func testPersistenceAndHiddenMenu() async {
        let keyboard = TestKeyboard()
        let prefs = Preferences()
        let initial = InputLock(keyboard: keyboard, defaults: prefs)
        initial.refresh()
        initial.choose(keyboard.second)
        initial.showIcon = false
        initial.reconcile()
        keyboard.selected = "one"
        let next = InputLock(keyboard: keyboard, defaults: prefs)
        next.refresh()
        next.reconcile()
        XCTAssertEqual(next.state, .locked)
        XCTAssertEqual(keyboard.selected, "two")
        XCTAssertFalse(next.showIcon)
        next.setEnabled(false)
        let last = InputLock(keyboard: keyboard, defaults: prefs)
        last.refresh()
        XCTAssertFalse(last.enabled)
        last.setEnabled(true)
        XCTAssertEqual(last.target, "two")
    }

    @MainActor func testRemovedAndReenabled() async {
        let keyboard = TestKeyboard()
        let lock = InputLock(keyboard: keyboard, defaults: Preferences())
        lock.refresh()
        lock.choose(keyboard.first)
        keyboard.selected = "two"
        keyboard.enabled = [keyboard.second]
        lock.refresh()
        XCTAssertEqual(lock.state, .missing)
        XCTAssertTrue(keyboard.requests.isEmpty)
        keyboard.enabled.append(keyboard.first)
        lock.refresh()
        lock.reconcile()
        XCTAssertEqual(lock.state, .locked)
        XCTAssertEqual(keyboard.requests, ["one"])
    }

    @MainActor func testPendingFailureCannotUndoUnlock() async throws {
        let keyboard = TestKeyboard()
        let lock = InputLock(keyboard: keyboard, defaults: Preferences())
        lock.refresh()
        keyboard.reject = true
        lock.choose(keyboard.second)
        XCTAssertEqual(lock.state, .restoring)
        lock.setEnabled(false)
        keyboard.reject = false
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(keyboard.requests, ["two"])
        XCTAssertEqual(keyboard.selected, "one")
    }

    @MainActor func testRetryAndReadbackWithoutNotifications() async throws {
        let keyboard = TestKeyboard()
        let lock = InputLock(keyboard: keyboard, defaults: Preferences())
        lock.refresh()
        keyboard.reject = true
        lock.choose(keyboard.second)
        keyboard.reject = false
        try await Task.sleep(for: .milliseconds(550))
        XCTAssertEqual(keyboard.requests, ["two", "two"])
        XCTAssertEqual(lock.state, .locked)
    }

    @MainActor func testUnknownKeyboardDoesNotForceSelection() async {
        let keyboard = TestKeyboard()
        let lock = InputLock(keyboard: keyboard, defaults: Preferences())
        lock.refresh()
        lock.choose(keyboard.first)
        keyboard.selected = nil
        for _ in 0..<4 { lock.reconcile() }
        XCTAssertEqual(lock.state, .restricted)
        XCTAssertTrue(keyboard.requests.isEmpty)
        keyboard.selected = "one"
        lock.reconcile()
        XCTAssertEqual(lock.state, .locked)
    }

    func testBudgetStopsConflictAndRecovers() {
        var budget = RestoreBudget()
        XCTAssertEqual(budget.next(at: 0), .select)
        XCTAssertEqual(budget.next(at: 0), .wait(0.08))
        for i in 1...8 { XCTAssertEqual(budget.next(at: Double(i)), .select) }
        XCTAssertEqual(budget.next(at: 9), .stop)
        XCTAssertEqual(budget.next(at: 13), .select)
    }
}
