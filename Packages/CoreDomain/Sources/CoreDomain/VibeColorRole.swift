//
//  VibeColorRole.swift
//  CoreDomain
//
//  Created by Oleg Bragin on 27.10.2026.
//

/// What a color inside a vibe is *for*.
///
/// Mirrors `PCColorRole` in `DSKit` one-for-one, but deliberately does not live there:
/// the persisted vibe is domain data, and `CoreDomain` is the only package the feature
/// layer may read it from. The conversion between this and `PCColorRole` belongs to the
/// feature layer, which is the only place that can see both.
///
/// **The raw values are a database contract.** A color stores this role as an `Int`
/// (`PinVibeColor.role`), so renumbering a case does not rename anything — it silently
/// repaints every stored vibe. Append new cases and never reorder; `VibeColorRole`'s
/// tests pin the numbers for exactly this reason.
public enum VibeColorRole: Int, CaseIterable, Hashable, Sendable {
    case background = 0
    case backgroundMain = 1
    case backgroundDisabled = 2
    case foreground = 3
    case foregroundDisabled = 4
    case foregroundEvent = 5
    case foregroundOnEventCard = 6
    case accent = 7
    case eventOption1 = 8
    case eventOption2 = 9
    case eventOption3 = 10
    case eventOption4 = 11
    case cardGradientTop = 12
    case cardGradientMid = 13
    case cardGradientBottom = 14
}
