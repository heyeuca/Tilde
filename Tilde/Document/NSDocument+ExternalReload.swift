//
//  NSDocument+ExternalReload.swift
//  Tilde
//

import AppKit

/// Another app's write to an open, unedited file shows up in the window
/// (#32).
///
/// AppKit already registers every open document as a file presenter, and
/// `presentedItemDidChange()` arrives for plain writes too: a shell
/// redirect, or a temp file renamed over the original, which is how most
/// agents and editors save. AppKit itself only reverts after a write
/// through `NSFileCoordinator`, and can drop an edit when it does (#74), so
/// both kinds are handled here. Nothing here watches files: this only acts
/// on the notification AppKit already receives (see
/// `NSDocument+ExternalWrites.swift`, which passes it on).
///
/// - Only a document with no unsaved edits reloads. An edited document
///   keeps the user's text, and its next save shows AppKit's "changed by
///   another application" sheet, as before.
/// - The reload is `revert(toContentsOf:ofType:)`, the path File → Revert
///   To takes: the file is decoded again (encoding, line
///   endings, lossy → read-only), the editor swaps its storage, and Reader
///   re-renders. Like Revert, it clears the undo history.
/// - Bursts are coalesced (`ExternalChangeTiming`), so an agent writing
///   several times a second doesn't restyle the document on every write.
extension NSDocument {
    /// Called on the main actor for every `presentedItemDidChange()`.
    func scheduleExternalChangeReload() {
        ExternalChangeReloader.shared.noteChange(of: self)
    }

    /// Reloads the document if the file on disk no longer matches it.
    ///
    /// The edited check and the revert run in one main-actor turn, so a
    /// keystroke can't land between them (#74).
    fileprivate func reloadIfChangedOnDisk() {
        guard !isDocumentEdited, let url = fileURL, let type = fileType else { return }

        // Marked text (Korean or Japanese input still being composed) may
        // not count as an edit yet; reloading would throw it away. Nor does
        // text inserted outside a key event: the document counts it once
        // its undo group closes, at the latest with the next event.
        if isComposingText || (undoManager?.groupingLevel ?? 0) > 0 {
            scheduleExternalChangeReload()
            return
        }

        // Missing while a temp file is being renamed over the original:
        // the rename sends another notification.
        guard let diskDate = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
            .contentModificationDate
        else { return }
        let dateChanged = diskDate != fileModificationDate
        let disk = try? Data(contentsOf: url)
        let current = try? fileWrapper(ofType: type).regularFileContents

        // Same bytes: Tilde's own save, or a new date only (`touch`, a
        // checkout that changes nothing). Keep the buffer and its undo
        // history, and adopt the date so the next autosave doesn't report
        // a conflict.
        if let disk, disk == current {
            if dateChanged { fileModificationDate = diskDate }
            return
        }

        // A writer can change the bytes and keep the date, so an equal date
        // alone doesn't mean nothing changed. It decides only when there is
        // nothing to compare (a lossily decoded document can't be encoded).
        guard dateChanged || (disk != nil && current != nil) else { return }

        // A failure (the file vanished mid-write, or isn't text any more)
        // leaves the window as it was; the next write tries again.
        try? revert(toContentsOf: url, ofType: type)
    }

    private var isComposingText: Bool {
        windowControllers.contains {
            ($0.window?.firstResponder as? NSTextView)?.hasMarkedText() == true
        }
    }
}

/// How long a burst of change notifications waits before the reload check.
nonisolated enum ExternalChangeTiming {
    /// Quiet time after the last notification. A shell redirect truncates
    /// the file before writing it, so reading on the first notification
    /// could see it empty.
    static let quiet: TimeInterval = 0.3
    /// Longest a burst can postpone the check: a file rewritten without
    /// pause still shows up about once a second.
    static let maxWait: TimeInterval = 1.0

    /// Delay from `now` until the check, for a burst whose first
    /// notification arrived at `burstStart`.
    static func delay(burstStart: Date, now: Date) -> TimeInterval {
        let untilMaxWait = burstStart.addingTimeInterval(maxWait).timeIntervalSince(now)
        return max(0, min(quiet, untilMaxWait))
    }
}

/// One pending check per document, restarted by each notification.
@MainActor
private final class ExternalChangeReloader {
    static let shared = ExternalChangeReloader()

    private struct Pending {
        let burstStart: Date
        let task: Task<Void, Never>
    }

    private var pending: [ObjectIdentifier: Pending] = [:]

    func noteChange(of document: NSDocument) {
        let id = ObjectIdentifier(document)
        let now = Date()
        let burstStart = pending[id]?.burstStart ?? now
        pending[id]?.task.cancel()

        let delay = ExternalChangeTiming.delay(burstStart: burstStart, now: now)
        let task = Task { [weak self, weak document] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.pending[id] = nil
            document?.reloadIfChangedOnDisk()
        }
        pending[id] = Pending(burstStart: burstStart, task: task)
    }
}
