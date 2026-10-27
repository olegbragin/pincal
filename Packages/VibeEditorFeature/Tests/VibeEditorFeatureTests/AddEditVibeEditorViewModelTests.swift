//
//  AddEditVibeEditorViewModelTests.swift
//  VibeEditorFeatureTests
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import Testing
import CoreDomain
@testable import VibeEditorFeature

/// The view model's bindings and commands, driven through the real store over a stub port.
///
/// These are the tests that own the *wiring*: that a binding reaches the store, that the store's
/// effects reach the port, and that what the port returns reaches the projections the view reads.
/// The reducer suite above already pins what each transition means, so nothing here re-asserts a
/// transition — it asserts that the transition happens at all.
@MainActor
@Suite("AddEditVibeEditor View Model Tests")
struct AddEditVibeEditorViewModelTests {
    // MARK: - Loading

    @Test("a new vibe reads nothing and is ready to type into")
    func newVibeDoesNotRead() async {
        let stub = VibePersistingStub()
        let viewModel = AddEditVibeEditorViewModel(persisting: stub)

        viewModel.appeared()

        #expect(viewModel.isContent)
        #expect(viewModel.isLoading == false)
        let reads = await stub.read()
        #expect(reads.isEmpty)
    }

    @Test("an existing vibe is read into the form, colors and all")
    func existingVibeLoads() async {
        let stored = PinVibe(id: 4, name: "Dusk", isFavorite: true, colors: [color(id: 1, name: "Accent")])
        let stub = VibePersistingStub(seed: [stored])
        let viewModel = AddEditVibeEditorViewModel(vibeID: 4, persisting: stub)
        #expect(viewModel.isLoading)

        viewModel.appeared()
        await waitUntil { viewModel.isContent }

        #expect(viewModel.name == "Dusk")
        #expect(viewModel.isFavorite)
        #expect(viewModel.colors.map(\.name) == ["Accent"])
        #expect(viewModel.selectedColorIndex == 0)
        #expect(viewModel.isDeleteAvailable)
    }

    @Test("a new vibe offers no delete, because there is no row to remove")
    func newVibeHasNoDelete() {
        let viewModel = AddEditVibeEditorViewModel(persisting: VibePersistingStub())

        viewModel.appeared()

        #expect(viewModel.isContent)
        #expect(viewModel.isDeleteAvailable == false)
    }

    @Test("an id that names nothing is notFound rather than a failure")
    func missingVibeIsNotFound() async {
        let viewModel = AddEditVibeEditorViewModel(vibeID: 9, persisting: VibePersistingStub())

        viewModel.appeared()
        await waitUntil { viewModel.isNotFound }

        #expect(viewModel.loadFailure == false)
        #expect(viewModel.isDeleteAvailable == false)
    }

    @Test("a failed read is recorded and reported, and a retry that lands clears it")
    func failedReadIsReportedAndRetried() async {
        let stored = PinVibe(id: 4, name: "Dusk")
        let stub = VibePersistingStub(seed: [stored])
        await stub.setReadFailure(TestVibeError.readFailed)
        let viewModel = AddEditVibeEditorViewModel(vibeID: 4, persisting: stub)

        var reported: [any Error] = []
        viewModel.store.onLoadFailed = { reported.append($0) }

        viewModel.appeared()
        await waitUntil { viewModel.loadFailure }

        #expect(reported.count == 1)
        #expect(reported.first as? TestVibeError == .readFailed)
        // The stage is untouched: the form is not swapped for an error screen over a read that may
        // succeed on the next tap.
        #expect(viewModel.isLoading)

        await stub.setReadFailure(nil)
        viewModel.retryLoad()
        await waitUntil { viewModel.isContent }

        #expect(viewModel.loadFailure == false)
        #expect(viewModel.name == "Dusk")
    }

    // MARK: - Writes

    @Test("typing a name writes it, and the draft learns the id the store assigned")
    func nameWritesThrough() async {
        let stub = VibePersistingStub()
        let viewModel = AddEditVibeEditorViewModel(persisting: stub)
        viewModel.appeared()

        viewModel.nameBinding.wrappedValue = "Dusk"
        await waitUntil { viewModel.vibeID == 1 }

        #expect(viewModel.name == "Dusk")
        let stored = await stub.storedVibe(id: 1)
        #expect(stored?.name == "Dusk")
    }

    @Test("toggling favourite writes it too")
    func favoriteWritesThrough() async {
        let stub = VibePersistingStub(seed: [PinVibe(id: 4, name: "Dusk")])
        let viewModel = AddEditVibeEditorViewModel(vibeID: 4, persisting: stub)
        viewModel.appeared()
        await waitUntil { viewModel.isContent }

        viewModel.favoriteBinding.wrappedValue = true
        await waitUntilAsync { await stub.storedVibe(id: 4)?.isFavorite == true }

        let stored = await stub.storedVibe(id: 4)
        #expect(stored?.isFavorite == true)
    }

    @Test("adding a colour writes it, gives it an id, and does not insert a second vibe")
    func addColorWritesAndKeepsOneRow() async {
        let stub = VibePersistingStub()
        let viewModel = AddEditVibeEditorViewModel(persisting: stub)
        viewModel.appeared()

        viewModel.addColor()
        await waitUntil { viewModel.vibeID == 1 }
        // The id is what makes the *next* write an update. Without it every save would re-insert
        // the colour, because a colour with id 0 means "new".
        await waitUntil { viewModel.colors.first?.id == 1 }

        viewModel.colorNameBinding(at: 0).wrappedValue = "Accent"
        await waitUntilAsync { await stub.storedVibe(id: 1)?.colors.map(\.name) == ["Accent"] }

        let vibes = await stub.allStoredVibes()
        #expect(vibes.count == 1)
        #expect(vibes.first?.colors.map(\.name) == ["Accent"])
        #expect(vibes.first?.colors.first?.id == 1)
    }

    @Test("deleting a colour writes the shorter list")
    func deleteColorWritesThrough() async {
        let stored = PinVibe(id: 4, name: "Dusk", colors: [color(id: 1, name: "A"), color(id: 2, name: "B")])
        let stub = VibePersistingStub(seed: [stored])
        let viewModel = AddEditVibeEditorViewModel(vibeID: 4, persisting: stub)
        viewModel.appeared()
        await waitUntil { viewModel.isContent }

        viewModel.deleteColor(at: 0)
        await waitUntilAsync { await stub.storedVibe(id: 4)?.colors.map(\.name) == ["B"] }

        let vibes = await stub.allStoredVibes()
        #expect(vibes.first?.colors.map(\.name) == ["B"])
    }

    @Test("a failed save records the operation, keeps the draft, and a retry lands it")
    func saveFailureAndRetry() async {
        let stub = VibePersistingStub(seed: [PinVibe(id: 4, name: "Old")])
        let viewModel = AddEditVibeEditorViewModel(vibeID: 4, persisting: stub)
        viewModel.appeared()
        await waitUntil { viewModel.isContent }

        var reported: [PCVibeEditorWriteFailure] = []
        viewModel.store.onWriteFailed = { reported.append($0) }
        await stub.setWriteFailure(TestVibeError.writeFailed)

        viewModel.nameBinding.wrappedValue = "New"
        await waitUntil { viewModel.writeFailure != nil }

        #expect(viewModel.writeFailure?.operation == .save)
        #expect(viewModel.writeFailure?.message == "the stub refused the write")
        #expect(viewModel.writeFailureMessage == "Couldn't save the vibe")
        #expect(reported.count == 1)
        // The draft is what the user typed, not what storage still holds: the retry has to re-send
        // the edit they can see.
        #expect(viewModel.name == "New")

        await stub.setWriteFailure(nil)
        viewModel.retryWrite()
        // The reducer clears `writeFailure` synchronously, so waiting on that would return before
        // the retry had run at all. Wait on what the write produced instead.
        await waitUntilAsync { await stub.storedVibe(id: 4)?.name == "New" }

        #expect(viewModel.writeFailure == nil)
        let stored = await stub.storedVibe(id: 4)
        #expect(stored?.name == "New")
    }

    @Test("dismissing the failure toast does not clear the failure")
    func toastBindingIsOneWay() async {
        let stub = VibePersistingStub(seed: [PinVibe(id: 4, name: "Old")])
        let viewModel = AddEditVibeEditorViewModel(vibeID: 4, persisting: stub)
        viewModel.appeared()
        await waitUntil { viewModel.isContent }
        await stub.setWriteFailure(TestVibeError.writeFailed)

        viewModel.nameBinding.wrappedValue = "New"
        await waitUntil { viewModel.writeFailure != nil }

        viewModel.writeFailureBinding.wrappedValue = false

        // Still recorded. The write did not happen, and only a write that lands can clear it.
        #expect(viewModel.writeFailure != nil)
        #expect(viewModel.writeFailureBinding.wrappedValue)
    }

    // MARK: - Deletion

    @Test("deleting removes the row and closes the screen")
    func deleteRemovesAndCloses() async {
        let stub = VibePersistingStub(seed: [PinVibe(id: 4, name: "Dusk", colors: [color(id: 1)])])
        let viewModel = AddEditVibeEditorViewModel(vibeID: 4, persisting: stub)
        viewModel.appeared()
        await waitUntil { viewModel.isContent }

        viewModel.deleteVibe()
        await waitUntil { viewModel.isDeleted }

        #expect(await stub.storedVibe(id: 4) == nil)
        #expect(await stub.deleted() == [4])
    }

    @Test("a failed delete keeps the screen and can be retried")
    func deleteFailureCanBeRetried() async {
        let stub = VibePersistingStub(seed: [PinVibe(id: 4, name: "Dusk")])
        let viewModel = AddEditVibeEditorViewModel(vibeID: 4, persisting: stub)
        viewModel.appeared()
        await waitUntil { viewModel.isContent }
        await stub.setWriteFailure(TestVibeError.writeFailed)

        viewModel.deleteVibe()
        await waitUntil { viewModel.writeFailure != nil }

        #expect(viewModel.isDeleted == false)
        #expect(viewModel.writeFailure?.operation == .deleteVibe)
        #expect(viewModel.writeFailureMessage == "Couldn't delete the vibe")

        await stub.setWriteFailure(nil)
        viewModel.retryWrite()
        await waitUntil { viewModel.isDeleted }

        #expect(await stub.storedVibe(id: 4) == nil)
    }

    // MARK: - Conversions

    @Test("the value binding round-trips hex text through the stored bytes")
    func valueBindingWritesBytes() async {
        let stub = VibePersistingStub(seed: [PinVibe(id: 4, name: "Dusk", colors: [color(id: 1, hex: "#FF0000")])])
        let viewModel = AddEditVibeEditorViewModel(vibeID: 4, persisting: stub)
        viewModel.appeared()
        await waitUntil { viewModel.isContent }

        #expect(viewModel.colorValueBinding(at: 0).wrappedValue == "#FF0000")

        viewModel.colorValueBinding(at: 0).wrappedValue = "#00FF00"
        await waitUntilAsync { await stub.storedVibe(id: 4)?.colors.first?.valueString == "#00FF00" }

        let stored = await stub.storedVibe(id: 4)
        #expect(stored?.colors.first?.value == Data("#00FF00".utf8))
    }

    @Test("the alpha binding converts the stored 0...255 to the slider's 0...1 and back")
    func alphaBindingConverts() async {
        let stub = VibePersistingStub(seed: [PinVibe(id: 4, name: "Dusk", colors: [color(id: 1, alpha: 255)])])
        let viewModel = AddEditVibeEditorViewModel(vibeID: 4, persisting: stub)
        viewModel.appeared()
        await waitUntil { viewModel.isContent }

        #expect(viewModel.colorAlphaBinding(at: 0).wrappedValue == 1)

        viewModel.colorAlphaBinding(at: 0).wrappedValue = 0.5
        await waitUntilAsync { await stub.storedVibe(id: 4)?.colors.first?.alpha == 128 }

        let stored = await stub.storedVibe(id: 4)
        #expect(stored?.colors.first?.alpha == 128)
    }

    @Test("a colour binding for a row that is gone does not resurrect it")
    func staleColorBindingWritesNothing() async {
        let stub = VibePersistingStub(seed: [PinVibe(id: 4, name: "Dusk", colors: [color(id: 1, name: "A")])])
        let viewModel = AddEditVibeEditorViewModel(vibeID: 4, persisting: stub)
        viewModel.appeared()
        await waitUntil { viewModel.isContent }

        viewModel.deleteColor(at: 0)
        await waitUntilAsync { await stub.storedVibe(id: 4)?.colors.isEmpty == true }

        // A binding that arrives for the row after it was removed — the shape a stale `Binding`
        // takes — writes nothing rather than putting the row back.
        viewModel.colorNameBinding(at: 0).wrappedValue = "Ghost"

        #expect(viewModel.colors.isEmpty)
        let stored = await stub.storedVibe(id: 4)
        #expect(stored?.colors.isEmpty == true)
    }
}

/// Waits for `condition` rather than sleeping for a fixed span, but still on a deadline.
///
/// The effects are queued as tasks on the main actor, so a state the test has just asked for
/// arrives a scheduler turn later. Polling for the condition is what makes that a condition
/// rather than a race, and the deadline keeps a genuine failure from hanging the run.
@MainActor
private func waitUntil(
    timeout: TimeInterval = 5,
    _ condition: @MainActor () -> Bool
) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition(), Date() < deadline {
        try? await Task.sleep(for: .milliseconds(10))
    }
}

/// The same wait, for a condition that has to be read through the port.
///
/// `waitUntil` polls main-actor state, and a state change on the main actor is *not* the same
/// moment as the write that caused it: `send` commits synchronously and the effect runs a turn
/// later. A test that waited on the draft and then read the stub would be racing its own write,
/// so anything asserted about storage waits here instead.
@MainActor
private func waitUntilAsync(
    timeout: TimeInterval = 5,
    _ condition: @MainActor () async -> Bool
) async {
    let deadline = Date().addingTimeInterval(timeout)
    while await !condition(), Date() < deadline {
        try? await Task.sleep(for: .milliseconds(10))
    }
}

/// A colour fixture. Hex, because that is the only type this build can produce.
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
