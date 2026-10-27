//
//  AddEditVibeEditorState.swift
//  VibeEditorFeature
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import CoreDomain

/// The whole of the vibe editor's state, as a value.
///
/// Mutated only by `addEditVibeEditorReducer`, so every transition can be read in one place and
/// asserted on without constructing a view model or a fake port — the same split
/// `CalendarListState` keeps for the calendar list.
///
/// **The draft is the state.** `vibe` is the thing on screen *and* the thing written: an edit
/// mutates it and immediately issues the save, so there is no separate "edited copy" that can
/// disagree with what the user is looking at. That is why the struct carries the colors too,
/// even though storage keeps them in their own rows — a caller that had to fetch them separately
/// would need the storage layer's shape.
public struct AddEditVibeEditorState: Equatable {
    /// What the screen is showing.
    public enum Stage: Equatable {
        /// A read is in flight and there is nothing to show yet.
        case loading
        /// The form is usable. A brand-new vibe starts here: there is nothing to read.
        case content
        /// The id the editor was opened with names nothing. Distinct from `loading`, because a
        /// spinner over a row that will never arrive is a screen that never resolves.
        case notFound
        /// The vibe was deleted from this screen. The owner closes it.
        case deleted
    }

    /// The stored vibe this editor is for, or `0` for one that has not been created yet.
    ///
    /// Kept beside `vibe.id` because the two answer different questions during a create: this is
    /// "which row was I opened for" (fixed for the life of the screen) and `vibe.id` is "has the
    /// row been written yet" (0 until the first save lands).
    public var vibeID: Int64

    /// The live draft.
    public var vibe: PinVibe

    public var stage: Stage

    /// Which color's fields are open, by position in `vibe.colors`.
    ///
    /// An index rather than an id because a color that has just been added has no id yet — every
    /// unsaved color carries `0`, so selecting by id could not tell two of them apart.
    public var selectedColorIndex: Int?

    /// The last read failed, cleared by the next successful one.
    ///
    /// Sticky across a retry, exactly as `CalendarListState.loadFailure` is: a retry is a
    /// re-read and the notice should stay up until a read actually lands, not disappear the
    /// instant the user taps the button that offers it.
    public var loadFailure: Bool

    /// A write that did not land, cleared by the next attempt or by retrying.
    ///
    /// Separate from `loadFailure` because the remedies differ: a failed read is retried as-is,
    /// while a failed write has to be retried as the specific operation it was — and a delete has
    /// to be asked for again rather than replayed behind the user's back.
    public var writeFailure: PCVibeEditorWriteFailure?

    public init(vibeID: Int64 = 0) {
        self.vibeID = vibeID
        self.vibe = PinVibe(name: "")
        // A new vibe needs no read: everything it holds is what the user is about to type.
        self.stage = vibeID == 0 ? .content : .loading
        self.selectedColorIndex = nil
        self.loadFailure = false
        self.writeFailure = nil
    }

    /// Whether this vibe exists in storage yet.
    public var isPersisted: Bool {
        vibeID > 0
    }
}
