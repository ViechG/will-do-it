import AppKit
import Carbon

/// Global ⌥X via Carbon `RegisterEventHotKey`. This does not use Accessibility.
private func hotKeyCallback(
    _ nextHandler: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let userData else { return noErr }
    let center = Unmanaged<HotkeyCenter>.fromOpaque(userData).takeUnretainedValue()
    DispatchQueue.main.async {
        center.fire()
    }
    return noErr
}

final class HotkeyCenter {
    var onFire: (@MainActor () -> Void)?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    func register() {
        guard hotKey == nil else { return }
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let installed = InstallEventHandler(
            GetApplicationEventTarget(),
            hotKeyCallback,
            numericCast(1),
            &spec,
            Unmanaged.passUnretained(self).toOpaque(),
            &handler
        )
        guard installed == noErr else { return }

        let hotKeyID = EventHotKeyID(signature: OSType(0x5744_4954), id: 1)
        // `optionKey` is Carbon's Option modifier (1 << optionKeyBit).
        let registered = RegisterEventHotKey(
            UInt32(kVK_ANSI_X),
            UInt32(optionKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKey
        )
        if registered != noErr {
            unregister()
        }
    }

    func unregister() {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
        if let handler {
            RemoveEventHandler(handler)
            self.handler = nil
        }
    }

    fileprivate func fire() {
        Task { @MainActor in
            self.onFire?()
        }
    }
}
