//
//  PCVibeEditorWriteFailure.swift
//  VibeEditorFeature
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation

/// A vibe-editor write that did not land.
///
/// A value, not an event, and for the same reason `PCCalendarListWriteFailure` is one: **the
/// thing that failed is the thing that has to be retried.** "Retry" on a failed delete must not
/// become a retry of whatever the user typed next, and the draft they were editing may have moved
/// on by the time the failure is shown.
///
/// Deliberately free of any user-facing wording. What went wrong is this package's business; what
/// to *say* about it belongs to whoever presents it — the same split `PCFailedSave` keeps, which
/// is why `message` is the raw error rather than a sentence.
public struct PCVibeEditorWriteFailure: Equatable, Sendable {
    /// What was attempted. Decides which retry runs and what the notice offers.
    public enum Operation: Equatable, Sendable {
        /// `saveVibe` with the draft as it stood.
        case save
        /// `deleteVibe` for this vibe.
        case deleteVibe
    }

    public let operation: Operation

    /// The raw error. Best available fallback only — see the type comment.
    public let message: String

    public init(operation: Operation, message: String) {
        self.operation = operation
        self.message = message
    }
}
