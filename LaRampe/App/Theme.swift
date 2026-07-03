import SwiftUI

/// The "motion-control desk" aesthetic: a near-black machined panel, amber/tungsten accents like
/// a film rig's status LEDs, and a cyan "live pose" reticle. Precise, instrument-like, calm.
enum Theme {
    static let panel = Color(red: 0.06, green: 0.065, blue: 0.075)
    static let panelRaised = Color(red: 0.10, green: 0.105, blue: 0.12)
    static let panelInset = Color(red: 0.03, green: 0.033, blue: 0.04)
    static let hairline = Color.white.opacity(0.07)

    /// Tungsten amber — the primary accent (dials, START marker, active states).
    static let accent = Color(red: 0.98, green: 0.72, blue: 0.28)
    /// Cool cyan — the live reticle / END marker, for contrast against the amber.
    static let reticle = Color(red: 0.42, green: 0.86, blue: 0.92)
    /// A soft green "ready to capture" indicator.
    static let ready = Color(red: 0.50, green: 0.86, blue: 0.55)
    static let danger = Color(red: 0.92, green: 0.42, blue: 0.38)

    static let textPrimary = Color.white.opacity(0.92)
    static let textSecondary = Color.white.opacity(0.55)
    static let textFaint = Color.white.opacity(0.32)

    /// Tabular monospaced digits for the desk readouts.
    static func mono(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

/// A raised machined panel container used throughout the desk.
struct PanelCard<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Theme.panelRaised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
    }
}

/// A small labelled numeric readout (e.g. "PANO  +12.4°").
struct Readout: View {
    let label: String
    let value: String
    var tint: Color = Theme.textPrimary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(Theme.textFaint)
            Text(value)
                .font(Theme.mono(17, weight: .semibold))
                .foregroundStyle(tint)
                .contentTransition(.numericText())
        }
    }
}
