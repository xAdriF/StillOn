import SwiftUI

/// A compact, native-feeling switch. Implemented as a `ToggleStyle` so it keeps
/// real toggle semantics (accessibility, keyboard, state) while allowing the
/// slightly tighter proportions StillOn uses.
struct StillOnSwitchStyle: ToggleStyle {
    enum Size {
        case regular
        case large

        var track: CGSize {
            switch self {
            case .regular: CGSize(width: 36, height: 21)
            case .large: CGSize(width: 44, height: 26)
            }
        }

        var knob: CGFloat {
            switch self {
            case .regular: 17
            case .large: 22
            }
        }
    }

    var size: Size = .regular

    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) { configuration.isOn.toggle() }
        } label: {
            HStack(spacing: 8) {
                configuration.label
                Spacer(minLength: 0)
                SwitchTrack(isOn: configuration.isOn, size: size)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            withAnimation(.snappy(duration: 0.2)) { configuration.isOn.toggle() }
        }
    }
}

extension ToggleStyle where Self == StillOnSwitchStyle {
    static var stillon: StillOnSwitchStyle { StillOnSwitchStyle() }
    static var stillonLarge: StillOnSwitchStyle { StillOnSwitchStyle(size: .large) }
}

/// The visual switch. Shared by the toggle style and the standalone control.
struct SwitchTrack: View {
    let isOn: Bool
    var size: StillOnSwitchStyle.Size = .regular

    var body: some View {
        let dimensions = size.track
        Capsule(style: .continuous)
            .fill(isOn ? Theme.accent : Color.primary.opacity(0.15))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Color.black.opacity(isOn ? 0.08 : 0.06), lineWidth: 0.5)
            )
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.18), radius: 1, y: 0.5)
                    .frame(width: size.knob, height: size.knob)
                    .padding(2)
            }
            .frame(width: dimensions.width, height: dimensions.height)
            .animation(.snappy(duration: 0.2), value: isOn)
    }
}

/// Standalone switch: one button, one state change. Used where a `Toggle`
/// wrapper would nest two interactive controls and make taps unreliable.
struct SwitchControl: View {
    @Binding var isOn: Bool
    var size: StillOnSwitchStyle.Size = .regular
    var label: String

    var body: some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) { isOn.toggle() }
        } label: {
            SwitchTrack(isOn: isOn, size: size)
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityLabel(label)
        .accessibilityAction { withAnimation(.snappy(duration: 0.2)) { isOn.toggle() } }
    }
}

// MARK: - Snapshot support

private struct SnapshotModeKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// When true, scrollable panes lay out inline so `ImageRenderer` can capture
    /// them. Only used by the debug snapshot tool.
    var isSnapshotMode: Bool {
        get { self[SnapshotModeKey.self] }
        set { self[SnapshotModeKey.self] = newValue }
    }
}
