import Carbon

/// One system-wide shortcut, without observing unrelated keyboard input.
@MainActor
final class GlobalHotKey {
    static let displayName = "⌘⇧7"

    private static let identifier = EventHotKeyID(signature: 0x48414E4B, id: 1) // HANK
    private var handler: EventHandlerRef?
    private var hotKey: EventHotKeyRef?
    private var isPressed = false
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
    }

    func register() -> OSStatus {
        if hotKey != nil { return noErr }
        var events = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        ]
        let installStatus = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var incomingID = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &incomingID)
            guard result == noErr else { return OSStatus(eventNotHandledErr) }
            let kind = GetEventKind(event)
            // The application event target dispatches these events on the main run loop.
            return MainActor.assumeIsolated {
                let shortcut = Unmanaged<GlobalHotKey>.fromOpaque(context).takeUnretainedValue()
                return shortcut.handle(kind: kind, identifier: incomingID)
            }
        }, events.count, &events, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard installStatus == noErr else { return installStatus }

        let status = RegisterEventHotKey(UInt32(kVK_ANSI_7), UInt32(cmdKey | shiftKey), Self.identifier,
                                         GetApplicationEventTarget(), 0, &hotKey)
        if status != noErr { unregister() }
        return status
    }

    func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        hotKey = nil
        handler = nil
        isPressed = false
    }

    private func handle(kind: UInt32, identifier: EventHotKeyID) -> OSStatus {
        guard identifier.signature == Self.identifier.signature, identifier.id == Self.identifier.id else {
            return OSStatus(eventNotHandledErr)
        }
        if kind == UInt32(kEventHotKeyReleased) {
            isPressed = false
        } else if !isPressed {
            isPressed = true
            action()
        }
        return noErr
    }
}
