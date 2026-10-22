import XCTest
import AVFoundation
@testable import LingoCore

private final class HTTPFixture: @unchecked Sendable {
    let lock=NSLock()
    var requests: [URLRequest]=[]
    var signs=0
    var fulfilled=false
    var response: (URLRequest,Int) -> (Int,[String:String],Data) = { _,_ in (500,[:],Data()) }
    func sign(_ url: URL) -> URL { lock.lock();defer { lock.unlock() };signs+=1;return url }
    func handle(_ request: URLRequest) -> (Int,[String:String],Data) { lock.lock();defer {lock.unlock()};requests.append(request);return response(request,requests.count) }
    func counts() -> (Int,Int) { lock.lock();defer {lock.unlock()};return (signs,requests.count) }
    func once(_ action: () -> Void) { lock.lock();defer {lock.unlock()};if !fulfilled { fulfilled=true;action() } }
}
private final class FixtureProtocol: URLProtocol {
    static let lock=NSLock()
    static var fixtures: [String:HTTPFixture]=[:]
    static func register(_ fixture: HTTPFixture,url: URL) { lock.lock();defer {lock.unlock()};fixtures[url.host!]=fixture }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.lock();let fixture=Self.fixtures[request.url!.host!];Self.lock.unlock()
        guard let fixture else { client?.urlProtocol(self,didFailWithError:URLError(.cannotFindHost));return }
        let (status,headers,data)=fixture.handle(request)
        client?.urlProtocol(self,didReceive:HTTPURLResponse(url:request.url!,statusCode:status,httpVersion:"HTTP/1.1",headerFields:headers)!,cacheStoragePolicy:.notAllowed)
        if !data.isEmpty { client?.urlProtocol(self,didLoad:data) }
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
final class ProgressiveMediaTests: XCTestCase {
    private func setup() throws -> (MediaCache,MediaCache.Handle,HTTPFixture,URL,URLSessionConfiguration) {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at:root) }
        let cache=try MediaCache(directory:root,limit:100000),handle=try cache.open(mediaID:"fixture",version:"one",fileExtension:"wav")
        let fixture=HTTPFixture(),url=URL(string:"https://fixture-\(UUID().uuidString.lowercased()).invalid/media.wav")!
        FixtureProtocol.register(fixture,url:url)
        let configuration=URLSessionConfiguration.ephemeral;configuration.protocolClasses=[FixtureProtocol.self]
        return (cache,handle,fixture,url,configuration)
    }
    func testHTTPRangeResumesPartialAndCompletesSameFile() async throws {
        let (cache,h,fixture,url,configuration)=try setup(),body=Data((0..<100).map(UInt8.init)),finished=expectation(description:"complete cached bytes")
        try cache.accept(h,status:200,start:0,total:100,etag:"same",contentType:"audio/wav");try cache.write(body.prefix(15),at:0,to:h)
        fixture.response={ request,_ in
            XCTAssertEqual(request.value(forHTTPHeaderField:"Range"),"bytes=15-");XCTAssertEqual(request.value(forHTTPHeaderField:"If-Range"),"same")
            return (206,["Content-Range":"bytes 15-99/100","Content-Length":"85","Content-Type":"audio/wav","ETag":"same"],body.suffix(85))
        }
        let resource=try ProgressiveMediaResource(cache:cache,handle:h,configuration:configuration,onCacheUpdate:{ if cache.completedURL(h) != nil { fixture.once { finished.fulfill() } } },sign:{fixture.sign(url)})
        defer { resource.stop() }
        await fulfillment(of:[finished],timeout:3)
        XCTAssertEqual(try cache.read(h,offset:0,count:100),body);XCTAssertEqual(cache.usage,100)
    }
    func testForbiddenResponseResignsExactlyOnce() async throws {
        let (cache,h,fixture,url,configuration)=try setup(),finished=expectation(description:"retry succeeded")
        fixture.response={ _,count in count == 1 ? (403,[:],Data()) : (200,["Content-Length":"10","Content-Type":"audio/wav"],Data(repeating:8,count:10)) }
        let resource=try ProgressiveMediaResource(cache:cache,handle:h,configuration:configuration,onCacheUpdate:{ if cache.completedURL(h) != nil { fixture.once { finished.fulfill() } } },sign:{fixture.sign(url)})
        defer { resource.stop() }
        await fulfillment(of:[finished],timeout:3)
        let (signs,requests)=fixture.counts()
        XCTAssertEqual(signs,2);XCTAssertEqual(requests,2);XCTAssertEqual(cache.usage,10)
    }
    func testRangeIgnoredByServerStartsFreshInsteadOfAppendingDuplicatePrefix() async throws {
        let (cache,h,fixture,url,configuration)=try setup(),finished=expectation(description:"range reset")
        try cache.accept(h,status:200,start:0,total:10,etag:"old",contentType:"audio/wav");try cache.write(Data(repeating:1,count:4),at:0,to:h)
        fixture.response={ _,_ in (200,["Content-Length":"10","Content-Type":"audio/wav","ETag":"new"],Data(repeating:2,count:10)) }
        let resource=try ProgressiveMediaResource(cache:cache,handle:h,configuration:configuration,onCacheUpdate:{ if cache.completedURL(h) != nil { fixture.once { finished.fulfill() } } },sign:{fixture.sign(url)})
        defer { resource.stop() }
        await fulfillment(of:[finished],timeout:3)
        XCTAssertEqual(cache.usage,10);XCTAssertEqual(try cache.read(h,offset:0,count:10),Data(repeating:2,count:10))
    }
    @MainActor func testAVAssetLoadsPlayableDurationThroughResourceLoaderWithRealPCMBytes() async throws {
        let (cache,h,fixture,url,configuration)=try setup(),wave=cache.directory.appendingPathComponent("fixture.wav")
        try IOSFoundationTests().wave(wave);let body=try Data(contentsOf:wave),finished=expectation(description:"media cached")
        fixture.response={ request,_ in
            let header=request.value(forHTTPHeaderField:"Range")
            let range=header?.dropFirst(6).split(separator:"-",omittingEmptySubsequences:false)
            let start=range?.first.flatMap { Int($0) } ?? 0
            let end=min(range?.last.flatMap { Int($0) } ?? body.count-1,body.count-1)
            guard start<=end else { return (416,[:],Data()) }
            var headers=["Content-Type":"application/octet-stream","Content-Length":String(end-start+1),"Accept-Ranges":"bytes"]
            if header != nil { headers["Content-Range"]="bytes \(start)-\(end)/\(body.count)" }
            return (header == nil ? 200 : 206,headers,body.subdata(in:start..<(end+1)))
        }
        let resource=try ProgressiveMediaResource(cache:cache,handle:h,configuration:configuration,onCacheUpdate:{ if cache.completedURL(h) != nil { fixture.once { finished.fulfill() } } },sign:{fixture.sign(url)})
        defer { resource.stop() }
        let playable=try await resource.asset.load(.isPlayable),duration=try await resource.asset.load(.duration)
        XCTAssertTrue(playable);XCTAssertEqual(duration.seconds,1,accuracy:0.01)
        await fulfillment(of:[finished],timeout:3)
        XCTAssertEqual(try Data(contentsOf:XCTUnwrap(cache.completedURL(h))),body)
    }
}

/// Realistic asynchronous delivery: short HTTP ranges, many small callbacks, and empty
/// callbacks at boundaries. Fixture bytes and callbacks never enter the App bundle.
private final class FragmentProtocol: URLProtocol {
    static let lock=NSLock()
    static var fixtures: [String:FragmentFixture]=[:]
    static func register(_ fixture: FragmentFixture,url: URL) { lock.lock();defer {lock.unlock()};fixtures[url.host!]=fixture }
    private let work=DispatchQueue(label:"test.fragment-origin")
    private var cancelled=false
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.lock();let fixture=Self.fixtures[request.url!.host!];Self.lock.unlock()
        guard let fixture else { return }
        work.async { [self] in
            let requested=request.value(forHTTPHeaderField:"Range")?.dropFirst(6).split(separator:"-",omittingEmptySubsequences:false)
            let requestedStart=requested?.first.flatMap { Int($0) } ?? 0
            let requestedEnd=requested?.last.flatMap { Int($0) }.map { $0+1 } ?? fixture.body.count
            let start=fixture.ignoreRange ? 0 : requestedStart
            let end=fixture.ignoreRange ? fixture.body.count : min(start+fixture.rangeLimit,min(requestedEnd,fixture.body.count))
            fixture.record(request:true);fixture.onRequest?()
            guard start<end else { client?.urlProtocol(self,didFailWithError:URLError(.badServerResponse));return }
            var headers=["Content-Length":String(end-start),"Content-Type":"audio/wav","ETag":"fragmented"]
            if !fixture.ignoreRange { headers["Content-Range"]="bytes \(start)-\(end-1)/\(fixture.body.count)" }
            client?.urlProtocol(self,didReceive:HTTPURLResponse(url:request.url!,statusCode:fixture.ignoreRange ? 200 : 206,httpVersion:"HTTP/1.1",headerFields:headers)!,cacheStoragePolicy:.notAllowed)
            if fixture.emptyEOF { client?.urlProtocol(self,didLoad:Data());client?.urlProtocolDidFinishLoading(self);return }
            work.asyncAfter(deadline:.now()+fixture.initialDelay) { [self] in send(fixture,offset:start,end:end) }
        }
    }
    private func send(_ fixture: FragmentFixture,offset: Int,end: Int) {
        guard !cancelled else { return }
        if offset>=end { client?.urlProtocolDidFinishLoading(self);return }
        fixture.record(request:false)
        client?.urlProtocol(self,didLoad:Data())
        let next=min(end,offset+fixture.chunk)
        client?.urlProtocol(self,didLoad:fixture.body.subdata(in:offset..<next))
        work.asyncAfter(deadline:.now()+0.001) { [self] in send(fixture,offset:next,end:end) }
    }
    override func stopLoading() { work.async { [self] in cancelled=true } }
}
private final class FragmentFixture: @unchecked Sendable {
    let body: Data
    let rangeLimit: Int
    let chunk: Int
    let emptyEOF: Bool
    let ignoreRange: Bool
    let initialDelay: Double
    let onRequest: (() -> Void)?
    private let lock=NSLock()
    private var requests=0,callbacks=0,done=false
    init(body: Data,rangeLimit: Int=32*1024,chunk: Int=1024,emptyEOF: Bool=false,ignoreRange: Bool=false,initialDelay: Double=0,onRequest: (() -> Void)?=nil) { self.body=body;self.rangeLimit=rangeLimit;self.chunk=chunk;self.emptyEOF=emptyEOF;self.ignoreRange=ignoreRange;self.initialDelay=initialDelay;self.onRequest=onRequest }
    func record(request: Bool) { lock.lock();defer {lock.unlock()};if request {requests+=1} else {callbacks+=1} }
    func counts() -> (Int,Int) { lock.lock();defer {lock.unlock()};return (requests,callbacks) }
    func once(_ action: () -> Void) { lock.lock();defer {lock.unlock()};if !done {done=true;action()} }
}
extension ProgressiveMediaTests {
    @MainActor func testFragmentedPartialRangesAndEmptyBoundariesReachPlaybackWithBoundedCallbacks() async throws {
        let (cache,h,_,url,configuration)=try setup(),wave=cache.directory.appendingPathComponent("long.wav")
        try IOSFoundationTests().wave(wave)
        var body=try Data(contentsOf:wave)
        // 40 seconds of valid PCM; seeking forces nonzero-offset AVFoundation requests.
        body.append(Data(count:39*16000))
        var riff=UInt32(body.count-8).littleEndian,pcm=UInt32(body.count-44).littleEndian
        withUnsafeBytes(of:&riff) { body.replaceSubrange(4..<8,with:$0) }
        withUnsafeBytes(of:&pcm) { body.replaceSubrange(40..<44,with:$0) }
        let fixture=FragmentFixture(body:body)
        FragmentProtocol.register(fixture,url:url);configuration.protocolClasses=[FragmentProtocol.self]
        let resource=try ProgressiveMediaResource(cache:cache,handle:h,configuration:configuration,sign:{url})
        let item=AVPlayerItem(asset:resource.asset),player=AVPlayer(playerItem:item)
        let reached=expectation(description:"fragmented stream seeks and advances")
        let status=item.observe(\.status,options:[.new]) { current,_ in
            if current.status == .failed { fixture.once { XCTFail("Fragmented stream failed: \(current.error?.localizedDescription ?? "unknown")");reached.fulfill() } }
        }
        let tick=player.addPeriodicTimeObserver(forInterval:CMTime(seconds:0.05,preferredTimescale:600),queue:.main) { time in
            if time.seconds>30.1 { fixture.once { reached.fulfill() } }
        }
        player.seek(to:CMTime(seconds:30,preferredTimescale:600),toleranceBefore:.zero,toleranceAfter:.zero) { success in
            if success { player.play() } else { fixture.once { XCTFail("Fragmented seek failed");reached.fulfill() } }
        }
        await fulfillment(of:[reached],timeout:8)
        player.pause();player.removeTimeObserver(tick);status.invalidate();resource.asset.cancelLoading();resource.stop()
        let (requests,callbacks)=fixture.counts()
        print("Fragment regression: requests=\(requests), callback batches=\(callbacks)")
        XCTAssertGreaterThan(callbacks,2);XCTAssertLessThan(requests,128);XCTAssertLessThan(callbacks,4096)
        XCTAssertNotEqual(item.status,.failed)
    }
}

extension ProgressiveMediaTests {
    @MainActor func testZeroByteNetworkEOFFailsWithoutRequestSpin() async throws {
        let (cache,h,_,url,configuration)=try setup()
        let fixture=FragmentFixture(body:Data(count:4096),emptyEOF:true)
        FragmentProtocol.register(fixture,url:url);configuration.protocolClasses=[FragmentProtocol.self]
        let resource=try ProgressiveMediaResource(cache:cache,handle:h,configuration:configuration,sign:{url})
        let ended=expectation(description:"empty EOF terminates load")
        let load=Task { do { _=try await resource.asset.load(.duration);XCTFail("Empty body must not load media") } catch {};ended.fulfill() }
        await fulfillment(of:[ended],timeout:3)
        resource.asset.cancelLoading();resource.stop();await load.value
        let (requests,callbacks)=fixture.counts()
        XCTAssertLessThanOrEqual(requests,4);XCTAssertEqual(callbacks,0);XCTAssertEqual(cache.received(h),0)
    }
    @MainActor func testCancellationAndMediaReplacementStopPendingFragments() async throws {
        let (cache,h,_,url,configuration)=try setup()
        let started=expectation(description:"network request is in flight")
        let fixture=FragmentFixture(body:Data(count:32000),initialDelay:0.3,onRequest:{started.fulfill()})
        FragmentProtocol.register(fixture,url:url);configuration.protocolClasses=[FragmentProtocol.self]
        let resource=try ProgressiveMediaResource(cache:cache,handle:h,configuration:configuration,sign:{url})
        let ended=expectation(description:"replacement cancels asset load")
        let load=Task { do { _=try await resource.asset.load(.duration);XCTFail("Cancelled invalid media must not load") } catch {};ended.fulfill() }
        await fulfillment(of:[started],timeout:2)
        // These are the same cancellation operations used when replacing a media item.
        resource.asset.cancelLoading();resource.stop()
        await fulfillment(of:[ended],timeout:3);await load.value
        let (requests,callbacks)=fixture.counts()
        XCTAssertLessThanOrEqual(requests,2);XCTAssertEqual(callbacks,0)
    }
    @MainActor func testCachedReadEOFTerminatesInsteadOfRetryingSameOffset() async throws {
        let (cache,h,_,url,configuration)=try setup(),wave=cache.directory.appendingPathComponent("fixture.wav")
        try IOSFoundationTests().wave(wave);let body=try Data(contentsOf:wave),fixture=HTTPFixture()
        fixture.response={ _,_ in (200,["Content-Length":String(body.count),"Content-Type":"audio/wav"],body) }
        FixtureProtocol.register(fixture,url:url)
        let truncated=expectation(description:"cached file truncated before AVFoundation reads")
        let resource=try ProgressiveMediaResource(cache:cache,handle:h,configuration:configuration,onCacheUpdate:{
            if let complete=cache.completedURL(h) { fixture.once {
                do { let output=try FileHandle(forWritingTo:complete);try output.truncate(atOffset:0);try output.close() } catch { XCTFail("Test truncation failed") }
                truncated.fulfill()
            } }
        },sign:{url})
        await fulfillment(of:[truncated],timeout:2)
        let ended=expectation(description:"cache EOF fails boundedly")
        let load=Task { do { _=try await resource.asset.load(.duration);XCTFail("Truncated bytes cannot be decoded") } catch {};ended.fulfill() }
        await fulfillment(of:[ended],timeout:3)
        resource.asset.cancelLoading();resource.stop();await load.value
        XCTAssertLessThanOrEqual(fixture.counts().1,4)
    }
    @MainActor func testFullyCachedIntervalLoadsWithoutRepeatingHTTPRanges() async throws {
        let (cache,h,_,url,configuration)=try setup(),wave=cache.directory.appendingPathComponent("fixture.wav")
        try IOSFoundationTests().wave(wave);let body=try Data(contentsOf:wave),fixture=FragmentFixture(body:body,rangeLimit:4096,chunk:128)
        FragmentProtocol.register(fixture,url:url);configuration.protocolClasses=[FragmentProtocol.self]
        let complete=expectation(description:"all ranges persisted"),once=HTTPFixture()
        let resource=try ProgressiveMediaResource(cache:cache,handle:h,configuration:configuration,onCacheUpdate:{ if cache.completedURL(h) != nil { once.once { complete.fulfill() } } },sign:{url})
        defer { resource.stop() }
        await fulfillment(of:[complete],timeout:3)
        let before=fixture.counts().0
        let duration=try await resource.asset.load(.duration)
        XCTAssertEqual(duration.seconds,1,accuracy:0.01);XCTAssertEqual(fixture.counts().0,before)
        XCTAssertEqual(try Data(contentsOf:XCTUnwrap(cache.completedURL(h))),body)
        XCTAssertLessThanOrEqual(before,4);XCTAssertLessThanOrEqual(fixture.counts().1,128)
    }
}

extension ProgressiveMediaTests {
    @MainActor func testFragmented200RebuildsOldPrefixAndLoadsNewLengthWithoutSpin() async throws {
        let (cache,h,_,url,configuration)=try setup(),wave=cache.directory.appendingPathComponent("new.wav")
        try IOSFoundationTests().wave(wave);let body=try Data(contentsOf:wave)
        try cache.accept(h,status:200,start:0,total:Int64(body.count*2),etag:"old",contentType:"audio/wav")
        try cache.write(Data(repeating:9,count:512),at:0,to:h)
        let fixture=FragmentFixture(body:body,chunk:256,ignoreRange:true)
        FragmentProtocol.register(fixture,url:url);configuration.protocolClasses=[FragmentProtocol.self]
        let complete=expectation(description:"200 replaced old prefix"),once=HTTPFixture()
        let resource=try ProgressiveMediaResource(cache:cache,handle:h,configuration:configuration,onCacheUpdate:{ if cache.completedURL(h) != nil { once.once { complete.fulfill() } } },sign:{url})
        defer { resource.stop() }
        let duration=try await resource.asset.load(.duration)
        await fulfillment(of:[complete],timeout:3)
        XCTAssertEqual(duration.seconds,1,accuracy:0.01);XCTAssertEqual(cache.received(h),Int64(body.count))
        XCTAssertEqual(try Data(contentsOf:XCTUnwrap(cache.completedURL(h))),body)
        XCTAssertLessThanOrEqual(fixture.counts().0,8);XCTAssertLessThanOrEqual(fixture.counts().1,512)
    }
}
