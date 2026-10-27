//
//  VibeColorRole+PCColorRole.swift
//  VibeEditorFeature
//
//  Created by Oleg Bragin on 27.10.2026.
//

import CoreDomain
import DSKit

extension VibeColorRole {
    /// The persisted role that corresponds to a static theme's role.
    ///
    /// An explicit switch rather than a positional cast, even though the two declarations happen
    /// to agree today. The raw values are a database contract and `PCColorRole`'s order is a
    /// private detail of the static theme — a case inserted into either list would silently
    /// repaint a stored vibe if this read `VibeColorRole(rawValue: index)`. Here a case added to
    /// `PCColorRole` fails to compile instead.
    init(_ role: PCColorRole) {
        switch role {
        case .background: self = .background
        case .backgroundMain: self = .backgroundMain
        case .backgroundDisabled: self = .backgroundDisabled
        case .foreground: self = .foreground
        case .foregroundDisabled: self = .foregroundDisabled
        case .foregroundEvent: self = .foregroundEvent
        case .foregroundOnEventCard: self = .foregroundOnEventCard
        case .accent: self = .accent
        case .eventOption1: self = .eventOption1
        case .eventOption2: self = .eventOption2
        case .eventOption3: self = .eventOption3
        case .eventOption4: self = .eventOption4
        case .cardGradientTop: self = .cardGradientTop
        case .cardGradientMid: self = .cardGradientMid
        case .cardGradientBottom: self = .cardGradientBottom
        }
    }
}
