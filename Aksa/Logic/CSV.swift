import Foundation

/// Comma-separated text as RFC 4180 has it: a field with a comma, quote or line break is quoted.
enum CSV {
    static func encode(_ rows: [[String]]) -> String {
        rows.map { $0.map(quoted).joined(separator: ",") + "\r\n" }.joined()
    }

    /// The rows of `text`, blank lines left out, or nil when a quote is never closed.
    static func decode(_ text: String) -> [[String]]? {
        var rows: [[String]] = []
        var row: [String] = []
        var field = String.UnicodeScalarView()
        var insideQuotes = false

        func endField() {
            row.append(String(field))
            field = String.UnicodeScalarView()
        }
        func endRow() {
            endField()
            if row != [""] { rows.append(row) }
            row = []
        }

        // Scalars, since Swift reads "\r\n" as one character.
        let scalars = Array(text.unicodeScalars)
        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            if insideQuotes {
                let isQuote = scalar == "\""
                if isQuote, index + 1 < scalars.count, scalars[index + 1] == "\"" {
                    field.append(scalar)
                    index += 1
                } else if isQuote {
                    insideQuotes = false
                } else {
                    field.append(scalar)
                }
            } else {
                switch scalar {
                case "\"": insideQuotes = true
                case ",": endField()
                case "\n": endRow()
                case "\r", "\u{FEFF}": break
                default: field.append(scalar)
                }
            }
            index += 1
        }
        if !field.isEmpty || !row.isEmpty { endRow() }
        return insideQuotes ? nil : rows
    }

    private static func quoted(_ field: String) -> String {
        let needsQuotes = field.unicodeScalars.contains { [",", "\"", "\n", "\r"].contains($0) }
        guard needsQuotes else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
