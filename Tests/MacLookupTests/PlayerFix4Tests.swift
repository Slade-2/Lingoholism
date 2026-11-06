import XCTest
import AppKit
import QuartzCore
import LingoCore
@testable import LingoVisualQA

@MainActor final class PlayerFix4Tests: XCTestCase {
    private func timeline(_ count:Int=3) -> [BilingualCue] {
        func srt(_ chinese:Bool)->String {
            func stamp(_ ms:Int)->String { String(format:"%02d:%02d:%02d,%03d",ms/3600000,ms/60000%60,ms/1000%60,ms%1000) }
            return (0..<count).map { i in
                let start=806040+i*640
                return "\(i+1)\n\(stamp(start)) --> \(stamp(start+600))\n\(chinese ? "中" : "EN")-\(i+1)"
            }.joined(separator:"\n\n")
        }
        return SubtitleTimeline.merge(english:SRTParser.parse(srt(false)),chinese:SRTParser.parse(srt(true)))
    }
    func testProgressUsesCueDurationAndRecomputesAfterSeek() throws {
        let cue=try XCTUnwrap(timeline().first)
        let start=Double(cue.startMs)/1000,end=Double(cue.endMs)/1000
        for (position,expected) in [(start-1,0.0),(start,0),(start+0.15,0.25),(start+0.3,0.5),(end,1),(end+1,1),(start+0.12,0.2)] {
            XCTAssertEqual(PlayerSubtitleFrame.progress(position:position,cue:cue),expected,accuracy:0.000001)
        }
        XCTAssertEqual(PlayerSubtitleFrame.progress(position:.nan,cue:cue),0)
    }
    func testFillAnimationStopsOnPauseAndRestartsFromSeekOrNextCue() throws {
        let view=TranscriptFillView(frame:NSRect(x:0,y:0,width:200,height:80))
        view.configure(fraction:0.25,remaining:0.45,playing:true,active:true,resetRevision:0)
        let animation=try XCTUnwrap(view.fill.animation(forKey:"cue-progress") as? CABasicAnimation)
        XCTAssertEqual(animation.fromValue as? Double,50)
        XCTAssertEqual(animation.toValue as? Double,200)
        XCTAssertEqual(animation.duration,0.45)
        var controlPoint:[Float]=[0,0]
        animation.timingFunction?.getControlPoint(at:1,values:&controlPoint)
        XCTAssertEqual(controlPoint,[0,0])
        animation.timingFunction?.getControlPoint(at:2,values:&controlPoint)
        XCTAssertEqual(controlPoint,[1,1])
        view.configure(fraction:0.4,remaining:0.36,playing:false,active:true,resetRevision:0)
        XCTAssertNil(view.fill.animation(forKey:"cue-progress"));XCTAssertEqual(view.fill.bounds.width,80)
        view.configure(fraction:0.1,remaining:0.27,playing:true,active:true,resetRevision:1) // seek + 2x remaining media time
        XCTAssertEqual((view.fill.animation(forKey:"cue-progress") as? CABasicAnimation)?.fromValue as? Double,20)
        XCTAssertEqual(view.fill.animation(forKey:"cue-progress")?.duration,0.27)
        view.configure(fraction:0,remaining:0,playing:false,active:false,resetRevision:1)
        XCTAssertNil(view.fill.animation(forKey:"cue-progress"));XCTAssertEqual(view.fill.bounds.width,0)
        view.configure(fraction:1,remaining:0,playing:false,active:true,resetRevision:1)
        XCTAssertNil(view.fill.animation(forKey:"cue-progress"));XCTAssertEqual(view.fill.bounds.width,200)
    }
    func testFinishedCueFillClearsAfterGapAndSeekRevisionRestartsFromTarget() throws {
        let view=TranscriptFillView(frame:NSRect(x:0,y:0,width:200,height:48))
        let cues=SubtitleTimeline.merge(english:SRTParser.parse("1\n00:00:01,000 --> 00:00:02,000\nOne\n\n2\n00:00:03,000 --> 00:00:04,000\nTwo"),chinese:[])
        func update(_ position:Double,playing:Bool,revision:Int) {
            let frame=TranscriptSubtitleFrame(position:position,cues:cues)
            let cue=frame.index == 0 ? frame.cue : nil
            let fraction=cue.map { PlayerSubtitleFrame.progress(position:position,cue:$0) } ?? 0
            let remaining=cue.map { max(0,Double($0.endMs)/1000-position) } ?? 0
            view.configure(fraction:fraction,remaining:remaining,playing:playing && cue != nil,active:cue != nil,resetRevision:revision)
        }
        update(1.9,playing:true,revision:0)
        update(2.5,playing:true,revision:0)
        XCTAssertEqual(view.fill.bounds.width,200) // The retained row stays full during the inter-cue gap.
        update(3.0,playing:true,revision:0)
        XCTAssertEqual(view.fill.bounds.width,0) // The previous row clears when the next cue starts.
        update(1.05,playing:false,revision:1)
        XCTAssertEqual(view.fill.bounds.width,10) // Seek resets to the target fraction, not the prior display width.
        update(1.05,playing:true,revision:1)
        XCTAssertEqual((view.fill.animation(forKey:"cue-progress") as? CABasicAnimation)?.fromValue as? Double,10)
        XCTAssertEqual(try XCTUnwrap(view.fill.animation(forKey:"cue-progress") as? CABasicAnimation).duration,0.95,accuracy:0.000001)
    }
    func test669AlignedPairsStayTogetherAtEveryBoundaryWithStaleCueIndex() throws {
        let cues=timeline(669),player=PlaybackCoordinator()
        player.freezeClockForPreview();defer { player.unload() }
        let clock=player.clock
        XCTAssertEqual(cues.count,669)
        func assertFrame(at ms:Int,expected:Int?,staleIndex:Int) {
            clock.cueIndex=staleIndex // Deliberately decouple the independently published index from position.
            clock.position=Double(ms)/1000
            let frame=PlayerSubtitleFrame(position:clock.position,cues:cues)
            XCTAssertEqual(frame.index,expected,"position=\(ms)ms")
            XCTAssertEqual(frame.cue?.english,expected.map { "EN-\($0+1)" },"position=\(ms)ms")
            XCTAssertEqual(frame.cue?.chinese,expected.map { "中-\($0+1)" },"position=\(ms)ms")
        }
        for (i,cue) in cues.enumerated() {
            for ms in [cue.startMs-1,cue.startMs,cue.startMs+1,cue.endMs-1,cue.endMs,cue.endMs+1] {
                let active=ms>=cue.startMs && ms<cue.endMs ? i : nil
                assertFrame(at:ms,expected:active,staleIndex:max(0,i-1))
            }
        }
        clock.cueIndex=504;clock.position=Double(cues[505].startMs)/1000
        let oldEnglish=cues[clock.cueIndex!].english
        let oldChinese=PlayerSubtitleFrame(position:clock.position,cues:cues).cue?.chinese
        XCTAssertEqual(oldEnglish,"EN-505");XCTAssertEqual(oldChinese,"中-506")
        print("J2 old split read at \(clock.position)s: \(oldEnglish) / \(oldChinese ?? "")")
        let first=cues[0].startMs,last=cues[cues.count-1].endMs
        var fullCourseSampleCount=0
        for ms in stride(from:first,through:last+40,by:10) {
            let candidate=(ms-first)/640
            let expected=candidate<cues.count && ms<cues[candidate].endMs ? candidate : nil
            assertFrame(at:ms,expected:expected,staleIndex:max(0,candidate-1))
            fullCourseSampleCount+=1
        }
        // Millisecond sweep through synthetic 505/506, including their 40ms gap.
        for ms in cues[504].startMs...cues[505].endMs {
            let frame=PlayerSubtitleFrame(position:Double(ms)/1000,cues:cues)
            if let cue=frame.cue { XCTAssertEqual(cue.english.replacingOccurrences(of:"EN",with:"中"),cue.chinese) }
        }
        print("J2 synthetic 669 pairs: 4014 boundary samples + \(fullCourseSampleCount) full-course 10ms samples + 1241ms sweep, paired; stale cueIndex ignored")
    }
    func testChineseOnlyAndSubtitleGapsUseSamePairedRecord() {
        let zh=SRTParser.parse("1\n00:00:01,000 --> 00:00:01,600\n只有中文")
        let cues=SubtitleTimeline.merge(english:[],chinese:zh)
        let frame=PlayerSubtitleFrame(position:1.2,cues:cues)
        XCTAssertEqual(frame.cue?.english,"");XCTAssertEqual(frame.cue?.chinese,"只有中文")
        XCTAssertNil(PlayerSubtitleFrame(position:1.6,cues:cues).cue)
        XCTAssertNil(PlayerSubtitleFrame(position:.nan,cues:cues).cue)
    }
    func testTranscriptGapRetainsFullPreviousRowWithoutChangingCaptions() {
        let cues=SubtitleTimeline.merge(english:SRTParser.parse("1\n00:00:01,000 --> 00:00:02,000\nOne\n\n2\n00:00:03,000 --> 00:00:04,000\nTwo"),chinese:[])
        for (time,index,fraction) in [(1.5,0,0.5),(2,0,1),(2.999,0,1),(3,1,0),(1.25,0,0.25)] {
            let frame=TranscriptSubtitleFrame(position:time,cues:cues)
            XCTAssertEqual(frame.index,index)
            if let cue=frame.cue { XCTAssertEqual(PlayerSubtitleFrame.progress(position:time,cue:cue),fraction,accuracy:0.000001) }
        }
        XCTAssertNil(PlayerSubtitleFrame(position:2.5,cues:cues).index)
        XCTAssertNil(TranscriptSubtitleFrame(position:0.5,cues:cues).index)
        XCTAssertNil(TranscriptSubtitleFrame(position:4,cues:cues).index)
        XCTAssertNil(TranscriptSubtitleFrame(position:.nan,cues:cues).index)
    }
    func testTranscriptFillDenseSamplesAcrossVariableCueDurationsAndGaps() throws {
        let intervals=[(1_000,1_600),(2_100,4_100),(7_100,8_300)]
        func stamp(_ ms:Int)->String { String(format:"00:00:%02d,%03d",ms/1_000,ms%1_000) }
        func srt(_ chinese:Bool)->String {
            intervals.enumerated().map { index,pair in "\(index+1)\n\(stamp(pair.0)) --> \(stamp(pair.1))\n\(chinese ? "中" : "EN")-\(index+1)" }.joined(separator:"\n\n")
        }
        let cues=SubtitleTimeline.merge(english:SRTParser.parse(srt(false)),chinese:SRTParser.parse(srt(true)))
        XCTAssertEqual(cues.map { $0.endMs-$0.startMs },[600,2_000,1_200])
        XCTAssertEqual(cues[1].startMs-cues[0].endMs,500)
        XCTAssertEqual(cues[2].startMs-cues[1].endMs,3_000)
        var samples=0
        for ms in stride(from:990,through:8_310,by:10) {
            let position=Double(ms)/1_000
            let frame=TranscriptSubtitleFrame(position:position,cues:cues)
            let active=intervals.firstIndex { ms >= $0.0 && ms < $0.1 }
            let expected=active ?? intervals.indices.last(where:{ intervals[$0].1<=ms && $0+1<intervals.count && ms<intervals[$0+1].0 })
            XCTAssertEqual(frame.index,expected,"position=\(ms)ms")
            if let expected {
                let cue=cues[expected]
                let fraction=min(1,max(0,Double(ms-cue.startMs)/Double(cue.endMs-cue.startMs)))
                XCTAssertEqual(PlayerSubtitleFrame.progress(position:position,cue:cue),fraction,accuracy:0.000001,"position=\(ms)ms")
                if ms>=cue.endMs && expected+1<intervals.count && ms<intervals[expected+1].0 { XCTAssertEqual(fraction,1,"gap position=\(ms)ms") }
            } else {
                XCTAssertNil(PlayerSubtitleFrame(position:position,cues:cues).index,"captions stay absent outside their own interval at \(ms)ms")
            }
            samples+=1
        }
        XCTAssertGreaterThan(samples,700)
        let fill=TranscriptFillView(frame:NSRect(x:0,y:0,width:200,height:48))
        fill.configure(fraction:0.75,remaining:0,playing:false,active:true,resetRevision:0);XCTAssertNil(fill.fill.animation(forKey:"cue-progress"));XCTAssertEqual(fill.fill.bounds.width,150)
        fill.configure(fraction:0.25,remaining:0,playing:false,active:true,resetRevision:1) // seek recomputes from the new media position
        XCTAssertNil(fill.fill.animation(forKey:"cue-progress"));XCTAssertEqual(fill.fill.bounds.width,50)
        print("Mac transcript fill: \(samples) samples at 10ms across 0.6/2.0/1.2s cues and 0.5/3.0s gaps; pause and seek widths verified")
    }

}
