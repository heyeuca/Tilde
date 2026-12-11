//
//  ChangedLines.swift
//  Tilde
//

import Foundation

/// What changed in a text since an earlier version, down to the
/// characters, for the highlight shown after another app rewrites the
/// file (#32).
///
/// Lines are aligned first; each group of lines that was replaced is then
/// compared character by character, so a one-word edit marks that word,
/// not its line. All offsets are UTF-16, in the new text.
nonisolated struct ChangedLines: Equatable {
    /// Characters added or changed. New lines are one range each run.
    var changed: [NSRange] = []
    /// Where whole lines were removed with nothing added in their place
    /// (the start of the line that now follows them, or the text's length
    /// when they were at the end), and where a line was added or emptied
    /// with nothing left on it to mark (its start).
    var removedLines: [Int] = []
    /// Where characters were removed inside a line with nothing added in
    /// their place.
    var removedText: [Int] = []

    var isEmpty: Bool { changed.isEmpty && removedLines.isEmpty && removedText.isEmpty }

    /// The same marks after `range` of the text was replaced by `length`
    /// characters (Reader swapping a paragraph for its translation): marks
    /// after it move, and marks touching it cover the whole replacement,
    /// so what changed stays marked in its new wording.
    func replacing(_ range: NSRange, withLength length: Int) -> ChangedLines {
        let delta = length - range.length
        let replacement = NSRange(location: range.location, length: length)
        func touches(_ mark: NSRange) -> Bool {
            mark.location < NSMaxRange(range) && NSMaxRange(mark) > range.location
                || mark.length == 0 && mark.location > range.location && mark.location < NSMaxRange(range)
        }
        func moved(_ offset: Int) -> Int {
            if offset >= NSMaxRange(range), offset > range.location { return offset + delta }
            return min(offset, NSMaxRange(replacement))
        }
        var result = ChangedLines()
        var coversReplacement = false
        for mark in changed {
            if touches(mark) {
                // The part outside the replaced range stays marked too.
                let start = min(mark.location, range.location)
                let end = max(NSMaxRange(mark) + delta, NSMaxRange(replacement))
                if length > 0 || start < range.location || end > NSMaxRange(replacement) {
                    result.changed.append(NSRange(location: start, length: end - start))
                }
                coversReplacement = true
            } else {
                result.changed.append(NSRange(location: moved(mark.location), length: mark.length))
            }
        }
        // Overlapping marks merged into one, in text order.
        result.changed.sort { $0.location < $1.location }
        var merged: [NSRange] = []
        for mark in result.changed {
            if let last = merged.last, mark.location <= NSMaxRange(last) {
                merged[merged.count - 1] = NSUnionRange(last, mark)
            } else {
                merged.append(mark)
            }
        }
        result.changed = merged
        for offset in removedText {
            let inside = offset > range.location && offset < NSMaxRange(range)
            if inside, length > 0 {
                if !coversReplacement { result.changed.append(replacement); coversReplacement = true }
            } else {
                result.removedText.append(moved(offset))
            }
        }
        result.changed.sort { $0.location < $1.location }
        result.removedLines = removedLines.map(moved)
        return result
    }

    /// A line, compared by `key` (its text, or for Reader its text plus
    /// fonts) and marked by `text`.
    struct Line: Equatable {
        var key: String
        var text: String
        /// How the line is styled, apart from its text (Reader: the font
        /// of each run, in order). Lines whose style changed are marked
        /// whole, since comparing their text can't show it.
        var style: String = ""
    }

    /// Texts longer than this (UTF-16) aren't compared: all of the new
    /// text is marked.
    static let maxLength = 1_000_000
    /// Most edits either diff looks for. Past this its work and memory
    /// grow too much for the main thread: lines count as a rewrite, and a
    /// replaced group is marked whole.
    static let maxLineEdits = 500
    static let maxCharacterEdits = 2_000
    /// Steps all the diffs of one comparison may take together (about
    /// 30 ms at worst). Once spent, lines still to compare are marked whole.
    static let workBudget = 3_000_000
    static let lineWorkBudget = 50_000_000
    /// Unchanged runs this short between two changes in a line are marked
    /// with them, so a rewritten word reads as one change, not as letters.
    static let joinedGap = 2

    /// What changed from `old` to `new`, or `nil` when nothing did. A
    /// rewrite of most of the text, or a text too long to compare, marks
    /// all of it: a reload is never silent.
    static func between(_ old: String, _ new: String) -> ChangedLines? {
        guard old != new else { return nil }
        func lines(_ text: String) -> [Line] {
            text.components(separatedBy: "\n").map { Line(key: $0, text: $0) }
        }
        return between(oldLines: lines(old), newLines: lines(new))
    }

    /// Every non-empty line of a text, for a change too large or too
    /// different to show in detail.
    static func everything(_ lines: [Line]) -> ChangedLines? {
        var result = ChangedLines()
        var offset = 0
        for line in lines {
            let length = (line.text as NSString).length
            if length > 0 {
                result.changed.append(NSRange(location: offset, length: length))
            } else {
                // A blank line has no characters to fill: mark its place.
                result.removedLines.append(offset)
            }
            offset += length + 1
        }
        return result.isEmpty ? nil : result
    }

    /// The same for texts already split at `\n`.
    static func between(oldLines: [Line], newLines: [Line]) -> ChangedLines? {
        guard oldLines != newLines else { return nil }
        let newLengths = newLines.map { ($0.text as NSString).length }
        let newLength = newLengths.reduce(0, +) + max(0, newLengths.count - 1)
        // The old text is split into arrays for the diffs too: a huge one
        // is as costly as a huge new one.
        let oldLength = oldLines.reduce(0) { $0 + ($1.text as NSString).length + 1 }
        guard newLength <= maxLength, oldLength <= maxLength + 1 else { return everything(newLines) }

        // Agents mostly append or touch one section: trim what's shared.
        var prefix = 0
        while prefix < oldLines.count, prefix < newLines.count, oldLines[prefix].key == newLines[prefix].key {
            prefix += 1
        }
        var suffix = 0
        while suffix < oldLines.count - prefix, suffix < newLines.count - prefix,
              oldLines[oldLines.count - 1 - suffix].key == newLines[newLines.count - 1 - suffix].key {
            suffix += 1
        }
        let oldMiddle = Array(oldLines[prefix ..< oldLines.count - suffix])
        let newMiddle = Array(newLines[prefix ..< newLines.count - suffix])

        // Lines with no equal on the other side are changes whatever the
        // alignment; enough of them already means a rewrite.
        var counts: [String: Int] = [:]
        for line in oldMiddle { counts[line.key, default: 0] += 1 }
        var unmatchedNew = 0
        for line in newMiddle {
            if let count = counts[line.key], count > 0 { counts[line.key] = count - 1 } else { unmatchedNew += 1 }
        }
        let rewriteLimit = max(10, newLines.count / 2)
        if unmatchedNew > rewriteLimit { return everything(newLines) }

        // Aligning lines is capped by `maxLineEdits` and gets its own
        // budget, so a long file with scattered edits is still aligned.
        var lineBudget = lineWorkBudget
        var budget = workBudget

        // Only added or only removed lines need no diff, however many.
        let lineHunks: [Hunk]
        if oldMiddle.isEmpty || newMiddle.isEmpty {
            lineHunks = [Hunk(old: 0 ..< oldMiddle.count, new: 0 ..< newMiddle.count)]
        } else if let script = editScript(ids(oldMiddle.map(\.key), newMiddle.map(\.key)), maxEdits: maxLineEdits, budget: &lineBudget) {
            lineHunks = hunks(script, oldCount: oldMiddle.count, newCount: newMiddle.count)
        } else {
            return everything(newLines)
        }
        if lineHunks.reduce(0, { $0 + $1.new.count }) > rewriteLimit { return everything(newLines) }

        // Start offset of each line of the new text, plus one past the end.
        var lineStarts: [Int] = []
        lineStarts.reserveCapacity(newLines.count + 1)
        var offset = 0
        for length in newLengths {
            lineStarts.append(offset)
            offset += length + 1
        }
        lineStarts.append(newLength + 1)

        /// Marks whole lines of the new text, each without its `\n` (which
        /// would paint to the end of the line); empty lines show nothing.
        func markLines(_ lines: Range<Int>, in result: inout ChangedLines) {
            for line in lines {
                if newLengths[line] > 0 {
                    result.changed.append(NSRange(location: lineStarts[line], length: newLengths[line]))
                } else {
                    // A blank line has no characters to fill: mark its place.
                    result.removedLines.append(lineStarts[line])
                }
            }
        }
        func startOfLine(_ line: Int) -> Int { line < newLines.count ? lineStarts[line] : newLength }

        var result = ChangedLines()
        for hunk in lineHunks {
            let newFirst = hunk.new.lowerBound + prefix
            if hunk.new.isEmpty {
                result.removedLines.append(startOfLine(newFirst))
                continue
            }
            if hunk.old.isEmpty {
                markLines(newFirst ..< hunk.new.upperBound + prefix, in: &result)
                continue
            }
            // Replaced lines: pair the old lines with the new ones they
            // became, then compare each pair character by character.
            let oldTexts = oldMiddle[hunk.old].map(\.text)
            let newTexts = newMiddle[hunk.new].map(\.text)
            let oldStyles = oldMiddle[hunk.old].map(\.style)
            let newStyles = newMiddle[hunk.new].map(\.style)
            var paired = ChangedLines()
            var removedBefore = false
            for step in pairLines(oldTexts, newTexts, budget: &budget) {
                switch step {
                case .removed:
                    removedBefore = true
                case let .added(index):
                    removedBefore = false
                    markLines(newFirst + index ..< newFirst + index + 1, in: &paired)
                case let .paired(oldIndex, index):
                    if removedBefore { paired.removedLines.append(startOfLine(newFirst + index)) }
                    removedBefore = false
                    let line = newFirst + index
                    if oldStyles[oldIndex] == newStyles[index],
                       let characters = characterChanges(from: oldTexts[oldIndex], to: newTexts[index], budget: &budget),
                       !characters.isEmpty {
                        paired.changed += characters.changed.map { NSRange(location: $0.location + lineStarts[line], length: $0.length) }
                        paired.removedText += characters.removedText.map { $0 + lineStarts[line] }
                    } else {
                        // Restyled, too different to align, or the same
                        // text keyed apart (Reader: a bold span moved).
                        markLines(line ..< line + 1, in: &paired)
                    }
                }
            }
            if removedBefore { paired.removedLines.append(startOfLine(hunk.new.upperBound + prefix)) }

            // When lines were split or joined (Reader: a paragraph gains a
            // blank line), pairing marks text that only moved to another
            // line. Comparing the group as one text may mark less; keep
            // whichever marks fewer characters.
            if hunk.old.count != hunk.new.count,
               // Comparing text alone would miss a change of style.
               Set(oldStyles) == Set(newStyles),
               let joined = joinedChanges(oldTexts, newTexts, at: lineStarts[newFirst], budget: &budget),
               joined.markedLength < paired.markedLength {
                result.changed += joined.changed
                result.removedText += joined.removedText
                result.removedLines += joined.removedLines
            } else {
                result.changed += paired.changed
                result.removedText += paired.removedText
                result.removedLines += paired.removedLines
            }
        }
        result.removedLines.sort()
        return result.isEmpty ? nil : result
    }

    /// How many characters the marks fill.
    var markedLength: Int { changed.reduce(0) { $0 + $1.length } }

    /// A group of lines compared as one text, offsets from `start`. Marks
    /// are split at line breaks, so none paints to the end of a line; a
    /// mark that was only a line break marks the start of the next line.
    static func joinedChanges(_ old: [String], _ new: [String], at start: Int, budget: inout Int) -> ChangedLines? {
        let newText = new.joined(separator: "\n") as NSString
        guard let characters = characterChanges(from: old.joined(separator: "\n"), to: newText as String, budget: &budget)
        else { return nil }
        var result = ChangedLines()
        result.removedText = characters.removedText.map { $0 + start }
        for range in characters.changed {
            // Only line breaks added: nothing to fill, so mark each new line.
            let onlyBreaks = newText.substring(with: range).allSatisfy { $0 == "\n" }
            var location = range.location
            while location < NSMaxRange(range) {
                let rest = NSRange(location: location, length: NSMaxRange(range) - location)
                let newline = newText.range(of: "\n", options: .literal, range: rest)
                let end = newline.location == NSNotFound ? NSMaxRange(range) : newline.location
                if end > location {
                    result.changed.append(NSRange(location: location + start, length: end - location))
                } else if onlyBreaks {
                    result.removedLines.append(end + 1 + start)
                }
                location = end + 1
            }
        }
        return result.isEmpty ? nil : result
    }

    // MARK: - Characters

    /// Characters changed within one group of replaced lines, offsets
    /// relative to `new`; `nil` when the texts are too different to align.
    static func characterChanges(from old: String, to new: String, budget: inout Int) -> ChangedLines? {
        let newNS = new as NSString
        let a = Array(old.utf16).map(Int.init)
        let b = Array(new.utf16).map(Int.init)
        guard let script = editScript((a, b), maxEdits: maxCharacterEdits, budget: &budget) else { return nil }

        // Each hunk is a range of the new text; one that only removed is
        // an empty range where the removal was. Hunks a short unchanged
        // run apart join, so "one" → "two" marks the word, not "tw".
        var result = ChangedLines()
        var pending: NSRange?
        func flush() {
            guard let range = pending else { return }
            if range.length > 0 {
                // Never split a surrogate pair or a composed character.
                result.changed.append(newNS.rangeOfComposedCharacterSequences(for: range))
            } else {
                result.removedText.append(range.location)
            }
            pending = nil
        }
        for hunk in hunks(script, oldCount: a.count, newCount: b.count) {
            let range = NSRange(location: hunk.new.lowerBound, length: hunk.new.count)
            if let current = pending {
                let gap = range.location - NSMaxRange(current)
                let gapText = newNS.substring(with: NSRange(location: NSMaxRange(current), length: gap))
                if gap <= joinedGap, !gapText.contains("\n") {
                    pending = NSUnionRange(current, range)
                    continue
                }
            }
            flush()
            pending = range
        }
        flush()
        return result
    }

    // MARK: - Pairing lines

    enum PairStep: Equatable {
        case paired(old: Int, new: Int)
        case added(Int)
        case removed(Int)
    }

    /// Lines at most this unalike (edits over both lengths) count as the
    /// same line edited; less alike ones as one removed and one added.
    static let pairingThreshold = 0.5
    /// Groups larger than this (old × new lines) pair line for line.
    static let maxPairedGroup = 400

    /// Pairs the old lines of a replaced group with the new lines they
    /// became, in order, so that the pairs are as alike as possible.
    static func pairLines(_ old: [String], _ new: [String], budget: inout Int) -> [PairStep] {
        let n = old.count, m = new.count
        guard n * m <= maxPairedGroup else {
            let paired = min(n, m)
            return (0 ..< paired).map { PairStep.paired(old: $0, new: $0) }
                + (paired ..< n).map(PairStep.removed) + (paired ..< m).map(PairStep.added)
        }
        func likeness(_ a: String, _ b: String) -> Double {
            let x = Array(a.utf16).map(Int.init), y = Array(b.utf16).map(Int.init)
            guard !x.isEmpty || !y.isEmpty else { return 1 }
            // More edits than this can't reach the threshold.
            let allowed = Int((1 - pairingThreshold) * Double(x.count + y.count))
            guard abs(x.count - y.count) <= allowed,
                  let script = editScript((x, y), maxEdits: min(maxCharacterEdits, allowed), budget: &budget)
            else { return 0 }
            return 1 - Double(script.removed.count + script.inserted.count) / Double(x.count + y.count)
        }
        // best[i][j]: the most likeness pairing old[i...] with new[j...].
        var best = [[Double]](repeating: [Double](repeating: 0, count: m + 1), count: n + 1)
        var alike = [[Double]](repeating: [Double](repeating: 0, count: m), count: n)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                alike[i][j] = likeness(old[i], new[j])
                var value = max(best[i + 1][j], best[i][j + 1])
                if alike[i][j] >= pairingThreshold { value = max(value, best[i + 1][j + 1] + alike[i][j]) }
                best[i][j] = value
            }
        }
        var steps: [PairStep] = []
        var i = 0, j = 0
        while i < n || j < m {
            if i < n, j < m, alike[i][j] >= pairingThreshold, best[i][j] == best[i + 1][j + 1] + alike[i][j] {
                steps.append(.paired(old: i, new: j)); i += 1; j += 1
            } else if i < n, best[i][j] == best[i + 1][j] {
                steps.append(.removed(i)); i += 1
            } else {
                steps.append(.added(j)); j += 1
            }
        }
        return steps
    }

    // MARK: - Diff

    /// A run of consecutive removals and insertions, as index ranges into
    /// the two sides.
    struct Hunk: Equatable {
        var old: Range<Int>
        var new: Range<Int>
    }

    /// Maps both sides' lines to small integers, which compare faster.
    private static func ids(_ old: [String], _ new: [String]) -> ([Int], [Int]) {
        var table: [String: Int] = [:]
        func id(_ line: String) -> Int {
            if let known = table[line] { return known }
            table[line] = table.count
            return table.count - 1
        }
        return (old.map(id), new.map(id))
    }

    /// Groups an edit script into hunks, in order.
    private static func hunks(_ script: (removed: Set<Int>, inserted: Set<Int>), oldCount: Int, newCount: Int) -> [Hunk] {
        var result: [Hunk] = []
        var i = 0, j = 0
        while i < oldCount || j < newCount {
            let oldStart = i, newStart = j
            while (i < oldCount && script.removed.contains(i)) || (j < newCount && script.inserted.contains(j)) {
                if i < oldCount, script.removed.contains(i) { i += 1 }
                if j < newCount, script.inserted.contains(j) { j += 1 }
            }
            if i > oldStart || j > newStart {
                result.append(Hunk(old: oldStart ..< i, new: newStart ..< j))
            } else {
                i += 1
                j += 1
            }
        }
        return result
    }

    /// Myers' diff (indices of `a` removed, of `b` inserted), or `nil` when
    /// it needs more than `maxEdits` edits or uses up `budget`. Its work grows with the number
    /// of edits, not with the square of the length, so a large reordering
    /// gives up quickly instead of stalling.
    static func editScript(_ sides: ([Int], [Int]), maxEdits: Int, budget: inout Int) -> (removed: Set<Int>, inserted: Set<Int>)? {
        let (a, b) = sides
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
                let snakeStart = x
                while x < n, y < m, a[x] == b[y] { x += 1; y += 1 }
                budget -= 1 + x - snakeStart
                guard budget > 0 else { return nil }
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
