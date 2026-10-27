//
//  AddEditVibeEditorAction.swift
//  VibeEditorFeature
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import CoreDomain

/// Everything that can happen to the vibe editor.
///
/// An action is a *statement of intent*, not a command: it says what the user did, and the reducer
/// decides what that means. A view never assigns state — it sends, and reads the result.
///
/// The split between "changed" and "outcome" carries the same weight it does in
/// `CalendarListAction`: `.saveSucceeded` exists so the reducer — not the store — owns what a
/// stored copy means for the draft, and so a test can assert it with no port at all.
///
/// No case carries an `Error`. State has to stay `Equatable` for the reducer tests, and an error
/// is neither `Equatable` nor something a transition should be described by. Failures reach the
/// owner through the effect that produced them instead.
public enum AddEditVibeEditorAction: Equatable {
    // MARK: Loading

    /// The screen appeared. Only a vibe that already exists has anything to read.
    case appeared
    case loadSucceeded(PinVibe)
    /// The read worked and the id names nothing.
    case vibeNotFound
    /// Deliberately carries nothing — see the type comment. The raw error is raised to
    /// `onLoadFailed` by the effect that caught it.
    case loadFailed
    case retryLoadTapped

    // MARK: Edits — every one of these persists

    case nameChanged(String)
    case favoriteToggled
    case addColorTapped
    /// Opens (or closes) one color's fields. Local only: selection is not stored.
    case selectColorTapped(Int?)
    case colorChanged(index: Int, color: PinVibeColor)
    case deleteColorTapped(index: Int)

    // MARK: Write outcomes

    case saveSucceeded(PinVibe)
    case saveFailed(PCVibeEditorWriteFailure)

    // MARK: Deletion

    case deleteVibeTapped
    case deleteSucceeded
    case deleteFailed(PCVibeEditorWriteFailure)

    // MARK: Retry

    /// Re-runs the operation named by `writeFailure`, exactly as it was attempted.
    case retryWriteTapped
}
