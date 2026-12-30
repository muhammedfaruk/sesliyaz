import AppKit
import ApplicationServices

/// Erişilebilirlik API'siyle okunan, odaktaki yazı alanı.
struct FocusedField {
    let element: AXUIElement
    /// Sol üst köşe kökenli ekran koordinatları.
    let frame: CGRect

    /// Odakta parola olmayan bir yazı alanı yoksa nil.
    static func current() -> FocusedField? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.3)
        guard let focused = copy(system, kAXFocusedUIElementAttribute),
              CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement
        let textRoles = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole]
        guard let role = copy(element, kAXRoleAttribute) as? String, textRoles.contains(role),
              copy(element, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole else { return nil }

        var origin = CGPoint.zero, size = CGSize.zero
        guard let p = copy(element, kAXPositionAttribute), let s = copy(element, kAXSizeAttribute),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID(),
              AXValueGetValue(p as! AXValue, .cgPoint, &origin),
              AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return FocusedField(element: element, frame: CGRect(origin: origin, size: size))
    }

    /// İmleçten önceki karakter; okunamıyorsa nil.
    var characterBeforeCaret: Character? {
        guard let value = Self.copy(element, kAXSelectedTextRangeAttribute),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range), range.location > 0,
              let text = Self.copy(element, kAXValueAttribute) as? String else { return nil }
        let string = text as NSString
        guard range.location <= string.length else { return nil }
        return string.substring(with: string.rangeOfComposedCharacterSequence(at: range.location - 1)).first
    }

    private static func copy(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }
}
