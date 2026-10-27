
import SwiftUI
import AppNavigation
import DSKit
import VibeEditorFeature

struct RootDetailView: View {
    @Environment(RootNavigation.self) private var navigation
    @Environment(\.pcVibe) private var vibe
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// Does not inject the store. `PinCalAppApp` does, app-wide, with the current calendar's
    /// store — see the note there. Injecting here instead would be tidier-looking and wrong: a
    /// `navigationDestination`'s content is rendered in the `NavigationStack`'s context and does
    /// not inherit an environment applied below it, so every pushed editor would trap on a
    /// missing required environment value.
    var body: some View {
        @Bindable var bindableNavigation = navigation
        NavigationStack(path: $bindableNavigation.path) {
            ZStack {
                Rectangle()
                    .fill(vibe.color(for: .backgroundMain))
                    .ignoresSafeArea()
                detail
            }
        }
        .background(vibe.color(for: .backgroundMain))
    }

    /// What the detail column is showing.
    ///
    /// The vibe editor wins over the calendar: it is presented *in* the detail column, so while it
    /// is up the calendar is not the thing on screen — even though `detailCalendarID` still names
    /// it, because closing the editor is meant to bring that calendar back.
    @ViewBuilder
    private var detail: some View {
        if navigation.isVibeEditorPresented {
            vibeEditor
        } else if let id = navigation.detailCalendarID {
            CalendarDetailView(calendarId: id)
        } else {
            ContentUnavailableView(
                "Select a calendar",
                systemImage: "calendar",
                description: Text("Choose a calendar from the list")
            )
        }
    }

    /// The persisted-vibe editor, hosted by the detail column.
    ///
    /// The package deliberately has no navigation of its own — it reports that the row was deleted
    /// and its owner decides what closing means. Here that means clearing the destination, which
    /// returns the column to the calendar it was showing.
    ///
    /// The Done button is for the regular-width layout only. On iPhone the split view already
    /// supplies a Back button when it moves to the detail column, and a second control that does
    /// the same thing would be two answers to one question.
    private var vibeEditor: some View {
        AddEditVibeEditorView(
            vibeID: navigation.vibeEditorID,
            onDeleted: { navigation.closeVibeEditor() }
        )
        .navigationTitle("Vibe")
        .pcNavigationBarTitleDisplayMode(.inline)
        .toolbar {
            if horizontalSizeClass == .regular {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        navigation.closeVibeEditor()
                    }
                    .accessibilityIdentifier("vibe-editor-done")
                }
            }
        }
    }
}
