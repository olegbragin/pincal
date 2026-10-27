//
//  VibePersistingEnvironment.swift
//  VibeEditorFeature
//
//  Created by Oleg Bragin on 27.10.2026.
//

import SwiftUI
import CoreDomain

public extension EnvironmentValues {
    /// The vibe-storage port, injected once at the app root.
    ///
    /// The same key-per-port shape `CalendarListFeature` uses for `calendarManaging`, and for
    /// the same reason: the concrete `ObjectBoxCalendarStorage` lives in `CorePersistence`, and
    /// handing it to a feature module would reopen the boundary the port closes. `VibePersisting`
    /// is domain-typed, speaks `PinVibe`, and is the only thing this package can reach storage
    /// through — the manifest has no `CorePersistence` dependency to fall back on.
    ///
    /// Optional so a preview or a test can render the screen without standing up a database.
    /// The editor treats an absent port as "nothing to read or write" and shows its spinner,
    /// which is the honest state for a screen that cannot persist the edit it would otherwise
    /// accept.
    @Entry var vibePersisting: (any VibePersisting)?
}
