//
//  VibeColorPresentation.swift
//  VibeEditorFeature
//
//  Created by Oleg Bragin on 27.10.2026.
//

import Foundation
import CoreDomain

/// The words a picker shows for a stored color role.
///
/// A pure mapping over `VibeColorRole`, and deliberately *not* a `CaseIterable` `rawValue` dump:
/// `backgroundMain` is a database contract, not a label, and showing it as-is would put
/// camelCase in front of the user and make the picker unreadable.
///
/// Exhaustive rather than defaulted, so a role added to `VibeColorRole` fails to compile here
/// instead of appearing in the picker under a name derived from its case name.
extension VibeColorRole {
    var displayName: String {
        switch self {
        case .background: return "Background"
        case .backgroundMain: return "Background (Main)"
        case .backgroundDisabled: return "Background (Disabled)"
        case .foreground: return "Foreground"
        case .foregroundDisabled: return "Foreground (Disabled)"
        case .foregroundEvent: return "Foreground (Event)"
        case .foregroundOnEventCard: return "Foreground (On Event Card)"
        case .accent: return "Accent"
        case .eventOption1: return "Event Option 1"
        case .eventOption2: return "Event Option 2"
        case .eventOption3: return "Event Option 3"
        case .eventOption4: return "Event Option 4"
        case .cardGradientTop: return "Card Gradient (Top)"
        case .cardGradientMid: return "Card Gradient (Mid)"
        case .cardGradientBottom: return "Card Gradient (Bottom)"
        }
    }
}

extension VibeColorType {
    var displayName: String {
        switch self {
        case .hex: return "Hex"
        case .image: return "Image"
        }
    }
}
