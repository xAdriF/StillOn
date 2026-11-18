import SwiftUI

// MARK: - Tokens

extension String {
    /// Localizes a string that is only known at runtime (component parameters).
    /// Literal SwiftUI text is localized automatically; this covers the rest.
    var stillonLocalized: String {
        Bundle.main.localizedString(forKey: self, value: self, table: nil)
    }
}

enum Theme {
    static let popoverWidth: CGFloat = 360
    static let windowWidth: CGFloat = 620
    static let windowHeight: CGFloat = 560
    static let padding: CGFloat = 14
    static let cardRadius: CGFloat = 12
    static let rowSpacing: CGFloat = 10
    static let sectionSpacing: CGFloat = 11
    static let contentSpacing: CGFloat = 8

    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.38, green: 0.88, blue: 0.58, alpha: 1)
            : NSColor(srgbRed: 0.11, green: 0.62, blue: 0.36, alpha: 1)
    })

    static let cardFill = Color.primary.opacity(0.045)
    static let cardStroke = Color.primary.opacity(0.07)
    static let subtleFill = Color.primary.opacity(0.03)
}

enum StatusTone {
    case positive
    case neutral
    case attention
    case negative

    var color: Color {
        switch self {
        case .positive: Theme.accent
        case .neutral: Color.secondary
        case .attention: Color(nsColor: .systemOrange)
        case .negative: Color(nsColor: .systemRed)
        }
    }
}

extension Font {
    static let stillonWordmark = Font.system(size: 15, weight: .semibold)
    static let stillonTitle = Font.system(size: 14, weight: .semibold)
    static let stillonRow = Font.system(size: 12.5, weight: .medium)
    static let stillonBody = Font.system(size: 11.5, weight: .regular)
    static let stillonCaption = Font.system(size: 10.5, weight: .regular)
    static let stillonSectionHeader = Font.system(size: 9.5, weight: .semibold)
    static let stillonValue = Font.system(size: 11.5, weight: .medium)
}

extension View {
    func sectionHeaderStyle() -> some View {
        self.font(.stillonSectionHeader)
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .tracking(0.6)
    }
}

// MARK: - Building blocks

/// A quiet, native card surface used throughout the popover.
struct CardSurface<Content: View>: View {
    var padding: CGFloat = 12
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .fill(Theme.cardFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(Theme.cardStroke, lineWidth: 0.5)
            )
    }
}

struct StatusPill: View {
    let text: String
    let tone: StatusTone
    var showsDot: Bool = true
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            if showsDot {
                Circle()
                    .fill(tone.color)
                    .frame(width: compact ? 5 : 6, height: compact ? 5 : 6)
            }
            Text(text.stillonLocalized)
                .font(.system(size: compact ? 9.5 : 10.5, weight: .medium))
                .foregroundStyle(tone == .neutral ? AnyShapeStyle(.secondary) : AnyShapeStyle(tone.color))
        }
        .padding(.horizontal, compact ? 6 : 7)
        .padding(.vertical, compact ? 2.5 : 3.5)
        .background(
            Capsule(style: .continuous)
                .fill(tone.color.opacity(tone == .neutral ? 0.08 : 0.12))
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text)
    }
}

struct SectionLabel: View {
    let title: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title.stillonLocalized).sectionHeaderStyle()
            Spacer(minLength: 6)
            if let trailing {
                Text(trailing)
                    .font(.stillonCaption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 2)
    }
}

/// Small coloured capsule with an SF Symbol, used for inline status.
struct InlineBadge: View {
    let text: String
    let symbol: String
    let tone: StatusTone

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: 8.5, weight: .semibold))
            Text(text.stillonLocalized)
                .font(.system(size: 9.5, weight: .medium))
        }
        .foregroundStyle(tone == .neutral ? AnyShapeStyle(.secondary) : AnyShapeStyle(tone.color))
    }
}

/// 26pt tinted icon tile for agent rows.
struct AgentIconTile: View {
    let symbol: String
    let tint: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(tint.opacity(0.14))
            .frame(width: 26, height: 26)
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(tint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(tint.opacity(0.14), lineWidth: 0.5)
            )
            .accessibilityHidden(true)
    }
}

extension AgentProviderID {
    var tint: Color {
        switch self {
        case .claudeCode: Color(red: 0.85, green: 0.47, blue: 0.34)
        case .codex: Color(red: 0.20, green: 0.65, blue: 0.62)
        case .gemini: Color(red: 0.35, green: 0.52, blue: 0.95)
        case .opencode: Color(red: 0.62, green: 0.44, blue: 0.93)
        case .githubCopilot: Color(red: 0.30, green: 0.34, blue: 0.40)
        case .cursor: Color(red: 0.20, green: 0.60, blue: 0.86)
        case .aider: Color(red: 0.55, green: 0.42, blue: 0.80)
        case .qwen: Color(red: 0.30, green: 0.55, blue: 0.95)
        case .amazonQ: Color(red: 0.95, green: 0.62, blue: 0.20)
        case .goose: Color(red: 0.36, green: 0.62, blue: 0.92)
        case .amp: Color(red: 0.30, green: 0.30, blue: 0.34)
        case .crush: Color(red: 0.92, green: 0.42, blue: 0.58)
        case .droid: Color(red: 0.45, green: 0.58, blue: 0.32)
        case .custom: Color(nsColor: .systemGray)
        }
    }
}

// MARK: - Formatting

enum DurationFormatter {
    static func short(_ interval: TimeInterval) -> String {
        guard interval >= 1 else { return "0s" }
        let total = Int(interval)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 { return "\(hours)h \(minutes)m" }
        if minutes > 0 { return "\(minutes)m \(seconds)s" }
        return "\(seconds)s"
    }

    static func clock(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, seconds) }
        return String(format: "%d:%02d", minutes, seconds)
    }

    /// Human description of a countdown, e.g. "in 42m" or "in 1h 05m".
    /// Rounds up so a timer with 59.9 minutes left reads "in 60m", never "in 59m".
    static func countdown(to date: Date) -> String {
        let remaining = date.timeIntervalSinceNow
        guard remaining > 0 else { return "now" }
        let minutes = Int(ceil(remaining / 60))
        if minutes >= 60 { return "in \(minutes / 60)h \(String(format: "%02d", minutes % 60))m" }
        return "in \(max(1, minutes))m"
    }
}

// MARK: - Reusable rows

struct SettingsToggleRow: View {
    let title: String
    var subtitle: String?
    /// When set, the subtitle reserves this many lines so the row height (and the
    /// switch position) never moves as the text changes.
    var subtitleLines: Int?
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title.stillonLocalized).font(.stillonRow)
                if let subtitle {
                    Text(subtitle.stillonLocalized)
                        .font(.stillonCaption)
                        .foregroundStyle(.secondary)
                        .lineLimit(subtitleLines)
                        .frame(height: subtitleLines.map { CGFloat($0) * 13 },
                               alignment: .topLeading)
                }
            }
            Spacer(minLength: 8)
            SwitchControl(isOn: $isOn, label: title.stillonLocalized)
        }
    }
}
