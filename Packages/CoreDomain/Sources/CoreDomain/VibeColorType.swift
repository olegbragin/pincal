//
//  VibeColorType.swift
//  CoreDomain
//
//  Created by Oleg Bragin on 27.10.2026.
//

/// How a stored color value should be read.
///
/// A `PinVibeColor` always stores raw bytes (`value: Data`) and never a path or a
/// pre-made `Color`, so the domain layer stays free of UI types and an image survives a
/// round-trip byte-for-byte. This type is what tells the upper layer which of the two
/// interpretations applies.
///
/// Like `VibeColorRole`, these raw values are persisted as an `Int` and are a database
/// contract.
public enum VibeColorType: Int, CaseIterable, Hashable, Sendable {
    /// UTF-8 bytes of a hex string, e.g. `#FF00AA`.
    case hex = 0
    /// Raw image bytes. The format is whatever the producer wrote; the value is opaque here.
    case image = 1
}
