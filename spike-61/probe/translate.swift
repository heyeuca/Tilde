// Translates a few strings from the command line with the macOS 26
// TranslationSession(installedSource:target:) init (no SwiftUI host).
// swiftc -O translate.swift -o /tmp/tr && /tmp/tr en ko
import Foundation
import Translation

let args = CommandLine.arguments
let source = Locale.Language(identifier: args.count > 1 ? args[1] : "en")
let target = Locale.Language(identifier: args.count > 2 ? args[2] : "ko")
let session = TranslationSession(installedSource: source, target: target)
print("isReady:", await session.isReady, "canRequestDownloads:", session.canRequestDownloads)

let samples = [
    "Tilde is a quiet text editor for reading and making small edits to Markdown files.",
    "Run `swift build` in the project folder, then open the app.",
    "The **Reader** shows the document rendered; press Esc to go back.",
]
do {
    let start = Date()
    for try await response in session.translate(batch: samples.enumerated().map {
        TranslationSession.Request(sourceText: $0.element, clientIdentifier: "\($0.offset)")
    }) {
        print(String(format: "%.0f ms", Date().timeIntervalSince(start) * 1000), response.clientIdentifier ?? "?", response.targetText)
    }

    // macOS 26.4: attributed text, with inline code marked skipsTranslation.
    var attributed = try AttributedString(markdown: "Run `swift build` in the **project folder**, then open [the app](https://example.com).")
    for run in attributed.runs where run.inlinePresentationIntent?.contains(.code) == true {
        attributed[run.range].translation.skipsTranslation = true
    }
    let response = try await session.translate(attributed)
    print("attributed target:", response.targetText)
    if let out = response.attributedTargetText {
        for run in out.runs {
            print("  run:", String(out[run.range].characters).debugDescription,
                  "inline:", run.inlinePresentationIntent.map { "\($0.rawValue)" } ?? "-",
                  "link:", run.link?.absoluteString ?? "-",
                  "skip:", run.translation.skipsTranslation.map { "\($0)" } ?? "-")
        }
    } else { print("  no attributedTargetText") }
} catch {
    print("error:", error)
}
