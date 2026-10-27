//
//  VibePersistingStub.swift
//  VibeEditorFeatureTests
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import CoreDomain

/// The failure a test arms the stub with.
///
/// `LocalizedError` rather than a bare `Error` so `PCVibeEditorWriteFailure.message` can be
/// asserted on a real sentence instead of on a type name: the store prefers
/// `errorDescription`, and a stub that never provides one would leave that preference untested.
enum TestVibeError: Error, Equatable, LocalizedError {
    case readFailed
    case writeFailed
    case missingVibe(Int64)
    case missingColor(Int64)

    var errorDescription: String? {
        switch self {
        case .readFailed: return "the stub refused the read"
        case .writeFailed: return "the stub refused the write"
        case let .missingVibe(id): return "no vibe with id \(id)"
        case let .missingColor(id): return "no color with id \(id)"
        }
    }
}

/// An in-memory `VibePersisting` that behaves like the real store where it matters.
///
/// Three of its behaviours are load-bearing rather than convenient, because the editor depends on
/// them and a stub that skipped them would let the editor regress silently:
///
/// - **Ids are assigned on insert, and only on insert.** A vibe's first save comes back with an id;
///   a color with `id == 0` comes back with one too. That is what `adoptColorIDs` exists to learn.
/// - **A non-zero id that names nothing throws**, exactly as the ObjectBox store does. A stub that
///   inserted under whatever id it was handed would hide the bug where a draft keeps an id for a
///   row that has since been deleted.
/// - **Writes can be made to fail, and then to stop failing.** Every failure path in the editor is
///   only reachable through a port that throws, and every retry only through one that recovers.
actor VibePersistingStub: VibePersisting {
    private var storedVibes: [Int64: PinVibe] = [:]
    private var knownColorIDs: Set<Int64> = []
    private var nextVibeID: Int64 = 1
    private var nextColorID: Int64 = 1

    private var readError: Error?
    private var writeError: Error?

    /// Every vibe handed to `saveVibe`, in order, as it was handed over.
    private var savedVibes: [PinVibe] = []
    private var deletedIDs: [Int64] = []
    private var readIDs: [Int64] = []

    init(seed: [PinVibe] = []) {
        for vibe in seed {
            storedVibes[vibe.id] = vibe
            knownColorIDs.formUnion(vibe.colors.map(\.id).filter { $0 > 0 })
            nextVibeID = max(nextVibeID, vibe.id + 1)
            for color in vibe.colors {
                nextColorID = max(nextColorID, color.id + 1)
            }
        }
    }

    // MARK: - Arming failures

    func setReadFailure(_ error: Error?) {
        readError = error
    }

    func setWriteFailure(_ error: Error?) {
        writeError = error
    }

    // MARK: - Direct reads, for assertions

    func storedVibe(id: Int64) -> PinVibe? {
        storedVibes[id]
    }

    func allStoredVibes() -> [PinVibe] {
        storedVibes.values.sorted { $0.id < $1.id }
    }

    func saved() -> [PinVibe] {
        savedVibes
    }

    func deleted() -> [Int64] {
        deletedIDs
    }

    func read() -> [Int64] {
        readIDs
    }

    // MARK: - VibePersisting

    func vibes() async throws -> [PinVibe] {
        if let readError {
            throw readError
        }
        return allStoredVibes()
    }

    func vibe(id: Int64) async throws -> PinVibe? {
        if let readError {
            throw readError
        }
        readIDs.append(id)
        guard id > 0 else { return nil }
        return storedVibes[id]
    }

    @discardableResult
    func saveVibe(_ vibe: PinVibe) async throws -> Int64 {
        if let writeError {
            throw writeError
        }
        savedVibes.append(vibe)

        let vibeID: Int64
        if vibe.id == 0 {
            vibeID = nextVibeID
            nextVibeID += 1
        } else {
            guard storedVibes[vibe.id] != nil else {
                throw TestVibeError.missingVibe(vibe.id)
            }
            vibeID = vibe.id
        }

        var colors: [PinVibeColor] = []
        for color in vibe.colors {
            var stored = color
            if color.id == 0 {
                stored.id = nextColorID
                nextColorID += 1
            } else {
                guard knownColorIDs.contains(color.id) else {
                    throw TestVibeError.missingColor(color.id)
                }
            }
            knownColorIDs.insert(stored.id)
            colors.append(stored)
        }

        storedVibes[vibeID] = PinVibe(
            id: vibeID,
            name: vibe.name,
            isFavorite: vibe.isFavorite,
            colors: colors
        )
        return vibeID
    }

    func deleteVibe(id: Int64) async throws {
        if let writeError {
            throw writeError
        }
        guard id > 0 else { return }
        deletedIDs.append(id)
        if let removed = storedVibes.removeValue(forKey: id) {
            knownColorIDs.subtract(removed.colors.map(\.id))
        }
    }

    func vibeForCalendar(calendarID: Int64) async throws -> PinVibe? {
        nil
    }

    func assignVibe(vibeID: Int64?, toCalendar calendarID: Int64) async throws {}
}
