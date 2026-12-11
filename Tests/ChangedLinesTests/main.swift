//
//  ChangedLinesTests — which lines the external-change highlight marks (#32).
//

import Foundation

var passed = 0
var failed = 0

func expect(_ condition: Bool, _ name: String) {
    if condition {
        passed += 1
    } else {
        failed += 1
        print("FAIL  \(name)")
    }
}

/// The marked text of each changed run, for readable expectations.
func changedText(_ old: String, _ new: String) -> [String] {
    guard let lines = ChangedLines.between(old, new) else { return [] }
    return lines.changed.map { (new as NSString).substring(with: $0) }
}

expect(ChangedLines.between("a\nb\n", "a\nb\n") == nil, "no change marks nothing")

expect(changedText("a\nb\n", "a\nb\nc\n") == ["c"], "an appended line is marked")
expect(changedText("a\nb", "a\nb\nc") == ["c"], "an appended line without a final newline")
expect(changedText("a\nb\n", "x\na\nb\n") == ["x"], "a prepended line is marked")
expect(changedText("a\nb\nc\n", "a\nB\nc\n") == ["B"], "a changed one-letter line")
expect(changedText("a\nb\nc\nd\n", "a\nB\nC\nd\n") == ["B", "C"], "changes on consecutive lines stay apart")
expect(changedText("a\nb\nc\nd\ne\n", "A\nb\nc\nd\nE\n") == ["A", "E"], "separate changes are separate runs")
expect(changedText("a\n\nc\n", "a\nx\n\nc\n") == ["x"], "empty lines align")

do {
    let lines = ChangedLines.between("a\nb\nc\n", "a\nc\n")
    expect(lines?.changed.isEmpty == true, "a removed line marks no text")
    expect(lines?.removedLines == [2], "a removed line marks where it was")
}
do {
    let new = "a\nb\n"
    let lines = ChangedLines.between("a\nb\nc\nd\n", new)
    expect(lines?.removedLines == [(new as NSString).length], "lines removed at the end mark the end")
}
do {
    let lines = ChangedLines.between("a\nb\nc\n", "a\nB\n")
    expect(lines?.changed.count == 1, "a replacement marks the new line")
    expect(lines?.removedLines.isEmpty == true && lines?.removedText.isEmpty == true, "a replacement has no separate removal mark")
}


// MARK: - Within a line

expect(changedText("the quick fox\n", "the slow fox\n") == ["slow"], "a replaced word is marked, not its line")
expect(changedText("Some plain words.", "Some **plain** words.") == ["**", "**"], "added markers are marked")
expect(changedText("- [ ] Measure", "- [x] Measure") == ["x"], "a ticked box marks the x")
expect(changedText("a11\n", "changed\n") == ["changed"], "letters kept by chance join the change")
do {
    let lines = ChangedLines.between("hello brave world", "hello world")
    expect(lines?.changed.isEmpty == true, "a removed word marks no text")
    expect(lines?.removedText == [6], "a removed word marks where it was")
}
do {
    let new = "a😃b"
    let ranges = ChangedLines.between("a😀b", new)?.changed ?? []
    expect(ranges == [NSRange(location: 1, length: 2)], "an emoji is marked whole, not half a surrogate pair")
}
expect(changedText("안녕하세요 세계", "안녕하세요 우주") == ["우주"], "Korean words are compared by syllable")


// MARK: - Groups of replaced lines

do {
    // Ten long lines (~12,000 characters each) all replaced: the work
    // budget runs out and the lines are marked whole, quickly.
    var seed: UInt64 = 1
    func words(_ count: Int) -> String {
        let vocabulary = ["the", "agent", "writes", "plan", "file", "reader", "quick", "slow", "note", "line"]
        return (0 ..< count).map { _ in
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return vocabulary[Int(seed >> 33) % vocabulary.count]
        }.joined(separator: " ")
    }
    let old = (0 ..< 10).map { _ in words(2000) }.joined(separator: "\n")
    let new = (0 ..< 10).map { _ in words(2000) }.joined(separator: "\n")
    let start = Date()
    let lines = ChangedLines.between("head\n" + old + "\ntail", "head\n" + new + "\ntail")
    expect(Date().timeIntervalSince(start) < 2, "long replaced lines compare within the work budget")
    expect(lines?.changed.isEmpty == false, "long replaced lines are still marked")
}

expect(changedText("- Implement the quick reload\nThe brave new world.\n",
                   "- Implement the slow reload\n- Highlight changes\nThe new world.\n")
       == ["slow", "- Highlight changes"],
       "an added line between two edited ones is marked alone")
do {
    let old = "keep\nThe brave new world.\nA line that goes away.\nLast line.\n"
    let new = "keep\nThe new world.\nLast line.\n"
    let lines = ChangedLines.between(old, new)
    expect(lines?.changed.isEmpty == true, "an edit and a removed line mark no text")
    expect(lines?.removedText == [9], "the removed word is marked in its line")
    expect(lines?.removedLines == [(new as NSString).range(of: "Last").location],
           "the removed line is marked between lines, not inside one")
}
expect(changedText("a\nb\n", "a\nb\nc\nd\n") == ["c", "d"], "added lines are marked one by one, without their newlines")



do {
    // Reader: soft breaks join lines into one paragraph, so an added
    // blank line splits it. Only the new words are marked.
    let old = "first line second line third line fourth line"
    let new = "first line second line new line from the agent\nthird line fourth line appended at the end"
    let marked = changedText(old, new)
    expect(!marked.contains { $0.contains("third") }, "text moved to the next line by a split isn't marked")
    expect(marked.joined().contains("from the agent") && marked.joined().contains("appended at the end"),
           "the words added around a split are marked")
}


// MARK: - Marks across a replacement (Reader translation)

do {
    var lines = ChangedLines()
    lines.changed = [NSRange(location: 2, length: 3), NSRange(location: 20, length: 2)]
    lines.removedText = [30]
    lines.removedLines = [0, 40]
    // Replace 10..<15 (no mark in it) with 8 characters: later marks move by 3.
    let after = lines.replacing(NSRange(location: 10, length: 5), withLength: 8)
    expect(after.changed == [NSRange(location: 2, length: 3), NSRange(location: 23, length: 2)],
           "marks after a replacement move with it")
    expect(after.removedText == [33] && after.removedLines == [0, 43], "removal marks move too")
}
do {
    var lines = ChangedLines()
    lines.changed = [NSRange(location: 12, length: 2)]
    // The marked word's paragraph 10..<20 becomes a 30-character translation.
    let after = lines.replacing(NSRange(location: 10, length: 10), withLength: 30)
    expect(after.changed == [NSRange(location: 10, length: 30)], "a translated paragraph with a mark is marked whole")
}
do {
    var lines = ChangedLines()
    lines.removedText = [15]
    let after = lines.replacing(NSRange(location: 10, length: 10), withLength: 4)
    expect(after.changed == [NSRange(location: 10, length: 4)] && after.removedText.isEmpty,
           "a removal inside a translated paragraph marks the translation")
}


// MARK: - Review fixes (CodeRabbit on #75)

do {
    let old = (1...12).map { "line \($0)" }.joined(separator: "\n")
    let new = String(repeating: "\n", count: 11)
    expect(ChangedLines.between(old, new)?.removedLines.count == 12, "a rewrite into blank lines marks each blank line")
}
do {
    let long = String(repeating: "x", count: 200_000)
    let old = (["head"] + Array(repeating: long, count: 10) + ["tail"]).joined(separator: "\n")
    let new = (["head"] + (1...10).map { "short \($0)" } + ["tail"]).joined(separator: "\n")
    let start = Date()
    let lines = ChangedLines.between(old, new)
    expect(lines?.changed.count == 12, "an outgoing text over the size limit marks the new one whole")
    expect(Date().timeIntervalSince(start) < 2, "an oversized outgoing text isn't compared")
}
do {
    // Reader: "plain words" → "**plain** words!": text and style change.
    let old = [ChangedLines.Line(key: "plain words\u{0}r", text: "plain words", style: "r;")]
    let new = [ChangedLines.Line(key: "plain words!\u{0}b r", text: "plain words!", style: "b;r;")]
    let lines = ChangedLines.between(oldLines: old, newLines: new)
    expect(lines?.changed == [NSRange(location: 0, length: 12)], "a line restyled and edited is marked whole")
}
do {
    // Reader: a bold span moved, same text and faces.
    let old = [ChangedLines.Line(key: "abcd\u{0}0+1b;1+1r;2+2b;", text: "abcd", style: "b;r;b;")]
    let new = [ChangedLines.Line(key: "abcd\u{0}0+2b;2+1r;3+1b;", text: "abcd", style: "b;r;b;")]
    let lines = ChangedLines.between(oldLines: old, newLines: new)
    expect(lines?.changed == [NSRange(location: 0, length: 4)], "a moved bold span marks its line")
}

// MARK: - Blank lines

do {
    let lines = ChangedLines.between("a\nfoo\nb", "a\n\nb")
    expect(lines?.removedLines == [2], "a line cleared to empty marks its place")
}
do {
    let lines = ChangedLines.between("a\nb", "a\n\nb")
    expect(lines?.removedLines == [2], "an added blank line marks its place")
}

do {
    // A long file with scattered one-word edits is still aligned.
    var lines = (1...20_000).map { "line \($0) of the plan" }
    let old = lines.joined(separator: "\n")
    for index in stride(from: 100, to: 20_000, by: 200) { lines[index] = "line \(index + 1) of the PLAN" }
    let start = Date()
    let changed = ChangedLines.between(old, lines.joined(separator: "\n"))?.changed.count ?? 0
    expect(changed == 100, "scattered edits in a long file are all marked")
    expect(Date().timeIntervalSince(start) < 2, "scattered edits in a long file compare quickly")
}

do {
    let new = "한글\n줄 하나 더\n😀 emoji\n"
    let ranges = ChangedLines.between("한글\n", new)?.changed ?? []
    expect(ranges.map { (new as NSString).substring(with: $0) } == ["줄 하나 더", "😀 emoji"],
           "ranges are UTF-16 in the new text")
}

do {
    let old = (1...40).map { "line \($0)" }.joined(separator: "\n")
    let new = (1...40).map { "other \($0)" }.joined(separator: "\n")
    expect(changedText(old, new).count == 40, "a rewrite of most of the text marks every line")
    expect(changedText("one", "two") == ["two"], "a short file's only line is still marked")
}

do {
    let big = String(repeating: "x\n", count: ChangedLines.maxLength)
    expect(ChangedLines.between(big, big + "y")?.changed.count == ChangedLines.maxLength + 1,
           "texts over the size limit are marked whole")
}

do {
    let old = (1...3000).map { "a\($0)" }.joined(separator: "\n")
    var newLines = (1...3000).map { "a\($0)" }
    newLines[10] = "changed"
    newLines[2990] = "changed too"
    let new = newLines.joined(separator: "\n")
    let start = Date()
    expect(changedText(old, new) == ["changed", "changed too"], "far-apart changes in a long file")
    expect(Date().timeIntervalSince(start) < 2, "a long file compares quickly")
}

do {
    let lines = (1...20_000).map { "line \($0)" }
    let text = lines.joined(separator: "\n")
    let start = Date()
    expect(ChangedLines.between(text, lines.reversed().joined(separator: "\n"))?.changed.count == 20_000,
           "a reordered long file is marked whole")
    expect(ChangedLines.between(text, lines.shuffled().joined(separator: "\n"))?.changed.count == 20_000,
           "a shuffled long file is marked whole")
    expect(Date().timeIntervalSince(start) < 2, "a reordered long file gives up quickly")
}

do {
    let big = (1...8000).map { "x\($0)" }
    let new = big.prefix(20).joined(separator: "\n")
    let lines = ChangedLines.between(big.joined(separator: "\n"), new)
    expect(lines?.removedLines == [(new as NSString).length], "a large removal still marks where it was")
}

print("\n\(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
