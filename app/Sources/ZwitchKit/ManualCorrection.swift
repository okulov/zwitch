import ApplicationServices
import Carbon.HIToolbox
import Foundation
import ZwitchCore

/// AX calls are synchronous IPC. Keep them off both the input tap and the main thread.
public actor ManualCorrection {
    public init() {}

    /// Only the target layout leaves this operation. No input history or pasteboard.
    public func apply(pair: LayoutPair, pid: pid_t, bundleID: String? = nil, triggeredAt: UInt64) async -> String? {
        let system = AXUIElementCreateSystemWide()
        guard AXUIElementSetMessagingTimeout(system, 0.15) == .success,
              !Permissions.isSecureInputActive, !Task.isCancelled,
              let field = await resolveField(system, pid: pid),
              AXUIElementSetMessagingTimeout(field, 0.15) == .success,
              !Permissions.isSecureInputActive,
              let method = replacementMethod(field, bundleID: bundleID, triggeredAt: triggeredAt),
              let original = selection(field),
              original.location >= 0, original.location <= Int.max - 16_384,
              original.length >= 0, original.length <= 16_384 else { return nil }

        func stillFocused() -> Bool {
            guard !Task.isCancelled, !Permissions.isSecureInputActive,
                  let focused = focusedField(system, pid: pid), CFEqual(field, focused),
                  DispatchTime.now().uptimeNanoseconds &- triggeredAt < 500_000_000 else { return false }
            return true
        }

        let useWordShortcut = method == .unicodeWithWordSelection && original.length == 0
        let range: NSRange
        let text: String
        if original.length > 0 {
            guard let selected = attribute(field, kAXSelectedTextAttribute) as? String,
                  selected.utf16.count == original.length else { return nil }
            range = original
            text = selected
        } else {
            let count = min(original.location, 256)
            let offset = original.location - count
            guard count > 0, let prefix = substring(field, NSRange(location: offset, length: count)),
                  prefix.utf16.count == count,
                  let word = CorrectionText.word(before: prefix, offset: offset) else { return nil }
            // Keyboard selection is anchored at the caret, including any trailing spaces.
            range = useWordShortcut ? NSRange(location: word.location, length: original.location - word.location) : word
            text = (prefix as NSString).substring(with: NSRange(location: range.location - offset, length: range.length))
        }

        guard let edit = pair.convert(text), edit.text.utf16.count == range.length,
              stillFocused(), selection(field) == original, noNewInput(since: triggeredAt) else { return nil }
        if original != range {
            // Re-read before selecting so a changed field cannot lose an unrelated word.
            guard substring(field, range) == text else { return nil }
            if useWordShortcut {
                guard stillFocused(), noNewInput(since: triggeredAt), selection(field) == original,
                      postArrow(kVK_LeftArrow, flags: [.maskAlternate, .maskShift], pid: pid) else { return nil }
            } else if !setSelection(field, range) { return nil }
        }
        // Chromium publishes range changes asynchronously. Never type over an unverified selection.
        let selected = await waitFor {
            selection(field) == range && attribute(field, kAXSelectedTextAttribute) as? String == text
        }
        guard selected, stillFocused(), noNewInput(since: triggeredAt) else {
            if original != range, stillFocused(), noNewInput(since: triggeredAt), let current = selection(field) {
                // A platform word boundary may disagree with ours. Collapse only our own
                // backwards selection and never type over a partial match.
                if useWordShortcut, current.length > 0, NSMaxRange(current) == original.location {
                    _ = postArrow(kVK_RightArrow, flags: [], pid: pid)
                } else if current == range {
                    setSelection(field, original)
                }
            }
            return nil
        }
        let sent: Bool
        switch method {
        case .unicode, .unicodeWithWordSelection:
            // Chromium can acknowledge AX writes without editing. Other composers lack
            // the setter altogether. Only send to this process after verifying selection.
            sent = replaceSelectionWithUnicode(edit.text, pid: pid)
        case .selectedText:
            sent = AXUIElementSetAttributeValue(field, kAXSelectedTextAttribute as CFString,
                                                edit.text as CFString) == .success
        }
        let replaced = await waitFor { substring(field, range) == edit.text }
        guard sent, replaced, stillFocused(), let after = selection(field),
              after == range || after == NSRange(location: NSMaxRange(range), length: 0) else {
            if original != range, stillFocused(), selection(field) == range { setSelection(field, original) }
            return nil
        }
        setSelection(field, original)
        return edit.target
    }

    private func noNewInput(since time: UInt64) -> Bool {
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds &- time) / 1e9
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) > elapsed
            && CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown) > elapsed
            && CGEventSource.flagsState(.combinedSessionState)
                .isDisjoint(with: [.maskCommand, .maskControl, .maskAlternate, .maskShift, .maskSecondaryFn])
    }

    /// Chromium can defer exposing its web tree until a client asks for the application's role.
    /// Only retry on an explicit gesture and recheck focus before changing anything.
    private func resolveField(_ system: AXUIElement, pid: pid_t) async -> AXUIElement? {
        if let field = focusedField(system, pid: pid) { return field }
        let app = AXUIElementCreateApplication(pid)
        _ = attribute(app, kAXRoleAttribute)
        guard await waitFor({ attribute(app, kAXFocusedUIElementAttribute) != nil }) else { return nil }
        return focusedField(system, pid: pid)
    }

    private func waitFor(_ condition: () -> Bool) async -> Bool {
        for attempt in 0...8 {
            if Task.isCancelled || Permissions.isSecureInputActive { return false }
            if condition() { return true }
            if attempt < 8 { try? await Task.sleep(for: .milliseconds(10)) }
        }
        return false
    }

    private func editorKind(_ field: AXUIElement, triggeredAt: UInt64) -> CorrectionEditor? {
        CorrectionEditor.identify(from: field, parent: { node in
            guard !Task.isCancelled, DispatchTime.now().uptimeNanoseconds &- triggeredAt < 500_000_000,
                  let parent = attribute(node, kAXParentAttribute),
                  CFGetTypeID(parent) == AXUIElementGetTypeID() else { return nil }
            return (parent as! AXUIElement)
        }, role: { attribute($0, kAXRoleAttribute) as? String })
    }

    private func postArrow(_ key: Int, flags: CGEventFlags, pid: pid_t) -> Bool {
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(key), keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(key), keyDown: false) else { return false }
        for event in [down, up] {
            event.flags = flags
            event.postToPid(pid)
        }
        return true
    }

    private func replaceSelectionWithUnicode(_ text: String, pid: pid_t) -> Bool {
        let units = Array(text.utf16)
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false) else { return false }
        for event in [down, up] {
            event.flags = []
            event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            event.postToPid(pid)
        }
        return true
    }

    private func focusedField(_ system: AXUIElement, pid: pid_t) -> AXUIElement? {
        let element: AXUIElement
        if let value = attribute(system, kAXFocusedUIElementAttribute) {
            guard CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
            element = value as! AXUIElement
        } else {
            // Some Chromium hosts expose the editor only on their application object.
            // Never override an existing system focus, even if it belongs to another process.
            let app = AXUIElementCreateApplication(pid)
            guard attribute(app, kAXFrontmostAttribute) as? Bool == true,
                  let value = attribute(app, kAXFocusedUIElementAttribute),
                  CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
            element = value as! AXUIElement
            guard attribute(element, kAXFocusedAttribute) as? Bool == true else { return nil }
        }
        var owner: pid_t = 0
        guard AXUIElementGetPid(element, &owner) == .success, owner == pid else { return nil }
        return element
    }

    private func replacementMethod(_ field: AXUIElement, bundleID: String?,
                                   triggeredAt: UInt64) -> CorrectionEditor.Replacement? {
        guard let role = attribute(field, kAXRoleAttribute) as? String,
              [kAXTextAreaRole, kAXTextFieldRole, kAXComboBoxRole].contains(role),
              attribute(field, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole,
              attribute(field, "AXProtectedContent") as? Bool != true,
              attribute(field, kAXEnabledAttribute) as? Bool != false,
              let editor = editorKind(field, triggeredAt: triggeredAt) else { return nil }

        func canSet(_ key: String) -> Bool {
            var writable = DarwinBoolean(false)
            return AXUIElementIsAttributeSettable(field, key as CFString, &writable) == .success
                && writable.boolValue
        }
        let direct = canSet(kAXSelectedTextAttribute)
        // AXValue is only a capability check. Never overwrite an entire draft.
        return editor.replacement(canSetSelectedText: direct,
                                  canSetValue: !direct && canSet(kAXValueAttribute),
                                  canSetRange: !direct && canSet(kAXSelectedTextRangeAttribute),
                                  bundleID: bundleID, role: role)
    }

    private func attribute(_ field: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(field, key as CFString, &value) == .success else { return nil }
        return value
    }

    private func selection(_ field: AXUIElement) -> NSRange? {
        guard let value = attribute(field, kAXSelectedTextRangeAttribute),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range) else { return nil }
        return NSRange(location: range.location, length: range.length)
    }

    private func axRange(_ range: NSRange) -> AXValue? {
        var r = CFRange(location: range.location, length: range.length)
        return AXValueCreate(.cfRange, &r)
    }

    @discardableResult
    private func setSelection(_ field: AXUIElement, _ range: NSRange) -> Bool {
        guard let value = axRange(range) else { return false }
        return AXUIElementSetAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, value) == .success
    }

    private func substring(_ field: AXUIElement, _ range: NSRange) -> String? {
        guard let parameter = axRange(range) else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(field, kAXStringForRangeParameterizedAttribute as CFString,
                                                          parameter, &value) == .success else { return nil }
        return value as? String
    }
}
