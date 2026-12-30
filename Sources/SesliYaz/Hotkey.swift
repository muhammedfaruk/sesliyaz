import AppKit

enum HotkeyChoice: String, CaseIterable {
    case rightCommand, rightOption

    var title: String { self == .rightCommand ? "Sağ ⌘" : "Sağ ⌥" }
    var keyCode: UInt16 { self == .rightCommand ? 54 : 61 }
    /// Sağdaki tuşa özgü bit (IOLLEvent.h, NX_DEVICER*KEYMASK).
    var deviceMask: UInt { self == .rightCommand ? 0x10 : 0x40 }
}

/// Kısa dokunuş aç/kapat, basılı tutma bas-konuş olarak çalışır.
/// Tuş bir kısayolun parçasıysa (ör. sağ ⌘ + C) hiçbir şey yapmaz.
@MainActor
final class Hotkey {
    var choice: HotkeyChoice
    var onTap: () -> Void = {}
    var onHoldStart: () -> Void = {}
    var onHoldEnd: () -> Void = {}

    private var isDown = false
    private var holding = false
    private var pending: DispatchWorkItem?
    private var monitors: [Any] = []

    init(choice: HotkeyChoice) { self.choice = choice }

    /// Erişilebilirlik izni verildikten sonra çağrılmalı.
    func start() {
        guard monitors.isEmpty else { return }
        let others: NSEvent.EventTypeMask = [.keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel]
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                MainActor.assumeIsolated { self?.flagsChanged(event) }
            },
            NSEvent.addGlobalMonitorForEvents(matching: others) { [weak self] _ in
                MainActor.assumeIsolated { self?.cancelPending() }
            },
        ].compactMap { $0 }
    }

    private func cancelPending() {
        pending?.cancel()
        pending = nil
    }

    private func flagsChanged(_ event: NSEvent) {
        guard event.keyCode == choice.keyCode else { return cancelPending() }
        let down = event.modifierFlags.rawValue & choice.deviceMask != 0
        guard down != isDown else { return }
        isDown = down

        if down {
            let expected: NSEvent.ModifierFlags = choice == .rightCommand ? .command : .option
            let held = event.modifierFlags.intersection([.command, .option, .control, .shift])
            guard held == expected else { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.pending = nil
                self.holding = true
                self.onHoldStart()
            }
            pending = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
        } else if holding {
            holding = false
            onHoldEnd()
        } else if pending != nil {
            cancelPending()
            onTap()
        }
    }
}
