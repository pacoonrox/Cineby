import SwiftUI

/// Borderless Apple TV+ / Infuse-style focus lift without tvOS's boxy grey `.card` bezel.
struct InfuseFocusStyle: ButtonStyle {
    var cornerRadius: CGFloat = 18
    var scale: CGFloat = 1.06

    func makeBody(configuration: Configuration) -> some View {
        InfuseFocusWrapper(
            configuration: configuration,
            cornerRadius: cornerRadius,
            scale: scale
        )
    }
}

private struct InfuseFocusWrapper: View {
    @Environment(\.isFocused) private var isFocused
    let configuration: ButtonStyle.Configuration
    let cornerRadius: CGFloat
    let scale: CGFloat

    var body: some View {
        configuration.label
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        isFocused ? Color.white.opacity(0.75) : Color.white.opacity(0.08),
                        lineWidth: isFocused ? 2.5 : 1
                    )
            )
            .shadow(
                color: .black.opacity(isFocused ? 0.65 : 0.28),
                radius: isFocused ? 26 : 10,
                x: 0,
                y: isFocused ? 16 : 6
            )
            .scaleEffect(configuration.isPressed ? scale * 0.97 : (isFocused ? scale : 1.0))
            .animation(.spring(response: 0.28, dampingFraction: 0.78), value: isFocused)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// High-contrast Vivid pill button for Discover & Search filters and category headers.
/// Always crystal-clear whether focused, selected, or idle on dark tvOS backgrounds.
struct VividPillButtonStyle: ButtonStyle {
    var isSelected: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        VividPillWrapper(configuration: configuration, isSelected: isSelected)
    }
}

private struct VividPillWrapper: View {
    @Environment(\.isFocused) private var isFocused
    let configuration: ButtonStyle.Configuration
    let isSelected: Bool

    var body: some View {
        configuration.label
            .font(.callout.weight(isFocused || isSelected ? .bold : .semibold))
            .foregroundStyle(isFocused ? Color(red: 0.05, green: 0.06, blue: 0.10) : Color.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .background(
                Group {
                    if isFocused {
                        Capsule().fill(Color.white)
                    } else if isSelected {
                        Capsule().fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.95, green: 0.18, blue: 0.36),
                                    Color(red: 0.56, green: 0.24, blue: 0.92),
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                    } else {
                        Capsule().fill(Color.white.opacity(0.14))
                    }
                }
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isFocused
                            ? Color.white
                            : (isSelected ? Color.white.opacity(0.35) : Color.white.opacity(0.22)),
                        lineWidth: isFocused ? 2 : 1
                    )
            )
            .shadow(color: .black.opacity(isFocused ? 0.5 : 0.2), radius: isFocused ? 14 : 4, y: isFocused ? 6 : 2)
            .scaleEffect(configuration.isPressed ? 0.96 : (isFocused ? 1.06 : 1.0))
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isFocused)
            .focusEffectDisabled()
    }
}

/// Lively, Vivid multi-stop brand palettes & accents for Network and Studio showcase tiles.
enum BrandPalette {
    static func gradient(for name: String) -> [Color] {
        switch name.lowercased() {
        case "apple tv+":
            return [Color(red: 0.26, green: 0.32, blue: 0.44), Color(red: 0.12, green: 0.15, blue: 0.24), Color(red: 0.07, green: 0.09, blue: 0.14)]
        case "netflix":
            return [Color(red: 0.85, green: 0.07, blue: 0.14), Color(red: 0.48, green: 0.04, blue: 0.10), Color(red: 0.16, green: 0.03, blue: 0.06)]
        case "hbo":
            return [Color(red: 0.52, green: 0.16, blue: 0.88), Color(red: 0.26, green: 0.09, blue: 0.52), Color(red: 0.10, green: 0.05, blue: 0.22)]
        case "disney+", "disney":
            return [Color(red: 0.06, green: 0.48, blue: 0.88), Color(red: 0.08, green: 0.24, blue: 0.62), Color(red: 0.05, green: 0.10, blue: 0.30)]
        case "paramount+", "paramount":
            return [Color(red: 0.05, green: 0.52, blue: 0.96), Color(red: 0.04, green: 0.28, blue: 0.68), Color(red: 0.04, green: 0.12, blue: 0.34)]
        case "prime video":
            return [Color(red: 0.04, green: 0.64, blue: 0.84), Color(red: 0.05, green: 0.34, blue: 0.56), Color(red: 0.04, green: 0.14, blue: 0.26)]
        case "hulu":
            return [Color(red: 0.08, green: 0.72, blue: 0.42), Color(red: 0.05, green: 0.42, blue: 0.26), Color(red: 0.04, green: 0.16, blue: 0.12)]
        case "peacock":
            return [Color(red: 0.92, green: 0.44, blue: 0.16), Color(red: 0.46, green: 0.20, blue: 0.64), Color(red: 0.10, green: 0.14, blue: 0.36)]
        case "amc":
            return [Color(red: 0.84, green: 0.34, blue: 0.08), Color(red: 0.46, green: 0.14, blue: 0.08), Color(red: 0.16, green: 0.06, blue: 0.06)]
        case "showtime":
            return [Color(red: 0.86, green: 0.10, blue: 0.28), Color(red: 0.48, green: 0.06, blue: 0.22), Color(red: 0.18, green: 0.04, blue: 0.12)]
        case "starz":
            return [Color(red: 0.18, green: 0.50, blue: 0.72), Color(red: 0.16, green: 0.22, blue: 0.48), Color(red: 0.08, green: 0.08, blue: 0.20)]
        case "hallmark":
            return [Color(red: 0.48, green: 0.18, blue: 0.68), Color(red: 0.66, green: 0.34, blue: 0.48), Color(red: 0.22, green: 0.10, blue: 0.32)]
        case "hallmark mystery":
            return [Color(red: 0.58, green: 0.12, blue: 0.36), Color(red: 0.28, green: 0.10, blue: 0.38), Color(red: 0.10, green: 0.06, blue: 0.18)]
        case "marvel studios":
            return [Color(red: 0.90, green: 0.12, blue: 0.16), Color(red: 0.56, green: 0.08, blue: 0.14), Color(red: 0.18, green: 0.04, blue: 0.07)]
        case "pixar":
            return [Color(red: 0.14, green: 0.56, blue: 0.84), Color(red: 0.22, green: 0.32, blue: 0.62), Color(red: 0.08, green: 0.12, blue: 0.26)]
        case "dreamworks":
            return [Color(red: 0.16, green: 0.44, blue: 0.86), Color(red: 0.12, green: 0.22, blue: 0.54), Color(red: 0.06, green: 0.10, blue: 0.24)]
        case "dc":
            return [Color(red: 0.10, green: 0.36, blue: 0.84), Color(red: 0.08, green: 0.18, blue: 0.46), Color(red: 0.04, green: 0.08, blue: 0.20)]
        case "a24":
            return [Color(red: 0.34, green: 0.28, blue: 0.42), Color(red: 0.18, green: 0.16, blue: 0.22), Color(red: 0.09, green: 0.09, blue: 0.12)]
        case "universal":
            return [Color(red: 0.16, green: 0.46, blue: 0.78), Color(red: 0.36, green: 0.22, blue: 0.58), Color(red: 0.08, green: 0.10, blue: 0.24)]
        case "sony pictures":
            return [Color(red: 0.82, green: 0.48, blue: 0.12), Color(red: 0.36, green: 0.18, blue: 0.42), Color(red: 0.10, green: 0.08, blue: 0.18)]
        case "warner bros. pictures":
            return [Color(red: 0.16, green: 0.36, blue: 0.76), Color(red: 0.52, green: 0.36, blue: 0.12), Color(red: 0.08, green: 0.12, blue: 0.26)]
        case "20th century studios":
            return [Color(red: 0.84, green: 0.54, blue: 0.12), Color(red: 0.42, green: 0.22, blue: 0.14), Color(red: 0.14, green: 0.08, blue: 0.10)]
        default:
            return [Color(red: 0.44, green: 0.22, blue: 0.72), Color(red: 0.20, green: 0.16, blue: 0.40), Color(red: 0.08, green: 0.09, blue: 0.18)]
        }
    }

    static func accentGlow(for name: String) -> Color {
        switch name.lowercased() {
        case "apple tv+": return Color(red: 0.60, green: 0.82, blue: 1.0)
        case "netflix", "marvel studios", "showtime": return Color(red: 1.0, green: 0.28, blue: 0.36)
        case "hbo", "hallmark": return Color(red: 0.86, green: 0.62, blue: 1.0)
        case "hallmark mystery": return Color(red: 0.98, green: 0.36, blue: 0.58)
        case "disney+", "disney", "paramount+", "paramount", "dc": return Color(red: 0.28, green: 0.76, blue: 1.0)
        case "prime video": return Color(red: 0.20, green: 0.90, blue: 0.96)
        case "hulu": return Color(red: 0.24, green: 0.98, blue: 0.58)
        case "peacock", "amc", "20th century studios", "sony pictures": return Color(red: 1.0, green: 0.64, blue: 0.24)
        default: return Color(red: 0.72, green: 0.50, blue: 1.0)
        }
    }

    static func symbol(for name: String, isNetwork: Bool) -> String {
        switch name.lowercased() {
        case "apple tv+": return "appletv.fill"
        case "netflix": return "play.rectangle.fill"
        case "hbo": return "sparkles.tv.fill"
        case "disney+", "disney": return "wand.and.stars"
        case "paramount+", "paramount": return "mountain.2.fill"
        case "prime video": return "bolt.fill"
        case "hulu": return "tv.fill"
        case "peacock": return "sun.max.fill"
        case "marvel studios": return "flame.fill"
        case "pixar": return "lamp.desk.fill"
        case "a24": return "film.stack.fill"
        case "hallmark": return "crown.fill"
        case "hallmark mystery": return "magnifyingglass.circle.fill"
        default: return isNetwork ? "tv.fill" : "film.fill"
        }
    }
}
