import SwiftUI

enum DiffEngine {
    enum OpType { case eq, del, ins }

    private static func tokenize(_ text: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var inSpace = false
        for ch in text {
            let sp = ch.isWhitespace
            if current.isEmpty {
                current.append(ch)
                inSpace = sp
            } else if sp == inSpace {
                current.append(ch)
            } else {
                tokens.append(current)
                current = String(ch)
                inSpace = sp
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
    }

    static func diffAttributed(oldText: String, newText: String) -> AttributedString {
        let a = tokenize(oldText)
        let b = tokenize(newText)
        let m = a.count
        let n = b.count

        if m * n > 600_000 {
            var out = AttributedString(oldText + "\n\n")
            out.strikethroughStyle = .single
            out.foregroundColor = .red
            var added = AttributedString(newText)
            added.foregroundColor = .green
            out.append(added)
            return out
        }

        var dp = Array(repeating: Array(repeating: 0, count: n + 1), count: m + 1)
        if m > 0 && n > 0 {
            for i in stride(from: m - 1, through: 0, by: -1) {
                for j in stride(from: n - 1, through: 0, by: -1) {
                    if a[i] == b[j] {
                        dp[i][j] = dp[i + 1][j + 1] + 1
                    } else {
                        dp[i][j] = max(dp[i + 1][j], dp[i][j + 1])
                    }
                }
            }
        }

        var ops: [(OpType, String)] = []
        var i = 0
        var j = 0
        while i < m && j < n {
            if a[i] == b[j] {
                ops.append((.eq, a[i]))
                i += 1; j += 1
            } else if dp[i + 1][j] >= dp[i][j + 1] {
                ops.append((.del, a[i]))
                i += 1
            } else {
                ops.append((.ins, b[j]))
                j += 1
            }
        }
        while i < m { ops.append((.del, a[i])); i += 1 }
        while j < n { ops.append((.ins, b[j])); j += 1 }

        // Merge consecutive same ops
        var merged: [(OpType, String)] = []
        for op in ops {
            if let last = merged.last, last.0 == op.0 {
                merged[merged.count - 1].1 += op.1
            } else {
                merged.append(op)
            }
        }

        var result = AttributedString()
        for (kind, text) in merged {
            var chunk = AttributedString(text)
            switch kind {
            case .eq:
                break
            case .ins:
                chunk.backgroundColor = Color.green.opacity(0.20)
                chunk.foregroundColor = Color(red: 0.08, green: 0.45, blue: 0.22)
                chunk.inlinePresentationIntent = .stronglyEmphasized
            case .del:
                chunk.backgroundColor = Color.red.opacity(0.18)
                chunk.foregroundColor = Color(red: 0.72, green: 0.12, blue: 0.12)
                chunk.strikethroughStyle = .single
            }
            result.append(chunk)
        }
        return result
    }
}
