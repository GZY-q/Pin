import AppKit
import Carbon.HIToolbox
import ServiceManagement

@main
@MainActor
final class PinApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = InputLock(keyboard: SystemKeyboard())
    private let menu = NSMenu()
    private var item: NSStatusItem?

    static func main() {
        let app = NSApplication.shared
        let delegate = PinApp()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        let fromLogin = event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
            || event?.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem) != nil
        menu.delegate = self
        model.stateChanged = { [weak self] in self?.syncIcon() }
        model.start()
        if !fromLogin && (!model.showIcon || !model.enabled) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.openMenu() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        DispatchQueue.main.async { self.openMenu() }
        return false
    }

    private func openMenu() {
        if let button = item?.button {
            button.performClick(nil)
        } else {
            // A manual launch remains a way back when the status item is hidden.
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
    }

    private func syncIcon() {
        guard model.showIcon else {
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            return
        }
        if item == nil {
            item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item?.menu = menu
        }
        guard let button = item?.button else { return }
        let symbol: String
        let label: String
        switch model.state {
        case .off:
            symbol = "lock.open"
            label = "不锁定"
        case .locked, .restoring:
            symbol = "lock.fill"
            label = "锁定「\(model.targetName)」"
        case .missing, .restricted:
            symbol = "exclamationmark.triangle"
            label = "无法锁定「\(model.targetName)」"
        }
        guard button.toolTip != "Pin · \(label)" else { return }
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        button.toolTip = "Pin · \(label)"
        button.setAccessibilityLabel("Pin，\(label)")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for source in model.sources {
            let row = menu.addItem(withTitle: source.name, action: #selector(selectSource), keyEquivalent: "")
            row.target = self
            row.representedObject = source.id
            row.state = model.target == source.id ? .on : .off
        }
        if model.state == .missing || model.state == .restricted || model.sources.isEmpty {
            let title = model.enabled ? "重试锁定「\(model.targetName)」" : "刷新输入法"
            menu.addItem(withTitle: title, action: #selector(retry), keyEquivalent: "").target = self
        }
        let off = menu.addItem(withTitle: "不锁定", action: #selector(unlock), keyEquivalent: "")
        off.target = self
        off.state = model.enabled ? .off : .on
        menu.addItem(.separator())
        let options = NSMenu(title: "设置")
        let icon = options.addItem(withTitle: "在菜单栏显示", action: #selector(toggleIcon), keyEquivalent: "")
        icon.target = self
        icon.state = model.showIcon ? .on : .off
        let status = SMAppService.mainApp.status
        let login = options.addItem(withTitle: "登录时启动", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = status == .enabled ? .on : .off
        if status == .requiresApproval {
            login.title = "登录时启动（需允许）…"
        }
        menu.addItem(withTitle: options.title, action: nil, keyEquivalent: "").submenu = options
        menu.addItem(withTitle: "退出 Pin", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
    }

    @objc private func selectSource(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let source = model.sources.first(where: { $0.id == id }) else { return }
        model.choose(source)
    }

    @objc private func retry() { model.retry() }
    @objc private func unlock() { model.unlock() }
    @objc private func toggleIcon() { model.showIcon.toggle() }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                if service.status != .requiresApproval { try service.register() }
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "无法更新登录项"
            alert.runModal()
        }
    }
}
