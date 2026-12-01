import Foundation

/// Minimal TOML parser, enough for `~/.codex/config.toml`.
/// Produces a `JSONObject` so the rest of the app treats every format the same way.
public enum MiniTOML {
    public struct ParseError: Error, CustomStringConvertible, Sendable {
        public let line: Int
        public let message: String
        public var description: String { "Invalid TOML (line \(line)): \(message)" }
    }

    public static func parse(_ text: String) throws -> JSONObject {
        var parser = TOMLParser(text)
        return try parser.run()
    }

    /// Path of a table header (`[a.b]` or `[[a.b]]`), or `nil` if the line is not one.
    public static func headerPath(_ line: String) -> [String]? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("[") else { return nil }
        var parser = TOMLParser(trimmed)
        return try? parser.parseHeaderOnly()
    }

    /// Modifies a nested value. Walks through arrays of tables by entering their last element.
    static func modify(_ object: inout JSONObject, path: ArraySlice<String>, _ transform: (inout JSONValue?) -> Void) {
        guard let key = path.first else { return }
        let rest = path.dropFirst()
        if rest.isEmpty {
            var value = object[key]
            transform(&value)
            object[key] = value
            return
        }
        var child = object[key]
        switch child {
        case .object(var nested)?:
            modify(&nested, path: rest, transform)
            child = .object(nested)
        case .array(var array)? where !array.isEmpty:
            if case .object(var last) = array[array.count - 1] {
                modify(&last, path: rest, transform)
                array[array.count - 1] = .object(last)
            }
            child = .array(array)
        default:
            var nested = JSONObject()
            modify(&nested, path: rest, transform)
            child = .object(nested)
        }
        object[key] = child
    }
}

private struct TOMLParser {
    let scalars: [Unicode.Scalar]
    var index = 0
    var root = JSONObject()
    var currentTable: [String] = []

    init(_ text: String) {
        scalars = Array(text.unicodeScalars)
    }

    func peek(_ offset: Int = 0) -> Unicode.Scalar? {
        index + offset < scalars.count ? scalars[index + offset] : nil
    }

    var lineNumber: Int {
        scalars[0..<min(index, scalars.count)].reduce(1) { $1 == "\n" ? $0 + 1 : $0 }
    }

    func error(_ message: String) -> MiniTOML.ParseError {
        MiniTOML.ParseError(line: lineNumber, message: message)
    }

    // MARK: Whitespace and comments

    mutating func skipInline() {
        while let c = peek(), c == " " || c == "\t" { index += 1 }
    }

    mutating func skipComment() {
        guard peek() == "#" else { return }
        while let c = peek(), c != "\n" { index += 1 }
    }

    mutating func skipAll() {
        while let c = peek() {
            if c == " " || c == "\t" || c == "\n" || c == "\r" {
                index += 1
            } else if c == "#" {
                skipComment()
            } else {
                break
            }
        }
    }

    mutating func expectEndOfLine() throws {
        skipInline()
        skipComment()
        if peek() == "\r" { index += 1 }
        if let c = peek(), c != "\n" { throw error("unexpected character '\(c)'") }
        if peek() == "\n" { index += 1 }
    }

    // MARK: Document

    mutating func run() throws -> JSONObject {
        while true {
            skipAll()
            guard let c = peek() else { break }
            if c == "[" {
                let isArray = peek(1) == "["
                let key = try parseHeaderOnly()
                index += isArray ? 2 : 1
                try expectEndOfLine()
                if isArray {
                    MiniTOML.modify(&root, path: key[...]) { value in
                        var array = value?.arrayValue ?? []
                        array.append(.object(JSONObject()))
                        value = .array(array)
                    }
                } else {
                    MiniTOML.modify(&root, path: key[...]) { value in
                        if value == nil { value = .object(JSONObject()) }
                    }
                }
                currentTable = key
            } else {
                let key = try parseKey()
                skipInline()
                guard peek() == "=" else { throw error("expected '='") }
                index += 1
                skipInline()
                let value = try parseValue()
                MiniTOML.modify(&root, path: (currentTable + key)[...]) { $0 = value }
                try expectEndOfLine()
            }
        }
        return root
    }

    /// Reads `[key]` or `[[key]]`, leaving the index on the first closing `]`.
    mutating func parseHeaderOnly() throws -> [String] {
        let isArray = peek(1) == "["
        index += isArray ? 2 : 1
        skipInline()
        let key = try parseKey()
        skipInline()
        guard peek() == "]" else { throw error("expected ']'") }
        if isArray && peek(1) != "]" { throw error("expected ']]'") }
        return key
    }

    // MARK: Keys

    static func isBare(_ c: Unicode.Scalar) -> Bool {
        let v = c.value
        return (48...57).contains(v) || (65...90).contains(v) || (97...122).contains(v) || v == 95 || v == 45
    }

    mutating func parseKey() throws -> [String] {
        var parts: [String] = []
        while true {
            skipInline()
            guard let c = peek() else { throw error("missing key") }
            if c == "\"" {
                parts.append(try parseBasicString())
            } else if c == "'" {
                parts.append(try parseLiteralString())
            } else {
                var out = String.UnicodeScalarView()
                while let c = peek(), Self.isBare(c) {
                    out.append(c)
                    index += 1
                }
                guard !out.isEmpty else { throw error("invalid key") }
                parts.append(String(out))
            }
            skipInline()
            if peek() == "." {
                index += 1
                continue
            }
            return parts
        }
    }

    // MARK: Values

    mutating func parseValue() throws -> JSONValue {
        guard let c = peek() else { throw error("missing value") }
        switch c {
        case "\"":
            if peek(1) == "\"" && peek(2) == "\"" { return .string(try parseMultilineBasic()) }
            return .string(try parseBasicString())
        case "'":
            if peek(1) == "'" && peek(2) == "'" { return .string(try parseMultilineLiteral()) }
            return .string(try parseLiteralString())
        case "[":
            return try parseArray()
        case "{":
            return try parseInlineTable()
        default:
            var out = String.UnicodeScalarView()
            let stops: Set<Unicode.Scalar> = [" ", "\t", "\n", "\r", ",", "]", "}", "#"]
            while let c = peek(), !stops.contains(c) {
                out.append(c)
                index += 1
            }
            let raw = String(out)
            guard !raw.isEmpty else { throw error("invalid value") }
            if raw == "true" { return .bool(true) }
            if raw == "false" { return .bool(false) }
            let cleaned = raw.replacingOccurrences(of: "_", with: "")
            if let first = cleaned.first, "+-0123456789".contains(first), Double(cleaned) != nil {
                return .number(cleaned)
            }
            // Dates and other values: kept as strings.
            return .string(raw)
        }
    }

    mutating func parseArray() throws -> JSONValue {
        index += 1
        var array: [JSONValue] = []
        while true {
            skipAll()
            if peek() == "]" {
                index += 1
                return .array(array)
            }
            array.append(try parseValue())
            skipAll()
            if peek() == "," {
                index += 1
                continue
            }
            if peek() == "]" {
                index += 1
                return .array(array)
            }
            throw error("expected ',' or ']'")
        }
    }

    mutating func parseInlineTable() throws -> JSONValue {
        index += 1
        var object = JSONObject()
        skipAll()
        if peek() == "}" {
            index += 1
            return .object(object)
        }
        while true {
            skipAll()
            let key = try parseKey()
            skipInline()
            guard peek() == "=" else { throw error("expected '='") }
            index += 1
            skipInline()
            let value = try parseValue()
            MiniTOML.modify(&object, path: key[...]) { $0 = value }
            skipAll()
            if peek() == "," {
                index += 1
                continue
            }
            if peek() == "}" {
                index += 1
                return .object(object)
            }
            throw error("expected ',' or '}'")
        }
    }

    // MARK: Strings

    mutating func parseEscape() throws -> Unicode.Scalar {
        guard let e = peek() else { throw error("incomplete escape") }
        index += 1
        switch e {
        case "n": return "\n"
        case "t": return "\t"
        case "r": return "\r"
        case "b": return "\u{08}"
        case "f": return "\u{0C}"
        case "e": return "\u{1B}"
        case "\"": return "\""
        case "\\": return "\\"
        case "u", "U":
            let length = e == "u" ? 4 : 8
            guard index + length <= scalars.count else { throw error("incomplete unicode escape") }
            var hex = String.UnicodeScalarView()
            hex.append(contentsOf: scalars[index..<index + length])
            index += length
            guard let value = UInt32(String(hex), radix: 16), let scalar = Unicode.Scalar(value) else {
                throw error("invalid unicode escape")
            }
            return scalar
        default:
            throw error("unknown escape '\\\(e)'")
        }
    }

    mutating func parseBasicString() throws -> String {
        index += 1
        var out = String.UnicodeScalarView()
        while let c = peek() {
            index += 1
            if c == "\"" { return String(out) }
            if c == "\n" { throw error("unterminated string") }
            if c == "\\" {
                out.append(try parseEscape())
            } else {
                out.append(c)
            }
        }
        throw error("unterminated string")
    }

    mutating func parseLiteralString() throws -> String {
        index += 1
        var out = String.UnicodeScalarView()
        while let c = peek() {
            index += 1
            if c == "'" { return String(out) }
            if c == "\n" { throw error("unterminated string") }
            out.append(c)
        }
        throw error("unterminated string")
    }

    mutating func skipLeadingNewline() {
        if peek() == "\n" {
            index += 1
        } else if peek() == "\r" && peek(1) == "\n" {
            index += 2
        }
    }

    mutating func parseMultilineBasic() throws -> String {
        index += 3
        skipLeadingNewline()
        var out = String.UnicodeScalarView()
        while let c = peek() {
            if c == "\"" && peek(1) == "\"" && peek(2) == "\"" {
                index += 3
                return String(out)
            }
            index += 1
            if c == "\\" {
                // Line-ending backslash: drops the newline and following whitespace.
                if let next = peek(), next == "\n" || next == "\r" || next == " " || next == "\t" {
                    while let w = peek(), w == "\n" || w == "\r" || w == " " || w == "\t" { index += 1 }
                } else {
                    out.append(try parseEscape())
                }
            } else {
                out.append(c)
            }
        }
        throw error("unterminated multiline string")
    }

    mutating func parseMultilineLiteral() throws -> String {
        index += 3
        skipLeadingNewline()
        var out = String.UnicodeScalarView()
        while let c = peek() {
            if c == "'" && peek(1) == "'" && peek(2) == "'" {
                index += 3
                return String(out)
            }
            index += 1
            out.append(c)
        }
        throw error("unterminated multiline string")
    }
}

// MARK: - Writing

public enum TOMLWriter {
    public static func key(_ key: String) -> String {
        !key.isEmpty && key.unicodeScalars.allSatisfy(TOMLParser.isBare) ? key : quote(key)
    }

    public static func quote(_ string: String) -> String {
        var out = "\""
        for scalar in string.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 || scalar.value == 0x7F {
                    out += String(format: "\\u%04X", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }

    public static func inlineValue(_ value: JSONValue) -> String? {
        switch value {
        case .null: return nil
        case .bool(let bool): return bool ? "true" : "false"
        case .number(let number): return number
        case .string(let string): return quote(string)
        case .array(let array): return "[" + array.compactMap(inlineValue).joined(separator: ", ") + "]"
        case .object(let object):
            let pairs = object.entries.compactMap { entry in
                inlineValue(entry.value).map { "\(key(entry.key)) = \($0)" }
            }
            return pairs.isEmpty ? "{}" : "{ " + pairs.joined(separator: ", ") + " }"
        }
    }

    /// `[mcp_servers.<name>]` table with any sub-tables (e.g. `env`).
    public static func mcpServerTable(name: String, config: JSONObject) -> String {
        let header = "mcp_servers.\(key(name))"
        var lines = ["[\(header)]"]
        var subtables: [(String, JSONObject)] = []
        for entry in config.entries {
            if case .object(let nested) = entry.value {
                subtables.append((entry.key, nested))
            } else if let value = inlineValue(entry.value) {
                lines.append("\(key(entry.key)) = \(value)")
            }
        }
        for (name, table) in subtables {
            lines.append("")
            lines.append("[\(header).\(key(name))]")
            for entry in table.entries {
                if let value = inlineValue(entry.value) {
                    lines.append("\(key(entry.key)) = \(value)")
                }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Removes every table whose path starts with `prefix`, leaving the rest of the text untouched.
    public static func removingTables(withPrefix prefix: [String], from text: String) -> String {
        var output: [String] = []
        var skipping = false
        for line in text.components(separatedBy: "\n") {
            if let path = MiniTOML.headerPath(line) {
                skipping = path.starts(with: prefix)
            }
            if !skipping { output.append(line) }
        }
        // Avoid blank lines piling up where the table was.
        var result = output.joined(separator: "\n")
        while result.contains("\n\n\n") {
            result = result.replacingOccurrences(of: "\n\n\n", with: "\n\n")
        }
        return result
    }
}
