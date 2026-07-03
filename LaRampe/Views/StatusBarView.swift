import SwiftUI

/// The desk's top status strip: connection state (real stand vs. simulated rig), and the app
/// wordmark. A live amber/green LED communicates whether motors are actually driving.
struct StatusBarView: View {
    @Environment(DockController.self) private var dock

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 7) {
                Circle()
                    .fill(ledColor)
                    .frame(width: 9, height: 9)
                    .shadow(color: ledColor.opacity(0.8), radius: 4)
                Image(systemName: dock.connection.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text(dock.connection.labelFR)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Capsule().fill(Theme.panelInset))
            .overlay(Capsule().strokeBorder(Theme.hairline))

            Spacer()

            VStack(alignment: .trailing, spacing: 0) {
                Text("LA RAMPE")
                    .font(.system(size: 15, weight: .heavy)).tracking(2)
                    .foregroundStyle(Theme.textPrimary)
                Text("banc-moteur")
                    .font(.system(size: 9, weight: .medium)).tracking(1.5)
                    .foregroundStyle(Theme.accent)
            }
        }
    }

    private var ledColor: Color {
        switch dock.connection {
        case .connected: return Theme.ready
        case .searching: return Theme.accent
        case .noStand: return Theme.reticle
        case .unsupported: return Theme.danger
        }
    }
}
