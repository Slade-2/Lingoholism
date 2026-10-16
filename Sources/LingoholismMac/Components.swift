import SwiftUI
import AppKit

struct LingoButtonStyle: ButtonStyle {
    var primary=false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(LingoTypography.body).padding(.horizontal,LingoSpacing.s4).frame(minHeight:32)
            .foregroundStyle(primary ? LingoColors.surface : LingoColors.brandText)
            .background(primary ? LingoColors.brandSolid : LingoColors.surface)
            .clipShape(RoundedRectangle(cornerRadius:LingoRadius.field))
            .overlay(RoundedRectangle(cornerRadius:LingoRadius.field).stroke(LingoColors.border,lineWidth:1))
            .contentShape(RoundedRectangle(cornerRadius:LingoRadius.field))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
struct ChipBar: View {
    let values: [String]
    @Binding var selection: String
    var body: some View {
        HStack(spacing:LingoSpacing.s2) {
            ForEach(values,id:\.self) { value in
                Button { selection=value } label: {
                    Text(value).font(LingoTypography.supporting).padding(.horizontal,LingoSpacing.s4).frame(height:32)
                        .foregroundStyle(selection == value ? LingoColors.brandText : LingoColors.textSecondary)
                        .background(selection == value ? LingoColors.brandSoft : LingoColors.surfaceSubtle)
                        .clipShape(Capsule()).contentShape(Capsule())
                }.buttonStyle(.plain).accessibilityAddTraits(selection == value ? .isSelected : [])
            }
        }
    }
}
struct LingoSearchField: View {
    let prompt: String
    @Binding var text: String
    var body: some View {
        HStack(spacing:LingoSpacing.s2) {
            Image(systemName:"magnifyingglass").foregroundStyle(LingoColors.textTertiary)
            TextField(prompt,text:$text).textFieldStyle(.plain).accessibilityLabel(prompt)
        }.padding(LingoSpacing.s3).background(LingoColors.surfaceSubtle).clipShape(RoundedRectangle(cornerRadius:LingoRadius.field))
    }
}
enum ContentState { case empty, loading, error, offline }
struct StatePanel: View {
    var state: ContentState = .empty
    let title: String
    let detail: String
    var actionTitle: String?
    var action: (() -> Void)?
    var body: some View {
        VStack(spacing:LingoSpacing.s3) {
            if state == .loading { ProgressView().controlSize(.small) }
            else { Image(systemName:symbol).font(.system(size:28,weight:.light)).foregroundStyle(LingoColors.brand).accessibilityHidden(true) }
            Text(title).font(LingoTypography.sectionTitle).foregroundStyle(LingoColors.textPrimary)
            Text(detail).font(LingoTypography.body).foregroundStyle(LingoColors.textSecondary).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            if let actionTitle,let action { Button(actionTitle,action:action).buttonStyle(LingoButtonStyle()) }
        }.padding(LingoSpacing.s6).frame(maxWidth:.infinity,minHeight:136)
            .background(LingoColors.surfaceSubtle).clipShape(RoundedRectangle(cornerRadius:LingoRadius.card))
            .overlay(RoundedRectangle(cornerRadius:LingoRadius.card).stroke(LingoColors.border,lineWidth:1))
    }
    private var symbol: String { switch state { case .empty:"tray";case .loading:"hourglass";case .error:"exclamationmark.triangle";case .offline:"wifi.slash" } }
}
struct PageHeading: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.s2) {
            Text(title).font(LingoTypography.pageTitle).accessibilityAddTraits(.isHeader)
            Text(subtitle).font(LingoTypography.body).foregroundStyle(LingoColors.textSecondary)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
struct SurfaceCard<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content.padding(LingoSpacing.s5).background(LingoColors.surface)
            .clipShape(RoundedRectangle(cornerRadius:LingoRadius.card))
            .overlay(RoundedRectangle(cornerRadius:LingoRadius.card).stroke(LingoColors.border,lineWidth:1))
    }
}
struct MediaCard: View {
    let title: String
    let isAudio: Bool
    let source: String
    let progress: Double?
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.s3) {
            RoundedRectangle(cornerRadius:LingoRadius.card).fill(LingoColors.brandSoft)
                .overlay(Image(systemName:isAudio ? "headphones" : "play.rectangle").font(.largeTitle).foregroundStyle(LingoColors.brand))
                .aspectRatio(1.5,contentMode:.fit)
            Text(title).font(LingoTypography.cardTitle).lineLimit(2)
            Text("\(source) · \(isAudio ? "音频" : "视频")").font(LingoTypography.supporting).foregroundStyle(LingoColors.textSecondary)
            if let progress { ProgressView(value:progress).tint(LingoColors.brand) }
        }
    }
}
struct MilestoneNotice: View {
    let text: String
    var body: some View { Label(text,systemImage:"info.circle").font(LingoTypography.supporting).foregroundStyle(LingoColors.textSecondary).fixedSize(horizontal:false,vertical:true) }
}

struct WindowDragRegion: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView,context: Context) {}
    private final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with:event) }
    }
}
