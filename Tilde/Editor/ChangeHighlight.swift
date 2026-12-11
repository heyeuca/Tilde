//
//  ChangeHighlight.swift
//  Tilde
//

import AppKit

/// A mark on the text another app just changed, fading out (#32).
///
/// A reload replaces the text without warning; the mark says where. It
/// holds for `hold`, then fades over `fade`, and is gone at once when the
/// user types or another reload arrives. With Reduce Motion on it holds
/// longer and disappears without fading. The text view draws it from its
/// `drawBackground(in:)`, so the text, its attributes and the undo history
/// are never touched.
@MainActor
final class ChangeHighlight {
    static let hold: TimeInterval = 1.5
    static let fade: TimeInterval = 1.5
    static let reducedMotionHold: TimeInterval = 3

    private(set) var lines: ChangedLines?
    /// 1 while holding, down to 0 at the end of the fade.
    private(set) var strength: CGFloat = 0
    private weak var view: NSView?
    private var timer: Timer?
    private var shownAt = Date.distantPast

    init(view: NSView) {
        self.view = view
    }

    var isActive: Bool { lines != nil }

    /// Bumped by every show and clear, so a comparison still running for
    /// an older text is dropped when it finishes.
    private var generation = 0
    /// Replacements made while a comparison was running, applied to its
    /// result when it lands.
    private var pendingReplacements: [(range: NSRange, length: Int)] = []
    private var isComparing = false

    /// Compares off the main thread (a long file can take tens of
    /// milliseconds), then shows the marks unless the text changed in
    /// the meantime. Replacements reported meanwhile are applied first.
    func show(computing compare: @escaping @Sendable () -> ChangedLines?) {
        clear()
        let token = generation
        isComparing = true
        Task { @MainActor [weak self] in
            let lines = await Task.detached(priority: .userInitiated) { compare() }.value
            guard let self, self.generation == token else { return }
            let adjusted = self.pendingReplacements.reduce(lines) { lines, edit in
                lines?.replacing(edit.range, withLength: edit.length)
            }
            self.present(adjusted)
        }
    }

    func show(_ lines: ChangedLines?) {
        clear()
        present(lines)
    }

    /// Keeps the marks in place when `range` of the text is replaced by
    /// `length` characters.
    func replaceCharacters(in range: NSRange, withLength length: Int) {
        if let lines {
            self.lines = lines.replacing(range, withLength: length)
            view?.needsDisplay = true
        } else if isComparing {
            pendingReplacements.append((range, length))
        }
    }

    private func present(_ lines: ChangedLines?) {
        pendingReplacements = []
        isComparing = false
        guard let lines, !lines.isEmpty else { return }
        self.lines = lines
        strength = 1
        shownAt = Date()
        view?.needsDisplay = true
        // .common keeps the fade going while the user scrolls.
        // A view closed mid-fade frees its highlight; the run loop would
        // keep firing the timer, so it stops itself.
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { return timer.invalidate() }
                self.tick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func clear() {
        generation += 1
        pendingReplacements = []
        isComparing = false
        timer?.invalidate()
        timer = nil
        guard lines != nil else { return }
        lines = nil
        strength = 0
        view?.needsDisplay = true
    }

    private func tick() {
        let elapsed = Date().timeIntervalSince(shownAt)
        let next: CGFloat
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            next = elapsed < Self.reducedMotionHold ? 1 : 0
        } else {
            next = elapsed < Self.hold ? 1 : max(0, 1 - CGFloat((elapsed - Self.hold) / Self.fade))
        }
        guard next > 0 else {
            clear()
            return
        }
        if next != strength {
            strength = next
            view?.needsDisplay = true
        }
    }

    // MARK: - Drawing

    /// How a text view locates characters, in its own coordinates.
    struct Geometry {
        /// The characters on screen; marks elsewhere aren't drawn.
        var visible: NSRange
        /// Rectangles covering a range of characters, line by line.
        var rects: (NSRange) -> [NSRect]
        /// A caret-like rectangle at an offset: its x, and its line's top
        /// and height.
        var caret: (Int) -> NSRect?
    }

    /// Fills the changed characters, and draws a thin mark where text or
    /// whole lines were removed (vertical in a line, horizontal across the
    /// text column between lines).
    func draw(_ geometry: Geometry, columnX: CGFloat, columnWidth: CGFloat) {
        guard let lines, strength > 0 else { return }
        let visible = geometry.visible
        func isVisible(_ range: NSRange) -> Bool {
            range.location <= NSMaxRange(visible) && NSMaxRange(range) >= visible.location
        }

        NSColor.systemYellow.withAlphaComponent(0.4 * strength).setFill()
        // The ranges are in text order: a whole file marked after a rewrite
        // can hold one per line, so start at the first that reaches the
        // visible text and stop past it.
        var low = 0, high = lines.changed.count
        while low < high {
            let middle = (low + high) / 2
            if NSMaxRange(lines.changed[middle]) <= visible.location { low = middle + 1 } else { high = middle }
        }
        for range in lines.changed[low...] {
            guard range.location < NSMaxRange(visible) else { break }
            let shown = NSIntersectionRange(range, visible)
            guard shown.length > 0 else { continue }
            for rect in geometry.rects(shown) {
                NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2).fill()
            }
        }

        NSColor.systemYellow.withAlphaComponent(0.9 * strength).setFill()
        let thickness: CGFloat = 2
        for offset in lines.removedText where isVisible(NSRange(location: offset, length: 0)) {
            guard let caret = geometry.caret(offset) else { continue }
            NSRect(x: caret.minX - thickness / 2, y: caret.minY, width: thickness, height: caret.height)
                .fill(using: .sourceOver)
        }
        for offset in lines.removedLines where isVisible(NSRange(location: offset, length: 0)) {
            guard let caret = geometry.caret(offset) else { continue }
            NSRect(x: columnX, y: caret.minY - thickness / 2, width: columnWidth, height: thickness)
                .fill(using: .sourceOver)
        }
    }
}
