//
//  AddEditVibeEditorViewModel.swift
//  VibeEditorFeature
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import Observation
import SwiftUI
import CoreDomain

/// The panel model the view talks to: projections out, commands in.
///
/// Deliberately thin, and it is the panel rather than the owner of the data — the same shape
/// `CalendarListViewModel` has over `CalendarListStore`. Everything that is *screen state* lives in
/// `AddEditVibeEditorState`; what stays here is the bindings SwiftUI needs and the two conversions
/// a value in `CoreDomain` cannot do for itself:
///
/// - **alpha** is stored as an `Int` 0…255, because that is what a database column and the domain
///   value carry, while a `Slider` speaks `Double` 0…1.
/// - **`value`** is raw `Data`, because a color is either hex bytes or image bytes and the store
///   must not care which; a text field edits the hex case as text.
///
/// Both conversions live here rather than in the view, so they are assertable without rendering
/// anything.
@MainActor
@Observable
public final class AddEditVibeEditorViewModel {
    /// The state owner. `@ObservationIgnored` because the projections below read through it, and
    /// observation follows the read — so a change to `store.state` invalidates a view reading
    /// `viewModel.name` without the panel re-announcing it.
    ///
    /// Internal rather than private, because the view installs its reporting callbacks on it — the
    /// same division `CalendarListViewModel.store` keeps.
    @ObservationIgnored let store: AddEditVibeEditorStore

    public init(vibeID: Int64? = nil, persisting: any VibePersisting) {
        self.store = AddEditVibeEditorStore(vibeID: vibeID, persisting: persisting)
    }

    // MARK: - Projections read by the view

    public var stage: AddEditVibeEditorState.Stage {
        store.state.stage
    }

    /// Whether the screen is a spinner.
    ///
    /// Derived from `stage` rather than stored as a flag beside it, so the two cannot disagree
    /// about whether there is anything to show.
    public var isLoading: Bool {
        stage == .loading
    }

    /// The id the editor was opened with names nothing.
    public var isNotFound: Bool {
        stage == .notFound
    }

    /// The vibe was deleted from this screen, so its owner closes it.
    public var isDeleted: Bool {
        stage == .deleted
    }

    public var isContent: Bool {
        stage == .content
    }

    public var vibeID: Int64 {
        store.state.vibeID
    }

    public var name: String {
        store.state.vibe.name
    }

    public var isFavorite: Bool {
        store.state.vibe.isFavorite
    }

    public var colors: [PinVibeColor] {
        store.state.vibe.colors
    }

    public var selectedColorIndex: Int? {
        store.state.selectedColorIndex
    }

    /// The roles a color can have, in the order the picker offers them.
    ///
    /// Read from the enum's own `allCases` rather than listed here, so a role added to
    /// `VibeColorRole` appears in the picker without an edit that could be forgotten.
    public var roleOptions: [VibeColorRole] {
        VibeColorRole.allCases
    }

    public var typeOptions: [VibeColorType] {
        VibeColorType.allCases
    }

    /// Whether the form offers a delete.
    ///
    /// Only for a vibe that exists: a new one has no row to remove, and a delete button that
    /// silently closes the screen is a worse answer than no button.
    public var isDeleteAvailable: Bool {
        store.state.isPersisted && isContent
    }

    public var loadFailure: Bool {
        store.state.loadFailure
    }

    public var writeFailure: PCVibeEditorWriteFailure? {
        store.state.writeFailure
    }

    /// The words for a failed write.
    ///
    /// Decided here, in the presentation layer, rather than stored on the failure — the same split
    /// `PCVibeEditorWriteFailure` documents and `CalendarListView` keeps: the model says *what*
    /// failed, the screen decides what to say about it.
    public var writeFailureMessage: String {
        switch writeFailure?.operation {
        case .save: return "Couldn't save the vibe"
        case .deleteVibe: return "Couldn't delete the vibe"
        case nil: return ""
        }
    }

    /// The name the empty field offers instead of a value.
    public var namePlaceholder: String {
        "Vibe name"
    }

    // MARK: - Bindings

    public var nameBinding: Binding<String> {
        Binding(get: { self.name }, set: { self.store.send(.nameChanged($0)) })
    }

    public var favoriteBinding: Binding<Bool> {
        Binding(get: { self.isFavorite }, set: { _ in self.store.send(.favoriteToggled) })
    }

    /// `loadFailure` as something the toast can bind to.
    ///
    /// `set` is empty because nothing here *clears* the failure — a successful read does, and it
    /// does it by transitioning, not by the toast's dismissal. A binding that could write it would
    /// let a dismissed toast look like a resolved one.
    public var loadFailureBinding: Binding<Bool> {
        Binding(get: { self.loadFailure }, set: { _ in })
    }

    /// `writeFailure`'s presence as something the toast can bind to.
    ///
    /// Same one-way shape, and for a sharper reason: dismissing this toast must not clear the
    /// failure, because the write did not happen and the only thing that can clear it is a write
    /// succeeding.
    public var writeFailureBinding: Binding<Bool> {
        Binding(get: { self.writeFailure != nil }, set: { _ in })
    }

    // MARK: - Color bindings

    public func colorNameBinding(at index: Int) -> Binding<String> {
        Binding(
            get: { self.color(at: index)?.name ?? "" },
            set: { newValue in self.mutateColor(at: index) { $0.name = newValue } }
        )
    }

    public func colorRoleBinding(at index: Int) -> Binding<Int> {
        Binding(
            get: { self.color(at: index)?.role ?? VibeColorRole.background.rawValue },
            set: { newValue in self.mutateColor(at: index) { $0.role = newValue } }
        )
    }

    public func colorTypeBinding(at index: Int) -> Binding<Int> {
        Binding(
            get: { self.color(at: index)?.type ?? VibeColorType.hex.rawValue },
            set: { newValue in self.mutateColor(at: index) { $0.type = newValue } }
        )
    }

    /// The stored bytes as text, for the hex field.
    ///
    /// An image payload is not UTF-8, so it reads as empty — and typing here replaces those bytes,
    /// which is the honest meaning of a text field over an opaque value. No importer exists in this
    /// build, so `.hex` is the only type the field can actually produce.
    public func colorValueBinding(at index: Int) -> Binding<String> {
        Binding(
            get: { self.color(at: index)?.valueString ?? "" },
            set: { newValue in self.mutateColor(at: index) { $0.value = Data(newValue.utf8) } }
        )
    }

    /// The stored alpha 0…255 as the 0…1 a `Slider` speaks.
    ///
    /// Rounded rather than truncated on the way back, so the value a user sees after letting go of
    /// the thumb is the one that was stored: a truncated `0.999` would read as `254` and jump.
    public func colorAlphaBinding(at index: Int) -> Binding<Double> {
        Binding(
            get: { Double(self.color(at: index)?.alpha ?? 255) / 255 },
            set: { newValue in
                let clamped = min(max(newValue, 0), 1)
                self.mutateColor(at: index) { $0.alpha = Int((clamped * 255).rounded()) }
            }
        )
    }

    // MARK: - Commands

    /// The screen appeared. A vibe that already exists is read; a new one has nothing to read.
    public func appeared() {
        store.send(.appeared)
    }

    /// Opens one color's fields, or closes them with `nil`.
    ///
    /// Local only: which row is expanded is not stored, so it neither writes nor clears a failure.
    public func selectColor(_ index: Int?) {
        store.send(.selectColorTapped(index))
    }

    public func addColor() {
        store.send(.addColorTapped)
    }

    public func deleteColor(at index: Int) {
        store.send(.deleteColorTapped(index: index))
    }

    /// Deletes the vibe on screen. Irreversible, and it takes the colors with it.
    public func deleteVibe() {
        store.send(.deleteVibeTapped)
    }

    /// Re-runs the failed write, exactly as it was attempted.
    ///
    /// Not "whatever the user last asked for": a save and a delete are different operations, and a
    /// retry that re-derived them from current state could do something other than what failed.
    public func retryWrite() {
        store.send(.retryWriteTapped)
    }

    public func retryLoad() {
        store.send(.retryLoadTapped)
    }

    // MARK: - Helpers

    private func color(at index: Int) -> PinVibeColor? {
        let colors = store.state.vibe.colors
        return colors.indices.contains(index) ? colors[index] : nil
    }

    /// Rebuilds one color from the state's current copy plus `change`, then sends the whole value.
    ///
    /// Read-modify-write rather than a field-specific action, so a binding that arrives for an
    /// index the user has since deleted writes nothing rather than resurrecting a row.
    private func mutateColor(at index: Int, _ change: (inout PinVibeColor) -> Void) {
        guard var color = color(at: index) else { return }
        change(&color)
        store.send(.colorChanged(index: index, color: color))
    }
}
