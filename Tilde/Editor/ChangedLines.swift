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
    /// Rough cost (lines × changes) past which the middle isn't diffed
    /// line by line but counted as one change.
    static let maxDiffCost = 20_000_000

    /// The lines of `new` that differ from `old`, or `nil` when there's
    /// nothing useful to show: no change, a text too long to compare, or
    /// a rewrite of most of the text, where marking everything would only
    /// flash the whole window.
    static func between(_ old: String, _ new: String) -> ChangedLines? {
        guard old != new else { return nil }
        let newNS = new as NSString
        guard (old as NSString).length <= maxLength, newNS.length <= maxLength else { return nil }

        let oldLines = old.components(separatedBy: "\n")
        let newLines = new.components(separatedBy: "\n")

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

        // Lines of `newMiddle` that are new, and the `newMiddle` positions
        // where removed lines left nothing behind.
        // Lines with no equal on the other side are changes whatever the
        // alignment: enough of them on the new side already means a
        // rewrite, and together they bound the diff's work.
        var counts: [String: Int] = [:]
        for line in oldMiddle { counts[line, default: 0] += 1 }
        var unmatchedNew = 0
        for line in newMiddle {
            if let count = counts[line], count > 0 { counts[line] = count - 1 } else { unmatchedNew += 1 }
        }
        let unmatchedOld = counts.values.reduce(0, +)
        if unmatchedNew > max(10, newLines.count / 2) { return nil }

        var addedLines: [Int] = []
        var removalPoints: [Int] = []
        let cost = (oldMiddle.count + newMiddle.count) * (unmatchedOld + unmatchedNew + 1)
        if cost > maxDiffCost {
            if newMiddle.isEmpty { removalPoints = [0] } else { addedLines = Array(newMiddle.indices) }
        } else {
            let difference = newMiddle.difference(from: oldMiddle)
            var removed = Set<Int>()
            var inserted = Set<Int>()
            for change in difference {
                switch change {
                case let .remove(offset, _, _): removed.insert(offset)
                case let .insert(offset, _, _): inserted.insert(offset)
                }
            }
            // Walk both sides together; each run of removals and
            // insertions is one hunk.
            var i = 0, j = 0
            while i < oldMiddle.count || j < newMiddle.count {
                let start = j
                var removedAny = false
                while (i < oldMiddle.count && removed.contains(i)) || (j < newMiddle.count && inserted.contains(j)) {
                    if i < oldMiddle.count, removed.contains(i) { i += 1; removedAny = true }
                    if j < newMiddle.count, inserted.contains(j) { addedLines.append(j); j += 1 }
                }
                if j > start { continue }
                if removedAny { removalPoints.append(start); continue }
                i += 1
                j += 1
            }
        }

        // A rewrite of most of the text isn't highlighted.
        if addedLines.count > max(10, newLines.count / 2) { return nil }

        // Start offset of each line of `new`, plus one past the end.
        var lineStarts: [Int] = []
        lineStarts.reserveCapacity(newLines.count + 1)
        var offset = 0
        for line in newLines {
            lineStarts.append(offset)
            offset += (line as NSString).length + 1
        }
        lineStarts.append(newNS.length + 1)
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
            return line < newLines.count ? lineStarts[line] : newNS.length
        }
        return result.isEmpty ? nil : result
    }
}
