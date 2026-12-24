import Foundation

public enum CorrectionEditor: Sendable {
    case native, web

    public enum Replacement: Sendable {
        case selectedText, unicode, unicodeWithWordSelection
    }

    /// Some composers allow selecting and editing text but lack an AXSelectedText setter.
    /// A selectable range alone is also common in read-only documents.
    public func replacement(canSetSelectedText: Bool, canSetValue: Bool, canSetRange: Bool,
                            bundleID: String? = nil, role: String? = nil) -> Replacement? {
        if canSetSelectedText { return self == .web ? .unicode : .selectedText }
        guard canSetValue && canSetRange else { return nil }
        // Discord's native composer acknowledges AX range writes without moving the caret.
        if self == .native, bundleID == "com.hnc.Discord", role == "AXTextArea" {
            return .unicodeWithWordSelection
        }
        return .unicode
    }

    /// A nested web editor can have many intermediate groups. Stop at the window,
    /// and fail closed if the accessibility hierarchy is incomplete or cyclic.
    public static func identify<Node: Hashable>(
        from field: Node, parent: (Node) -> Node?, role: (Node) -> String?
    ) -> Self? {
        var seen: Set<Node> = [field]
        var node = field
        while let next = parent(node), seen.insert(next).inserted, let kind = role(next) {
            switch kind {
            case "AXWebArea": return .web
            case "AXWindow", "AXApplication": return .native
            default: node = next
            }
        }
        return nil
    }
}

public enum CorrectionText {
    /// AX ranges count UTF-16 units. Don't rewrite a partial word at the start of a bounded read.
    public static func word(before prefix: String, offset: Int) -> NSRange? {
        var word = prefix[...]
        while let c = word.last, c.isWhitespace && !c.isNewline { word = word.dropLast() }
        let start = word.lastIndex(where: \.isWhitespace).map { word.index(after: $0) } ?? word.startIndex
        guard start != word.endIndex, start != prefix.startIndex || offset == 0 else { return nil }
        let range = NSRange(start..<word.endIndex, in: prefix)
        return NSRange(location: offset + range.location, length: range.length)
    }
}

/// Positions match physical key + Shift state. Ignore missing or ambiguous keys.
public struct LayoutPair: Sendable {
    public let current: String
    private let other: String
    private let forward: [Character: Character]
    private let reverse: [Character: Character]

    public init(current: String, other: String, first: [Character?], second: [Character?]) {
        self.current = current
        self.other = other
        var a = [Character: Character]()
        var b = [Character: Character]()
        for (left, right) in zip(first, second) {
            guard let left, let right, a[left] == nil, b[right] == nil else { continue }
            a[left] = right
            b[right] = left
        }
        forward = a
        reverse = b
    }

    /// Prefer the script of the actual text if the user already changed the active source.
    public func convert(_ text: String) -> (text: String, target: String)? {
        var balance = 0
        for c in text where c.isLetter {
            if forward[c] != nil { balance += 1 }
            if reverse[c] != nil { balance -= 1 }
        }
        let map = balance >= 0 ? forward : reverse
        let result = String(text.map { map[$0] ?? $0 })
        guard result != text, text.contains(where: \.isLetter) || result.contains(where: \.isLetter) else {
            return nil
        }
        return (result, balance >= 0 ? other : current)
    }
}
