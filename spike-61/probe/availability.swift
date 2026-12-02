// Prints LanguageAvailability status for the pairs Tilde ships in.
// swiftc -O availability.swift -o /tmp/avail && /tmp/avail
import Foundation
import Translation

let langs = ["en", "ko", "ja", "zh-Hans", "zh-Hant", "ar", "he", "fr", "de", "es"]
let availability = LanguageAvailability()
let supported = await availability.supportedLanguages
print("supported:", supported.map(\.minimalIdentifier).sorted().joined(separator: " "))
for source in ["en", "ko", "ja", "zh-Hans"] {
    var row: [String] = []
    for target in langs where target != source {
        let status = await availability.status(from: Locale.Language(identifier: source), to: Locale.Language(identifier: target))
        row.append("\(target)=\(status)")
    }
    print(source, "→", row.joined(separator: " "))
}
print("preferred:", Locale.preferredLanguages)
