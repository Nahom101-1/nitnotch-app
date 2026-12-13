//
//  SmartText.swift
//  NitNotch
//
//  What a copied piece of text is, and the one-click things worth doing with it: format
//  JSON, decode Base64 / URL encoding / a JWT, read a Unix timestamp, show a colour and
//  copy it in another notation. Recognising is strict so plain sentences stay plain.
//

import AppKit

enum SmartText: Equatable {
    case json
    case jwt
    case base64(decoded: String)
    case urlEncoded(decoded: String)
    case timestamp(Date)
    case color(NSColor)
    case code
    case plain

    /// The short label on the card, or nil for plain text.
    var badge: String? {
        switch self {
        case .json: "JSON"
        case .jwt: "JWT"
        case .base64: "Base64"
        case .urlEncoded: "URL-encoded"
        case .timestamp: "Timestamp"
        case .color: "Colour"
        case .code: "Code"
        case .plain: nil
        }
    }

    /// Monospace suits anything machine-shaped.
    var isMonospaced: Bool {
        switch self {
        case .plain, .timestamp, .color: false
        default: true
        }
    }

    struct Action: Identifiable, Equatable {
        let title: String
        let result: String
        var id: String { title }
    }

    // MARK: - Recognising

    /// Recognising runs once per item, not on every redraw.
    @MainActor private static var cache: [UUID: SmartText] = [:]

    @MainActor
    static func detect(_ item: ShelfItem) -> SmartText {
        guard case .text(let string) = item.kind else { return .plain }
        if let known = cache[item.id] { return known }
        let kind = detect(string)
        if cache.count > 200 { cache.removeAll() }
        cache[item.id] = kind
        return kind
    }

    static func detect(_ raw: String) -> SmartText {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 200_000 else { return .plain }
        if let color = parseColor(text) { return .color(color) }
        if let date = parseTimestamp(text) { return .timestamp(date) }
        if isJWT(text) { return .jwt }
        if (text.hasPrefix("{") || text.hasPrefix("[")),
           (try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed])) != nil {
            return .json
        }
        if let decoded = decodeURLEncoding(text) { return .urlEncoded(decoded: decoded) }
        if let decoded = decodeBase64(text) { return .base64(decoded: decoded) }
        if looksLikeCode(text) { return .code }
        return .plain
    }

    /// The things worth doing with this text, each as the text it would copy.
    static func actions(for text: String) -> [Action] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch detect(trimmed) {
        case .json:
            var actions: [Action] = []
            if let pretty = reformatJSON(trimmed, pretty: true), pretty != trimmed {
                actions.append(Action(title: "Copy Formatted JSON", result: pretty))
            }
            if let compact = reformatJSON(trimmed, pretty: false), compact != trimmed {
                actions.append(Action(title: "Copy Minified JSON", result: compact))
            }
            return actions
        case .jwt:
            return decodeJWTPayload(trimmed).map { [Action(title: "Copy Decoded Payload", result: $0)] } ?? []
        case .base64(let decoded):
            return [Action(title: "Copy Decoded Text", result: decoded)]
        case .urlEncoded(let decoded):
            return [Action(title: "Copy Decoded Text", result: decoded)]
        case .timestamp(let date):
            let iso = ISO8601DateFormatter().string(from: date)
            let local = date.formatted(date: .abbreviated, time: .standard)
            return [Action(title: "Copy as \(local)", result: local), Action(title: "Copy as ISO 8601", result: iso)]
        case .color(let color):
            return colorNotations(color).map { Action(title: "Copy \($0.name)", result: $0.value) }
        case .code, .plain:
            let collapsed = trimmed.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
                .joined(separator: " ")
            return collapsed != trimmed && !looksLikeCode(trimmed)
                ? [Action(title: "Copy as One Line", result: collapsed)] : []
        }
    }

    // MARK: - Pieces

    static func reformatJSON(_ text: String, pretty: Bool) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed]),
              let data = try? JSONSerialization.data(withJSONObject: object,
                                                     options: pretty ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
                                                                     : [.withoutEscapingSlashes])
        else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    /// 10 digits (seconds) or 13 (milliseconds) between 2001 and 2100.
    static func parseTimestamp(_ text: String) -> Date? {
        guard text.allSatisfy(\.isNumber), text.count == 10 || text.count == 13, let value = Double(text) else { return nil }
        let seconds = text.count == 13 ? value / 1000 : value
        guard seconds > 978_307_200, seconds < 4_102_444_800 else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    static func parseColor(_ text: String) -> NSColor? {
        let lower = text.lowercased()
        if lower.hasPrefix("#") {
            let hex = String(lower.dropFirst())
            guard [3, 6, 8].contains(hex.count), hex.allSatisfy(\.isHexDigit), let value = UInt64(hex, radix: 16) else { return nil }
            switch hex.count {
            case 3:
                let r = (value >> 8) & 0xF, g = (value >> 4) & 0xF, b = value & 0xF
                return NSColor(srgbRed: CGFloat(r * 17) / 255, green: CGFloat(g * 17) / 255, blue: CGFloat(b * 17) / 255, alpha: 1)
            case 6:
                return NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                               blue: CGFloat(value & 0xFF) / 255, alpha: 1)
            default:
                return NSColor(srgbRed: CGFloat((value >> 24) & 0xFF) / 255, green: CGFloat((value >> 16) & 0xFF) / 255,
                               blue: CGFloat((value >> 8) & 0xFF) / 255, alpha: CGFloat(value & 0xFF) / 255)
            }
        }
        if lower.hasPrefix("rgb(") || lower.hasPrefix("rgba("), lower.hasSuffix(")"),
           let open = lower.firstIndex(of: "(") {
            let parts = lower[lower.index(after: open)..<lower.index(before: lower.endIndex)]
                .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 3 || parts.count == 4 else { return nil }
            let channels = parts.prefix(3).compactMap(Double.init)
            guard channels.count == 3, channels.allSatisfy({ (0...255).contains($0) }) else { return nil }
            let alpha = parts.count == 4 ? (Double(parts[3]) ?? 1) : 1
            return NSColor(srgbRed: channels[0] / 255, green: channels[1] / 255, blue: channels[2] / 255, alpha: alpha)
        }
        return nil
    }

    static func colorNotations(_ color: NSColor) -> [(name: String, value: String)] {
        let c = color.usingColorSpace(.sRGB) ?? color
        let r = Int((c.redComponent * 255).rounded()), g = Int((c.greenComponent * 255).rounded())
        let b = Int((c.blueComponent * 255).rounded())
        let f = { (v: CGFloat) in String(format: "%.3f", v) }
        return [
            ("Hex", String(format: "#%02X%02X%02X", r, g, b)),
            ("RGB", "rgb(\(r), \(g), \(b))"),
            ("SwiftUI", "Color(red: \(f(c.redComponent)), green: \(f(c.greenComponent)), blue: \(f(c.blueComponent)))"),
        ]
    }

    static func isJWT(_ text: String) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, text.hasPrefix("eyJ"), !text.contains(where: \.isWhitespace) else { return false }
        return decodeJWTPayload(text) != nil
    }

    static func decodeJWTPayload(_ text: String) -> String? {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, let data = base64URLData(String(parts[1])) else { return nil }
        return reformatJSON(String(decoding: data, as: UTF8.self), pretty: true)
    }

    /// Base64 that decodes to readable text. Requires length and mixed characters so
    /// ordinary words ("hello", "TODO") aren't mistaken for it.
    static func decodeBase64(_ text: String) -> String? {
        guard text.count >= 12, text.count % 4 == 0, !text.contains(where: \.isWhitespace),
              text.contains(where: \.isUppercase), text.contains(where: \.isLowercase),
              text.allSatisfy({ $0.isLetter || $0.isNumber || "+/=".contains($0) }),
              let data = Data(base64Encoded: text),
              let decoded = String(data: data, encoding: .utf8),
              decoded.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) || "\n\r\t".unicodeScalars.contains($0) })
        else { return nil }
        return decoded
    }

    static func base64URLData(_ text: String) -> Data? {
        var base64 = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64 += "=" }
        return Data(base64Encoded: base64)
    }

    static func decodeURLEncoding(_ text: String) -> String? {
        guard text.range(of: "%[0-9A-Fa-f]{2}", options: .regularExpression) != nil,
              let decoded = text.replacingOccurrences(of: "+", with: " ").removingPercentEncoding,
              decoded != text else { return nil }
        return decoded
    }

    /// Several lines that end or open like code, or one line full of code punctuation.
    static func looksLikeCode(_ text: String) -> Bool {
        let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let codeish = lines.filter { line in
            let t = line.trimmingCharacters(in: .whitespaces)
            return t.hasSuffix("{") || t.hasSuffix("}") || t.hasSuffix(";") || t.hasSuffix(")") || t.hasPrefix("//")
                || t.hasPrefix("#include") || t.hasPrefix("import ") || t.hasPrefix("func ") || t.hasPrefix("def ")
                || t.hasPrefix("const ") || t.hasPrefix("let ") || t.hasPrefix("return ") || t.contains(" => ")
                || t.hasPrefix("$ ") || t.hasPrefix("sudo ") || t.hasPrefix("git ") || t.hasPrefix("npm ")
        }
        return lines.count >= 2 ? Double(codeish.count) / Double(lines.count) >= 0.4 : !codeish.isEmpty
    }
}
