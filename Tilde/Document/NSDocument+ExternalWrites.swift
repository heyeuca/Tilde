//
//  NSDocument+ExternalWrites.swift
//  Tilde
//

import AppKit
import ObjectiveC

/// Unsaved edits survive another app's coordinated write (#32, #74).
///
/// When another process writes the file through `NSFileCoordinator`,
/// AppKit's `presentedItemDidChange()` reverts an autosave-in-place
/// document to the file on disk even when it has unsaved changes: the
/// window switches to the other content, and the edit and its undo
/// history are gone without a prompt. SwiftUI's document class is private,
/// so AppKit's implementation is exchanged once at launch.
///
/// AppKit's implementation is never called, not even for a clean document:
/// it reverts later, on its own schedule, so an edit made after any check
/// here could still be lost. `NSDocument+ExternalReload.swift` handles
/// every write instead, checking and reverting in one main-actor turn.
///
/// - A clean document reloads.
/// - An edited document keeps the user's text. Its `fileModificationDate`
///   is still the one from before the write, so the next save or autosave
///   shows AppKit's "The file has been changed by another application."
///   sheet (Save Anyway / Revert).
extension NSDocument {
    static func keepUnsavedEditsOnExternalWrites() {
        _ = exchangePresentedItemDidChange
    }

    private static let exchangePresentedItemDidChange: Void = {
        guard let original = class_getInstanceMethod(NSDocument.self, #selector(presentedItemDidChange)),
              let replacement = class_getInstanceMethod(NSDocument.self, #selector(tilde_presentedItemDidChange))
        else { return }
        method_exchangeImplementations(original, replacement)
    }()

    /// Runs on the presenter queue.
    @objc private nonisolated dynamic func tilde_presentedItemDidChange() {
        Task { @MainActor in
            self.scheduleExternalChangeReload()
        }
    }
}
