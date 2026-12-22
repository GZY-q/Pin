import Carbon.HIToolbox
import Foundation

struct InputSource: Equatable, Identifiable {
    let id: String
    let name: String
}

@MainActor
protocol Keyboard {
    func reload() -> [InputSource]
    func currentID() -> String?
    func select(_ id: String) -> Bool
}

@MainActor
final class SystemKeyboard: Keyboard {
    private var handles: [String: TISInputSource] = [:]

    private func property<T>(_ source: TISInputSource, _ key: CFString) -> T? {
        guard let value = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFTypeRef>.fromOpaque(value).takeUnretainedValue() as? T
    }

    func reload() -> [InputSource] {
        let filter: [String: Any] = [
            kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource!,
            kTISPropertyInputSourceIsSelectCapable as String: true,
            kTISPropertyInputSourceIsEnabled as String: true
        ]
        let sources = TISCreateInputSourceList(filter as CFDictionary, false)?
            .takeRetainedValue() as? [TISInputSource] ?? []
        handles.removeAll(keepingCapacity: true)
        return sources.compactMap { source in
            guard let id: String = property(source, kTISPropertyInputSourceID),
                  handles[id] == nil else { return nil }
            handles[id] = source
            let name: String = property(source, kTISPropertyLocalizedName) ?? id
            return InputSource(id: id, name: name)
        }
    }

    func currentID() -> String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return property(source, kTISPropertyInputSourceID)
    }

    func select(_ id: String) -> Bool {
        guard let handle = handles[id] else { return false }
        return TISSelectInputSource(handle) == noErr
    }
}
