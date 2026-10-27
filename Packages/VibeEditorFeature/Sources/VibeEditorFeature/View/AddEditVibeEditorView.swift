//
//  AddEditVibeEditorView.swift
//  VibeEditorFeature
//
//  Created by Oleg Bragin on 27.10.2026.
//

import SwiftUI
import CoreDomain
import DSKit

/// The screen that adds or edits one vibe and its colors.
///
/// **There is no Save.** Every field writes as it is edited — the same rule the batch editor keeps,
/// and the reason there is no save-or-discard question anywhere in this feature. A save button
/// could only re-write a row that is already durable, or navigate away from one that is not.
///
/// The model is built in `.task` rather than in `init`, because it needs the port from the
/// environment and the reporting callbacks from this view's parameters — neither of which exists
/// when a `View` is constructed. An absent port leaves the spinner up: a screen that cannot
/// persist the edit it would otherwise accept should not pretend to.
public struct AddEditVibeEditorView: View {
    @Environment(\.vibePersisting) private var persisting
    @Environment(\.pcVibe) private var vibe

    @State private var viewModel: AddEditVibeEditorViewModel?

    /// One stack for every toast this screen raises.
    ///
    /// Shared, and for the reason `CalendarListView` shares one: the two failures can be on screen
    /// together, and one stack each would land them on top of each other and bury the Retry.
    @State private var toasts = PCToastStack()

    /// The confirmation for the one irreversible control on the screen.
    ///
    /// A `nil` value means no alert. The whole alert is the state rather than a `Bool` beside its
    /// text, so the two cannot disagree about what is being confirmed.
    @State private var deleteConfirmation: PCAlertContent?

    /// The row this editor was opened for, or `nil` for a new vibe.
    let vibeID: Int64?

    /// Told when a read fails, with the error that came back.
    public var onLoadFailed: ((any Error) -> Void)?

    /// Told when a write fails, with the failure that has to be retried.
    public var onWriteFailed: ((PCVibeEditorWriteFailure) -> Void)?

    /// The vibe was deleted here. Its owner closes the screen — this package does not know whether
    /// that means popping a stack or clearing a detail column.
    public var onDeleted: () -> Void = {}

    /// Shown when the id names nothing.
    ///
    /// No Retry: the read succeeded and there is simply no such row, so a button offering to look
    /// again would invite a tap that cannot succeed.
    private var notFound: some View {
        VStack(spacing: 8) {
            Text("This vibe no longer exists.")
                .font(.headline)
                // A leaf, so an identifier here shadows nothing.
                .accessibilityIdentifier("vibe-not-found")
            Text("It may have been deleted on another device.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(24)
    }

    public init(
        vibeID: Int64? = nil,
        onLoadFailed: ((any Error) -> Void)? = nil,
        onWriteFailed: ((PCVibeEditorWriteFailure) -> Void)? = nil,
        onDeleted: @escaping () -> Void = {}
    ) {
        self.vibeID = vibeID
        self.onLoadFailed = onLoadFailed
        self.onWriteFailed = onWriteFailed
        self.onDeleted = onDeleted
    }

    public var body: some View {
        Group {
            if let viewModel {
                content(for: viewModel)
            } else {
                PCProgressView()
            }
        }
        .task {
            guard viewModel == nil, let persisting else { return }
            let model = AddEditVibeEditorViewModel(vibeID: vibeID, persisting: persisting)
            // Assigned here rather than folded into `init`: the callbacks close over this view's
            // parameters, and the model is only ever built once per screen.
            model.store.onLoadFailed = onLoadFailed
            model.store.onWriteFailed = onWriteFailed
            viewModel = model
            // Dispatches `.load` for a vibe that exists and nothing for a new one — the decision is
            // the effects function's, not this view's.
            model.appeared()
        }
    }

    private func content(for model: AddEditVibeEditorViewModel) -> some View {
        Group {
            if model.isLoading {
                PCProgressView()
            } else if model.isNotFound {
                notFound
            } else {
                form(for: model)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(vibe.color(for: .backgroundMain))
        .toolbarTitleDisplayMode(.inline)
        .pcAlert($deleteConfirmation)
        // The owner closes the screen; the package has no navigation of its own.
        .onChange(of: model.stage) { _, stage in
            guard stage == .deleted else { return }
            onDeleted()
        }
        /// A load that failed, offered with a retry.
        ///
        /// No progress bar, and for the reason `CalendarListView` gives: an error that times out on
        /// its own is an error the user walks away from without knowing it happened.
        .pcToast(
            isPresented: model.loadFailureBinding,
            stack: toasts,
            position: .bottom,
            message: "Couldn't load this vibe",
            actionTitle: "Retry",
            action: { model.retryLoad() },
            backgroundColor: .black.opacity(0.85),
            identifier: "vibe-load-failed-toast",
            actionIdentifier: "vibe-load-failed-retry"
        )
        /// A write that did not land, offered with a retry of *that* write.
        ///
        /// The draft is deliberately left as the user typed it, so the Retry re-sends the edit they
        /// can see rather than reverting it first.
        .pcToast(
            isPresented: model.writeFailureBinding,
            stack: toasts,
            position: .bottom,
            message: model.writeFailureMessage,
            actionTitle: "Retry",
            action: { model.retryWrite() },
            backgroundColor: .black.opacity(0.85),
            identifier: "vibe-write-failed-toast",
            actionIdentifier: "vibe-write-failed-retry"
        )
    }

    /// A plain `ScrollView` of groups rather than a `Form`, for the reason the batch editor
    /// records: a `Form` owns its background, insets and spacing, and every one of those has to be
    /// overridden to stop the editor looking like a Settings screen.
    private func form(for viewModel: AddEditVibeEditorViewModel) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                PCTextField(
                    title: viewModel.namePlaceholder,
                    text: viewModel.nameBinding,
                    identifier: "vibe-name-field"
                )

                Toggle("Favorite", isOn: viewModel.favoriteBinding)
                    .accessibilityIdentifier("vibe-favorite-toggle")

                colorsSection(for: viewModel)

                if viewModel.isDeleteAvailable {
                    PCButton(
                        action: { deleteConfirmation = deleteAlert(for: viewModel) },
                        identifier: "vibe-delete-button"
                    ) {
                        Label("Delete vibe", systemImage: "trash")
                            .foregroundStyle(.red)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .keyboardAvoidable()
    }

    private func colorsSection(for viewModel: AddEditVibeEditorViewModel) -> some View {
        VStack(spacing: 8) {
            ForEach(Array(viewModel.colors.enumerated()), id: \.offset) { index, color in
                colorRow(color, index: index, for: viewModel)
                if viewModel.selectedColorIndex == index {
                    colorEditor(at: index, for: viewModel)
                }
            }

            PCButton(action: { viewModel.addColor() }, identifier: "vibe-add-color-button") {
                Label("Add color", systemImage: "plus")
            }
        }
    }

    /// One row of the color list. Tapping it opens (or closes) that color's fields.
    private func colorRow(
        _ color: PinVibeColor,
        index: Int,
        for viewModel: AddEditVibeEditorViewModel
    ) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(color.swatchColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(.black.opacity(0.15), lineWidth: 0.5)
                )
                .frame(width: 28, height: 28)

            Text(color.name.isEmpty ? "Untitled color" : color.name)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The tap target's own name. An identifier on the row's container would shadow
                // everything inside it — see the accessibility note in AGENTS.md.
                .accessibilityIdentifier("vibe-color-row-\(index)")
                .contentShape(Rectangle())
                .onTapGesture {
                    viewModel.selectColor(viewModel.selectedColorIndex == index ? nil : index)
                }

            Text(VibeColorRole(rawValue: color.role)?.displayName ?? "Unknown role")
                .font(.footnote)
                .foregroundStyle(.secondary)

            PCButton(
                action: { viewModel.deleteColor(at: index) },
                identifier: "vibe-color-delete-\(index)"
            ) {
                Image(systemName: "trash")
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(vibe.color(for: .background).opacity(0.5))
        )
    }

    /// The open color's fields.
    ///
    /// Every control is a binding straight into the draft, so there is no local copy to fall out of
    /// sync and no "apply" step: each change is a `colorChanged` and writes.
    private func colorEditor(at index: Int, for viewModel: AddEditVibeEditorViewModel) -> some View {
        VStack(spacing: 12) {
            PCTextField(
                title: "Color name",
                text: viewModel.colorNameBinding(at: index),
                identifier: "vibe-color-name-field"
            )

            Picker("Role", selection: viewModel.colorRoleBinding(at: index)) {
                ForEach(viewModel.roleOptions, id: \.rawValue) { role in
                    Text(role.displayName).tag(role.rawValue)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("vibe-color-role-picker")

            Picker("Type", selection: viewModel.colorTypeBinding(at: index)) {
                ForEach(viewModel.typeOptions, id: \.rawValue) { type in
                    Text(type.displayName).tag(type.rawValue)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("vibe-color-type-picker")

            // Hex is the only value this build can produce — there is no image importer — but the
            // field is not disabled for `.image`: the type is a stored property the user can change
            // back, and a control that greys out reads as a value that cannot be fixed.
            PCTextField(
                title: "#RRGGBB",
                text: viewModel.colorValueBinding(at: index),
                identifier: "vibe-color-value-field"
            )

            HStack(spacing: 12) {
                Text("Opacity")
                    .font(.footnote)
                Slider(value: viewModel.colorAlphaBinding(at: index), in: 0...1)
                    .accessibilityIdentifier("vibe-color-alpha-slider")
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(.black.opacity(0.1), lineWidth: 0.5)
        )
    }

    /// The alert that guards the only irreversible control here.
    ///
    /// A delete takes the colors with it and cannot be undone, so a single tap on a form row is not
    /// enough of a decision. The calendar list hides its permanent delete in a context menu for the
    /// same reason; a button in the middle of a form has no such second gesture.
    private func deleteAlert(for viewModel: AddEditVibeEditorViewModel) -> PCAlertContent {
        PCAlertContent(
            title: "Delete this vibe?",
            message: "Its colors go with it, and every calendar using it will be unthemed. This can't be undone.",
            buttons: [
                PCAlertButton(title: "Delete", role: .destructive, action: { viewModel.deleteVibe() }),
                .dismiss(title: "Cancel"),
            ]
        )
    }
}

private extension PinVibeColor {
    /// A swatch for the list, or `.clear` when the stored bytes are not a hex string.
    ///
    /// Read-only presentation: `value` stays raw bytes in the model, and an image payload — which is
    /// not text at all — simply draws nothing rather than a wrong colour.
    var swatchColor: Color {
        guard type == VibeColorType.hex.rawValue,
              let text = valueString?.trimmingCharacters(in: .whitespacesAndNewlines),
              let color = Color(hexString: text)
        else { return .clear }
        return color.opacity(Double(alpha) / 255)
    }
}

private extension Color {
    /// `#RRGGBB` or `#RRGGBBAA`, with or without the leading `#`.
    ///
    /// Deliberately strict about length and digits, so a half-typed value draws nothing instead of
    /// a colour the user did not choose. `alpha` is not read from the string: a color's opacity is
    /// its own field, and two places to set it is one too many.
    init?(hexString: String) {
        var digits = hexString.hasPrefix("#") ? String(hexString.dropFirst()) : hexString
        guard digits.count == 6 || digits.count == 8 else { return nil }
        if digits.count == 8 {
            digits = String(digits.prefix(6))
        }
        guard let value = UInt32(digits, radix: 16) else { return nil }
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
            opacity: 1
        )
    }
}
