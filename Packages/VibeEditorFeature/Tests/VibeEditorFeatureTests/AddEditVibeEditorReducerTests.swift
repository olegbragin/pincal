//
//  AddEditVibeEditorReducerTests.swift
//  VibeEditorFeatureTests
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import Testing
import CoreDomain
@testable import VibeEditorFeature

/// The reducer's transitions, asserted on bare state.
///
/// No port, no store and no view: the reducer is pure, so every one of these is one call and one
/// comparison. That is the point of the split, and it is why the editor's real behaviour can be
/// pinned here even though nothing in this file can write anything.
@Suite("AddEditVibeEditor Reducer Tests")
struct AddEditVibeEditorReducerTests {
    // MARK: - Loading

    @Test("appearing leaves an existing vibe loading, for the effects to read")
    func appearedKeepsExistingVibeLoading() {
        let state = AddEditVibeEditorState(vibeID: 7)
        #expect(state.stage == .loading)
        #expect(addEditVibeEditorReducer(state, .appeared) == state)
    }

    @Test("appearing leaves a new vibe in content: there is nothing to read")
    func appearedKeepsNewVibeInContent() {
        let state = AddEditVibeEditorState()
        #expect(state.stage == .content)
        #expect(addEditVibeEditorReducer(state, .appeared) == state)
    }

    @Test("a loaded vibe becomes the draft, with its id and its first colour open")
    func loadSucceededAdoptsTheStoredVibe() {
        let stored = PinVibe(id: 7, name: "Nord", isFavorite: true, colors: [color(id: 1), color(id: 2)])

        let next = addEditVibeEditorReducer(AddEditVibeEditorState(vibeID: 7), .loadSucceeded(stored))

        #expect(next.vibe == stored)
        #expect(next.vibeID == 7)
        #expect(next.stage == .content)
        #expect(next.selectedColorIndex == 0)
        #expect(next.writeFailure == nil)
    }

    @Test("a loaded vibe with no colours opens nothing")
    func loadSucceededWithNoColorsSelectsNothing() {
        let stored = PinVibe(id: 7, name: "Bare")

        let next = addEditVibeEditorReducer(AddEditVibeEditorState(vibeID: 7), .loadSucceeded(stored))

        #expect(next.selectedColorIndex == nil)
    }

    @Test("a load that lands clears a failure recorded before it")
    func loadSucceededClearsLoadFailure() {
        var state = AddEditVibeEditorState(vibeID: 7)
        state.loadFailure = true

        #expect(addEditVibeEditorReducer(state, .loadSucceeded(PinVibe(id: 7, name: "A"))).loadFailure == false)
    }

    @Test("an id that names nothing is notFound rather than a failure")
    func vibeNotFoundChangesStageOnly() {
        let next = addEditVibeEditorReducer(AddEditVibeEditorState(vibeID: 7), .vibeNotFound)

        #expect(next.stage == .notFound)
        #expect(next.loadFailure == false)
    }

    @Test("a failed read records the failure and keeps the stage it had")
    func loadFailedKeepsTheStage() {
        var state = AddEditVibeEditorState(vibeID: 7)
        state.stage = .content
        state.vibe = PinVibe(id: 7, name: "Kept")

        let next = addEditVibeEditorReducer(state, .loadFailed)

        #expect(next.loadFailure)
        #expect(next.stage == .content)
        #expect(next.vibe.name == "Kept")
    }

    @Test("a retry clears the failure it is retrying")
    func retryLoadClearsFailure() {
        var state = AddEditVibeEditorState(vibeID: 7)
        state.loadFailure = true

        #expect(addEditVibeEditorReducer(state, .retryLoadTapped).loadFailure == false)
    }

    // MARK: - Edits

    @Test("a name change lands in the draft and clears a standing write failure")
    func nameChangedWritesTheDraft() {
        var state = AddEditVibeEditorState(vibeID: 7)
        state.writeFailure = PCVibeEditorWriteFailure(operation: .save, message: "nope")

        let next = addEditVibeEditorReducer(state, .nameChanged("Dusk"))

        #expect(next.vibe.name == "Dusk")
        #expect(next.writeFailure == nil)
    }

    @Test("favourite toggles both ways from one action")
    func favoriteToggles() {
        let state = AddEditVibeEditorState()

        let on = addEditVibeEditorReducer(state, .favoriteToggled)
        let off = addEditVibeEditorReducer(on, .favoriteToggled)

        #expect(on.vibe.isFavorite)
        #expect(off.vibe.isFavorite == false)
    }

    @Test("adding a colour appends it, opens it, and gives it the first free role")
    func addColorAppendsAndSelects() {
        var state = AddEditVibeEditorState()
        state.vibe.colors = [color(role: .background)]

        let next = addEditVibeEditorReducer(state, .addColorTapped)

        #expect(next.vibe.colors.count == 2)
        #expect(next.vibe.colors[1].role == VibeColorRole.backgroundMain.rawValue)
        #expect(next.vibe.colors[1].name.isEmpty)
        #expect(next.vibe.colors[1].alpha == 255)
        #expect(next.vibe.colors[1].valueString == "#FFFFFF")
        #expect(next.selectedColorIndex == 1)
    }

    @Test("adding a colour to an empty vibe starts at the first role")
    func addColorToEmptyVibe() {
        let next = addEditVibeEditorReducer(AddEditVibeEditorState(), .addColorTapped)

        #expect(next.vibe.colors.first?.role == VibeColorRole.background.rawValue)
    }

    @Test("adding a colour when every role is taken falls back to a duplicate rather than refusing")
    func addColorWithEveryRoleTaken() {
        var state = AddEditVibeEditorState()
        state.vibe.colors = VibeColorRole.allCases.map { color(role: $0) }

        let next = addEditVibeEditorReducer(state, .addColorTapped)

        #expect(next.vibe.colors.count == VibeColorRole.allCases.count + 1)
        #expect(next.vibe.colors.last?.role == VibeColorRole.background.rawValue)
    }

    @Test("selecting a colour opens it, and selecting outside the list closes everything")
    func selectColor() {
        var state = AddEditVibeEditorState()
        state.vibe.colors = [color(), color()]

        #expect(addEditVibeEditorReducer(state, .selectColorTapped(1)).selectedColorIndex == 1)
        #expect(addEditVibeEditorReducer(state, .selectColorTapped(9)).selectedColorIndex == nil)
        #expect(addEditVibeEditorReducer(state, .selectColorTapped(nil)).selectedColorIndex == nil)
    }

    @Test("a colour change replaces the row it names")
    func colorChanged() {
        var state = AddEditVibeEditorState()
        state.vibe.colors = [color(name: "Before")]
        let changed = color(name: "After")

        let next = addEditVibeEditorReducer(state, .colorChanged(index: 0, color: changed))

        #expect(next.vibe.colors == [changed])
    }

    @Test("a colour change for a row that is gone changes nothing")
    func colorChangedOutOfRange() {
        var state = AddEditVibeEditorState()
        state.vibe.colors = [color()]
        state.writeFailure = PCVibeEditorWriteFailure(operation: .save, message: "nope")

        let next = addEditVibeEditorReducer(state, .colorChanged(index: 4, color: color(name: "Ghost")))

        #expect(next == state)
    }

    @Test("deleting the open colour closes it")
    func deletingSelectedColorClosesIt() {
        var state = AddEditVibeEditorState()
        state.vibe.colors = [color(name: "A"), color(name: "B"), color(name: "C")]
        state.selectedColorIndex = 1

        let next = addEditVibeEditorReducer(state, .deleteColorTapped(index: 1))

        #expect(next.vibe.colors.map(\.name) == ["A", "C"])
        #expect(next.selectedColorIndex == nil)
    }

    @Test("deleting a colour above the open one shifts the selection down with it")
    func deletingColorAboveSelectedShiftsSelection() {
        var state = AddEditVibeEditorState()
        state.vibe.colors = [color(name: "A"), color(name: "B"), color(name: "C")]
        state.selectedColorIndex = 2

        let next = addEditVibeEditorReducer(state, .deleteColorTapped(index: 0))

        #expect(next.selectedColorIndex == 1)
        #expect(next.vibe.colors.count == 2)
    }

    @Test("deleting a colour below the open one leaves the selection alone")
    func deletingColorBelowSelectedKeepsSelection() {
        var state = AddEditVibeEditorState()
        state.vibe.colors = [color(name: "A"), color(name: "B")]
        state.selectedColorIndex = 0

        let next = addEditVibeEditorReducer(state, .deleteColorTapped(index: 1))

        #expect(next.selectedColorIndex == 0)
    }

    @Test("deleting a colour that is not there changes nothing")
    func deleteColorOutOfRange() {
        var state = AddEditVibeEditorState()
        state.vibe.colors = [color(name: "A")]

        #expect(addEditVibeEditorReducer(state, .deleteColorTapped(index: 3)) == state)
    }

    // MARK: - Write outcomes

    @Test("a save that lands adopts the assigned ids and leaves the draft untouched")
    func saveSucceededAdoptsIDs() {
        var state = AddEditVibeEditorState()
        state.vibe = PinVibe(name: "Dusk", colors: [color(name: "A"), color(name: "B")])
        state.writeFailure = PCVibeEditorWriteFailure(operation: .save, message: "nope")
        let stored = PinVibe(id: 5, name: "Dusk", colors: [color(id: 11, name: "A"), color(id: 12, name: "B")])

        let next = addEditVibeEditorReducer(state, .saveSucceeded(stored))

        #expect(next.vibeID == 5)
        #expect(next.vibe.id == 5)
        #expect(next.vibe.colors.map(\.id) == [11, 12])
        #expect(next.vibe.name == "Dusk")
        #expect(next.writeFailure == nil)
    }

    @Test("a save whose stored list has moved on keeps the draft's ids as they were")
    func saveSucceededWithADifferentColorCountKeepsTheDraft() {
        var state = AddEditVibeEditorState()
        state.vibe = PinVibe(name: "Dusk", colors: [color(name: "A"), color(name: "B")])
        // One colour: the user deleted one while the save was in flight, so the stored list is not
        // the list the save was given and matching ids by position would attach them to the wrong
        // rows.
        let stored = PinVibe(id: 5, name: "Dusk", colors: [color(id: 11, name: "A")])

        let next = addEditVibeEditorReducer(state, .saveSucceeded(stored))

        #expect(next.vibe.id == 5)
        #expect(next.vibe.colors.map(\.id) == [0, 0])
        #expect(next.vibe.colors.count == 2)
    }

    @Test("a save that lands does not reopen a colour the user closed")
    func saveSucceededLeavesSelectionAlone() {
        var state = AddEditVibeEditorState()
        state.vibe = PinVibe(id: 5, name: "Dusk", colors: [color(id: 1)])
        state.selectedColorIndex = nil

        let next = addEditVibeEditorReducer(state, .saveSucceeded(state.vibe))

        #expect(next.selectedColorIndex == nil)
    }

    @Test("a failed save records that operation and keeps the draft")
    func saveFailedKeepsTheDraft() {
        var state = AddEditVibeEditorState()
        state.vibe.name = "Typed"
        let failure = PCVibeEditorWriteFailure(operation: .save, message: "nope")

        let next = addEditVibeEditorReducer(state, .saveFailed(failure))

        #expect(next.writeFailure == failure)
        #expect(next.vibe.name == "Typed")
        #expect(next.stage == .content)
    }

    @Test("a retry clears the failure it is retrying")
    func retryWriteClearsFailure() {
        var state = AddEditVibeEditorState()
        state.writeFailure = PCVibeEditorWriteFailure(operation: .deleteVibe, message: "nope")

        #expect(addEditVibeEditorReducer(state, .retryWriteTapped).writeFailure == nil)
    }

    // MARK: - Deletion

    @Test("deleting a stored vibe waits for the store rather than closing the screen")
    func deletePersistedVibeWaits() {
        var state = AddEditVibeEditorState(vibeID: 5)
        state.stage = .content

        let next = addEditVibeEditorReducer(state, .deleteVibeTapped)

        // Still on screen: a delete that fails has to leave the form where it was with its
        // failure, which it cannot do if the tap has already closed the screen.
        #expect(next.stage == .content)
        #expect(next.stage != .deleted)
    }

    @Test("deleting a vibe that was never written closes the screen with no round trip")
    func deleteUnpersistedVibeClosesImmediately() {
        let next = addEditVibeEditorReducer(AddEditVibeEditorState(), .deleteVibeTapped)

        #expect(next.stage == .deleted)
    }

    @Test("a placed delete closes the screen")
    func deleteSucceededCloses() {
        #expect(addEditVibeEditorReducer(AddEditVibeEditorState(vibeID: 5), .deleteSucceeded).stage == .deleted)
    }

    @Test("a delete that failed keeps the screen and records the operation")
    func deleteFailedKeepsTheScreen() {
        var state = AddEditVibeEditorState(vibeID: 5)
        state.stage = .content
        let failure = PCVibeEditorWriteFailure(operation: .deleteVibe, message: "nope")

        let next = addEditVibeEditorReducer(state, .deleteFailed(failure))

        #expect(next.stage == .content)
        #expect(next.writeFailure == failure)
    }
}

/// The effects, asserted the same way: a transition in, a list of things to tell the world out.
@Suite("AddEditVibeEditor Effects Tests")
struct AddEditVibeEditorEffectsTests {
    @Test("appearing reads an existing vibe and does not read a new one")
    func appeared() {
        let existing = AddEditVibeEditorState(vibeID: 7)
        #expect(addEditVibeEditorEffects(.appeared, existing, existing) == [.load])

        let fresh = AddEditVibeEditorState()
        #expect(addEditVibeEditorEffects(.appeared, fresh, fresh) == [])
    }

    @Test("a retry reads only when the editor can still name a row")
    func retryLoad() {
        var state = AddEditVibeEditorState(vibeID: 7)
        state.loadFailure = true
        let next = addEditVibeEditorReducer(state, .retryLoadTapped)
        #expect(addEditVibeEditorEffects(.retryLoadTapped, state, next) == [.load])

        #expect(addEditVibeEditorEffects(.retryLoadTapped, AddEditVibeEditorState(), AddEditVibeEditorState()) == [])
    }

    @Test("every edit that changes the draft saves")
    func editsSaveWhenTheDraftMoves() {
        var base = AddEditVibeEditorState()
        base.vibe.colors = [color(name: "A")]

        let actions: [AddEditVibeEditorAction] = [
            .nameChanged("Dusk"),
            .favoriteToggled,
            .addColorTapped,
            .colorChanged(index: 0, color: color(name: "B")),
            .deleteColorTapped(index: 0),
        ]

        for action in actions {
            let next = addEditVibeEditorReducer(base, action)
            #expect(next != base)
            #expect(addEditVibeEditorEffects(action, base, next) == [.save])
        }
    }

    @Test("an edit that changes nothing does not write")
    func editsThatChangeNothingDoNotSave() {
        var base = AddEditVibeEditorState()
        base.vibe.colors = [color(name: "A")]

        let action = AddEditVibeEditorAction.colorChanged(index: 4, color: color(name: "Ghost"))
        let next = addEditVibeEditorReducer(base, action)

        #expect(addEditVibeEditorEffects(action, base, next) == [])
    }

    @Test("opening a colour saves nothing: selection is not stored")
    func selectingAColorDoesNotSave() {
        var base = AddEditVibeEditorState()
        base.vibe.colors = [color()]
        let next = addEditVibeEditorReducer(base, .selectColorTapped(0))

        #expect(addEditVibeEditorEffects(.selectColorTapped(0), base, next) == [])
    }

    @Test("a retry re-runs the operation that failed, and only that one")
    func retryWrite() {
        var saveState = AddEditVibeEditorState(vibeID: 5)
        saveState.writeFailure = PCVibeEditorWriteFailure(operation: .save, message: "nope")
        let afterSaveRetry = addEditVibeEditorReducer(saveState, .retryWriteTapped)
        #expect(addEditVibeEditorEffects(.retryWriteTapped, saveState, afterSaveRetry) == [.save])

        var deleteState = AddEditVibeEditorState(vibeID: 5)
        deleteState.writeFailure = PCVibeEditorWriteFailure(operation: .deleteVibe, message: "nope")
        let afterDeleteRetry = addEditVibeEditorReducer(deleteState, .retryWriteTapped)
        #expect(addEditVibeEditorEffects(.retryWriteTapped, deleteState, afterDeleteRetry) == [.deleteVibe])

        let noFailure = AddEditVibeEditorState(vibeID: 5)
        #expect(addEditVibeEditorEffects(.retryWriteTapped, noFailure, noFailure) == [])
    }

    @Test("deleting deletes a row and skips a vibe that was never written")
    func deleteVibe() {
        let existing = AddEditVibeEditorState(vibeID: 5)
        let afterTap = addEditVibeEditorReducer(existing, .deleteVibeTapped)
        #expect(addEditVibeEditorEffects(.deleteVibeTapped, existing, afterTap) == [.deleteVibe])

        let fresh = AddEditVibeEditorState()
        let afterFreshTap = addEditVibeEditorReducer(fresh, .deleteVibeTapped)
        #expect(addEditVibeEditorEffects(.deleteVibeTapped, fresh, afterFreshTap) == [])
    }

    @Test("outcomes and view-only actions issue nothing")
    func outcomesIssueNothing() {
        let state = AddEditVibeEditorState(vibeID: 5)
        let outcomes: [AddEditVibeEditorAction] = [
            .loadSucceeded(PinVibe(id: 5, name: "Dusk")),
            .vibeNotFound,
            .loadFailed,
            .saveSucceeded(PinVibe(id: 5, name: "Dusk")),
            .saveFailed(PCVibeEditorWriteFailure(operation: .save, message: "nope")),
            .deleteSucceeded,
            .deleteFailed(PCVibeEditorWriteFailure(operation: .deleteVibe, message: "nope")),
        ]

        for action in outcomes {
            let next = addEditVibeEditorReducer(state, action)
            #expect(addEditVibeEditorEffects(action, state, next) == [])
        }
    }
}

/// A colour fixture.
///
/// `#FF0000` rather than an empty value, so a test that forgets to set a value still produces a
/// colour a hex field can show.
private func color(
    id: Int64 = 0,
    name: String = "Accent",
    role: VibeColorRole = .accent,
    hex: String = "#FF0000",
    alpha: Int = 255
) -> PinVibeColor {
    PinVibeColor(
        id: id,
        name: name,
        role: role.rawValue,
        type: VibeColorType.hex.rawValue,
        value: Data(hex.utf8),
        alpha: alpha
    )
}
