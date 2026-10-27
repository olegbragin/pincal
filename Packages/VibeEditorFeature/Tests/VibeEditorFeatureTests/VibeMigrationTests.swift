//
//  VibeMigrationTests.swift
//  VibeEditorFeatureTests
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import Testing
import CoreDomain
import DSKit
@testable import VibeEditorFeature

/// The one-time seed from the static themes into storage.
///
/// Driven through the in-memory port rather than a fake that answers questions about itself: the
/// migration's whole job is a sequence of reads and writes, so the assertions are on what the
/// port was asked to write and what it now holds.
@Suite("Vibe Migration Tests")
struct VibeMigrationTests {
    @Test("An empty store is seeded with every static vibe")
    func seedsEveryStaticVibe() async throws {
        let stub = VibePersistingStub()

        try await VibeMigration.seedIfNeeded(into: stub)

        let stored = await stub.allStoredVibes()
        #expect(stored.count == PCVibe.all.count)
        #expect(stored.map(\.name) == PCVibe.all.map(\.name))
        #expect(stored.allSatisfy { $0.id > 0 })
    }

    @Test("The default theme is the seeded favorite and the rest are not")
    func defaultThemeIsTheFavorite() async throws {
        let stub = VibePersistingStub()

        try await VibeMigration.seedIfNeeded(into: stub)

        let stored = await stub.allStoredVibes()
        let favoriteNames = stored.filter(\.isFavorite).map(\.name)
        #expect(favoriteNames == [PCVibe.default.name])
    }

    /// The guard that makes the migration safe to run on every launch. A store with anything in it
    /// is a store the user could have edited, so re-seeding would overwrite their work.
    @Test("A store that already holds a vibe is left alone")
    func existingVibesAreNotReseeded() async throws {
        let stub = VibePersistingStub(seed: [PinVibe(id: 1, name: "Mine")])

        try await VibeMigration.seedIfNeeded(into: stub)

        let saved = await stub.saved()
        let stored = await stub.allStoredVibes()
        #expect(saved.isEmpty)
        #expect(stored.map(\.name) == ["Mine"])
    }

    @Test("Each seeded vibe carries one hex color for every role")
    func seedsEveryColorRole() async throws {
        let stub = VibePersistingStub()

        try await VibeMigration.seedIfNeeded(into: stub)

        let expectedRoles = Set(VibeColorRole.allCases.map(\.rawValue))
        for vibe in await stub.allStoredVibes() {
            #expect(vibe.colors.count == VibeColorRole.allCases.count)
            #expect(Set(vibe.colors.map(\.role)) == expectedRoles)
            #expect(vibe.colors.allSatisfy { $0.type == VibeColorType.hex.rawValue })
            #expect(vibe.colors.allSatisfy { $0.alpha == 255 })
            #expect(vibe.colors.allSatisfy { ($0.valueString ?? "").hasPrefix("#") })
            #expect(vibe.colors.allSatisfy { color in
                let length = color.valueString?.count ?? 0
                return length == 7 || length == 9
            })
        }
    }

    @Test("A seeded color's name is the role's display name")
    func seededColorNamesAreReadable() async throws {
        let stub = VibePersistingStub()

        try await VibeMigration.seedIfNeeded(into: stub)

        guard let seeded = await stub.allStoredVibes().first else {
            Issue.record("the migration wrote no vibe")
            return
        }
        for color in seeded.colors {
            guard let role = VibeColorRole(rawValue: color.role) else {
                Issue.record("a seeded color carries an unknown role \(color.role)")
                continue
            }
            #expect(color.name == role.displayName)
        }
    }

    /// A failed write must reach the caller. Swallowing it here would leave the app on an empty
    /// vibe list while reporting nothing, which is the failure mode this codebase keeps fixing.
    @Test("A write failure propagates instead of being swallowed")
    func writeFailurePropagates() async {
        let stub = VibePersistingStub()
        await stub.setWriteFailure(TestVibeError.writeFailed)

        await #expect(throws: TestVibeError.writeFailed) {
            try await VibeMigration.seedIfNeeded(into: stub)
        }
    }

    @Test("A failed initial read propagates too")
    func readFailurePropagates() async {
        let stub = VibePersistingStub()
        await stub.setReadFailure(TestVibeError.readFailed)

        await #expect(throws: TestVibeError.readFailed) {
            try await VibeMigration.seedIfNeeded(into: stub)
        }
    }
}
