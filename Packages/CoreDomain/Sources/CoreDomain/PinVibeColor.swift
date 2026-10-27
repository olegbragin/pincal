//
//  PinVibeColor.swift
//  CoreDomain
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation

/// One named color inside a user-editable `PinVibe`.
///
/// `role` and `type` are stored as `Int` rather than as the enums themselves. The enums
/// exist (`VibeColorRole`, `VibeColorType`) so callers do not work in magic numbers, but
/// the struct keeps the raw value: a database written by an older build can carry a role
/// this build has no case for, and reading it back as a throwing initialiser would turn
/// "unknown role" into "the vibe cannot be loaded". An unknown number renders as a
/// default and survives the next write unchanged.
///
/// `value` is always raw bytes — there is no hex-string field and no image path. Hex
/// colors are stored as the UTF-8 bytes of their string, images as their file bytes, so
/// the store never has to know which is which; `type` says how to read it and
/// `valueString` is the convenience for the hex case.
public struct PinVibeColor: Identifiable, Hashable, Sendable {
    public var id: Int64
    public var name: String
    public var role: Int
    public var type: Int
    public var value: Data
    public var alpha: Int

    /// The stored value decoded as text, or `nil` for a non-UTF-8 payload (an image).
    public var valueString: String? {
        String(data: value, encoding: .utf8)
    }

    public init(
        id: Int64 = 0,
        name: String,
        role: Int,
        type: Int,
        value: Data,
        alpha: Int = 255
    ) {
        self.id = id
        self.name = name
        self.role = role
        self.type = type
        self.value = value
        self.alpha = alpha
    }
}
