//
//  ChangeHighlight.swift
//  Tilde
//

import AppKit

/// The band behind lines another app just changed, fading out (#32).
///
/// A reload replaces the text without warning; the band says where. It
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

    func show(_ lines: ChangedLines?) {
        clear()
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

    /// One laid-out line or paragraph: its characters, and its rectangle
    /// in the view's coordinates.
    struct Fragment {
        var characters: NSRange
        var rect: NSRect
    }

    /// Fills one band across `x ..< x + width` for each run of `fragments`
    /// (visible, in order) that holds changed lines, and a thin mark where
    /// lines were removed.
    func draw(_ fragments: [Fragment], x: CGFloat, width: CGFloat, textLength: Int) {
        guard let lines, strength > 0, !fragments.isEmpty else { return }

        func isChanged(_ fragment: Fragment) -> Bool {
            let start = fragment.characters.location
            let end = NSMaxRange(fragment.characters)
            // A run ends before its last line's `\n`, so the next line's
            // fragment, which starts after it, isn't included.
            return lines.changed.contains { $0.location < max(end, start + 1) && NSMaxRange($0) >= start }
        }

        NSColor.systemYellow.withAlphaComponent(0.28 * strength).setFill()
        var union = CGRect.null
        func flush() {
            guard !union.isNull else { return }
            NSRect(x: x, y: union.minY, width: width, height: union.height).fill(using: .sourceOver)
            union = .null
        }
        for fragment in fragments {
            if isChanged(fragment) {
                union = union.union(fragment.rect)
            } else {
                flush()
            }
        }
        flush()

        guard !lines.deletedAt.isEmpty else { return }
        NSColor.systemYellow.withAlphaComponent(0.85 * strength).setFill()
        let thickness: CGFloat = 2
        for offset in lines.deletedAt {
            let y: CGFloat
            if let next = fragments.first(where: {
                $0.characters.location <= offset && offset < NSMaxRange($0.characters)
            }) {
                y = next.rect.minY
            } else if offset >= textLength, let last = fragments.last,
                      NSMaxRange(last.characters) >= textLength {
                y = last.rect.maxY
            } else {
                continue
            }
            NSRect(x: x, y: y - thickness / 2, width: width, height: thickness).fill(using: .sourceOver)
        }
    }
}
