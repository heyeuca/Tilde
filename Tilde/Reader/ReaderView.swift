//
//  ReaderView.swift
//  Tilde
//

import SwiftUI
import AppKit

/// Read-only rendered Markdown for Reader mode (⌘⇧R).
///
/// Shares the editor's content width, padding, and semantic colors so
/// entering Reader reads as the syntax markers dissolving. Selection,
/// copy, and ⌘F Find come from the underlying `NSTextView` for free.
struct ReaderView: NSViewRepresentable {
    var document: TextDocument
    var fontSize: CGFloat
    /// The document's file URL: its directory anchors relative image and
    /// link paths. Passed in (rather than read off the window) so the
    /// first render can already resolve them.
    var fileURL: URL?
    /// Asks the editor for its reading position (fraction of characters
    /// above the viewport top) so Reader opens at the same place instead of
    /// the top. Read at makeNSView time — the editor is still mounted
    /// underneath — so ANY entry path gets position restore for free.
    var entryFraction: () -> CGFloat = { 0 }
    /// Receives Reader's reading position (fraction of the source above
    /// its top line) when Reader closes, by any path, so the editor can
    /// scroll there. Not called when Reader wasn't scrolled after entry:
    /// the mapping is approximate, and entering and leaving without
    /// scrolling must leave the editor where it was.
    var exitFraction: (CGFloat) -> Void = { _ in }
    /// Called when the user presses Esc to leave Reader.
    var onExit: () -> Void
    /// The window's translation state (#61); Reader's coordinator hands it
    /// the blocks to translate and swaps the results in.
    var translation: ReaderTranslation?

    private var baseURL: URL? { fileURL?.deletingLastPathComponent() }

    func makeNSView(context: Context) -> NSScrollView {
        // Build the TextKit 1 stack explicitly: NSTextTable (used for
        // Markdown tables) is not supported by TextKit 2. The preview is
        // read-only and re-rendered per toggle, so TextKit 1 here is fine;
        // the editor stays on TextKit 2.
        let textStorage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        // Read-only view: non-contiguous layout lets the entry-position
        // scroll estimate the height above its target instead of laying out
        // the whole prefix on the main thread.
        layoutManager.allowsNonContiguousLayout = true
        textStorage.addLayoutManager(layoutManager)
        // Width tracks the view; height is unbounded so the text view grows to
        // fit all content and the scroll view can reach the bottom.
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        container.heightTracksTextView = false
        layoutManager.addTextContainer(container)

        let textView = ExitingTextView(frame: .zero, textContainer: container)
        textView.onExit = onExit
        // The coordinator handles clicks on local and in-document links.
        textView.delegate = context.coordinator
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.drawsBackground = true
        textView.backgroundColor = .textBackgroundColor
        textView.textContainerInset = NSSize(width: EditorTheme.padding, height: EditorTheme.padding)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        // Links open in the user's browser; nothing is editable.
        textView.isAutomaticLinkDetectionEnabled = false
        // Links style themselves in the renderer — link-colored and
        // underlined in the text, but a quiet "+N more" in the metadata
        // header — so the view adds only the pointing hand. The `.link`
        // attribute is what VoiceOver announces, whatever it looks like.
        textView.linkTextAttributes = [.cursor: NSCursor.pointingHand]

        let scrollView = FocusReturningScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = .textBackgroundColor
        scrollView.documentView = textView

        context.coordinator.textView = textView
        context.coordinator.exitFraction = exitFraction
        context.coordinator.translation = translation
        translation?.reader = context.coordinator
        // Render exactly once: relative paths resolve against the passed-in
        // fileURL, so nothing needs to wait for the window (a second render
        // here used to double the entry cost on large documents). The entry
        // scroll is deferred inside render — at this point the view has no
        // window and a zero frame, so a scroll now would be computed against
        // bogus geometry and thrown away one runloop later anyway.
        context.coordinator.render(
            document: document,
            fontSize: fontSize,
            baseURL: baseURL,
            restoringFraction: entryFraction()
        )

        // Re-center the capped content column when the window resizes;
        // updateNSView alone doesn't fire on live resize.
        textView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.viewFrameDidChange(_:)),
            name: NSView.frameDidChangeNotification,
            object: textView
        )

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        (scrollView.documentView as? ExitingTextView)?.onExit = onExit
        context.coordinator.renderIfNeeded(document: document, fontSize: fontSize, baseURL: baseURL)
        context.coordinator.centerContent(in: scrollView)
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        NotificationCenter.default.removeObserver(coordinator)
        coordinator.translation?.readerClosed(coordinator)
        if let fraction = coordinator.exitSourceFraction() { coordinator.exitFraction(fraction) }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, NSTextViewDelegate {
        weak var textView: NSTextView?
        var exitFraction: (CGFloat) -> Void = { _ in }
        /// The clip view's origin right after the entry scroll; `nil` until
        /// the entry render is in place. Leaving Reader restores the editor
        /// only when the origin has moved since.
        private var entryOrigin: CGFloat?
        /// What `sourceFraction(forRenderedFraction:…)` needs from the
        /// installed rendering.
        private var installedRendering: MarkdownRenderer.Rendering?
        private var installedSourceLength = 0
        private var renderedText: String?
        private var renderedSize: CGFloat?
        private var renderedBaseURL: URL?
        /// Bumped per render so a slow background render can tell if it has
        /// been superseded before it installs its result.
        private var generation = 0
        /// What the reader has unfolded in the metadata header — the folded
        /// rows ("+N more") and cut values, each on its own. Holds while
        /// Reader stays open, so a font-size change doesn't fold them again.
        private var showsAllMetadataRows = false
        private var wholeMetadataValues: Set<Int> = []
        /// The metadata header at the top of the installed text, and the
        /// render that installed it — unfolding rebuilds just this range.
        private var installedHeader: (metadata: [MarkdownFrontmatter.Entry], bodyFollows: Bool, length: Int)?
        private var installedGeneration = 0

        /// Documents at or below this size render synchronously (no flash);
        /// larger ones render off the main thread so ⌘⇧P never freezes.
        private static let syncThreshold = 256 * 1024

        func renderIfNeeded(document: TextDocument, fontSize: CGFloat, baseURL: URL?) {
            if document.textStorage.string == renderedText, fontSize == renderedSize, baseURL == renderedBaseURL { return }
            render(document: document, fontSize: fontSize, baseURL: baseURL)
        }

        func render(document: TextDocument, fontSize: CGFloat, baseURL: URL?, restoringFraction: CGFloat? = nil) {
            guard let textView else { return }
            let text = document.textStorage.string
            // The source changed under an open Reader (another app wrote the
            // file, #32): compare the renderings to mark what changed. When
            // they can't be compared (translations showing, or a new size or
            // base URL restyled everything), all of the new one is marked.
            let sourceChanged = renderedText != nil && renderedText != text
            let comparable = fontSize == renderedSize && baseURL == renderedBaseURL && unitStates.isEmpty
            let previousRendering: ChangeSource? = !sourceChanged ? nil
                : !comparable ? .unknown
                : textView.textStorage.map { .rendering(Rendered(NSAttributedString(attributedString: $0))) }
            renderedText = text
            renderedSize = fontSize
            renderedBaseURL = baseURL
            generation += 1
            let token = generation
            let renderer = makeRenderer(fontSize: fontSize, baseURL: baseURL)

            if text.utf8.count <= Self.syncThreshold {
                let rendering = renderer.renderDocument(text)
                textView.textStorage?.setAttributedString(rendering.text)
                install(rendering, generation: token)
                showChanges(from: previousRendering, to: rendering.text)
                if let restoringFraction = restoringFraction.map({
                    rendering.renderedFraction(forSourceFraction: $0, sourceLength: (text as NSString).length)
                }) {
                    // Geometry (window, frame) is only trustworthy one
                    // runloop after makeNSView; the content is already in
                    // place, so the deferred scroll doesn't flash.
                    DispatchQueue.main.async { [weak self] in
                        self?.scroll(toCharacterFraction: restoringFraction)
                        self?.recordEntryOrigin()
                    }
                }
                return
            }

            // Apple's Markdown parser dominates the cost on multi-hundred-KB
            // documents and cannot be sped up, so render off the main thread.
            DispatchQueue.global(qos: .userInitiated).async {
                let rendering = renderer.renderDocument(text)
                let rendered = rendering.text
                let restoringFraction = restoringFraction.map {
                    rendering.renderedFraction(forSourceFraction: $0, sourceLength: (text as NSString).length)
                }
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.generation == token, let textView = self.textView else { return }
                    textView.textStorage?.setAttributedString(rendered)
                    self.install(rendering, generation: token)
                    self.showChanges(from: previousRendering, to: rendered)
                    // Unfolded while this render was on its way: it was
                    // started with the old state, so rebuild its header now.
                    if renderer.showsAllMetadataRows != self.showsAllMetadataRows
                        || renderer.wholeMetadataValues != self.wholeMetadataValues {
                        self.rebuildInstalledHeader()
                    }
                    if let restoringFraction {
                        self.scroll(toCharacterFraction: restoringFraction)
                        self.recordEntryOrigin()
                    }
                }
            }
        }

        /// Scrolls so the character at `fraction` of the rendered text sits at
        /// the top of the viewport — an approximate but cheap mapping of the
        /// editor's position (source and rendered lengths differ only by the
        /// dissolved markers).
        private func scroll(toCharacterFraction fraction: CGFloat) {
            guard fraction > 0, let textView else { return }
            let length = (textView.string as NSString).length
            guard length > 0 else { return }
            scroll(toCharacterIndex: min(length - 1, Int(CGFloat(length) * fraction)))
        }

        /// Scrolls the line containing `target` to the top of the viewport.
        private func scroll(toCharacterIndex target: Int) {
            guard let textView, let layoutManager = textView.layoutManager else { return }
            // Lay out only the target's own range: with non-contiguous
            // layout TextKit estimates the height above it, so a large
            // document doesn't pay a full main-thread layout pass here.
            layoutManager.ensureLayout(forCharacterRange: NSRange(location: target, length: 1))
            let glyphIndex = layoutManager.glyphIndexForCharacter(at: target)
            let lineRect = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
            textView.scroll(NSPoint(x: 0, y: lineRect.minY + textView.textContainerInset.height))
        }

        // MARK: - Link clicks

        /// Routes clicked links: "+N more" and cut values unfold the metadata
        /// header; everything else follows `MarkdownLink.open` — `#fragment`
        /// jumps to the matching rendered heading. The renderer has already
        /// resolved relative paths against the document's directory.
        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            guard let url = link as? URL else { return false }

            if let unfold = MarkdownRenderer.MetadataUnfold(link: url) {
                unfoldMetadata(unfold)
                return true
            }

            // A relative link that couldn't resolve falls through to the
            // text view's default handling, as before.
            return MarkdownLink.open(url) { scroll(toAnchor: $0) }
        }

        private func recordEntryOrigin() {
            entryOrigin = textView?.enclosingScrollView?.contentView.bounds.origin.y
        }

        /// Reader's top line as a fraction of the source, or `nil` when the
        /// entry render isn't in place yet or Reader hasn't scrolled since.
        func exitSourceFraction() -> CGFloat? {
            guard let entryOrigin, let rendering = installedRendering,
                  let textView, let layoutManager = textView.layoutManager,
                  let container = textView.textContainer,
                  let origin = textView.enclosingScrollView?.contentView.bounds.origin.y,
                  abs(origin - entryOrigin) > 1
            else { return nil }
            let length = (textView.string as NSString).length
            guard length > 0 else { return nil }
            let point = NSPoint(x: 0, y: max(0, textView.visibleRect.minY - textView.textContainerInset.height))
            let glyph = layoutManager.glyphIndex(for: point, in: container)
            let index = layoutManager.characterIndexForGlyph(at: glyph)
            return rendering.sourceFraction(
                forRenderedFraction: CGFloat(index) / CGFloat(length),
                sourceLength: installedSourceLength,
                renderedLength: length,
                prefixLength: installedHeader?.length
            )
        }

        /// What a new rendering is compared with.
        private enum ChangeSource {
            case rendering(Rendered)
            /// Not comparable: mark all of the new rendering.
            case unknown
        }

        /// An immutable copy of a rendering, read off the main thread.
        nonisolated private struct Rendered: @unchecked Sendable {
            let text: NSAttributedString
            init(_ text: NSAttributedString) { self.text = text }
        }

        private func showChanges(from previous: ChangeSource?, to rendered: NSAttributedString) {
            guard let highlight = (textView as? ExitingTextView)?.changeHighlight else { return }
            guard let previous else { return highlight.clear() }
            let new = Rendered(NSAttributedString(attributedString: rendered))
            highlight.show {
                let lines = Self.comparableLines(new.text)
                switch previous {
                case let .rendering(old): return ChangedLines.between(oldLines: Self.comparableLines(old.text), newLines: lines)
                case .unknown: return ChangedLines.everything(lines)
                }
            }
        }

        /// Each rendered line, keyed so the key changes when what it shows
        /// does: its text, with each checkbox as ☐ or ☑ (the attachment
        /// character is the same either way), plus the fonts of its runs and
        /// where they lie, so `plain` → `**plain**`, `#` → `##` or a moved
        /// bold span counts as a change too.
        nonisolated private static func comparableLines(_ rendered: NSAttributedString) -> [ChangedLines.Line] {
            let string = rendered.string as NSString
            var lines: [ChangedLines.Line] = []
            var start = 0
            while true {
                let newline = string.range(of: "\n", options: .literal, range: NSRange(location: start, length: string.length - start))
                let end = newline.location == NSNotFound ? string.length : newline.location
                let range = NSRange(location: start, length: end - start)
                let text = NSMutableString(string: string.substring(with: range))
                var fonts = ""
                var style = ""
                rendered.enumerateAttributes(in: range) { attributes, run, _ in
                    if let box = attributes[MarkdownRenderer.copyTextKey] as? String, run.length == 1,
                       let unit = box.utf16.first {
                        text.replaceCharacters(
                            in: NSRange(location: run.location - start, length: 1),
                            with: String(utf16CodeUnits: [unit], count: 1)
                        )
                    }
                    if let font = attributes[.font] as? NSFont {
                        let face = "\(font.pointSize):\(font.fontDescriptor.symbolicTraits.rawValue)"
                        // Where each run lies is in the key, so moving a
                        // bold span counts; the style is the faces alone,
                        // so a text edit inside one run doesn't restyle.
                        fonts += "\(run.location - start)+\(run.length):\(face);"
                        if !style.hasSuffix(face + ";") { style += face + ";" }
                    }
                }
                lines.append(ChangedLines.Line(key: (text as String) + "\u{0}" + fonts, text: text as String, style: style))
                guard newline.location != NSNotFound else { break }
                start = end + 1
            }
            return lines
        }

        private func install(_ rendering: MarkdownRenderer.Rendering, generation: Int) {
            installedRendering = rendering
            installedSourceLength = (renderedText.map { $0 as NSString })?.length ?? 0
            installedHeader = (rendering.metadata, rendering.bodyFollows, rendering.prefixLength)
            installedGeneration = generation
            // A fresh rendering shows the original.
            unitStates = [:]
            unitHints = [:]
            unitOriginals = [:]
            translation?.documentRendered(rendering.units)
        }

        // MARK: - Translation (#61)

        var translation: ReaderTranslation?

        private enum UnitState { case requested, translated }
        /// Units handed out for translation, and those showing translated.
        private var unitStates: [Int: UnitState] = [:]
        /// Where a handed-out unit's text was, to find it again cheaply.
        private var unitHints: [Int: Int] = [:]
        /// A translated unit's own text as it stood, to put back. Kept
        /// rather than rebuilt from its runs: the text storage picks
        /// fallback fonts by context, so rebuilt Chinese came back in a
        /// different typeface.
        private var unitOriginals: [Int: NSAttributedString] = [:]

        /// The first character in view.
        private func topCharacterIndex() -> Int? {
            guard let textView, let layoutManager = textView.layoutManager,
                  let container = textView.textContainer, let storage = textView.textStorage,
                  storage.length > 0
            else { return nil }
            let point = NSPoint(x: 0, y: max(0, textView.visibleRect.minY - textView.textContainerInset.height))
            let glyph = layoutManager.glyphIndex(for: point, in: container)
            return min(storage.length - 1, layoutManager.characterIndexForGlyph(at: glyph))
        }

        /// The units with text in view right now.
        func visibleUnitIDs() -> Set<Int> {
            guard let textView, let layoutManager = textView.layoutManager,
                  let container = textView.textContainer, let storage = textView.textStorage
            else { return [] }
            var rect = textView.visibleRect
            rect.origin.y -= textView.textContainerInset.height
            let glyphs = layoutManager.glyphRange(forBoundingRect: rect, in: container)
            let characters = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            var ids: Set<Int> = []
            storage.enumerateAttribute(MarkdownRenderer.translationUnitKey, in: characters) { value, _, _ in
                if let id = value as? Int { ids.insert(id) }
            }
            return ids
        }

        /// The next units to translate: from the top of the view downward,
        /// then, once everything below is done, upward from the view.
        func nextTranslationBatch(limit: Int) -> [(id: Int, unit: MarkdownRenderer.TranslationUnit)] {
            guard let storage = textView?.textStorage, storage.length > 0,
                  let units = installedRendering?.units
            else { return [] }
            let top = topCharacterIndex() ?? 0
            var batch: [(id: Int, unit: MarkdownRenderer.TranslationUnit)] = []
            func collect(in range: NSRange, options: NSAttributedString.EnumerationOptions) {
                storage.enumerateAttribute(MarkdownRenderer.translationUnitKey, in: range, options: options) { value, range, stop in
                    guard let id = value as? Int, units.indices.contains(id), unitStates[id] == nil,
                          !batch.contains(where: { $0.id == id })
                    else { return }
                    batch.append((id, units[id]))
                    unitHints[id] = range.location
                    if batch.count == limit { stop.pointee = true }
                }
            }
            // The unit the top line cuts through starts before `top`.
            var start = top
            if storage.attribute(MarkdownRenderer.translationUnitKey, at: top, longestEffectiveRange: nil,
                                 in: NSRange(location: 0, length: storage.length)) != nil {
                var whole = NSRange()
                _ = storage.attribute(MarkdownRenderer.translationUnitKey, at: top, longestEffectiveRange: &whole,
                                      in: NSRange(location: 0, length: storage.length))
                start = whole.location
            }
            collect(in: NSRange(location: start, length: storage.length - start), options: [])
            if batch.isEmpty {
                collect(in: NSRange(location: 0, length: start), options: .reverse)
            }
            for item in batch { unitStates[item.id] = .requested }
            return batch
        }

        /// The whole range tagged as unit `id`, looked for at its hint first.
        private func range(ofUnit id: Int, in storage: NSTextStorage) -> NSRange? {
            let all = NSRange(location: 0, length: storage.length)
            if let hint = unitHints[id], hint < storage.length {
                var whole = NSRange()
                if storage.attribute(MarkdownRenderer.translationUnitKey, at: hint, longestEffectiveRange: &whole, in: all) as? Int == id {
                    return whole
                }
            }
            var found: NSRange?
            storage.enumerateAttribute(MarkdownRenderer.translationUnitKey, in: all) { value, range, stop in
                if value as? Int == id {
                    found = range
                    stop.pointee = true
                }
            }
            return found
        }

        /// Puts a unit's translated runs where its text is.
        func applyTranslation(_ runs: [MarkdownRenderer.InlineRun], toUnit id: Int) {
            guard unitStates[id] == .requested, let renderedSize,
                  let storage = textView?.textStorage, let units = installedRendering?.units,
                  units.indices.contains(id), let range = range(ofUnit: id, in: storage)
            else { return }
            unitStates[id] = .translated
            let text = makeRenderer(fontSize: renderedSize, baseURL: renderedBaseURL).inlineText(runs, for: units[id])
            guard text.length > 0 else { return }
            let anchor = scrollAnchor()
            unitOriginals[id] = storage.attributedSubstring(from: range)
            let delta = replace(range, with: text, in: storage)
            for (other, hint) in unitHints where hint > range.location { unitHints[other] = hint + delta }
            unitHints[id] = nil
            if let anchor, NSMaxRange(range) <= anchor.index {
                restore(ScrollAnchor(index: anchor.index + delta, offset: anchor.offset))
            } else if let anchor, range.location < anchor.index, text.length > 0 {
                // The top line cuts through this unit: keep the same
                // share of it above the edge.
                let share = Double(anchor.index - range.location) / Double(range.length)
                let index = range.location + min(text.length - 1, Int(share * Double(text.length)))
                restore(ScrollAnchor(index: index, offset: anchor.offset))
            }
        }

        /// Replaces a unit's text, keeping what belongs to its block: the
        /// paragraph style, the heading anchor, and the unit tag itself.
        /// Returns the change in length.
        @discardableResult
        private func replace(_ range: NSRange, with text: NSAttributedString, in storage: NSTextStorage) -> Int {
            let replacement = NSMutableAttributedString(attributedString: text)
            let whole = NSRange(location: 0, length: replacement.length)
            for key in [NSAttributedString.Key.paragraphStyle, MarkdownRenderer.headingAnchorKey, MarkdownRenderer.translationUnitKey] {
                if let value = storage.attribute(key, at: range.location, effectiveRange: nil) {
                    replacement.addAttribute(key, value: value, range: whole)
                }
            }
            // A reload's marks move with the text (#32).
            (textView as? ExitingTextView)?.changeHighlight.replaceCharacters(in: range, withLength: replacement.length)
            storage.replaceCharacters(in: range, with: replacement)
            return replacement.length - range.length
        }

        var hasTranslatedUnits: Bool { !unitOriginals.isEmpty }

        /// Units handed out but never answered can be handed out again.
        func forgetUnansweredUnits() {
            unitStates = unitStates.filter { $0.value == .translated }
        }

        /// Shows every translated unit's own text again, where it stands.
        func restoreOriginal() {
            defer {
                unitStates = [:]
                unitHints = [:]
                unitOriginals = [:]
            }
            guard let storage = textView?.textStorage else { return }
            var translated: [(id: Int, range: NSRange)] = []
            storage.enumerateAttribute(MarkdownRenderer.translationUnitKey, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
                if let id = value as? Int, unitOriginals[id] != nil {
                    translated.append((id, range))
                }
            }
            guard !translated.isEmpty else { return }
            var anchor = scrollAnchor()
            let anchorIndex = anchor?.index ?? 0
            storage.beginEditing()
            // Back to front, so the ranges still ahead keep their offsets.
            for item in translated.reversed() {
                guard let original = unitOriginals[item.id] else { continue }
                (textView as? ExitingTextView)?.changeHighlight.replaceCharacters(in: item.range, withLength: original.length)
                storage.replaceCharacters(in: item.range, with: original)
                if NSMaxRange(item.range) <= anchorIndex {
                    anchor?.index += original.length - item.range.length
                } else if item.range.location < anchorIndex, original.length > 0 {
                    // The top line cuts through this unit: keep the same
                    // share of it above the edge.
                    let share = Double(anchorIndex - item.range.location) / Double(item.range.length)
                    anchor?.index = item.range.location + min(original.length - 1, Int(share * Double(original.length)))
                }
            }
            storage.endEditing()
            if let anchor { restore(anchor) }
        }

        /// The first character in view and how far its line sits below the
        /// top of the view, so the page can be put back after text above
        /// it changes height.
        private struct ScrollAnchor {
            var index: Int
            var offset: CGFloat
        }

        private func scrollAnchor() -> ScrollAnchor? {
            guard let textView, let layoutManager = textView.layoutManager,
                  let clip = textView.enclosingScrollView?.contentView,
                  let index = topCharacterIndex()
            else { return nil }
            let glyph = layoutManager.glyphIndexForCharacter(at: index)
            let line = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            return ScrollAnchor(index: index, offset: line.minY - clip.bounds.origin.y)
        }

        private func restore(_ anchor: ScrollAnchor) {
            guard let textView, let layoutManager = textView.layoutManager,
                  let scrollView = textView.enclosingScrollView,
                  let storage = textView.textStorage, storage.length > 0
            else { return }
            let index = min(max(0, anchor.index), storage.length - 1)
            layoutManager.ensureLayout(forCharacterRange: NSRange(location: index, length: 1))
            let glyph = layoutManager.glyphIndexForCharacter(at: index)
            let line = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            let clip = scrollView.contentView
            guard abs((line.minY - clip.bounds.origin.y) - anchor.offset) > 0.5 else { return }
            // The text view first takes its new height: until it has,
            // the first scroll after text above the view was replaced
            // is undone (measured — `scroll(to:)`, `setBoundsOrigin`
            // and `NSView.scroll(_:)` alike). Sometimes it is undone
            // anyway, and a second scroll holds.
            let target = NSPoint(x: 0, y: max(0, line.minY - anchor.offset))
            textView.sizeToFit()
            textView.scroll(target)
            if abs(clip.bounds.origin.y - target.y) > 0.5 {
                textView.scroll(target)
            }
        }

        private func makeRenderer(fontSize: CGFloat, baseURL: URL?) -> MarkdownRenderer {
            MarkdownRenderer(
                fontSize: fontSize,
                baseURL: baseURL,
                showsAllMetadataRows: showsAllMetadataRows,
                wholeMetadataValues: wholeMetadataValues
            )
        }

        /// Unfolds just what was clicked: "+N more" shows the folded rows
        /// (their long values stay cut), a cut value shows that value whole.
        private func unfoldMetadata(_ unfold: MarkdownRenderer.MetadataUnfold) {
            switch unfold {
            case .rows:
                guard !showsAllMetadataRows else { return }
                showsAllMetadataRows = true
            case .value(let index):
                guard wholeMetadataValues.insert(index).inserted else { return }
            }
            // A render still on its way rebuilds its own header when it lands.
            guard installedGeneration == generation else { return }
            rebuildInstalledHeader()
        }

        /// The header is the installed text's first characters, so only that
        /// range is rebuilt and swapped — the body isn't parsed again — and
        /// the page stays where it is.
        private func rebuildInstalledHeader() {
            guard let header = installedHeader, let renderedSize, let storage = textView?.textStorage else { return }
            let rebuilt = makeRenderer(fontSize: renderedSize, baseURL: renderedBaseURL)
                .metadataHeader(header.metadata, followedByBody: header.bodyFollows)
            let origin = textView?.enclosingScrollView?.contentView.bounds.origin
            (textView as? ExitingTextView)?.changeHighlight.replaceCharacters(
                in: NSRange(location: 0, length: header.length), withLength: rebuilt.length
            )
            storage.replaceCharacters(in: NSRange(location: 0, length: header.length), with: rebuilt)
            installedHeader?.length = rebuilt.length
            if let origin, let scrollView = textView?.enclosingScrollView {
                scrollView.contentView.scroll(to: origin)
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
        }

        /// Jumps to the heading whose anchor slug matches `fragment`.
        private func scroll(toAnchor fragment: String) {
            guard let textView, let storage = textView.textStorage else { return }
            let target = MarkdownLink.anchorSlug(forFragment: fragment)
            var location: Int?
            storage.enumerateAttribute(
                MarkdownRenderer.headingAnchorKey,
                in: NSRange(location: 0, length: storage.length)
            ) { value, range, stop in
                if let slug = value as? String, slug == target {
                    location = range.location
                    stop.pointee = true
                }
            }
            guard let location else {
                NSSound.beep()
                return
            }
            scroll(toCharacterIndex: location)
        }

        /// Markdown content is capped and centered like the editor.
        func centerContent(in scrollView: NSScrollView) {
            guard let textView else { return }
            let cap = EditorTheme.maxContentWidth(for: renderedSize ?? EditorTheme.defaultFontSize)
            let excess = scrollView.contentSize.width - cap
            let horizontal = max(EditorTheme.padding, excess / 2)
            let inset = NSSize(width: horizontal, height: EditorTheme.padding)
            if textView.textContainerInset != inset {
                textView.textContainerInset = inset
            }
        }

        @objc func viewFrameDidChange(_ notification: Notification) {
            guard let scrollView = textView?.enclosingScrollView else { return }
            centerContent(in: scrollView)
        }
    }

    /// Scroll view that hands focus back to the text when the find bar
    /// closes. The bar's search field holds first responder while it is
    /// open; closing it left the window with none, so the next Esc never
    /// reached `cancelOperation` and Reader couldn't be left with it.
    private final class FocusReturningScrollView: NSScrollView {
        override var isFindBarVisible: Bool {
            didSet {
                guard oldValue, !isFindBarVisible else { return }
                DispatchQueue.main.async { [weak self] in
                    guard let self, let documentView = self.documentView else { return }
                    self.window?.makeFirstResponder(documentView)
                }
            }
        }
    }

    /// NSTextView that leaves Reader on Esc, copies checkboxes as text, and
    /// paints one rounded band behind each code listing. The renderer tags
    /// listings with `codeBlockMarker` instead of giving their NSTextBlock
    /// a square background fill, so the code's "room" keeps the editor's
    /// exact geometry — same color, same 5pt corners — across ⌘⇧R.
    private final class ExitingTextView: NSTextView {
        var onExit: (() -> Void)?
        override func cancelOperation(_ sender: Any?) { onExit?() }

        /// Lines another app just changed, drawn behind the text (#32).
        private(set) lazy var changeHighlight = ChangeHighlight(view: self)

        /// Become first responder so Esc (cancelOperation) reaches this view.
        /// Claimed when the view lands in its window, not one runloop after
        /// creation: entering Reader from the View menu or the title-bar
        /// toggle, the view had no window yet by then, so the claim was
        /// skipped and Esc did nothing. (⌘⇧R happened to mount it in time.)
        /// The find bar, when open, takes the responder chain first, so ⌘F's
        /// own Esc still closes the search before this exits Reader.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.window else { return }
                window.makeFirstResponder(self)
            }
        }

        /// Trackpad pinch changes the shared font size (#4).
        private let pinchFontSize = PinchFontSizeTracker()
        override func magnify(with event: NSEvent) { pinchFontSize.handle(event) }

        /// NSTextView still asks for plain text by its legacy name.
        private static let plainTextTypes: Set<NSPasteboard.PasteboardType> = [
            .string, NSPasteboard.PasteboardType("NSStringPboardType"),
        ]

        /// Plain text gets each checkbox as ☐ / ☑︎ instead of U+FFFC
        /// (`MarkdownRenderer.copyTextKey`). Rich text and every other type
        /// stay NSTextView's, so the box still pastes as an image where
        /// attachments are taken.
        override func writeSelection(to pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
            let ranges = selectedRanges.map(\.rangeValue).filter { $0.length > 0 }
            guard Self.plainTextTypes.contains(type), let storage = textStorage, !ranges.isEmpty else {
                return super.writeSelection(to: pboard, type: type)
            }
            // A multiple selection goes one piece per line, as NSTextView
            // writes it.
            let text = ranges
                .map { MarkdownRenderer.copyText(of: storage.attributedSubstring(from: $0)) }
                .joined(separator: "\n")
            return pboard.setString(text, forType: type)
        }

        override func drawBackground(in rect: NSRect) {
            super.drawBackground(in: rect)
            guard
                let layoutManager,
                let storage = textStorage,
                storage.length > 0
            else {
                // Another app emptied the file: still mark where the text was.
                drawChangeHighlight(in: rect)
                return
            }

            EditorTheme.codeBackgroundColor.setFill()
            let origin = textContainerOrigin
            let pad = MarkdownRenderer.codeBlockPadding
            storage.enumerateAttribute(
                EditorTheme.codeBlockMarker,
                in: NSRange(location: 0, length: storage.length)
            ) { value, range, _ in
                guard value != nil else { return }
                let glyphRange = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                var union = CGRect.null
                layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { fragment, _, _, _, _ in
                    union = union.union(fragment)
                }
                guard !union.isNull else { return }
                if let style = storage.attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle {
                    union.size.height = max(0, union.height - style.lineSpacing)
                }
                let band = NSRect(
                    x: union.minX + origin.x - pad,
                    y: union.minY + origin.y - pad,
                    width: union.width + pad * 2,
                    height: union.height + pad * 2
                )
                guard band.intersects(rect) else { return }
                NSBezierPath(
                    roundedRect: band,
                    xRadius: EditorTheme.codeCornerRadius,
                    yRadius: EditorTheme.codeCornerRadius
                ).fill()
            }
            drawChangeHighlight(in: rect)
        }

        private func drawChangeHighlight(in rect: NSRect) {
            guard changeHighlight.isActive, let layoutManager, let textContainer, let storage = textStorage else { return }
            let origin = textContainerOrigin
            let glyphs = layoutManager.glyphRange(forBoundingRect: rect.offsetBy(dx: -origin.x, dy: -origin.y), in: textContainer)
            let length = storage.length

            let geometry = ChangeHighlight.Geometry(
                visible: layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil),
                rects: { range in
                    let glyphRange = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                    var rects: [NSRect] = []
                    layoutManager.enumerateEnclosingRects(
                        forGlyphRange: glyphRange,
                        withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                        in: textContainer
                    ) { enclosing, _ in
                        rects.append(enclosing.offsetBy(dx: origin.x, dy: origin.y))
                    }
                    return rects
                },
                caret: { offset in
                    // Emptied by another app: mark where the text began.
                    guard length > 0 else {
                        let height = layoutManager.defaultLineHeight(for: self.font ?? .systemFont(ofSize: NSFont.systemFontSize))
                        return NSRect(x: origin.x, y: origin.y, width: 0, height: height)
                    }
                    // At the end, the caret follows the last character.
                    let atEnd = offset >= length
                    let glyph = layoutManager.glyphIndexForCharacter(at: min(offset, length - 1))
                    let line = layoutManager.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil)
                    let lineOrigin = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).origin
                    let x = atEnd
                        ? line.maxX
                        : lineOrigin.x + layoutManager.location(forGlyphAt: glyph).x
                    // Past a final newline the caret starts the next line.
                    let belowLast = atEnd && (storage.string as NSString).character(at: length - 1) == 0x0A
                    return NSRect(x: x + origin.x, y: (belowLast ? line.maxY : line.minY) + origin.y,
                                  width: 0, height: line.height)
                }
            )
            changeHighlight.draw(geometry, columnX: origin.x, columnWidth: max(0, bounds.width - origin.x * 2))
        }
    }
}
