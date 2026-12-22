import Carbon
import SwiftUI

private final class SettingsPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }

    override func orderOut(_ sender: Any?) {
        super.orderOut(sender)
        // Drop the SwiftUI hierarchy and its observers while running in the background.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isVisible else { return }
            self.contentView = nil
        }
    }
}

@main
@MainActor
final class PinApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model = InputLock(keyboard: SystemKeyboard())
    private var item: NSStatusItem?
    private var panel: SettingsPanel?
    private var lastSymbol: String?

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
        model.stateChanged = { [weak self] in self?.syncIcon() }
        model.start()
        if !fromLogin {
            // The menu extra receives its actual position after launch.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self, self.panel == nil else { return }
                self.showPanel()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    private func syncIcon() {
        guard model.showIcon else {
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            lastSymbol = nil
            return
        }
        if item == nil {
            item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item?.button?.target = self
            item?.button?.action = #selector(togglePanel)
        }
        guard let button = item?.button else { return }
        let symbol: String
        let description: String
        switch model.state {
        case .off:
            symbol = "lock.open"
            description = "自由切换"
        case .locked, .restoring:
            symbol = "lock.fill"
            description = "锁定「\(model.targetName)」"
        case .missing, .restricted:
            symbol = "exclamationmark.lock"
            description = "无法锁定「\(model.targetName)」"
        }
        if lastSymbol != symbol {
            let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
                ?? NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
            icon?.isTemplate = true
            button.image = icon
            lastSymbol = symbol
        }
        if button.toolTip != "Pin · \(description)" {
            button.toolTip = "Pin · \(description)"
            button.setAccessibilityLabel("Pin，\(description)")
        }
    }

    @objc private func togglePanel() {
        if let panel, panel.isVisible {
            panel.orderOut(nil)
        } else {
            showPanel()
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        (notification.object as? NSPanel)?.orderOut(nil)
    }

    private func showPanel() {
        model.refresh()
        let window = panel ?? SettingsPanel(contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.hidesOnDeactivate = false
        window.isFloatingPanel = true
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.title = "Pin"
        let controls = ControlView(model: model, login: LoginItem(),
            close: { [weak window] in window?.orderOut(nil) }, quit: { NSApp.terminate(nil) })
        let view = NSHostingView(rootView: controls.background {
            GeometryReader { [weak window] proxy in
                Color.clear.onChange(of: proxy.size) { [weak window] size in
                    guard let window, window.isVisible else { return }
                    let frame = window.frame
                    window.setFrame(NSRect(x: frame.minX, y: frame.maxY - size.height,
                                           width: size.width, height: size.height), display: true)
                    window.invalidateShadow()
                }
            }
        })
        let size = view.fittingSize
        window.contentView = view
        window.setContentSize(size)
        if let button = item?.button, let bar = button.window, let screen = bar.screen,
           bar.frame.intersects(screen.frame), bar.frame.maxY >= screen.frame.maxY - 48 {
            let anchor = bar.convertToScreen(button.convert(button.bounds, to: nil))
            let bounds = screen.visibleFrame.insetBy(dx: 8, dy: 6)
            let x = min(max(bounds.minX, anchor.midX - size.width / 2), bounds.maxX - size.width)
            let y = min(bounds.maxY, max(bounds.minY + size.height, anchor.minY - 6))
            window.setFrameTopLeftPoint(NSPoint(x: x, y: y))
        } else {
            window.center()
        }
        panel = window
        window.makeKeyAndOrderFront(nil)
    }
}
