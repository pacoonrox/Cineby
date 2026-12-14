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

/// Brand-tinted dark glass gradients for Network & Studio tiles.
enum BrandPalette {
    static func gradient(for name: String) -> [Color] {
        switch name.lowercased() {
        case "apple tv+": return [Color(red: 0.18, green: 0.20, blue: 0.24), Color(red: 0.08, green: 0.09, blue: 0.11)]
        case "netflix": return [Color(red: 0.52, green: 0.05, blue: 0.08), Color(red: 0.14, green: 0.03, blue: 0.04)]
        case "hbo": return [Color(red: 0.24, green: 0.12, blue: 0.44), Color(red: 0.09, green: 0.06, blue: 0.18)]
        case "disney+", "disney": return [Color(red: 0.07, green: 0.22, blue: 0.48), Color(red: 0.04, green: 0.09, blue: 0.22)]
        case "paramount+", "paramount": return [Color(red: 0.05, green: 0.26, blue: 0.56), Color(red: 0.04, green: 0.10, blue: 0.24)]
        case "prime video": return [Color(red: 0.04, green: 0.30, blue: 0.42), Color(red: 0.04, green: 0.11, blue: 0.18)]
        case "hulu": return [Color(red: 0.06, green: 0.36, blue: 0.22), Color(red: 0.04, green: 0.13, blue: 0.09)]
        case "peacock": return [Color(red: 0.22, green: 0.18, blue: 0.34), Color(red: 0.08, green: 0.08, blue: 0.14)]
        case "marvel studios": return [Color(red: 0.55, green: 0.07, blue: 0.09), Color(red: 0.16, green: 0.04, blue: 0.05)]
        case "pixar": return [Color(red: 0.12, green: 0.28, blue: 0.40), Color(red: 0.06, green: 0.11, blue: 0.18)]
        case "a24": return [Color(red: 0.20, green: 0.20, blue: 0.22), Color(red: 0.08, green: 0.08, blue: 0.09)]
        default: return [Color(red: 0.15, green: 0.17, blue: 0.24), Color(red: 0.07, green: 0.08, blue: 0.12)]
        }
    }
}
