// Does attributed text survive each way of asking? (macOS 26.4)
// swiftc -O attributed.swift -o /tmp/attr && /tmp/attr en ko [markdown] [low]
import Foundation
import Translation

let args = CommandLine.arguments
let low = args.count > 4 && args[4] == "low"
let session = TranslationSession(installedSource: Locale.Language(identifier: args[1]), target: Locale.Language(identifier: args[2]), preferredStrategy: low ? .lowLatency : .highFidelity)
let markdown = args.count > 3 && !args[3].isEmpty ? args[3] : "Run `swift build` in the **project folder**, then open [the app](https://example.com)."
print("strategy:", low ? "lowLatency" : "highFidelity")

func describe(_ label: String, _ response: TranslationSession.Response) {
    print(label, "→", response.targetText)
    guard let out = response.attributedTargetText else { print("   attributedTargetText: nil"); return }
    for run in out.runs {
        print("   ", String(out[run.range].characters).debugDescription,
              "inline:", run.inlinePresentationIntent?.rawValue ?? 0,
              "link:", run.link?.absoluteString ?? "-",
              "skip:", run.translation.skipsTranslation ?? false)
    }
}

// Built by hand from runs, the way Reader does it.
let parsed = try AttributedString(markdown: markdown)
var built = AttributedString()
for run in parsed.runs {
    var piece = AttributedString(String(parsed[run.range].characters))
    piece.inlinePresentationIntent = run.inlinePresentationIntent
    piece.link = run.link
    if run.inlinePresentationIntent?.contains(.code) == true { piece.translation.skipsTranslation = true }
    built.append(piece)
}
do {
    describe("single, parsed ", try await session.translate(parsed))
    describe("single, built  ", try await session.translate(built))
    for try await response in session.translate(batch: [.init(sourceText: built, clientIdentifier: "0")]) {
        describe("batch,  built  ", response)
    }
    let all = try await session.translations(from: [.init(sourceText: built, clientIdentifier: "0")])
    describe("translations() ", all[0])
} catch { print("error:", error) }
