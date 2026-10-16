// Lingoholism / UI Design Tokens v1.0
// Proposed implementation values (logical macOS points).
// Drop into a SwiftUI target; does not bundle proprietary SF font files.
import SwiftUI

public enum LingoColors {
    public static let canvas = Color(lingoHex: "#F4F7FB")
    public static let surface = Color(lingoHex: "#FFFFFF")
    public static let sidebar = Color(lingoHex: "#F6F8FB")
    public static let surfaceSubtle = Color(lingoHex: "#F8FAFC")
    public static let textPrimary = Color(lingoHex: "#19253B")
    public static let textSecondary = Color(lingoHex: "#59667B")
    public static let textTertiary = Color(lingoHex: "#64748B")
    public static let textPlaceholder = Color(lingoHex: "#8A94A8")
    public static let border = Color(lingoHex: "#E8EDF4")
    public static let brand = Color(lingoHex: "#347FC9")
    public static let brandText = Color(lingoHex: "#226BB4")
    public static let brandSolid = Color(lingoHex: "#226BB4")
    public static let brandSoft = Color(lingoHex: "#E9F2FF")
    public static let success = Color(lingoHex: "#2F8B69")
    public static let warning = Color(lingoHex: "#A87932")
    public static let danger = Color(lingoHex: "#C45867")
    public static let star = Color(lingoHex: "#E6AC34")
}

public enum LingoLayout {
    public static let referenceWidth: CGFloat = 1360
    public static let referenceHeight: CGFloat = 840
    public static let minWidth: CGFloat = 1100
    public static let minHeight: CGFloat = 700
    public static let sidebar: CGFloat = 212
    public static let sidebarCompact: CGFloat = 64
    public static let toolbarHeight: CGFloat = 64
    public static let pagePaddingX: CGFloat = 32
    public static let pagePaddingY: CGFloat = 28
    public static let pagePaddingCompact: CGFloat = 24
    public static let inspectorWidth: CGFloat = 320
    public static let vocabPreviewWidth: CGFloat = 302
    public static let cardGap: CGFloat = 16
    public static let wordPopoverWidth: CGFloat = 314
    public static let wordPopoverMaxHeight: CGFloat = 420
    public static let safeEdge: CGFloat = 16
    public static let popoverPadding: CGFloat = 16
    public static let podcastArtworkSize: CGFloat = 230
    public static let videoStageAspectRatio: CGFloat = 1.95
}

public enum LingoRadius {
    public static let control: CGFloat = 8
    public static let field: CGFloat = 10
    public static let card: CGFloat = 13
    public static let window: CGFloat = 17
    public static let highlight: CGFloat = 20
}

public enum LingoSpacing {
    public static let s1: CGFloat = 4
    public static let s2: CGFloat = 8
    public static let s3: CGFloat = 12
    public static let s4: CGFloat = 16
    public static let s5: CGFloat = 20
    public static let s6: CGFloat = 24
    public static let s7: CGFloat = 28
    public static let s8: CGFloat = 32
    public static let s10: CGFloat = 40
    public static let s12: CGFloat = 48
}

public enum LingoMotion {
    public static let pageChangeMs: Double = 0.220
    public static let hoverMs: Double = 0.160
    public static let cardHoverMs: Double = 0.220
    public static let popoverInMs: Double = 0.200
    public static let popoverOutMs: Double = 0.120
    public static let cueHighlightMs: Double = 0.180
    public static let toastInMs: Double = 0.200
    public static let toastOutMs: Double = 0.160
    public static let reviewRevealMinMs: Double = 0.240
    public static let reviewRevealMaxMs: Double = 0.360
}

public enum LingoTypography {
    public static let pageTitle = Font.system(size: 27, weight: .semibold)
    public static let sectionTitle = Font.system(size: 15, weight: .semibold)
    public static let cardTitle = Font.system(size: 13, weight: .semibold)
    public static let body = Font.system(size: 12)
    public static let supporting = Font.system(size: 11)
    public static let caption = Font.system(size: 10, weight: .medium)
    public static let subtitleEnglish = Font.system(size: 19, weight: .semibold)
    public static let subtitleChinese = Font.system(size: 13)
    public static let wordPopoverTitle = Font.system(size: 22, weight: .semibold)
    public static let reviewWord = Font.system(size: 38, weight: .semibold)
}

private extension Color {
    init(lingoHex hex: String) {
        let stripped = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let raw = Int(stripped, radix: 16) ?? 0
        self.init(
            .sRGB,
            red: Double((raw >> 16) & 0xFF) / 255,
            green: Double((raw >> 8) & 0xFF) / 255,
            blue: Double(raw & 0xFF) / 255,
            opacity: 1.0
        )
    }
}
