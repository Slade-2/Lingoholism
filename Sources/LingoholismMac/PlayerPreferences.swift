import SwiftUI

enum MacSubtitleMode: String, CaseIterable {
    case bilingual, english, chinese, off
    var next: Self {
        switch self { case .bilingual: .english;case .english: .chinese;case .chinese: .off;case .off: .bilingual }
    }
    var english: Bool { self == .bilingual || self == .english }
    var chinese: Bool { self == .bilingual || self == .chinese }
    var title: String {
        switch self { case .bilingual: "双语";case .english: "只英";case .chinese: "只中";case .off: "关闭" }
    }
}

/// All pointer positions are in the fixed player-content coordinate space.
/// Capture these values once; moving the divider must never move the drag's origin.
struct PlayerSplitDrag {
    let width: CGFloat
    let startingFraction: Double
    let pointerX: CGFloat
    init(width: CGFloat,fraction: Double,pointerX: CGFloat) {
        self.width=max(1,width);startingFraction=AppModel.clampedTranscriptFraction(fraction);self.pointerX=pointerX
    }
    func fraction(at x: CGFloat) -> Double {
        AppModel.clampedTranscriptFraction(startingFraction-Double((x-pointerX)/width))
    }
}

struct SubtitleModeButton: View {
    @EnvironmentObject var model: AppModel
    var compact=false
    var body: some View {
        Button { model.cycleSubtitles() } label: {
            Label(model.subtitleMode.title,systemImage:"captions.bubble")
                .font(compact ? LingoTypography.caption : LingoTypography.cardTitle).padding(.horizontal,compact ? LingoSpacing.s2 : LingoSpacing.s3).frame(minHeight:compact ? 28 : LingoSpacing.s10)
                .foregroundStyle(LingoColors.textPrimary).background(LingoColors.surfaceSubtle)
                .clipShape(RoundedRectangle(cornerRadius:LingoRadius.control)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("播放器字幕显示")
            .accessibilityValue(model.subtitleMode.title).help("播放器字幕：\(model.subtitleMode.title)；点击切换，快捷键 S")
    }
}
