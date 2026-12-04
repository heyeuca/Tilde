//
//  ReaderLanguage.swift
//  Tilde
//

import Foundation
import NaturalLanguage

/// Works out what language a rendered document is written in, and whether
/// the reader already reads it (#61).
nonisolated enum ReaderLanguage {
    /// How much prose is sampled. Detection settles long before this.
    static let sampleLimit = 20_000

    /// Below this the document counts as mixed or unknown and no
    /// translation is offered.
    static let confidenceThreshold = 0.6

    struct Detection {
        var language: Locale.Language
        var confidence: Double
    }

    /// The dominant language of the units' prose. Inline code and raw
    /// HTML are left out, and code blocks and frontmatter keys never
    /// become units.
    ///
    /// Each block is recognized on its own and votes with its size:
    /// `NLLanguageRecognizer` settles on a long string's opening lines, so
    /// one pass over the whole text reported a Chinese README as Japanese
    /// because its first paragraph is a row of language names.
    static func detect(in units: [MarkdownRenderer.TranslationUnit]) -> Detection? {
        let recognizer = NLLanguageRecognizer()
        var votes: [String: Double] = [:]
        var total = 0.0
        var sampled = 0
        for unit in units {
            let text = unit.runs.filter { !MarkdownRenderer.isVerbatim($0) }.map(\.text).joined()
            guard text.contains(where: \.isLetter) else { continue }
            recognizer.reset()
            recognizer.processString(text)
            // UTF-8 bytes, so a line of Chinese counts for about as much
            // as the English line saying the same thing.
            let weight = Double(text.utf8.count)
            for (language, probability) in recognizer.languageHypotheses(withMaximum: 2) {
                votes[language.rawValue, default: 0] += probability * weight
            }
            total += weight
            sampled += text.utf16.count
            if sampled >= sampleLimit { break }
        }
        let ranked = votes.sorted { $0.value > $1.value }
        guard total > 0, let first = ranked.first else { return nil }
        return Detection(
            language: Locale.Language(identifier: first.key),
            confidence: first.value / total
        )
    }

    /// True when `language` is one of the reader's preferred languages.
    /// Compared by language code only: someone who reads Simplified
    /// Chinese isn't offered a translation of Traditional.
    static func isRead(_ language: Locale.Language, preferred: [String] = Locale.preferredLanguages) -> Bool {
        preferred.contains { Locale.Language(identifier: $0).languageCode == language.languageCode }
    }

    /// Arabic, Hebrew and the like. Reader lays every block out left to
    /// right, so these are neither translated from nor into until it can
    /// set a block's direction (#61).
    static func isRightToLeft(_ language: Locale.Language) -> Bool {
        language.characterDirection == .rightToLeft
    }

    /// The reader's preferred languages, one per language code, in order,
    /// without `source` and without right-to-left languages.
    static func candidateTargets(for source: Locale.Language, preferred: [String] = Locale.preferredLanguages) -> [Locale.Language] {
        var seen: Set<Locale.LanguageCode> = []
        var targets: [Locale.Language] = []
        for identifier in preferred {
            // "en-JP" → "en": the region is where the reader lives, not a
            // translation target.
            let full = Locale.Language(identifier: identifier)
            guard let code = full.languageCode, code != source.languageCode, !isRightToLeft(full),
                  seen.insert(code).inserted
            else { continue }
            let script = full.script.map { "-\($0.identifier)" } ?? ""
            targets.append(Locale.Language(identifier: code.identifier + (code.identifier == "zh" ? script : "")))
        }
        return targets
    }
}
