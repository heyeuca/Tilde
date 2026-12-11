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
expect(changedText("a\nb\nc\n", "a\nB\nc\n") == ["B"], "a changed line is marked whole")
expect(changedText("a\nb\nc\nd\n", "a\nB\nC\nd\n") == ["B\nC"], "consecutive changes are one run")
expect(changedText("a\nb\nc\nd\ne\n", "A\nb\nc\nd\nE\n") == ["A", "E"], "separate changes are separate runs")
expect(changedText("a\n\nc\n", "a\nx\n\nc\n") == ["x"], "empty lines align")

do {
    let lines = ChangedLines.between("a\nb\nc\n", "a\nc\n")
    expect(lines?.changed.isEmpty == true, "a removed line marks no text")
    expect(lines?.deletedAt == [2], "a removed line marks where it was")
}
do {
    let new = "a\nb\n"
    let lines = ChangedLines.between("a\nb\nc\nd\n", new)
    expect(lines?.deletedAt == [(new as NSString).length], "lines removed at the end mark the end")
}
do {
    let lines = ChangedLines.between("a\nb\nc\n", "a\nB\n")
    expect(lines?.changed.count == 1, "a replacement marks the new line")
    expect(lines?.deletedAt.isEmpty == true, "a replacement has no separate removal mark")
}

do {
    let new = "한글\n줄 하나 더\n😀 emoji\n"
    let ranges = ChangedLines.between("한글\n", new)?.changed ?? []
    expect(ranges.map { (new as NSString).substring(with: $0) } == ["줄 하나 더\n😀 emoji"],
           "ranges are UTF-16 in the new text")
}

do {
    let old = (1...40).map { "line \($0)" }.joined(separator: "\n")
    let new = (1...40).map { "other \($0)" }.joined(separator: "\n")
    expect(ChangedLines.between(old, new) == nil, "a rewrite of most of the text isn't marked")
    expect(changedText("one", "two") == ["two"], "a short file's only line is still marked")
}

do {
    let big = String(repeating: "x\n", count: ChangedLines.maxLength)
    expect(ChangedLines.between(big, big + "y") == nil, "texts over the size limit aren't compared")
}

do {
    let old = (1...3000).map { "a\($0)" }.joined(separator: "\n")
    var newLines = (1...3000).map { "a\($0)" }
    newLines[10] = "changed"
    newLines[2990] = "changed too"
    let new = newLines.joined(separator: "\n")
    let start = Date()
    expect(changedText(old, new) == ["changed", "changed too"], "far-apart changes in a long file")
    expect(Date().timeIntervalSince(start) < 1, "a long file compares quickly")
}

do {
    let lines = (1...20_000).map { "line \($0)" }
    let text = lines.joined(separator: "\n")
    let start = Date()
    expect(ChangedLines.between(text, lines.reversed().joined(separator: "\n")) == nil,
           "a reordered long file counts as a rewrite")
    expect(ChangedLines.between(text, lines.shuffled().joined(separator: "\n")) == nil,
           "a shuffled long file counts as a rewrite")
    expect(Date().timeIntervalSince(start) < 0.5, "a reordered long file gives up quickly")
}

do {
    let big = (1...8000).map { "x\($0)" }
    let new = big.prefix(20).joined(separator: "\n")
    let lines = ChangedLines.between(big.joined(separator: "\n"), new)
    expect(lines?.deletedAt == [(new as NSString).length], "a large removal still marks where it was")
}

print("\n\(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
