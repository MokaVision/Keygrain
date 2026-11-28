import AppKit
import CoreGraphics

@MainActor
final class KeyboardMonitor {
    private var localMonitor: Any?
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private let onStroke: (KeyStroke) -> Void
    private let onTapStopped: () -> Void

    var isSystemWide: Bool { tap != nil }

    init(onStroke: @escaping (KeyStroke) -> Void, onTapStopped: @escaping () -> Void) {
        self.onStroke = onStroke
        self.onTapStopped = onTapStopped
    }

    func refresh(enabled: Bool) {
        guard enabled else {
            stopTap()
            stopLocalMonitor()
            return
        }

        if CGPreflightListenEventAccess() {
            if tap == nil { startTap() }
        } else {
            stopTap()
        }

        if isSystemWide {
            stopLocalMonitor()
        } else {
            startLocalMonitor()
        }
    }

    private func startTap() {
        let mask: CGEventMask = [CGEventType.keyDown, .keyUp, .flagsChanged].reduce(0) { mask, type in
            mask | (1 << type.rawValue)
        }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .tailAppendEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: { _, type, event, context in
                if let context {
                    // The event source is installed on the main run loop.
                    MainActor.assumeIsolated {
                        Unmanaged<KeyboardMonitor>.fromOpaque(context).takeUnretainedValue()
                            .handle(type: type, event: event)
                    }
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ), let source = CFMachPortCreateRunLoopSource(nil, port, 0) else { return }

        tap = port
        tapSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    private func stopTap() {
        if let tap { CFMachPortInvalidate(tap) }
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        tapSource = nil
        tap = nil
    }

    private func stopLocalMonitor() {
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        localMonitor = nil
    }

    private func startLocalMonitor() {
        guard localMonitor == nil else { return }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            if let event = event.cgEvent {
                self?.handle(type: event.type, event: event)
            }
            return event
        }
    }

    private func handle(type: CGEventType, event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        case .tapDisabledByUserInput:
            stopTap()
            startLocalMonitor()
            onTapStopped()
        case .keyDown, .keyUp, .flagsChanged:
            if let stroke = Self.stroke(type: type, event: event) { onStroke(stroke) }
        default:
            break
        }
    }

    static func stroke(type: CGEventType, event: CGEvent) -> KeyStroke? {
        let key = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        let release: Bool
        switch type {
        case .keyDown:
            guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return nil }
            release = false
        case .keyUp:
            release = true
        case .flagsChanged:
            guard let mask = modifierMasks[key] else { return nil }
            release = event.flags.rawValue & mask == 0
        default:
            return nil
        }

        return KeyStroke(position: positions[key] ?? 0, isRelease: release, keyCode: key)
    }

    // Side-specific masks let left and right modifiers sound independently.
    private static let modifierMasks: [UInt16: UInt64] = [
        54: 0x0010, 55: 0x0008, 56: 0x0002, 57: CGEventFlags.maskAlphaShift.rawValue,
        58: 0x0020, 59: 0x0001, 60: 0x0004, 61: 0x0040, 62: 0x2000,
        63: CGEventFlags.maskSecondaryFn.rawValue
    ]

    // Physical positions on an ANSI keyboard. Layouts and typed characters are irrelevant to playback.
    private static let positions: [UInt16: Float] = {
        let rows: [[UInt16]] = [
            [50, 18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24, 51],
            [48, 12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30, 42],
            [57, 0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39, 36],
            [56, 6, 7, 8, 9, 11, 45, 46, 43, 47, 44, 60],
            [63, 59, 58, 55, 49, 54, 61, 62, 123, 125, 124],
            [53, 122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111],
        ]
        var positions: [UInt16: Float] = [:]
        for row in rows {
            for (index, key) in row.enumerated() {
                positions[key] = 2 * Float(index) / Float(row.count - 1) - 1
            }
        }
        positions[49] = 0
        return positions
    }()
}
