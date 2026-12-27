import SwiftUI

enum Theme {
    static let surface = color(light: 0xF7F7F5, dark: 0x131417)
    static let surfaceRaised = color(light: 0xFFFFFF, dark: 0x1E2026)
    static let surfaceMuted = color(light: 0xF0F0EE, dark: 0x272A32)
    static let border = color(light: 0xE5E5E3, dark: 0x32353F)
    static let fg = color(light: 0x171717, dark: 0xEDEEF2)
    static let fgMuted = color(light: 0x737373, dark: 0x9397A8)
    static let fgSubtle = color(light: 0xA3A3A3, dark: 0x606270)
    static let canvasDot = color(light: 0xC9C9C4, dark: 0x2A2D35)
    // iOS always draws white text on the system paste button.
    static let pasteButton = color(light: 0x171717, dark: 0x4A4E5C)
    static let danger = color(light: 0xDC2626, dark: 0xF87171)

    enum Radius {
        static let md: CGFloat = 6
        static let lg: CGFloat = 12
        static let card: CGFloat = 16
    }

    static let cardSpring = Animation.interpolatingSpring(stiffness: 300, damping: 30)
    static let panelSpring = Animation.interpolatingSpring(stiffness: 350, damping: 35)
    static let boardFade = Animation.easeInOut(duration: 0.35)
    static let dotSpacing: CGFloat = 24

    private nonisolated static func color(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { @Sendable traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat(hex >> 16 & 0xFF) / 255,
                green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}
