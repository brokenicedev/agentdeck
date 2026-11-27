import Foundation

/// JSON value that preserves key order and the exact representation of numbers.
///
/// Used to rewrite files such as `~/.claude.json` touching only the keys we care about:
/// everything else (unknown fields, order, numbers) stays identical.
public enum JSONValue: Hashable, Sendable {
    case null
    case bool(Bool)
    /// Number in its original textual form (e.g. "1", "1.50", "1e3").
    case number(String)
    case string(String)
    case array([JSONValue])
    case object(JSONObject)
}

/// JSON object with ordered keys.
public struct JSONObject: Hashable, Sendable {
    public struct Entry: Hashable, Sendable {
        public var key: String
        public var value: JSONValue
        public init(key: String, value: JSONValue) {
            self.key = key
            self.value = value
        }
    }

    public var entries: [Entry]

    public init(_ entries: [Entry] = []) {
        self.entries = entries
    }

    public var keys: [String] { entries.map(\.key) }
    public var isEmpty: Bool { entries.isEmpty }
    public var count: Int { entries.count }

    /// Read/write by key. Assigning `nil` removes the key; a new key is appended at the end.
    public subscript(key: String) -> JSONValue? {
        get { entries.first { $0.key == key }?.value }
        set {
            if let index = entries.firstIndex(where: { $0.key == key }) {
                if let newValue {
                    entries[index].value = newValue
                } else {
                    entries.remove(at: index)
                }
            } else if let newValue {
                entries.append(Entry(key: key, value: newValue))
            }
        }
    }

    public func value(at path: [String]) -> JSONValue? {
        guard let first = path.first else { return .object(self) }
        return self[first]?.value(at: Array(path.dropFirst()))
    }

    /// Sets a value at a nested path, creating missing intermediate objects.
    public mutating func setValue(_ value: JSONValue?, at path: [String]) {
        guard let first = path.first else { return }
        if path.count == 1 {
            self[first] = value
            return
        }
        var child = self[first]?.objectValue ?? JSONObject()
        child.setValue(value, at: Array(path.dropFirst()))
        self[first] = .object(child)
    }
}

// MARK: - Access

public extension JSONValue {
    var objectValue: JSONObject? {
        if case .object(let object) = self { return object }
        return nil
    }

    var arrayValue: [JSONValue]? {
        if case .array(let array) = self { return array }
        return nil
    }

    var stringValue: String? {
        if case .string(let string) = self { return string }
        return nil
    }

    subscript(key: String) -> JSONValue? {
        objectValue?[key]
    }

    func value(at path: [String]) -> JSONValue? {
        var current: JSONValue? = self
        for key in path {
            current = current?[key]
        }
        return current
    }

    /// Semantic equality: ignores key order in objects.
    func isEquivalent(to other: JSONValue) -> Bool {
        switch (self, other) {
        case (.object(let a), .object(let b)):
            guard a.count == b.count else { return false }
            return a.entries.allSatisfy { entry in
                guard let otherValue = b[entry.key] else { return false }
                return entry.value.isEquivalent(to: otherValue)
            }
        case (.array(let a), .array(let b)):
            return a.count == b.count && zip(a, b).allSatisfy { $0.isEquivalent(to: $1) }
        case (.number(let a), .number(let b)):
            return a == b || Double(a) == Double(b)
        default:
            return self == other
        }
    }
}

public extension JSONObject {
    func isEquivalent(to other: JSONObject) -> Bool {
        JSONValue.object(self).isEquivalent(to: .object(other))
    }
}

// MARK: - Parsing

public struct JSONParseError: Error, CustomStringConvertible, Sendable {
    public let offset: Int
    public let message: String
    public var description: String { "Invalid JSON (position \(offset)): \(message)" }
}

public extension JSONValue {
    static func parse(_ data: Data) throws -> JSONValue {
        var parser = JSONParser(bytes: [UInt8](data))
        // Skip a UTF-8 BOM, if any.
        if parser.bytes.starts(with: [0xEF, 0xBB, 0xBF]) { parser.index = 3 }
        parser.skipWhitespace()
        let value = try parser.parseValue()
        parser.skipWhitespace()
        guard parser.isAtEnd else { throw parser.error("content after the end of the document") }
        return value
    }

    static func parse(_ string: String) throws -> JSONValue {
        try parse(Data(string.utf8))
    }
}

private struct JSONParser {
    let bytes: [UInt8]
    var index = 0

    init(bytes: [UInt8]) {
        self.bytes = bytes
    }

    var isAtEnd: Bool { index >= bytes.count }
    var current: UInt8? { index < bytes.count ? bytes[index] : nil }

    func error(_ message: String) -> JSONParseError {
        JSONParseError(offset: index, message: message)
    }

    mutating func skipWhitespace() {
        while let byte = current, byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D {
            index += 1
        }
    }

    mutating func parseValue() throws -> JSONValue {
        guard let byte = current else { throw error("unexpected end") }
        switch byte {
        case UInt8(ascii: "{"): return try parseObject()
        case UInt8(ascii: "["): return try parseArray()
        case UInt8(ascii: "\""): return .string(try parseString())
        case UInt8(ascii: "t"): try expectLiteral("true"); return .bool(true)
        case UInt8(ascii: "f"): try expectLiteral("false"); return .bool(false)
        case UInt8(ascii: "n"): try expectLiteral("null"); return .null
        default: return try parseNumber()
        }
    }

    mutating func expectLiteral(_ literal: String) throws {
        let utf8 = Array(literal.utf8)
        guard index + utf8.count <= bytes.count, Array(bytes[index..<index + utf8.count]) == utf8 else {
            throw error("expected \(literal)")
        }
        index += utf8.count
    }

    mutating func parseObject() throws -> JSONValue {
        index += 1
        var object = JSONObject()
        skipWhitespace()
        if current == UInt8(ascii: "}") {
            index += 1
            return .object(object)
        }
        while true {
            skipWhitespace()
            guard current == UInt8(ascii: "\"") else { throw error("expected a key") }
            let key = try parseString()
            skipWhitespace()
            guard current == UInt8(ascii: ":") else { throw error("expected ':'") }
            index += 1
            skipWhitespace()
            let value = try parseValue()
            object.entries.append(.init(key: key, value: value))
            skipWhitespace()
            if current == UInt8(ascii: ",") {
                index += 1
                continue
            }
            if current == UInt8(ascii: "}") {
                index += 1
                return .object(object)
            }
            throw error("expected ',' or '}'")
        }
    }

    mutating func parseArray() throws -> JSONValue {
        index += 1
        var array: [JSONValue] = []
        skipWhitespace()
        if current == UInt8(ascii: "]") {
            index += 1
            return .array(array)
        }
        while true {
            skipWhitespace()
            array.append(try parseValue())
            skipWhitespace()
            if current == UInt8(ascii: ",") {
                index += 1
                continue
            }
            if current == UInt8(ascii: "]") {
                index += 1
                return .array(array)
            }
            throw error("expected ',' or ']'")
        }
    }

    mutating func readHex4() throws -> UInt32 {
        guard index + 4 <= bytes.count,
              let text = String(bytes: bytes[index..<index + 4], encoding: .ascii),
              let value = UInt32(text, radix: 16) else {
            throw error("invalid \\u escape")
        }
        index += 4
        return value
    }

    mutating func parseString() throws -> String {
        index += 1
        var output: [UInt8] = []
        while let byte = current {
            index += 1
            switch byte {
            case UInt8(ascii: "\""):
                return String(decoding: output, as: UTF8.self)
            case UInt8(ascii: "\\"):
                guard let escape = current else { throw error("incomplete escape") }
                index += 1
                switch escape {
                case UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "/"): output.append(escape)
                case UInt8(ascii: "b"): output.append(0x08)
                case UInt8(ascii: "f"): output.append(0x0C)
                case UInt8(ascii: "n"): output.append(0x0A)
                case UInt8(ascii: "r"): output.append(0x0D)
                case UInt8(ascii: "t"): output.append(0x09)
                case UInt8(ascii: "u"):
                    var code = try readHex4()
                    // UTF-16 surrogate pair.
                    if (0xD800...0xDBFF).contains(code),
                       index + 1 < bytes.count,
                       bytes[index] == UInt8(ascii: "\\"),
                       bytes[index + 1] == UInt8(ascii: "u") {
                        index += 2
                        let low = try readHex4()
                        code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                    }
                    let scalar = Unicode.Scalar(code) ?? "\u{FFFD}"
                    output.append(contentsOf: Array(String(scalar).utf8))
                default:
                    throw error("unknown escape")
                }
            default:
                output.append(byte)
            }
        }
        throw error("unterminated string")
    }

    mutating func parseNumber() throws -> JSONValue {
        let start = index
        let allowed = Set("+-.eE0123456789".utf8)
        while let byte = current, allowed.contains(byte) {
            index += 1
        }
        guard index > start,
              let raw = String(bytes: bytes[start..<index], encoding: .ascii),
              Double(raw) != nil else {
            index = start
            throw error("invalid value")
        }
        return .number(raw)
    }
}

// MARK: - Serialization

public extension JSONValue {
    /// Serializes like `JSON.stringify(value, null, 2)`, the format used by Claude Code and Cursor.
    func serialized(indent: Int = 2) -> String {
        var output = ""
        Self.write(self, into: &output, level: 0, indent: indent)
        return output
    }

    private static func write(_ value: JSONValue, into output: inout String, level: Int, indent: Int) {
        let pad = { (level: Int) in String(repeating: " ", count: level * indent) }
        switch value {
        case .null:
            output += "null"
        case .bool(let bool):
            output += bool ? "true" : "false"
        case .number(let number):
            output += number
        case .string(let string):
            writeString(string, into: &output)
        case .array(let array):
            guard !array.isEmpty else {
                output += "[]"
                return
            }
            output += "[\n"
            for (offset, element) in array.enumerated() {
                output += pad(level + 1)
                write(element, into: &output, level: level + 1, indent: indent)
                if offset < array.count - 1 { output += "," }
                output += "\n"
            }
            output += pad(level) + "]"
        case .object(let object):
            guard !object.isEmpty else {
                output += "{}"
                return
            }
            output += "{\n"
            for (offset, entry) in object.entries.enumerated() {
                output += pad(level + 1)
                writeString(entry.key, into: &output)
                output += ": "
                write(entry.value, into: &output, level: level + 1, indent: indent)
                if offset < object.count - 1 { output += "," }
                output += "\n"
            }
            output += pad(level) + "}"
        }
    }

    private static func writeString(_ string: String, into output: inout String) {
        output += "\""
        for scalar in string.unicodeScalars {
            switch scalar {
            case "\"": output += "\\\""
            case "\\": output += "\\\\"
            case "\n": output += "\\n"
            case "\r": output += "\\r"
            case "\t": output += "\\t"
            case "\u{08}": output += "\\b"
            case "\u{0C}": output += "\\f"
            default:
                if scalar.value < 0x20 {
                    output += String(format: "\\u%04x", scalar.value)
                } else {
                    output.unicodeScalars.append(scalar)
                }
            }
        }
        output += "\""
    }
}
