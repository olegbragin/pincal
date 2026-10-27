//
//  AddEditVibeEditorStore.swift
//  VibeEditorFeature
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import CoreDomain

/// The single owner of `AddEditVibeEditorState`, and the only thing that talks to the port.
///
/// The same shape as `CalendarListStore`: one `send`, a pure reducer deciding what an action
/// means, and a second pure function saying what the world should be told. Nothing outside this
/// type assigns `state`.
///
/// Effects run in a `Task` rather than being awaited by `send`, because every caller is a
/// synchronous view command — a keystroke, a toggle, a button — and making the UI await a write
/// would put storage on the path of a user's typing. A failed write comes back as an action
/// rather than as a throw, so the outcome re-enters through the same funnel as the intent.
///
/// Every edit writes, so this is a busier writer than the calendar list: a name typed one letter
/// at a time is one write per letter. That is deliberate — "edits persist as they are made" is the
/// rule the rest of the app keeps, and the alternative is a save button, which the batch editor
/// already argued against.
@MainActor
@Observable
public final class AddEditVibeEditorStore {
    /// The whole of the screen's state. Everything the UI reads is either here or projected from
    /// it, so there is one place to look and nothing can disagree with itself.
    public private(set) var state: AddEditVibeEditorState

    @ObservationIgnored private let persisting: any VibePersisting

    /// Told when a read fails, with the error that came back.
    ///
    /// Raised by the failing effect rather than through an action, because the state has to stay
    /// `Equatable` and an `Error` is neither `Equatable` nor something a transition should be
    /// described by.
    @ObservationIgnored public var onLoadFailed: ((any Error) -> Void)?

    /// Told when a write fails, with the failure that has to be retried.
    @ObservationIgnored public var onWriteFailed: ((PCVibeEditorWriteFailure) -> Void)?

    /// - Parameter vibeID: the row this editor was opened for, or `nil` for a new vibe.
    public init(vibeID: Int64? = nil, persisting: any VibePersisting) {
        self.state = AddEditVibeEditorState(vibeID: vibeID ?? 0)
        self.persisting = persisting
    }

    // MARK: - The one mutation point

    /// The single funnel every state change goes through.
    ///
    /// State is committed before effects are issued, so an effect reads the state the views are
    /// already showing, and a rejected action — one whose transition returns the state unchanged —
    /// runs no effect at all rather than issuing a pointless write.
    public func send(_ action: AddEditVibeEditorAction) {
        let previous = state
        let next = commit(action)
        for effect in addEditVibeEditorEffects(action, previous, next) {
            perform(effect)
        }
    }

    /// Applies an action's transition without running its effects. Returns the new state so
    /// `send` can hand both it and the previous one to `addEditVibeEditorEffects`.
    @discardableResult
    private func commit(_ action: AddEditVibeEditorAction) -> AddEditVibeEditorState {
        let previous = state
        let next = addEditVibeEditorReducer(previous, action)
        if next != previous {
            state = next
        }
        return next
    }

    // MARK: - Executing effects

    /// The last effect issued, so the next one can wait for it.
    @ObservationIgnored private var effectTail: Task<Void, Never>?

    /// Queues an effect behind every effect already issued.
    ///
    /// Chained rather than spawned, for the reason `CalendarListStore.perform` gives: the port is
    /// not safe to interleave. `saveVibe` is a read-modify-write — it deletes the colors absent
    /// from the input, then re-inserts — split by an `await` inside one transaction; two of them
    /// racing can delete a color the other just wrote. Here it is also a correctness question
    /// rather than only an ordering one: the second save of a new vibe must see the id the first
    /// one returned, or it inserts a second row and the first becomes unreachable.
    ///
    /// Deliberately *not* `async`: `send` has to stay synchronous because every caller is a view
    /// command. See the type comment.
    ///
    /// Strong `self`, so a queued write runs even if the screen goes away mid-flight. An edit the
    /// user already made is not one that may be dropped because a view disappeared.
    private func perform(_ effect: AddEditVibeEditorEffect) {
        let previous = effectTail
        effectTail = Task {
            await previous?.value
            await run(effect)
        }
    }

    private func run(_ effect: AddEditVibeEditorEffect) async {
        switch effect {
        case .load:
            await load()

        case .save:
            await save()

        case .deleteVibe:
            await delete()
        }
    }

    // MARK: - Reads

    /// Reads the vibe this editor was opened for and reports the result back as an action.
    ///
    /// A missing row is `.vibeNotFound` rather than a failure: nothing went wrong, there is simply
    /// no such vibe, and the editor cannot offer a retry for a read that cannot succeed.
    private func load() async {
        do {
            guard let stored = try await persisting.vibe(id: state.vibeID) else {
                send(.vibeNotFound)
                return
            }
            send(.loadSucceeded(stored))
        } catch {
            send(.loadFailed)
            onLoadFailed?(error)
        }
    }

    // MARK: - Writes

    /// Writes the draft, then reads it back so the rows the store created learn their ids.
    ///
    /// The re-read is not optional politeness. `saveVibe` reports the *vibe's* id and nothing else,
    /// so a color that was new when the save was issued comes back with `id == 0` unless the draft
    /// asks again — and a color with `id == 0` is an insert on the next save. Without this, every
    /// keystroke would delete and re-insert every color row, and a color's identity would never
    /// survive the write that created it.
    ///
    /// A failed re-read does not fail the save: the write landed, and reporting a failure would
    /// invite a retry that duplicates nothing but tells the user their edit was lost when it was
    /// not. The draft keeps its zeros instead, and the next save reconciles the colors by content.
    private func save() async {
        let draft = state.vibe
        do {
            let id = try await persisting.saveVibe(draft)
            var stored = draft
            stored.id = id
            if let reloaded = try? await persisting.vibe(id: id) {
                stored = reloaded
            }
            send(.saveSucceeded(stored))
        } catch {
            fail(.save, error: error)
        }
    }

    /// Deletes the vibe on screen, its colors, and every calendar's pointer at it.
    private func delete() async {
        do {
            try await persisting.deleteVibe(id: state.vibeID)
            send(.deleteSucceeded)
        } catch {
            fail(.deleteVibe, error: error)
        }
    }

    /// Records a failed write. The last one wins.
    ///
    /// Last-wins rather than first-wins because each failure carries its own retry, and offering a
    /// retry for something that has since failed differently would replay the wrong operation.
    ///
    /// `onWriteFailed` is raised from here rather than observed from `state.writeFailure`, for the
    /// reason `CalendarListStore.fail` gives: observing a state change cannot see two identical
    /// failures in a row, because the value did not move — and "it failed, I retried, it failed
    /// again" is exactly the case a diagnostics record most needs to show.
    private func fail(_ operation: PCVibeEditorWriteFailure.Operation, error: any Error) {
        let failure = PCVibeEditorWriteFailure(
            operation: operation,
            message: userFacingDescription(of: error)
        )
        switch operation {
        case .save:
            send(.saveFailed(failure))
        case .deleteVibe:
            send(.deleteFailed(failure))
        }
        onWriteFailed?(failure)
    }

    /// The best available description of an error, for a failure that has to outlive it.
    ///
    /// `CalendarListFeature` has the same helper as an internal extension on `Error`, and this
    /// package cannot see it — the duplication is the price of the module boundary rather than an
    /// oversight. The fallback is `String(describing: Self.self)` rather than
    /// `localizedDescription`, because a bare `NSError` reports "The operation couldn't be
    /// completed", which says nothing a reader could act on.
    private func userFacingDescription(of error: any Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? String(describing: Swift.type(of: error))
    }
}
