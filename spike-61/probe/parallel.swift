// Does running several sessions at once go faster than one?
// swiftc -O parallel.swift -o /tmp/par && /tmp/par <file> <source> <target> <sessions>
import Foundation
import Translation

let args = CommandLine.arguments
let text = try String(contentsOfFile: args[1], encoding: .utf8)
let source = Locale.Language(identifier: args[2])
let target = Locale.Language(identifier: args[3])
let sessions = Int(args[4])!
let paragraphs = text.components(separatedBy: "\n\n").map { $0.replacingOccurrences(of: "\n", with: " ") }.filter { !$0.hasPrefix("```") && $0.contains { $0.isLetter } }
let start = Date()
let counts = await withTaskGroup(of: Int.self) { group in
    for worker in 0..<sessions {
        group.addTask {
            let session = TranslationSession(installedSource: source, target: target)
            let mine = paragraphs.enumerated().filter { $0.offset % sessions == worker }.map { TranslationSession.Request(sourceText: $0.element, clientIdentifier: "\($0.offset)") }
            return ((try? await session.translations(from: mine)) ?? []).count
        }
    }
    var all: [Int] = []
    for await count in group { all.append(count) }
    return all
}
let total = Date().timeIntervalSince(start)
let characters = paragraphs.reduce(0) { $0 + $1.count }
print(String(format: "%d sessions: %d paragraphs (%@), %.2f s, %.0f chars/s", sessions, paragraphs.count, counts.map(String.init).joined(separator: "+"), total, Double(characters) / total))
