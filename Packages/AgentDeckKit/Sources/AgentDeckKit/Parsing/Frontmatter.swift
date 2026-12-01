import Foundation

/// Lenient parser for the `---` frontmatter of skills, rules and agents.
///
/// Deliberately not a full YAML parser: Cursor rules often contain values such as
/// `globs: src/**/*.ts`, which are not valid YAML (`*` is an alias) but must still be read.
public struct Frontmatter: Hashable, Sendable {
    public var fields: [String: String] = [:]
    public var lists: [String: [String]] = [:]
    public var order: [String] = []
    public var body: String
    public var hasFrontmatter: Bool

    public static func parse(_ text: String) -> Frontmatter {
        let lines = text.components(separatedBy: "\n").map { line in
            line.hasSuffix("\r") ? String(line.dropLast()) : line
        }
        guard let first = lines.first, first.trimmingCharacters(in: .whitespaces) == "---",
              let end = lines.indices.dropFirst().first(where: { lines[$0].trimmingCharacters(in: .whitespaces) == "---" })
        else {
            return Frontmatter(body: text, hasFrontmatter: false)
        }

        var result = Frontmatter(body: lines[(end + 1)...].joined(separator: "\n"), hasFrontmatter: true)
        var currentKey: String?
        var blockLines: [String] = []
        var blockSeparator = " "
        var isBlockScalar = false

        func flushBlock() {
            if let key = currentKey, !blockLines.isEmpty {
                result.fields[key] = blockLines.joined(separator: blockSeparator)
            }
            blockLines = []
        }

        for line in lines[1..<end] {
            if line.trimmingCharacters(in: .whitespaces).isEmpty || line.hasPrefix("#") { continue }

            let isContinuation = line.first == " " || line.first == "\t" || line.hasPrefix("-")
            if isContinuation {
                guard let key = currentKey else { continue }
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed == "-" || trimmed.hasPrefix("- ") {
                    let item = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
                    result.lists[key, default: []].append(unquote(item))
                } else if !isBlockScalar, let colon = trimmed.firstIndex(of: ":"),
                          trimmed[..<colon].allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }) {
                    // Nested map (e.g. metadata:\n  type: project) → fields["metadata.type"].
                    let subkey = String(trimmed[..<colon])
                    let value = trimmed[trimmed.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                    result.fields["\(key).\(subkey)"] = unquote(value)
                } else {
                    blockLines.append(trimmed)
                }
                continue
            }

            flushBlock()
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            currentKey = key
            result.order.append(key)

            isBlockScalar = value.hasPrefix("|") || value.hasPrefix(">")
            if isBlockScalar {
                blockSeparator = value.hasPrefix("|") ? "\n" : " "
                result.fields[key] = ""
            } else if value.hasPrefix("[") && value.hasSuffix("]") {
                let inner = value.dropFirst().dropLast()
                result.lists[key] = inner.split(separator: ",")
                    .map { unquote($0.trimmingCharacters(in: .whitespaces)) }
                    .filter { !$0.isEmpty }
                result.fields[key] = value
            } else {
                blockSeparator = " "
                result.fields[key] = unquote(value)
            }
        }
        flushBlock()
        return result
    }

    /// List for a key, accepting both the list form and a comma-separated value.
    public func list(_ key: String) -> [String] {
        if let list = lists[key], !list.isEmpty { return list }
        guard let value = fields[key], !value.isEmpty else { return [] }
        return value.split(separator: ",")
            .map { unquote($0.trimmingCharacters(in: .whitespaces)) }
            .filter { !$0.isEmpty }
    }

    public static func quote(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "\"\(escaped)\""
    }
}

private func unquote(_ value: String) -> String {
    guard value.count >= 2 else { return value }
    if (value.hasPrefix("\"") && value.hasSuffix("\"")) || (value.hasPrefix("'") && value.hasSuffix("'")) {
        let inner = String(value.dropFirst().dropLast())
        return value.hasPrefix("\"")
            ? inner.replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\\\", with: "\\")
            : inner.replacingOccurrences(of: "''", with: "'")
    }
    return value
}

public extension String {
    /// First meaningful line of a markdown text, without heading marks: used as a short description.
    var markdownSummary: String? {
        for line in components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "#>-* "))
            if !trimmed.isEmpty, trimmed != "---" {
                return trimmed.count > 160 ? String(trimmed.prefix(157)) + "…" : trimmed
            }
        }
        return nil
    }
}
