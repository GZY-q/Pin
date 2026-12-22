import SwiftUI
import ServiceManagement

@MainActor
final class LoginItem: ObservableObject {
    @Published private(set) var status = SMAppService.mainApp.status
    @Published private(set) var error: String?
    var registered: Bool { status == .enabled || status == .requiresApproval }

    func refresh() { status = SMAppService.mainApp.status }

    func set(_ enabled: Bool) {
        error = nil
        defer { refresh() }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            self.error = "登录项更新失败，请在系统设置中检查。"
        }
    }
}

struct ControlView: View {
    @ObservedObject var model: InputLock
    @ObservedObject var login: LoginItem
    var close: () -> Void
    var quit: () -> Void
    @Environment(\.colorScheme) private var scheme

    private var accent: Color {
        scheme == .dark ? .white : .black
    }

    private var card: Color {
        scheme == .dark ? Color.white.opacity(0.065) : .white
    }

    private var status: String {
        switch model.state {
        case .off: return "自由切换"
        case .locked: return "已锁定"
        case .restoring: return "正在切回"
        case .missing: return "输入法不可用"
        case .restricted: return "暂时无法切回"
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                if let mark = NSImage(named: "Mark") {
                    Image(nsImage: mark).resizable().frame(width: 38, height: 38)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: "lock.square.fill").font(.system(size: 34)).foregroundStyle(accent)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Pin").font(.system(size: 19, weight: .bold, design: .rounded))
                    Text(status).font(.system(size: 12, weight: .medium))
                        .foregroundStyle(model.state == .locked ? accent : .secondary)
                }
                Spacer()
                Toggle("锁定输入法", isOn: Binding(get: { model.enabled }, set: model.setEnabled))
                    .font(.system(size: 13, weight: .medium))
                    .accessibilityLabel("锁定输入法")
                    .disabled(model.sources.isEmpty && !model.enabled)
                    .help(model.enabled ? "解除锁定" : "锁定上次选择的输入法")
            }
            .padding(.horizontal, 4).padding(.top, 4)

            VStack(spacing: 6) {
                if model.sources.isEmpty {
                    message("没有可用的输入法", action: "刷新", perform: model.retry)
                } else if model.state == .missing {
                    message("找不到「\(model.targetName)」", action: "刷新", perform: model.retry)
                } else if model.state == .restricted {
                    message("无法切回「\(model.targetName)」", action: "重试", perform: model.retry)
                }
                if model.sources.count > 5 {
                    ScrollView { sourceList }.frame(height: 220)
                } else if !model.sources.isEmpty {
                    sourceList
                }
            }.padding(5).background(card, in: RoundedRectangle(cornerRadius: 14))

            VStack(spacing: 0) {
                option("在菜单栏显示", icon: "menubar.rectangle", isOn: $model.showIcon)
                Divider().padding(.leading, 41)
                option("登录时启动", icon: "arrow.up.forward.app", isOn: Binding(get: { login.registered }, set: login.set))
                if login.status == .requiresApproval || login.error != nil {
                    message(login.error ?? "需要允许 Pin 在登录时启动", action: "系统设置") {
                        SMAppService.openSystemSettingsLoginItems()
                    }.padding(.bottom, 6)
                }
            }
            .background(card, in: RoundedRectangle(cornerRadius: 14))

            HStack {
                Button(action: quit) { Label("退出 Pin", systemImage: "power") }
                    .keyboardShortcut("q", modifiers: .command)
                Spacer()
                Button("完成", action: close).keyboardShortcut(.cancelAction)
                    .fontWeight(.medium).foregroundStyle(accent)
            }
            .font(.system(size: 12)).buttonStyle(.plain).foregroundStyle(.secondary)
            .padding(.horizontal, 6)
        }
        .toggleStyle(.switch).tint(accent)
        .padding(16).frame(width: 328)
        .background(Color(white: scheme == .dark ? 0.12 : 0.95))
        .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 21, style: .continuous).strokeBorder(.primary.opacity(0.09)))
        .fixedSize()
    }

    private var sourceList: some View {
        VStack(spacing: 0) {
            ForEach(model.sources) { source in
                let selected = model.target == source.id
                Button {
                    model.choose(source)
                } label: {
                    HStack(spacing: 11) {
                        Image(systemName: selected ? "lock.fill" : "keyboard")
                            .font(.system(size: 15)).frame(width: 23)
                        Text(source.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                        Spacer(minLength: 2)
                        if selected {
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 17))
                                .accessibilityLabel("已选择")
                        } else if model.current == source.id {
                            Text("当前").font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 11).frame(height: 44)
                    .foregroundStyle(selected ? (scheme == .dark ? Color.black : .white) : .primary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SourceStyle(selected: selected, accent: accent))
                .help("锁定「\(source.name)」")
            }
        }
    }

    private func option(_ title: String, icon: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon).frame(width: 19).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(title)
            Spacer()
            Toggle(title, isOn: isOn).labelsHidden().controlSize(.small)
        }.frame(height: 39).padding(.horizontal, 14)
    }

    private func message(_ text: String, action: String, perform: @escaping () -> Void) -> some View {
        HStack {
            Text(text).lineLimit(2)
            Spacer()
            Button(action, action: perform).buttonStyle(.link)
        }.font(.system(size: 12)).padding(8)
    }
}

private struct SourceStyle: ButtonStyle {
    let selected: Bool
    let accent: Color
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: 10)
                .fill(selected ? accent : Color.primary.opacity(hovering ? 0.055 : 0)))
            .opacity(configuration.isPressed ? 0.65 : 1)
            .onHover { hovering = $0 }
    }
}
