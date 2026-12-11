//
//  ChangedLines.swift
//  Tilde
//

import Foundation

/// Which lines of a text changed since an earlier version, for the
/// highlight shown after another app rewrites the file (#32).
///
/// Lines are compared whole: a line that changed by one character is
/// marked like a new one. Ranges are UTF-16, in the new text.
nonisolated struct ChangedLines: Equatable {
    /// Runs of consecutive changed or added lines, each from the start of
    /// its first line to the end of its last (the final `\n` excluded).
    var changed: [NSRange] = []
    /// Where lines were removed with nothing added in their place: the
    /// start of the line that now follows them, or the text's length when
    /// they were at the end.
    var deletedAt: [Int] = []

    var isEmpty: Bool { changed.isEmpty && deletedAt.isEmpty }

    /// Texts longer than this (UTF-16) aren't compared.
    static let maxLength = 1_000_000
    /// Most changed lines (removed plus added) the line-by-line diff looks
    /// for. Past this its work and memory grow too much for the main
    /// thread, and the change counts as a rewrite.
    static let maxEdits = 500

    /// The lines of `new` that differ from `old`, or `nil` when there's
    /// nothing useful to show: no change, a text too long to compare, or
    /// a rewrite of most of the text, where marking everything would only
    /// flash the whole window.
    static func between(_ old: String, _ new: String) -> ChangedLines? {
        guard old != new else { return nil }
        guard (old as NSString).length <= maxLength, (new as NSString).length <= maxLength else { return nil }
        let newLines = new.components(separatedBy: "\n")
        return between(
            oldLines: old.components(separatedBy: "\n"),
            newLines: newLines,
            newLineLengths: newLines.map { ($0 as NSString).length }
        )
    }

    /// The same, for lines compared by a key other than their text (Reader
    /// adds each line's fonts). `newLineLengths` are the UTF-16 lengths of
    /// the new text's lines, which were joined by `\n`.
    static func between(oldLines: [String], newLines: [String], newLineLengths: [Int]) -> ChangedLines? {
        guard oldLines != newLines, newLines.count == newLineLengths.count else { return nil }
        let newLength = newLineLengths.reduce(0, +) + max(0, newLineLengths.count - 1)
        guard newLength <= maxLength else { return nil }

        // Agents mostly append or touch one section: trim what's shared.
        var prefix = 0
        while prefix < oldLines.count, prefix < newLines.count, oldLines[prefix] == newLines[prefix] {
            prefix += 1
        }
        var suffix = 0
        while suffix < oldLines.count - prefix, suffix < newLines.count - prefix,
              oldLines[oldLines.count - 1 - suffix] == newLines[newLines.count - 1 - suffix] {
            suffix += 1
        }
        let oldMiddle = Array(oldLines[prefix ..< oldLines.count - suffix])
        let newMiddle = Array(newLines[prefix ..< newLines.count - suffix])

        // Lines with no equal on the other side are changes whatever the
        // alignment; enough of them already means a rewrite.
        var counts: [String: Int] = [:]
        for line in oldMiddle { counts[line, default: 0] += 1 }
        var unmatchedNew = 0
        for line in newMiddle {
            if let count = counts[line], count > 0 { counts[line] = count - 1 } else { unmatchedNew += 1 }
        }
        if unmatchedNew > max(10, newLines.count / 2) { return nil }

        // Only added or only removed lines need no diff, however many.
        let edits: (removed: Set<Int>, inserted: Set<Int>)
        if oldMiddle.isEmpty || newMiddle.isEmpty {
            edits = (Set(oldMiddle.indices), Set(newMiddle.indices))
        } else if let script = editScript(from: oldMiddle, to: newMiddle, maxEdits: maxEdits) {
            edits = script
        } else {
            return nil
        }

        // Each run of removals and insertions is one hunk: its added lines
        // are marked; a hunk that only removed marks where it was.
        var addedLines: [Int] = []
        var removalPoints: [Int] = []
        var i = 0, j = 0
        while i < oldMiddle.count || j < newMiddle.count {
            let start = j
            var removedAny = false
            while (i < oldMiddle.count && edits.removed.contains(i)) || (j < newMiddle.count && edits.inserted.contains(j)) {
                if i < oldMiddle.count, edits.removed.contains(i) { i += 1; removedAny = true }
                if j < newMiddle.count, edits.inserted.contains(j) { addedLines.append(j); j += 1 }
            }
            if j > start { continue }
            if removedAny { removalPoints.append(start); continue }
            i += 1
            j += 1
        }

        // A rewrite of most of the text isn't highlighted.
        if addedLines.count > max(10, newLines.count / 2) { return nil }

        // Start offset of each line of `new`, plus one past the end.
        var lineStarts: [Int] = []
        lineStarts.reserveCapacity(newLines.count + 1)
        var offset = 0
        for length in newLineLengths {
            lineStarts.append(offset)
            offset += length + 1
        }
        lineStarts.append(newLength + 1)
        func lineEnd(_ line: Int) -> Int { lineStarts[line + 1] - 1 }

        var result = ChangedLines()
        var run: (first: Int, last: Int)?
        func flush() {
            guard let current = run else { return }
            let start = lineStarts[current.first]
            result.changed.append(NSRange(location: start, length: lineEnd(current.last) - start))
            run = nil
        }
        for line in addedLines.map({ $0 + prefix }) {
            if let current = run, current.last + 1 == line {
                run = (current.first, line)
            } else {
                flush()
                run = (line, line)
            }
        }
        flush()
        result.deletedAt = removalPoints.map { point in
            let line = point + prefix
            return line < newLines.count ? lineStarts[line] : newLength
        }
        return result.isEmpty ? nil : result
    }

    /// Myers' diff (lines of `old` removed, lines of `new` inserted), or
    /// `nil` when it needs more than `maxEdits` edits. Its work grows with
    /// the number of edits, not with the square of the length, so a large
    /// reordering gives up quickly instead of stalling.
    static func editScript(from old: [String], to new: [String], maxEdits: Int) -> (removed: Set<Int>, inserted: Set<Int>)? {
        // Compare small integers instead of strings.
        var ids: [String: Int] = [:]
        let a = old.map { line in ids[line] ?? { ids[line] = ids.count; return ids.count - 1 }() }
        let b = new.map { line in ids[line] ?? { ids[line] = ids.count; return ids.count - 1 }() }
        let n = a.count, m = b.count
        let limit = min(maxEdits, n + m)
        let offset = limit + 1
        var v = [Int](repeating: 0, count: 2 * limit + 3)
        var trace: [[Int]] = []

        for d in 0 ... limit {
            trace.append(v)
            for k in stride(from: -d, through: d, by: 2) {
                var x = (k == -d || (k != d && v[k - 1 + offset] < v[k + 1 + offset]))
                    ? v[k + 1 + offset]
                    : v[k - 1 + offset] + 1
                var y = x - k
                while x < n, y < m, a[x] == b[y] { x += 1; y += 1 }
                v[k + offset] = x
                guard x >= n, y >= m else { continue }

                // Walk back through the recorded steps.
                var removed = Set<Int>(), inserted = Set<Int>()
                var cx = n, cy = m
                for step in stride(from: d, through: 1, by: -1) {
                    let pv = trace[step]
                    let ck = cx - cy
                    let pk = (ck == -step || (ck != step && pv[ck - 1 + offset] < pv[ck + 1 + offset])) ? ck + 1 : ck - 1
                    let px = pv[pk + offset]
                    let py = px - pk
                    while cx > px, cy > py { cx -= 1; cy -= 1 }
                    if cx == px { inserted.insert(py) } else { removed.insert(px) }
                    cx = px
                    cy = py
                }
                return (removed, inserted)
            }
        }
        return nil
    }
}
