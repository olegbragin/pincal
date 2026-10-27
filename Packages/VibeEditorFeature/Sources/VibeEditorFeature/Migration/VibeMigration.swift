//
//  VibeMigration.swift
//  VibeEditorFeature
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import CoreDomain
import DSKit

/// Brings the store's vibe list into existence from the themes the app ships with.
///
/// The editor can only edit vibes that are already rows, and a fresh install has none — so
/// without this the first launch would present an empty management surface and the user would
/// have to build the default theme by hand. Seeding the static `PCVibe` themes gives them
/// something to start from, once.
///
/// **Guarded by "the store has no vibes", not by a version number.** That is what makes it
/// idempotent and what makes it survive an upgrade: a store that already holds anything is a
/// store the user has been able to edit, and re-seeding it would either duplicate rows or
/// overwrite edits. The cost is that later changes to the seed values do not reach an existing
/// install — which is the right trade for a v1, because the alternative is deciding which
/// differences are the app's and which are the user's.
///
/// Failures propagate. A caller that swallowed one would leave the UI showing an empty list with
/// no explanation; the app logs the error and carries on with an empty list, which is the honest
/// state rather than a lie about a successful seed.
public enum VibeMigration {
    /// Seeds the store from `PCVibe.all` if, and only if, it contains no vibes.
    public static func seedIfNeeded(into persisting: any VibePersisting) async throws {
        guard try await persisting.vibes().isEmpty else { return }
        for vibe in PCVibe.all {
            try await persisting.saveVibe(pinVibe(from: vibe))
        }
    }

    /// One static theme as a persisted vibe.
    ///
    /// The default theme is the favorite: it is the one the app itself wears before anyone
    /// chooses, so it is the obvious first entry in a list the user has not curated yet. `id` is
    /// left at `0` for the store to assign — inventing an id here would be the seeder writing a
    /// row under a number it does not own.
    ///
    /// Every role is seeded, `PCColorRole.allCases` and not a subset. A vibe with gaps would
    /// render the missing roles from whatever the view falls back to, and the user would be
    /// editing a theme that is visibly not the one it claims to start from.
    static func pinVibe(from vibe: PCVibe) -> PinVibe {
        PinVibe(
            name: vibe.name,
            isFavorite: vibe.id == PCVibe.default.id,
            colors: PCColorRole.allCases.map { role in
                let persistedRole = VibeColorRole(role)
                return PinVibeColor(
                    // The same words the colour editor's role picker shows, so a seeded row reads
                    // as something the user can recognise rather than as a camelCase identifier.
                    name: persistedRole.displayName,
                    role: persistedRole.rawValue,
                    type: VibeColorType.hex.rawValue,
                    value: Data(VibeColorHex.hexString(for: vibe.color(for: role)).utf8),
                    alpha: 255
                )
            }
        )
    }
}
