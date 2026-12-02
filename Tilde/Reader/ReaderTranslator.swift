//
//  ReaderTranslator.swift
//  Tilde
//
//  SPIKE #61 — not for merge. The only file that imports Translation.
//

import SwiftUI
import Translation
import os

/// One window's Reader translation (#61): what can be offered, what is
/// showing, and the loop that feeds blocks to the system's on-device
/// translator. Lives in `EditorView`; Reader's coordinator registers
/// itself while Reader is open.
///
/// The type exists on every macOS Tilde runs on, but nothing is ever
/// offered below macOS 15, where the batch API doesn't exist.
@Observable
final class ReaderTranslation {
    struct Request: Equatable {
        var source: Locale.Language
        var target: Locale.Language
        /// Tells one go from the next, so results that arrive late are dropped.
        var serial: Int
    }

    /// The document's language, when it's one the reader doesn't read.
    private(set) var source: Locale.Language?
    /// The reader's preferred languages the system can translate into.
    private(set) var targets: [Locale.Language] = []
    /// The language showing, or on its way.
    private(set) var active: Locale.Language?
    private(set) var isWorking = false
    /// Drives `.translationTask`.
    private(set) var request: Request?

    @ObservationIgnored weak var reader: ReaderView.Coordinator?
    @ObservationIgnored private var detectionToken = 0
    @ObservationIgnored private var serial = 0
    @ObservationIgnored private var startedAt = Date()

    static let log = Logger(subsystem: "co.euca.Tilde", category: "translate")

    /// Blocks per `translate(batch:)` call. Small, so the next call can
    /// follow the reader's scrolling: the system translates about 200
    /// characters a second and calls cost nothing extra (spike-61/REPORT.md).
    static let batchSize = 4

    var isOffered: Bool { source != nil && !targets.isEmpty }

    static func name(of language: Locale.Language) -> String {
        Locale.current.localizedString(forIdentifier: language.minimalIdentifier) ?? language.minimalIdentifier
    }

    // MARK: - From Reader

    /// A rendering was installed: it shows the original, so any translation
    /// is over, and the offer is worked out again for the new text.
    func documentRendered(_ units: [MarkdownRenderer.TranslationUnit]) {
        detectionToken += 1
        let token = detectionToken
        request = nil
        active = nil
        isWorking = false
        source = nil
        targets = []
        guard #available(macOS 15.0, *) else { return }

        let detectStart = Date()
        guard let detection = ReaderLanguage.detect(in: units) else { return }
        let spikeTarget = UserDefaults.standard.string(forKey: "SpikeTranslateTo")
        Self.log.notice("""
            detect \(detection.language.minimalIdentifier, privacy: .public) \
            \(detection.confidence, format: .fixed(precision: 2), privacy: .public) \
            second \(detection.second?.language ?? "-", privacy: .public) \
            \(detection.second?.confidence ?? 0, format: .fixed(precision: 2), privacy: .public) \
            units \(units.count, privacy: .public) \
            in \(Date().timeIntervalSince(detectStart) * 1000, format: .fixed(precision: 1), privacy: .public) ms
            """)
        guard detection.confidence >= ReaderLanguage.confidenceThreshold else { return }
        var candidates = ReaderLanguage.candidateTargets(for: detection.language)
        if let spikeTarget {
            // SPIKE: offer this language whatever the preferred languages are.
            let forced = Locale.Language(identifier: spikeTarget)
            candidates.removeAll { $0.minimalIdentifier == forced.minimalIdentifier }
            candidates.insert(forced, at: 0)
        } else if ReaderLanguage.isRead(detection.language) {
            return
        }

        Task {
            var supported: [Locale.Language] = []
            let availability = LanguageAvailability()
            for candidate in candidates {
                let status = await availability.status(from: detection.language, to: candidate)
                Self.log.notice("status \(detection.language.minimalIdentifier, privacy: .public)→\(candidate.minimalIdentifier, privacy: .public) \(String(describing: status), privacy: .public)")
                if status != .unsupported { supported.append(candidate) }
            }
            guard token == detectionToken else { return }
            source = detection.language
            targets = supported

            // SPIKE: scroll and translate without a click, for measuring.
            if spikeTarget != nil, let first = supported.first {
                try? await Task.sleep(for: .milliseconds(600))
                guard token == detectionToken else { return }
                let fraction = UserDefaults.standard.double(forKey: "SpikeScrollFraction")
                if fraction > 0 { reader?.spikeScroll(toFraction: fraction) }
                translate(to: first)
            }
        }
    }

    func readerClosed() {
        detectionToken += 1
        request = nil
        active = nil
        isWorking = false
        source = nil
        targets = []
    }

    // MARK: - From the menus

    func translate(to target: Locale.Language) {
        guard let source, active != target else { return }
        // Switching languages starts again from the original.
        if active != nil { reader?.restoreOriginal() }
        serial += 1
        startedAt = Date()
        active = target
        isWorking = true
        request = Request(source: source, target: target, serial: serial)
    }

    func viewOriginal() {
        guard active != nil else { return }
        request = nil
        active = nil
        isWorking = false
        reader?.restoreOriginal()
    }

    // MARK: - Translating

    /// Runs inside `.translationTask`, which hands over a session for the
    /// current request and cancels this when the request changes.
    @available(macOS 15.0, *)
    fileprivate func run(_ session: TranslationSession) async {
        guard let request, let reader else { return }
        let serial = request.serial
        var isCurrent: Bool { !Task.isCancelled && self.request?.serial == serial }
        func elapsed() -> Double { Date().timeIntervalSince(startedAt) }

        let inView = reader.visibleUnitIDs()
        var inViewLeft = inView
        var applied = 0
        do {
            // Shows the system's download sheet when a language isn't
            // installed; throws if the reader cancels it.
            try await session.prepareTranslation()
            Self.log.notice("home \(NSHomeDirectory(), privacy: .public) sandbox \(ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] ?? "none", privacy: .public)")
                        Self.log.notice("prepared at \(elapsed(), format: .fixed(precision: 2), privacy: .public) s, in view \(inView.count, privacy: .public)")

            func applyResponse(_ response: TranslationSession.Response, id: Int, unit: MarkdownRenderer.TranslationUnit) {
                reader.applyTranslation(Self.runs(from: response, for: unit), toUnit: id)
                applied += 1
                if applied % 500 == 0 {
                    Self.log.notice("\(applied, privacy: .public) blocks at \(elapsed(), format: .fixed(precision: 2), privacy: .public) s; \(reader.swapSummary(), privacy: .public)")
                }
                if applied == 1 {
                    Self.log.notice("first block at \(elapsed(), format: .fixed(precision: 2), privacy: .public) s")
                }
                if inViewLeft.remove(id) != nil, inViewLeft.isEmpty {
                    Self.log.notice("in view done at \(elapsed(), format: .fixed(precision: 2), privacy: .public) s (\(inView.count, privacy: .public) blocks)")
                }
            }

            while isCurrent {
                let batch = reader.nextTranslationBatch(limit: Self.batchSize)
                if batch.isEmpty { break }
                if #available(macOS 26.4, *), !UserDefaults.standard.bool(forKey: "SpikePlainText") {
                    // One block per call: `translate(batch:)` drops the
                    // attributes (measured on macOS 27.2), and it's no
                    // faster than single calls.
                    for item in batch {
                        let response = try await session.translate(Self.attributedText(of: item.unit))
                        guard isCurrent else { return }
                        applyResponse(response, id: item.id, unit: item.unit)
                    }
                } else {
                    let requests = batch.map {
                        TranslationSession.Request(sourceText: $0.unit.runs.map(\.text).joined(), clientIdentifier: String($0.id))
                    }
                    for try await response in session.translate(batch: requests) {
                        guard isCurrent else { return }
                        guard let id = response.clientIdentifier.flatMap({ Int($0) }),
                              let unit = batch.first(where: { $0.id == id })?.unit
                        else { continue }
                        applyResponse(response, id: id, unit: unit)
                    }
                }
            }
        } catch {
            Self.log.notice("error after \(applied, privacy: .public) blocks: \(String(describing: error), privacy: .public)")
            // Nothing translated (the download was cancelled, say): stay on
            // the original, with no banner.
            if applied == 0, isCurrent { viewOriginal() }
        }
        guard self.request?.serial == serial else { return }
        isWorking = false
        Self.log.notice("done \(applied, privacy: .public) blocks at \(elapsed(), format: .fixed(precision: 2), privacy: .public) s; \(reader.swapSummary(), privacy: .public)")

        // SPIKE: `-SpikeRoundTrip YES` goes straight back to the original
        // and checks the text is exactly what was rendered.
        if UserDefaults.standard.bool(forKey: "SpikeRoundTrip") {
            let start = Date()
            viewOriginal()
            Self.log.notice("view original in \(Date().timeIntervalSince(start) * 1000, format: .fixed(precision: 1), privacy: .public) ms, matches rendering: \(reader.spikeMatchesOriginal(), privacy: .public); \(reader.swapSummary(), privacy: .public)")
        }
    }

    /// macOS 26.4 translates attributed text: bold, italic and links come
    /// back on the right words, and inline code and raw HTML are marked to
    /// be left alone. Before that only plain strings go in.
    @available(macOS 26.4, *)
    private static func attributedText(of unit: MarkdownRenderer.TranslationUnit) -> AttributedString {
        var text = AttributedString()
        for run in unit.runs {
            var piece = AttributedString(run.text)
            piece.inlinePresentationIntent = run.inline
            piece.link = run.link
            if MarkdownRenderer.isVerbatim(run) { piece.translation.skipsTranslation = true }
            text.append(piece)
        }
        return text
    }

    @available(macOS 15.0, *)
    private static func runs(from response: TranslationSession.Response, for unit: MarkdownRenderer.TranslationUnit) -> [MarkdownRenderer.InlineRun] {
        if #available(macOS 26.4, *), let attributed = response.attributedTargetText {
            return attributed.runs.map {
                (String(attributed[$0.range].characters), $0.inlinePresentationIntent, $0.link, nil)
            }
        }
        // Plain strings: the block keeps its own style (heading, list item)
        // and loses what was inside it — emphasis, links, inline code.
        return [(response.targetText, nil, nil, nil)]
    }
}

// MARK: - SwiftUI wiring

@available(macOS 15.0, *)
private struct ReaderTranslationTask: ViewModifier {
    var translation: ReaderTranslation
    @State private var configuration: TranslationSession.Configuration?

    func body(content: Content) -> some View {
        content
            .onChange(of: translation.request) { _, request in
                configuration = request.map {
                    // SPIKE: `-SpikeLowLatency YES` asks for the smaller,
                    // faster models (macOS 26.4 defaults to high fidelity).
                    if #available(macOS 26.4, *), UserDefaults.standard.bool(forKey: "SpikeLowLatency") {
                        return TranslationSession.Configuration(source: $0.source, target: $0.target, preferredStrategy: .lowLatency)
                    }
                    return TranslationSession.Configuration(source: $0.source, target: $0.target)
                }
            }
            .translationTask(configuration) { session in
                await translation.run(session)
            }
    }
}

extension View {
    /// Hosts the system translation session for `translation`. Does
    /// nothing below macOS 15.
    @ViewBuilder
    func readerTranslationTask(_ translation: ReaderTranslation) -> some View {
        if #available(macOS 15.0, *) {
            modifier(ReaderTranslationTask(translation: translation))
        } else {
            self
        }
    }
}

/// The translate menu's items, shared by the title-bar button and
/// View → Translation.
struct ReaderTranslationMenuItems: View {
    var translation: ReaderTranslation

    var body: some View {
        ForEach(translation.targets, id: \.maximalIdentifier) { target in
            let name = ReaderTranslation.name(of: target)
            Button(String(localized: "Translate to \(name)")) {
                translation.translate(to: target)
            }
            .disabled(translation.active == target)
        }
        if translation.active != nil {
            Button("View Original") {
                translation.viewOriginal()
            }
        }
        Divider()
        Button("Preferred Languages…") {
            if let url = URL(string: "x-apple.systempreferences:com.apple.Localization-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        }
    }
}

struct ReaderTranslationFocusedValueKey: FocusedValueKey {
    typealias Value = ReaderTranslation
}

extension FocusedValues {
    /// The frontmost window's translation, while its Reader is showing a
    /// document that can be translated; nil otherwise.
    var readerTranslation: ReaderTranslation? {
        get { self[ReaderTranslationFocusedValueKey.self] }
        set { self[ReaderTranslationFocusedValueKey.self] = newValue }
    }
}
