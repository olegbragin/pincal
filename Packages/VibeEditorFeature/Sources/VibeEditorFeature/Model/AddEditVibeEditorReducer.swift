//
//  AddEditVibeEditorReducer.swift
//  VibeEditorFeature
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import CoreDomain

/// The one pure function that decides what an action means.
///
/// A declared `func` rather than a `public let` of function type, for the reason
/// `calendarListReducer` gives: a global `let` of function type has to be `Sendable` in Swift 6,
/// and these types reach `Data` through the colors — fine today, but the constraint is on the
/// shape rather than on today's types, and the declared function has neither problem.
///
/// Pure in the strong sense — it reads only its arguments and touches nothing outside them.
/// Every effectful step is derived separately by `addEditVibeEditorEffects`, which is what lets a
/// test assert a transition with no port, no write and no view.
public func addEditVibeEditorReducer(
    _ state: AddEditVibeEditorState,
    _ action: AddEditVibeEditorAction
) -> AddEditVibeEditorState {
    var next = state

    switch action {
    case .appeared:
        // Nothing to decide: `AddEditVibeEditorState.init` already puts an existing vibe in
        // `.loading` and a new one in `.content`. The *effect* is what `.appeared` is for, and it
        // is derived from that same stage — see `addEditVibeEditorEffects`.
        break

    case let .loadSucceeded(vibe):
        next.vibe = vibe
        next.vibeID = vibe.id
        next.stage = .content
        next.loadFailure = false
        // The first color opens, so the form does not present a list where nothing can be edited
        // without a further tap. A reload after a *save* does not do this — see `.saveSucceeded`.
        next.selectedColorIndex = vibe.colors.isEmpty ? nil : 0

    case .vibeNotFound:
        // Not `loadFailure`: nothing went wrong, there is simply no such row, and offering a
        // Retry for it would invite the user to press a button that cannot succeed.
        next.stage = .notFound

    case .loadFailed:
        // `stage` is left where it was, so a failed re-read keeps whatever the form was already
        // showing. `loadFailure` is what the notice binds to.
        next.loadFailure = true

    case .retryLoadTapped:
        // Cleared here as well as on success, so a retry that fails again is recorded afresh
        // rather than leaving a stale `true` that a later success would look like no change from.
        next.loadFailure = false

    case let .nameChanged(name):
        next.writeFailure = nil
        next.vibe.name = name

    case .favoriteToggled:
        next.writeFailure = nil
        next.vibe.isFavorite.toggle()

    case .addColorTapped:
        next.writeFailure = nil
        next.vibe.colors.append(newColor(among: next.vibe.colors))
        next.selectedColorIndex = next.vibe.colors.count - 1

    case let .selectColorTapped(index):
        // The only action that is deliberately local: which color's fields are open is not part
        // of the vibe, so it neither saves nor clears a failure.
        guard let index else {
            next.selectedColorIndex = nil
            return next
        }
        next.selectedColorIndex = next.vibe.colors.indices.contains(index) ? index : nil

    case let .colorChanged(index, color):
        guard next.vibe.colors.indices.contains(index) else { return state }
        next.writeFailure = nil
        next.vibe.colors[index] = color

    case let .deleteColorTapped(index):
        guard next.vibe.colors.indices.contains(index) else { return state }
        next.writeFailure = nil
        next.vibe.colors.remove(at: index)
        // The selection follows the row that was removed: closing it when it *was* the row, and
        // shifting it up when the row above it went. Otherwise the open fields would silently
        // start editing a different color than the one the user tapped.
        if let selected = next.selectedColorIndex {
            if selected == index {
                next.selectedColorIndex = nil
            } else if selected > index {
                next.selectedColorIndex = selected - 1
            }
        }

    case let .saveSucceeded(stored):
        next.writeFailure = nil
        next.vibeID = stored.id
        next.vibe.id = stored.id
        adoptColorIDs(from: stored, into: &next)

    case let .saveFailed(failure):
        // The draft is left exactly as the user left it. Reverting it would throw away the edit
        // they can see, and the write they are being offered a retry for is that edit.
        next.writeFailure = failure

    case .deleteVibeTapped:
        next.writeFailure = nil
        // A vibe that was never written has nothing to delete, so the screen closes without a
        // round trip. An existing one waits for `.deleteSucceeded`, because a delete that fails
        // must leave the form on screen with its failure.
        if !next.isPersisted {
            next.stage = .deleted
        }

    case .deleteSucceeded:
        next.stage = .deleted

    case let .deleteFailed(failure):
        next.writeFailure = failure

    case .retryWriteTapped:
        // Cleared before the effect runs, so a failure that recurs is recorded afresh rather
        // than leaving a stale one that a later success would wrongly clear.
        next.writeFailure = nil
    }

    return next
}

/// The color a tap on "add" creates.
///
/// The first role nothing else claims, so a vibe the user builds up from empty ends up with one
/// color per role and no duplicates to explain. When every role is taken it falls back to
/// `.background`: refusing the tap would leave a button that does nothing, and a duplicate role
/// is a state the user can see and fix.
///
/// White and opaque, because a new row has to be visible to be edited — an empty value renders as
/// nothing at all, which reads as a broken row rather than an unfinished one.
private func newColor(among colors: [PinVibeColor]) -> PinVibeColor {
    let taken = Set(colors.map(\.role))
    let role = VibeColorRole.allCases.first { !taken.contains($0.rawValue) } ?? .background
    return PinVibeColor(
        name: "",
        role: role.rawValue,
        type: VibeColorType.hex.rawValue,
        value: Data("#FFFFFF".utf8)
    )
}

/// Fills in the ids the store assigned to colors that were new when the save was issued.
///
/// The editor needs them: a color with `id == 0` is an *insert* on the next save, so a draft that
/// never learned its ids would delete and re-insert every row on every keystroke.
///
/// Deliberately narrow in two ways, and both are about not losing an edit:
///
/// - Only `id` is adopted. The stored copy is *not* written over the draft, so an edit made while
///   the save was in flight survives the reload that reports it.
/// - Adoption is skipped unless the stored list is the same list the save was given. Ids are
///   matched by position, which is only sound when the two agree; when they do not — the user
///   deleted a color in the meantime — the draft keeps its zeros and the next save reconciles the
///   rows by content. Converging one keystroke later is the right trade against guessing wrong
///   and attaching an edit to the wrong row.
private func adoptColorIDs(from stored: PinVibe, into state: inout AddEditVibeEditorState) {
    guard state.vibe.colors.count == stored.colors.count else { return }
    for index in state.vibe.colors.indices where sameContent(state.vibe.colors[index], stored.colors[index]) {
        state.vibe.colors[index].id = stored.colors[index].id
    }
}

/// Whether two colors are the same color, ignoring the id the store assigned.
private func sameContent(_ lhs: PinVibeColor, _ rhs: PinVibeColor) -> Bool {
    lhs.name == rhs.name
        && lhs.role == rhs.role
        && lhs.type == rhs.type
        && lhs.value == rhs.value
        && lhs.alpha == rhs.alpha
}
