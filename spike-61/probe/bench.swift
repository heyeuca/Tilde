// Document-scale timing from the command line: splits a Markdown file into
// prose paragraphs (fenced code skipped), translates them as one batch or
// in chunks, and prints when results arrive and in what order.
// swiftc -O bench.swift -o /tmp/bench && /tmp/bench <file> <source> <target> [chunk] [low|high]
import Foundation
import Translation

let args = CommandLine.arguments
let text = try String(contentsOfFile: args[1], encoding: .utf8)
let source = Locale.Language(identifier: args[2])
let target = Locale.Language(identifier: args[3])
let chunk = args.count > 4 ? Int(args[4])! : Int.max

var paragraphs: [String] = []
var current: [String] = []
var inFence = false
for line in text.components(separatedBy: "\n") {
    if line.hasPrefix("```") { inFence.toggle(); continue }
    if inFence { continue }
    if line.trimmingCharacters(in: .whitespaces).isEmpty {
        if !current.isEmpty { paragraphs.append(current.joined(separator: " ")); current = [] }
    } else { current.append(line) }
}
if !current.isEmpty { paragraphs.append(current.joined(separator: " ")) }

let strategyName = args.count > 5 ? args[5] : "default"
let session: TranslationSession
switch strategyName {
case "low": session = TranslationSession(installedSource: source, target: target, preferredStrategy: .lowLatency)
case "high": session = TranslationSession(installedSource: source, target: target, preferredStrategy: .highFidelity)
default: session = TranslationSession(installedSource: source, target: target)
}
let preferred = LanguageAvailability().preferredStrategy
print("strategy asked: \(strategyName), session: \(session.preferredStrategy == .lowLatency ? "lowLatency" : "highFidelity"), system preferred: \(preferred == .lowLatency ? "lowLatency" : "highFidelity"), ready: \(await session.isReady)")
if args.count > 6 { for p in paragraphs.prefix(4) { print("  >", (try? await session.translate(p).targetText) ?? "error") } }
let characters = paragraphs.reduce(0) { $0 + $1.count }
print("file \(text.utf8.count) bytes, \(paragraphs.count) paragraphs, \(characters) characters, chunk \(chunk == .max ? "all" : String(chunk))")

func rss() -> Int {
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
    _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count) } }
    return Int(info.resident_size) / 1_048_576
}

let start = Date()
var received = 0
var outOfOrder = 0
var lastID = -1
var marks: [Int: Double] = [:]
let checkpoints: Set<Int> = [1, 15, paragraphs.count / 4, paragraphs.count / 2, paragraphs.count]
var index = 0
do {
    while index < paragraphs.count {
        let end = min(paragraphs.count, chunk == .max ? paragraphs.count : index + chunk)
        let requests = (index..<end).map { TranslationSession.Request(sourceText: paragraphs[$0], clientIdentifier: "\($0)") }
        for try await response in session.translate(batch: requests) {
            received += 1
            let id = Int(response.clientIdentifier ?? "-1")!
            if id < lastID { outOfOrder += 1 }
            lastID = id
            if checkpoints.contains(received) { marks[received] = Date().timeIntervalSince(start) }
        }
        index = end
    }
} catch { print("error after \(received):", error) }
let total = Date().timeIntervalSince(start)
for key in marks.keys.sorted() { print(String(format: "  %5d results at %7.2f s", key, marks[key]!)) }
print(String(format: "total %.2f s, %.0f ms/paragraph, %.0f chars/s, out of order %d, rss %d MB", total, total * 1000 / Double(max(received, 1)), Double(characters) / total, outOfOrder, rss()))
