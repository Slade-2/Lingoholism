// LingoholismTheme.swift
// Suggested implementation tokens translated from the iOS visual concepts.
// Not an executable app and not measured from a Figma design file.
import SwiftUI

enum LLColor {
    static let primary = Color(red: 23/255, green: 105/255, blue: 232/255)
    static let primaryPressed = Color(red: 14/255, green: 86/255, blue: 194/255)
    static let primarySoft = Color(red: 232/255, green: 241/255, blue: 255/255)
    static let canvas = Color(red: 247/255, green: 249/255, blue: 252/255)
    static let surface = Color.white
    static let surfaceSecondary = Color(red: 243/255, green: 246/255, blue: 250/255)
    static let ink = Color(red: 20/255, green: 35/255, blue: 68/255)
    static let secondaryInk = Color(red: 115/255, green: 129/255, blue: 154/255)
    static let hairline = Color(red: 229/255, green: 235/255, blue: 244/255)
    static let favorite = Color(red: 249/255, green: 178/255, blue: 37/255)
}

enum LLSpacing {
    static let unit: CGFloat = 4
    static let page: CGFloat = 20
    static let section: CGFloat = 24
    static let card: CGFloat = 16
    static let gap: CGFloat = 12
    static let smallGap: CGFloat = 8
    static let minimumTapTarget: CGFloat = 44
}

enum LLRadius {
    static let chip: CGFloat = 16
    static let input: CGFloat = 14
    static let card: CGFloat = 18
    static let sheet: CGFloat = 26
    static let button: CGFloat = 14
}

struct LLCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(LLSpacing.card)
            .background(LLColor.surface, in: RoundedRectangle(cornerRadius: LLRadius.card))
            .overlay(RoundedRectangle(cornerRadius: LLRadius.card)
                .stroke(LLColor.hairline, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.035), radius: 14, x: 0, y: 5)
    }
}

struct LLPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(.white)
            .background(configuration.isPressed ? LLColor.primaryPressed : LLColor.primary,
                        in: RoundedRectangle(cornerRadius: LLRadius.button))
            .contentShape(Rectangle())
    }
}

extension View {
    func llCard() -> some View { modifier(LLCardModifier()) }
}

// Design notes:
// 1. Prefer TabView and system safe-area behavior; never draw your own fake status bar.
// 2. Prefer .font(.body) and other Dynamic Type text styles for production.
// 3. Use the native SwiftUI .sheet for tapped-word dictionary presentation.
// 4. Resolve the desktop 4-grade vs iOS 3-grade review discrepancy before release.
