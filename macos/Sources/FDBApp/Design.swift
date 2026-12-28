// The app's visual identity, kept small on purpose: one accent (the banner's green), system fonts
// and system colors everywhere else. No custom font or theme engine — macOS uses SF Pro and does
// not support Dynamic Type, so the system text styles are the design system. Liquid Glass is left
// to the system for standard controls (Form, List, toolbar, sidebar); hand-built glass appears
// only in the one floating cluster, gated to macOS 26+ with a bordered fallback below it.

import SwiftUI

enum Design {
    /// The banner and icon's green (#00EF72), used as the window tint for primary actions and selection.
    static let accent = Color(red: 0.0, green: 0.937, blue: 0.447)
}
