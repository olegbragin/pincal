//
//  CalendarRepositoryFactory.swift
//  PinCalApp
//
//  Created by Oleg Bragin on 05.09.2026.
//

import Foundation
import CoreDomain
import ObjectBox

public enum CalendarRepositoryFactory {
    /// The two things that share one database, returned together.
    ///
    /// A struct rather than two factories because they cannot be built independently: ObjectBox
    /// allows one `Store` per directory, so a caller wanting both would otherwise either open the
    /// database twice or have to know that they must. Returning them together is what makes
    /// "one store" a property of the wiring rather than something to remember.
    public struct Stack {
        public let repository: any CalendarRepository
        public let reporter: any PCErrorReporting
        /// The same storage object, under the vibe port.
        ///
        /// A second property rather than a cast at the composition root: ObjectBox permits one
        /// `Store` per directory, so the vibe side cannot be built independently — it is literally
        /// the same `ObjectBoxCalendarStorage` instance. Naming it here is what keeps the app root
        /// from having to know that a `CalendarRepository` happens to also be a `VibePersisting`,
        /// which is a fact about this implementation rather than about the port.
        public let vibeStore: any VibePersisting

        public init(
            repository: any CalendarRepository,
            reporter: any PCErrorReporting,
            vibeStore: any VibePersisting
        ) {
            self.repository = repository
            self.reporter = reporter
            self.vibeStore = vibeStore
        }
    }

    /// Returns the storage stack for the current run: a seeded store when
    /// running under UI tests, otherwise the persistent production store. Keeps
    /// the test-vs-production branching out of `PinCalAppApp`.
    ///
    /// `directory` is forwarded to `ObjectBoxFactory.makePersistentStore(directory:)` and ignored on
    /// the seeded branch, which already gets a fresh temporary directory of its own. It exists so a
    /// test can build exactly what the app builds — same repository, same storage — pointed
    /// somewhere disposable. Passing it alongside `-UITestSeedData` is a mistake rather than an
    /// error: the seeded branch wins and the argument is silently unused.
    ///
    /// Throws. It did not, and that meant the *only* place a storage failure could be reported to
    /// the user could not report one: this is the production wiring, and opening the database is
    /// the first thing it does. A failure here used to trap at launch (via `try!` further down)
    /// rather than surface as anything a person could read or recover from.
    public static func makeDefault(directory: URL? = nil) throws -> Stack {
        let store: Store
        if UITestStoreFactory.shouldSeedForUITests() {
            store = try UITestStoreFactory.makeSeededStore()
        } else {
            store = try ObjectBoxFactory.makePersistentStore(directory: directory)
        }
        let storage = ObjectBoxCalendarStorage(store: store)
        return Stack(
            repository: storage,
            reporter: ObjectBoxPCErrorReporter(store: store),
            vibeStore: storage
        )
    }
}
