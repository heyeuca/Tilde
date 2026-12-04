//
//  ReaderTranslator.swift
//  Tilde
//
//  The only file that imports Translation.
//

import SwiftUI
import Translation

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
    /// The last go stopped on an error with part of the document done;
    /// choosing the same language again carries on.
    private(set) var isIncomplete = false
    /// Drives `.translationTask`.
    private(set) var request: Request?

    @ObservationIgnored weak var reader: ReaderView.Coordinator?
    @ObservationIgnored private var detectionToken = 0
    @ObservationIgnored private var serial = 0

    /// Blocks asked for at a time. Small, so the next lot can follow the
    /// reader's scrolling: the system translates about 200 characters a
    /// second, and small lots cost nothing extra (measured for #61).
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
        isIncomplete = false
        guard #available(macOS 15.0, *) else { return }

        // Off the main thread: recognizing a long document takes about
        // 100 ms, and every Reader render gets here. The last offer stays
        // up meanwhile, so a font-size change doesn't blink the button.
        Task {
            let detection = await Task.detached(priority: .userInitiated) {
                ReaderLanguage.detect(in: units)
            }.value
            guard token == detectionToken else { return }
            guard let detection,
                  detection.confidence >= ReaderLanguage.confidenceThreshold,
                  !ReaderLanguage.isRead(detection.language),
                  !ReaderLanguage.isRightToLeft(detection.language)
            else {
                source = nil
                targets = []
                return
            }

            var supported: [Locale.Language] = []
            let availability = LanguageAvailability()
            for candidate in ReaderLanguage.candidateTargets(for: detection.language) {
                let status = await availability.status(from: detection.language, to: candidate)
                if status != .unsupported { supported.append(candidate) }
            }
            guard token == detectionToken else { return }
            source = detection.language
            targets = supported
        }
    }

    /// `closing` left the window. A Reader opened since then has already
    /// taken over, and its offer stands.
    func readerClosed(_ closing: ReaderView.Coordinator) {
        guard reader == nil || reader === closing else { return }
        detectionToken += 1
        request = nil
        active = nil
        isWorking = false
        isIncomplete = false
        source = nil
        targets = []
    }

    // MARK: - From the menus

    func translate(to target: Locale.Language) {
        guard let source, active != target || isIncomplete else { return }
        if active == target {
            // Carrying on after an error: what's translated stays.
            reader?.forgetUnansweredUnits()
        } else if active != nil {
            // Switching languages starts again from the original.
            reader?.restoreOriginal()
        }
        isIncomplete = false
        serial += 1
        active = target
        isWorking = true
        request = Request(source: source, target: target, serial: serial)
    }

    func viewOriginal() {
        guard active != nil else { return }
        request = nil
        active = nil
        isWorking = false
        isIncomplete = false
        reader?.restoreOriginal()
    }

    // MARK: - Translating

    /// Runs inside `.translationTask`, which hands over a session for the
    /// current request and cancels this when the request changes.
    @available(macOS 15.0, *)
    fileprivate func run(_ session: TranslationSession) async {
        guard let request else { return }
        guard let reader else {
            // Reader went away between the click and the session.
            viewOriginal()
            return
        }
        let serial = request.serial
        var isCurrent: Bool { !Task.isCancelled && self.request?.serial == serial }

        // Carrying on after an error: blocks from the earlier go are showing.
        let hadProgress = reader.hasTranslatedUnits
        var applied = 0
        do {
            // Shows the system's download sheet when a language isn't
            // installed; throws if the reader cancels it.
            try await session.prepareTranslation()

            while isCurrent {
                let batch = reader.nextTranslationBatch(limit: Self.batchSize)
                if batch.isEmpty { break }
                if #available(macOS 26.4, *) {
                    // One block per call: `translate(batch:)` drops the
                    // attributes (measured on macOS 27.2), and it's no
                    // faster than single calls.
                    for item in batch {
                        let response = try await session.translate(Self.attributedText(of: item.unit))
                        guard isCurrent else { return }
                        reader.applyTranslation(Self.runs(from: response, for: item.unit), toUnit: item.id)
                        applied += 1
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
                        reader.applyTranslation(Self.runs(from: response, for: unit), toUnit: id)
                        applied += 1
                    }
                }
            }
        } catch {
            // Nothing translated (the download was cancelled, say): stay on
            // the original, with no banner.
            if applied == 0, !hadProgress, isCurrent { viewOriginal() }
            // Part of it is done: leave that, and let the same language
            // be chosen again to carry on.
            else if isCurrent { isIncomplete = true }
        }
        guard self.request?.serial == serial else { return }
        isWorking = false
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
                // Back on the original: the configuration stays, and
                // `run` stops by itself when the request is gone.
                guard let request else { return }
                if configuration?.source == request.source, configuration?.target == request.target {
                    // The same languages as last time (translate, View
                    // Original, translate again): a configuration equal
                    // to the last one doesn't start the task again, so
                    // the one in place is invalidated instead.
                    configuration?.invalidate()
                } else {
                    configuration = TranslationSession.Configuration(source: request.source, target: request.target)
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
            .disabled(translation.active == target && !translation.isIncomplete)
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
