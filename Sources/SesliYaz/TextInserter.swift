import AppKit
import Carbon.HIToolbox

/// Metni odaktaki alana yapıştırır, ardından panonun eski içeriğini geri koyar.
@MainActor
enum TextInserter {
    private static var saved: [NSPasteboardItem]?
    private static var restore: DispatchWorkItem?

    static func insert(_ text: String) {
        let board = NSPasteboard.general
        restore?.cancel()
        if saved == nil { saved = copyItems(of: board) }

        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        // Pano geçmişi uygulamalarının bunu kaydetmemesi için.
        item.setString("", forType: .init("org.nspasteboard.TransientType"))
        board.clearContents()
        board.writeObjects([item])
        let ours = board.changeCount

        pressPaste()

        let work = DispatchWorkItem {
            if board.changeCount == ours, let items = saved {
                board.clearContents()
                if !items.isEmpty { board.writeObjects(items) }
            }
            saved = nil
        }
        restore = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    private static func copyItems(of board: NSPasteboard) -> [NSPasteboardItem] {
        (board.pasteboardItems ?? []).map { old in
            let copy = NSPasteboardItem()
            for type in old.types {
                if let data = old.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }

    private static func pressPaste() {
        let source = CGEventSource(stateID: .privateState)
        let key = keyCode(for: "v") ?? CGKeyCode(kVK_ANSI_V)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }

    /// "v" tuşunun yeri klavye düzenine göre değişir (ör. Türkçe F).
    private static func keyCode(for character: String) -> CGKeyCode? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        return data.withUnsafeBytes { bytes in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            for code in CGKeyCode(0)..<50 {
                var dead: UInt32 = 0, length = 0
                var chars = [UniChar](repeating: 0, count: 4)
                // Komut tuşu basılıyken geçerli olan düzene bak.
                UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), UInt32(cmdKey >> 8),
                               UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask),
                               &dead, chars.count, &length, &chars)
                if String(utf16CodeUnits: chars, count: length) == character { return code }
            }
            return nil
        }
    }
}
