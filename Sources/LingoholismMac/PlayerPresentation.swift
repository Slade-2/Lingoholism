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
    let resetRevision: Int
    func makeNSView(context: Context) -> TranscriptFillView { TranscriptFillView() }
    func updateNSView(_ view: TranscriptFillView,context: Context) {
        view.configure(fraction:fraction,remaining:remaining,playing:playing,resetRevision:resetRevision)
    }
}
final class TranscriptFillView: NSView {
    let fill=CALayer()
    private var fraction=0.0,remaining=0.0,playing=false
    private var configured=false,resetRevision=0
    private var frozenFraction=0.0,animationStart=0.0,animationDuration=0.0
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
        let revision=configured && fraction<self.fraction ? resetRevision+1 : resetRevision
        configure(fraction:fraction,remaining:remaining,playing:playing,resetRevision:revision)
    }
    func configure(fraction: Double,remaining: Double,playing: Bool,resetRevision: Int) {
        let reset = !configured || self.resetRevision != resetRevision
        let changed = self.fraction != fraction || self.remaining != remaining || self.playing != playing
        let visual=visibleFraction()
        self.fraction=fraction;self.remaining=remaining;self.playing=playing;self.resetRevision=resetRevision;configured=true
        guard reset || changed else { return }
        let target=min(1,max(0,fraction))
        frozenFraction=reset ? target : max(target,visual)
        drawProgress()
    }
    override func layout() {
        super.layout()
        // Scroll-follow changes origin, not size; it must not restart the fill animation.
        if drawnSize != bounds.size { frozenFraction=visibleFraction();drawProgress() }
    }
    private func visibleFraction() -> Double {
        guard playing,animationDuration>0 else { return frozenFraction }
        if let presentation=fill.presentation(),drawnSize.width>0 { return min(1,max(0,presentation.bounds.width/drawnSize.width)) }
        return min(1,frozenFraction+(1-frozenFraction)*max(0,CACurrentMediaTime()-animationStart)/animationDuration)
    }
    private func drawProgress() {
        drawnSize=bounds.size
        fill.removeAllAnimations()
        // Continue from the displayed width between clock ticks. A seek revision
        // explicitly discards that continuity for both arriving and departing rows.
        animationDuration=playing && fraction<1 ? max(0,remaining)*(1-frozenFraction)/(1-fraction) : 0
        animationStart=CACurrentMediaTime()
        let start=bounds.width*frozenFraction
        CATransaction.begin();CATransaction.setDisableActions(true)
        fill.position = .zero
        fill.bounds=CGRect(x:0,y:0,width:animationDuration>0 ? bounds.width : start,height:bounds.height)
        CATransaction.commit()
        if animationDuration>0,bounds.width>0 {
            let animation=CABasicAnimation(keyPath:"bounds.size.width")
            animation.fromValue=start;animation.toValue=bounds.width;animation.duration=animationDuration
            animation.beginTime=fill.convertTime(animationStart,from:nil)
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
