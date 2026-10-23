import XCTest
import AVFoundation
import CoreVideo
import LingoCore
@testable import LingoVisualQA

@MainActor final class MacAutoplayTests: XCTestCase {
    private func writeVideoFixture(to url:URL) throws {
        let width=32,height=32,writer=try AVAssetWriter(outputURL:url,fileType:.mp4)
        let input=AVAssetWriterInput(mediaType:.video,outputSettings:[AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:width,AVVideoHeightKey:height])
        let attributes:[String:Any]=[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height]
        let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:attributes)
        guard writer.canAdd(input) else { throw writer.error ?? NSError(domain:"MacAutoplayFixture",code:1) }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? NSError(domain:"MacAutoplayFixture",code:2) }
        writer.startSession(atSourceTime:.zero)
        for frame in 0..<60 {
            while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval:0.001) }
            var buffer:CVPixelBuffer?
            guard let pool=adaptor.pixelBufferPool,
                  CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault,pool,&buffer)==kCVReturnSuccess,
                  let buffer else { throw writer.error ?? NSError(domain:"MacAutoplayFixture",code:3) }
            CVPixelBufferLockBaseAddress(buffer,[])
            if let base=CVPixelBufferGetBaseAddress(buffer) {
                let pixels=base.assumingMemoryBound(to:UInt8.self),stride=CVPixelBufferGetBytesPerRow(buffer)
                for y in 0..<height { for x in 0..<width {
                    let offset=y*stride+x*4
                    pixels[offset]=UInt8(frame*3%255);pixels[offset+1]=UInt8(x*7%255);pixels[offset+2]=UInt8(y*7%255);pixels[offset+3]=255
                } }
            }
            CVPixelBufferUnlockBaseAddress(buffer,[])
            guard adaptor.append(buffer,withPresentationTime:CMTime(value:Int64(frame),timescale:5)) else {
                throw writer.error ?? NSError(domain:"MacAutoplayFixture",code:4)
            }
        }
        input.markAsFinished()
        let finished=DispatchSemaphore(value:0)
        writer.finishWriting { finished.signal() }
        guard finished.wait(timeout:.now()+10) == .success,writer.status == .completed else {
            throw writer.error ?? NSError(domain:"MacAutoplayFixture",code:5)
        }
    }
    private func fixture(_ kind: LingoCore.LibraryItem.Kind = .audio) throws -> (AppModel,ContentItem) {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        addTeardownBlock { try? FileManager.default.removeItem(at:root) }
        let url=root.appendingPathComponent(kind == .video ? "fixture.mp4" : "fixture.wav")
        if kind == .video { try writeVideoFixture(to:url) }
        else {
            let format=AVAudioFormat(standardFormatWithSampleRate:8000,channels:1)!
            let file=try AVAudioFile(forWriting:url,settings:format.settings)
            let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:96000)!;buffer.frameLength=96000
            for i in 0..<96000 { buffer.floatChannelData![0][i]=0 };try file.write(from:buffer)
        }
        let repository=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let model=AppModel(dataDirectory:root,dictionaryURL:repository.appendingPathComponent("DictionaryData/ecdict.sqlite"),lookup:WordLookupModel(loadSecrets:{ ServiceSecrets() }))
        let item=ContentItem(id:UUID().uuidString,title:"Autoplay fixture",kind:kind,source:.local,addedAt:"",mediaKey:"",durationMs:12000,bookmark:try LocalContentImporter.bookmark(url))
        try model.store?.savePlayback(mediaID:item.id,positionMs:3000,durationMs:12000,completed:false,seconds:0)
        return (model,try XCTUnwrap(model.store?.decorate([item]).first))
    }
    private func enter(_ model: AppModel,_ item: ContentItem) async {
        let done=expectation(description:"player entry finishes")
        let task=Task { await model.enterPlayer(item);done.fulfill() }
        await fulfillment(of:[done],timeout:4)
        task.cancel()
    }
    func testBothPlayerRoutesAutoplaySavedProgressAndKeepLookupPauseResume() async throws {
        for kind in [LingoCore.LibraryItem.Kind.video,.audio] {
            let (model,item)=try fixture(kind);defer { model.lookup.close(allowResume:false);model.playback.unload() }
            model.openContent(item);await enter(model,item)
            XCTAssertNil(model.playback.error);XCTAssertTrue(model.playback.clock.playing)
            try await Task.sleep(for:.milliseconds(150))
            XCTAssertEqual(model.playback.player.currentTime().seconds,3,accuracy:0.5)
            XCTAssertGreaterThan(model.playback.player.rate,0)
            let cue=SubtitleTimeline.merge(english:SRTParser.parse("1\n00:00:03,000 --> 00:00:08,000\nWe figure out why."),chinese:[])[0]
            model.lookup.select(anchor:"autoplay",cue:cue,offset:3,model:model)
            XCTAssertFalse(model.playback.clock.playing)
            model.lookup.close();XCTAssertTrue(model.playback.clock.playing)
            model.playback.pause();model.lookup.close();XCTAssertFalse(model.playback.clock.playing)
            model.lookup.select(anchor:"already-open",cue:cue,offset:3,model:model)
            await enter(model,item)
            XCTAssertFalse(model.playback.clock.playing)
            model.lookup.close();XCTAssertFalse(model.playback.clock.playing)
        }
    }
    func testLoadFailureNeverAutoplaysOrClaimsPlaying() async throws {
        let (model,valid)=try fixture();defer { model.playback.unload() }
        var missing=valid;missing.id=UUID().uuidString;missing.bookmark=nil
        model.openContent(missing);await enter(model,missing)
        XCTAssertNotNil(model.playback.error);XCTAssertFalse(model.playback.clock.playing)
        XCTAssertNil(model.playback.player.currentItem)
        let bad=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".mp4")
        try Data("not a media file".utf8).write(to:bad);defer { try? FileManager.default.removeItem(at:bad) }
        var corrupt=valid;corrupt.id=UUID().uuidString;corrupt.bookmark=try LocalContentImporter.bookmark(bad)
        model.openContent(corrupt);await enter(model,corrupt)
        try await Task.sleep(for:.milliseconds(20))
        XCTAssertNotNil(model.playback.error);XCTAssertFalse(model.playback.clock.playing)
    }
    func testEntryCannotAutoplayAfterLeavingPageOrTaskCancellation() async throws {
        let (model,item)=try fixture();defer { model.playback.unload() }
        model.openContent(item);model.route = .home
        await enter(model,item);XCTAssertFalse(model.playback.clock.playing)
        model.openContent(item)
        let task=Task { await model.enterPlayer(item) };task.cancel();await task.value
        XCTAssertFalse(model.playback.clock.playing)
    }
    func testOriginalSentenceOverridesNormalAutoplayAndStillStopsAtSentenceEnd() async throws {
        let (model,item)=try fixture();defer { model.playback.unload() }
        model.mediaItems=[item]
        try model.store?.saveVocabulary(VocabularyEntry(lemma:"word",displayForm:"word",definition:nil,explanation:nil,sentenceEN:"A word.",sentenceZH:"一个词。",mediaID:item.id,cueID:"fixture",startMs:4000,endMs:4400))
        let word=try XCTUnwrap(model.store?.vocabularyRecords().first)
        model.replay(word);await enter(model,item)
        XCTAssertTrue(model.playback.clock.playing)
        XCTAssertEqual(model.playback.clock.position,4,accuracy:0.1)
        try await Task.sleep(for:.milliseconds(800))
        XCTAssertFalse(model.playback.clock.playing)
        XCTAssertEqual(model.playback.clock.position,4.4,accuracy:0.25)
    }
}
