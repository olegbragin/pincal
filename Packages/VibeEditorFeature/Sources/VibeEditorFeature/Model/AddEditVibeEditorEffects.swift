//
//  AddEditVibeEditorEffects.swift
//  VibeEditorFeature
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import CoreDomain

/// Something the world has to be told about, derived from a state transition.
///
/// The second pure function, and the same answer `CalendarListEffect` gives to "how does a pure
/// reducer trigger a write?": it does not. This reads the transition and says what should happen;
/// only `AddEditVibeEditorStore` executes it.
public enum AddEditVibeEditorEffect: Equatable, Sendable {
    /// Read the vibe the state names.
    case load
    /// Write the draft as it stands.
    ///
    /// Carries no payload on purpose: the draft *is* `state.vibe`, so the write is whatever the
    /// form shows when the effect runs. A snapshot taken here would be a second copy of the draft
    /// that could disagree with the one on screen.
    case save
    /// Delete the vibe the state names, and the colors under it.
    case deleteVibe
}

/// Derives the effects of one transition.
///
/// Takes the *previous* state as well as the post-action one, for the same two reasons
/// `calendarListEffects` does:
///
/// - `retryWriteTapped` reads the operation it must re-run out of `previous.writeFailure`, which
///   the action deliberately cleared. Nothing else in the new state names it.
/// - The edit cases fire `.save` only when the draft actually moved. Every one of them persists,
///   but a rejected tap — a color index that no longer exists — must not write the state it did
///   not change.
///
/// Nothing is derived from "the user did something": an action that reads as an intent to write
/// still has to have produced a different draft, which is what keeps a no-op tap from becoming a
/// database write.
public func addEditVibeEditorEffects(
    _ action: AddEditVibeEditorAction,
    _ previous: AddEditVibeEditorState,
    _ next: AddEditVibeEditorState
) -> [AddEditVibeEditorEffect] {
    switch action {
    case .appeared:
        // Read from the stage rather than from the id: `AddEditVibeEditorState.init` already puts
        // an existing vibe in `.loading` and a new one in `.content`, and that is the same
        // decision — a new vibe has nothing to read.
        return next.stage == .loading ? [.load] : []

    case .retryLoadTapped:
        // A retry with no id behind it — one the editor can no longer name — has nothing to read
        // and no way to learn anything, so it issues nothing rather than a pointless round trip.
        return next.vibeID > 0 ? [.load] : []

    case .nameChanged, .favoriteToggled, .addColorTapped, .colorChanged, .deleteColorTapped:
        return next.vibe != previous.vibe ? [.save] : []

    case .retryWriteTapped:
        // Read from `previous`: the reducer cleared the failure so that a retry which fails again
        // is recorded afresh instead of leaving a stale one a later success would wrongly clear.
        guard let failure = previous.writeFailure else { return [] }
        return retryEffects(for: failure.operation, in: next)

    case .deleteVibeTapped:
        // A vibe that was never written has nothing to delete: the reducer closes the screen
        // without a round trip, and issuing a delete for id 0 would only ask the port to remove a
        // row that does not exist.
        return next.vibeID > 0 ? [.deleteVibe] : []

    case .selectColorTapped, .loadSucceeded, .vibeNotFound, .loadFailed,
         .saveSucceeded, .saveFailed, .deleteSucceeded, .deleteFailed:
        // Outcomes of effects already issued, or view-only. Nothing to do.
        return []
    }
}

/// The effect that re-runs one failed operation.
///
/// One function for both operations, so a retry of a save and a retry of a delete cannot drift
/// into re-running each other. The delete is guarded again: the only way to reach this with no id
/// is a draft whose row never existed, and asking the port to delete nothing is not the same
/// operation the user saw fail.
private func retryEffects(
    for operation: PCVibeEditorWriteFailure.Operation,
    in state: AddEditVibeEditorState
) -> [AddEditVibeEditorEffect] {
    switch operation {
    case .save:
        return [.save]
    case .deleteVibe:
        return state.vibeID > 0 ? [.deleteVibe] : []
    }
}
