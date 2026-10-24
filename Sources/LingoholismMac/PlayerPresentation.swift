import SwiftUI
import QuartzCore
import LingoCore

/// A render pass chooses one bilingual record from one clock position.
struct PlayerSubtitleFrame {
    let index: Int?
    let cue: BilingualCue?
    init(position: Double,cues: [BilingualCue]) {
        // Keep exact SRT millisecond boundaries stable after Double seconds round-trips.
        let index=position.isFinite ? SubtitleTimeline.activeIndex(at:Int((position*1000).rounded()),in:cues) : nil
        self.index=index;cue=index.map { cues[$0] }
    }
    static func progress(position: Double,cue: BilingualCue) -> Double {
        guard position.isFinite,cue.endMs>cue.startMs else { return 0 }
        return min(1,max(0,(position*1000-Double(cue.startMs))/Double(cue.endMs-cue.startMs)))
    }
}

/// Core Animation interpolates between the existing 200ms clock publications.
/// Every publication/seek/pause replaces the animation from the authoritative media position.
struct TranscriptProgressFill: NSViewRepresentable {
    let fraction: Double
    let remaining: Double
    let playing: Bool
    func makeNSView(context: Context) -> TranscriptFillView { TranscriptFillView() }
    func updateNSView(_ view: TranscriptFillView,context: Context) {
        view.configure(fraction:fraction,remaining:remaining,playing:playing)
    }
}
final class TranscriptFillView: NSView {
    let fill=CALayer()
    private var fraction=0.0,remaining=0.0,playing=false
    private var drawnSize=NSSize.zero
    override init(frame: NSRect) {
        super.init(frame:frame);wantsLayer=true
        layer?.backgroundColor=NSColor(LingoColors.surfaceSubtle).cgColor
        layer?.cornerRadius=LingoRadius.control;layer?.masksToBounds=true
        fill.anchorPoint=CGPoint(x:0,y:0);fill.backgroundColor=NSColor(LingoColors.brandSoft).cgColor
        layer?.addSublayer(fill)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    func configure(fraction: Double,remaining: Double,playing: Bool) {
        self.fraction=fraction;self.remaining=remaining;self.playing=playing;drawProgress()
    }
    override func layout() {
        super.layout()
        // Scroll-follow changes origin, not size; it must not restart the fill animation.
        if drawnSize != bounds.size { drawProgress() }
    }
    private func drawProgress() {
        drawnSize=bounds.size
        fill.removeAllAnimations()
        let start=bounds.width*min(1,max(0,fraction))
        CATransaction.begin();CATransaction.setDisableActions(true)
        fill.position = .zero
        fill.bounds=CGRect(x:0,y:0,width:playing && remaining>0 ? bounds.width : start,height:bounds.height)
        CATransaction.commit()
        if playing,remaining>0,bounds.width>0 {
            let animation=CABasicAnimation(keyPath:"bounds.size.width")
            animation.fromValue=start;animation.toValue=bounds.width;animation.duration=remaining
            animation.timingFunction=CAMediaTimingFunction(name:.linear)
            fill.add(animation,forKey:"cue-progress")
        }
    }
}

/// Only list rows retain the completed sentence through an inter-cue gap.
struct TranscriptSubtitleFrame {
    let index: Int?
    let cue: BilingualCue?
    init(position: Double,cues: [BilingualCue]) {
        var index=PlayerSubtitleFrame(position:position,cues:cues).index
        if index == nil,position.isFinite {
            let ms=Int((position*1000).rounded())
            if let previous=cues.lastIndex(where:{$0.endMs<=ms}),previous+1<cues.count,ms<cues[previous+1].startMs { index=previous }
        }
        self.index=index;cue=index.map { cues[$0] }
    }
}
