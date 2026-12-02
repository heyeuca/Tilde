import AppKit
import NaturalLanguage
for path in CommandLine.arguments.dropFirst() {
    let text = try! String(contentsOfFile: path, encoding: .utf8)
    let rendering = MarkdownRenderer().renderDocument(text)
    let start = Date()
    let d = ReaderLanguage.detect(in: rendering.units)
    let ms = Date().timeIntervalSince(start) * 1000
    print(String(format: "%-22@ %6d bytes %5d units → %@ %.2f, second %@ %.2f, %.1f ms", path.split(separator: "/").last! as CVarArg, text.utf8.count, rendering.units.count,
                 d?.language.minimalIdentifier ?? "-", d?.confidence ?? 0, d?.second?.language ?? "-", d?.second?.confidence ?? 0, ms))
}
