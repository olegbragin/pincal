//
//  SettingsView.swift
//  SettingsFeature
//
//  Created by Oleg Bragin on 08.09.2026.
//

import SwiftUI
import DSKit

public struct SettingsView: View {
    /// The app's settings, as the port this feature declares.
    ///
    /// Injected at the app root and observed, not copied: the store is `@Observable`, so a read
    /// during `body` re-renders this screen *and* the app root when the theme or the vibe changes.
    /// That is why the port exposes values rather than a prepared model — a model handed in would be
    /// a second holder, and two holders over one store is the arrangement this design exists to
    /// avoid.
    @Environment(\.settingsPersisting) private var store
    @State private var viewModel: SettingsViewModel?

    /// Asks the owner to show the persisted-vibe editor.
    ///
    /// A closure rather than a `NavigationLink`, because *where* the editor goes is the root's
    /// decision and this package cannot see the root's navigation. On iPhone the editor is
    /// pushed over this screen; on iPad it replaces the detail column beside it. A link declared
    /// here would have to pick one of those, and would pick push on both.
    ///
    /// The default makes previews and `SettingsView()` call sites compile unchanged; the app
    /// supplies the real route.
    public var onOpenVibeEditor: () -> Void

    /// Spelled out because a `public struct` gets an *internal* memberwise initialiser once all its
    /// stored properties are property wrappers, and `SettingsView()` is called from the app target —
    /// which would otherwise not compile.
    public init(onOpenVibeEditor: @escaping () -> Void = {}) {
        self.onOpenVibeEditor = onOpenVibeEditor
    }

    public var body: some View {
        Group {
            if let viewModel {
                content(for: viewModel)
            } else {
                PCProgressView(label: "Loading")
            }
        }
        .task {
            // Built here rather than in `init` because `@Environment` is not readable from an
            // initialiser — the same trade `CalendarDetailView` and `CalendarListView` make.
            guard viewModel == nil else { return }
            guard let store else {
                // Not a state this screen should render. The app root injects unconditionally, so a
                // `nil` here means the wiring was changed and the injection missed — and silently
                // spinning on "Loading" would report that as a slow screen rather than as a bug.
                assertionFailure("SettingsView presented without \\.settingsPersisting in the environment.")
                return
            }
            viewModel = SettingsViewModel(store: store)
        }
    }

    private func content(for model: SettingsViewModel) -> some View {
        Form {
            Section(.appearance) {
                Picker(String(localized: .theme), selection: model.themeBinding) {
                    ForEach(AppTheme.allCases) { theme in
                        Text(theme.localizedTitle)
                            .tag(theme)
                    }
                }
                vibeRow
            }
        }
        .navigationTitle(String(localized: .settings))
        .pcNavigationBarTitleDisplayMode(.inline)
    }

    /// The way into the persisted-vibe editor.
    ///
    /// Replaced the static `PCVibe` picker. The static theme is still what the app *wears* — the
    /// stored `vibeId` is read by `RootView` — but choosing among persisted vibes and editing their
    /// colors is the editor's job, and a picker here could only ever select from the compile-time
    /// list. The identifier is on the label, which is a leaf: a container identifier would shadow
    /// everything inside the row.
    private var vibeRow: some View {
        Button(action: onOpenVibeEditor) {
            HStack {
                Text(String(localized: .vibe))
                    .accessibilityIdentifier("settings-vibe-row")
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
    .environment(\.settingsPersisting, PreviewSettingsStore())
}

/// Backs the preview, and only the preview.
///
/// `SettingsView` reads the port from the environment, so a preview without one sits on "Loading"
/// forever — which reads as a broken screen rather than as a missing fixture.
///
/// `MainActor` rather than the `@unchecked Sendable` this used to need: the port is main-actor
/// isolated now, so a conformance has to be, and a main-actor type is `Sendable` properly. That is a
/// strict improvement over asserting thread-safety the fixture did not have — the old version's doc
/// had to explain why unchecked was honest *here* and would not be anywhere else.
@MainActor
private final class PreviewSettingsStore: SettingsPersisting {
    var lastSelectedTheme: String? = AppTheme.system.rawValue
    var lastSelectedVibeId: String?
    var lastSelectedCalendarId: Int64?
}
