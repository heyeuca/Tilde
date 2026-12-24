//
//  NSDocument+ExternalWrites.swift
//  Tilde
//

import AppKit
import ObjectiveC

/// Unsaved edits survive another app's coordinated write (#32, #74), and a
/// write made right after Tilde's own save still shows up (#82).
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
///
/// The system sends no `presentedItemDidChange()` for a plain write in the
/// first 0.5–0.7 s (measured) after the document's own save, and nothing makes up
/// for it later. So every completed save, autosaves included, also checks
/// the file once that time has passed.
extension NSDocument {
    static func keepUnsavedEditsOnExternalWrites() {
        _ = exchangePresentedItemDidChange
        _ = exchangeSave
    }

    /// From a completed save to the check for a write nothing announced:
    /// well past the 0.7 s, in case the system is slower under load.
    private static let checkAfterSave: Duration = .seconds(1.5)

    private static let exchangePresentedItemDidChange: Void = {
        guard let original = class_getInstanceMethod(NSDocument.self, #selector(presentedItemDidChange)),
              let replacement = class_getInstanceMethod(NSDocument.self, #selector(tilde_presentedItemDidChange))
        else { return }
        method_exchangeImplementations(original, replacement)
    }()

    private static let exchangeSave: Void = {
        guard let original = class_getInstanceMethod(NSDocument.self, #selector(save(to:ofType:for:completionHandler:))),
              let replacement = class_getInstanceMethod(NSDocument.self, #selector(tilde_save(to:ofType:for:completionHandler:)))
        else { return }
        method_exchangeImplementations(original, replacement)
    }()

    /// Every save and autosave goes through this method.
    @objc private dynamic func tilde_save(
        to url: URL, ofType typeName: String, for saveOperation: SaveOperationType,
        completionHandler: @escaping (Error?) -> Void
    ) {
        // Exchanged: this calls AppKit's implementation.
        tilde_save(to: url, ofType: typeName, for: saveOperation) { [weak self] error in
            completionHandler(error)
            guard error == nil else { return }
            // Its own timer: a notification arriving meanwhile must not
            // bring this check forward into the silent period.
            Task { @MainActor in
                try? await Task.sleep(for: Self.checkAfterSave)
                self?.scheduleExternalChangeReload()
            }
        }
    }

    /// Runs on the presenter queue.
    @objc private nonisolated dynamic func tilde_presentedItemDidChange() {
        Task { @MainActor in
            self.scheduleExternalChangeReload()
        }
    }
}
