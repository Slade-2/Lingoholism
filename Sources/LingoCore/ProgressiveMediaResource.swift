import Foundation
import AVFoundation
import UniformTypeIdentifiers

/// Cached prefixes and HTTP ranges share a serial, event-driven request state machine.
public final class ProgressiveMediaResource: NSObject,PlaybackResource,AVAssetResourceLoaderDelegate,URLSessionDataDelegate,@unchecked Sendable {
    public let asset: AVURLAsset
    private let cache: MediaCache
    private let handle: MediaCache.Handle
    private let onCacheUpdate: (@Sendable () -> Void)?
    private let sign: @Sendable () throws -> URL
    private let queue=DispatchQueue(label:"com.slade2.lingoholism.media-stream")
    private var session: URLSession!
    private final class Loading {
        let request: AVAssetResourceLoadingRequest
        // AVFoundation may publish currentOffset later. Never use it as the response ledger.
        var cursor: Int64
        var scheduled=false
        var informationSent=false
        var transfer: URLSessionDataTask?
        init(_ request: AVAssetResourceLoadingRequest) {
            self.request=request
            cursor=request.dataRequest.map { max($0.requestedOffset,$0.currentOffset) } ?? 0
        }
    }
    private struct Transfer {
        let task: URLSessionDataTask
        let loading: Loading?
        let start: Int64
        var offset: Int64
        var retried: Bool
        var received=0
    }
    private var warm: Transfer?
    private var transfers: [Int:Transfer]=[:]
    private var pending: [ObjectIdentifier:Loading]=[:]
    private var cacheEnabled=true
    private var length: Int64?
    private var contentType: String
    private let fileType: UTType?
    private var stopped=false
    private var validated=false
    private static let chunk=256*1024
    private static let chunksPerTurn=8
    public init(cache: MediaCache,handle: MediaCache.Handle,configuration: URLSessionConfiguration = .ephemeral,onCacheUpdate: (@Sendable () -> Void)?=nil,sign: @escaping @Sendable () throws -> URL) throws {
        self.cache=cache;self.handle=handle;self.sign=sign;self.onCacheUpdate=onCacheUpdate
        let state=cache.state(handle),ext=state?.fileExtension ?? "media"
        fileType=UTType(filenameExtension:ext)
        contentType=fileType?.identifier ?? UTType.data.identifier
        asset=AVURLAsset(url:URL(string:"lingocache://media/"+handle.key+"."+ext)!)
        length=state?.length
        super.init()
        cache.pin(handle)
        let config=configuration;config.urlCache=nil;config.httpShouldSetCookies=false
        config.timeoutIntervalForRequest=30;config.timeoutIntervalForResource=24*3600
        let operations=OperationQueue();operations.maxConcurrentOperationCount=1;operations.underlyingQueue=queue
        session=URLSession(configuration:config,delegate:self,delegateQueue:operations)
        asset.resourceLoader.setDelegate(self,queue:queue)
        queue.async { [self] in startWarm() }
    }
    public func stop() { queue.async { [self] in
        guard !stopped else { return };stopped=true
        for loading in Array(pending.values) { finish(loading,error:URLError(.cancelled)) }
        warm=nil;transfers=[:];session.invalidateAndCancel();cache.unpin(handle)
    } }
    public func stopCaching() { queue.async { [self] in
        cacheEnabled=false;warm?.task.cancel();warm=nil
        for loading in Array(pending.values) { pump(loading) }
    } }
    public func resourceLoader(_ resourceLoader: AVAssetResourceLoader,shouldWaitForLoadingOfRequestedResource request: AVAssetResourceLoadingRequest) -> Bool {
        guard !stopped else { request.finishLoading(with:URLError(.cancelled));return false }
        let loading=Loading(request);pending[ObjectIdentifier(request)]=loading;pump(loading);return true
    }
    public func resourceLoader(_ resourceLoader: AVAssetResourceLoader,didCancel request: AVAssetResourceLoadingRequest) {
        guard let loading=pending.removeValue(forKey:ObjectIdentifier(request)) else { return }
        cancelTransfer(loading)
    }
    private func active(_ loading: Loading) -> Bool { !stopped && pending[ObjectIdentifier(loading.request)] === loading && !loading.request.isCancelled }
    private func end(_ loading: Loading) -> Int64? {
        guard let data=loading.request.dataRequest else { return length }
        if data.requestsAllDataToEndOfResource { return length }
        let requested=data.requestedOffset+Int64(data.requestedLength)
        return length.map { min($0,requested) } ?? requested
    }
    private func startWarm(offset: Int64?=nil,retried: Bool=false) {
        guard !stopped,cacheEnabled,warm == nil else { return }
        do {
            let start=offset ?? cache.received(handle)
            if let length,start>=length { return }
            var request=URLRequest(url:try sign())
            if start>0 { request.setValue("bytes=\(start)-",forHTTPHeaderField:"Range");if let etag=cache.state(handle)?.etag { request.setValue(etag,forHTTPHeaderField:"If-Range") } }
            let task=session.dataTask(with:request)
            warm=Transfer(task:task,loading:nil,start:start,offset:start,retried:retried);task.resume()
        } catch { failWaiting(error) }
    }
    private func startRange(_ loading: Loading,retried: Bool=false) {
        guard active(loading),loading.transfer == nil else { return }
        do {
            var request=URLRequest(url:try sign())
            let last=end(loading).map { String($0-1) } ?? ""
            request.setValue("bytes=\(loading.cursor)-\(last)",forHTTPHeaderField:"Range")
            let task=session.dataTask(with:request);loading.transfer=task
            transfers[task.taskIdentifier]=Transfer(task:task,loading:loading,start:loading.cursor,offset:loading.cursor,retried:retried);task.resume()
        } catch { finish(loading,error:error) }
    }
    public func urlSession(_ session: URLSession,task: URLSessionTask,willPerformHTTPRedirection response: HTTPURLResponse,newRequest request: URLRequest,completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    public func urlSession(_ session: URLSession,dataTask: URLSessionDataTask,didReceive response: URLResponse,completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let isWarm=warm?.task === dataTask
        guard !stopped,let transfer=isWarm ? warm : transfers[dataTask.taskIdentifier],let http=response as? HTTPURLResponse else { completionHandler(.cancel);return }
        if http.statusCode == 403 {
            completionHandler(.cancel)
            if isWarm { warm=nil;if !transfer.retried { startWarm(offset:transfer.start,retried:true) } else { failWaiting(URLError(.noPermissionsToReadFile)) } }
            else if let loading=transfer.loading {
                transfers[dataTask.taskIdentifier]=nil;loading.transfer=nil
                if !transfer.retried { startRange(loading,retried:true) } else { finish(loading,error:URLError(.noPermissionsToReadFile)) }
            }
            return
        }
        let range=http.value(forHTTPHeaderField:"Content-Range")
        let start=range.flatMap { $0.split(separator:" ").last?.split(separator:"-").first }.flatMap { Int64($0) } ?? 0
        let total=range.flatMap { $0.split(separator:"/").last }.flatMap { Int64($0) } ?? response.expectedContentLength
        guard (http.statusCode == 200 || http.statusCode == 206),total>0,start<total,http.statusCode == 200 || start == transfer.start else {
            completionHandler(.cancel);reject(dataTask,error:URLError(.badServerResponse));return
        }
        length=total
        let declared=response.mimeType.flatMap { UTType(mimeType:$0) }
        contentType=(declared?.conforms(to:.audiovisualContent) == true ? declared : fileType)?.identifier ?? UTType.data.identifier
        if isWarm {
            if http.statusCode == 206,let prior=cache.state(handle)?.etag,prior != http.value(forHTTPHeaderField:"ETag") {
                try? cache.discard(handle);cacheEnabled=false;completionHandler(.cancel);reject(dataTask,error:URLError(.badServerResponse));return
            }
            do { if cacheEnabled { try cache.accept(handle,status:http.statusCode,start:start,total:total,etag:http.value(forHTTPHeaderField:"ETag"),contentType:response.mimeType) } }
            catch { cacheEnabled=false }
            warm?.offset=start;validated=true
        } else { transfers[dataTask.taskIdentifier]?.offset=start }
        completionHandler(.allow)
        for loading in Array(pending.values) { pump(loading) }
    }
    public func urlSession(_ session: URLSession,dataTask: URLSessionDataTask,didReceive data: Data) {
        // A zero-byte callback is a boundary, not a reason to poll or recurse. EOF is
        // handled only by didCompleteWithError; a later nonempty callback can continue.
        guard !stopped,!data.isEmpty else { return }
        if var transfer=warm,transfer.task === dataTask {
            if cacheEnabled {
                do { try cache.write(data,at:transfer.offset,to:handle);onCacheUpdate?() }
                catch { cacheEnabled=false }
            }
            for loading in Array(pending.values) { respond(loading,data:data,offset:transfer.offset) }
            transfer.offset+=Int64(data.count);transfer.received+=data.count;warm=transfer
        } else if var transfer=transfers[dataTask.taskIdentifier],let loading=transfer.loading {
            respond(loading,data:data,offset:transfer.offset);transfer.offset+=Int64(data.count);transfer.received+=data.count
            // respond may have finished/cancelled this transfer.
            if transfers[dataTask.taskIdentifier] != nil { transfers[dataTask.taskIdentifier]=transfer }
        }
        for loading in Array(pending.values) { pump(loading) }
    }
    private func respond(_ loading: Loading,data: Data,offset: Int64) {
        guard active(loading),let request=loading.request.dataRequest,let end=end(loading),loading.cursor>=offset,loading.cursor<offset+Int64(data.count) else { return }
        let start=Int(loading.cursor-offset),count=Int(min(Int64(data.count-start),end-loading.cursor))
        guard count>0 else { return }
        // Advance our ledger before calling AVFoundation, whose currentOffset can lag.
        loading.cursor+=Int64(count)
        let payload=start == 0 && count == data.count ? data : data.subdata(in:start..<start+count)
        request.respond(with:payload)
        completeIfReady(loading)
    }
    private func pump(_ loading: Loading) {
        guard active(loading) else { return }
        if !loading.informationSent,let info=loading.request.contentInformationRequest,let length {
            info.contentLength=length;info.isByteRangeAccessSupported=true;info.contentType=contentType;loading.informationSent=true
        }
        if completeIfReady(loading) { return }
        guard loading.request.dataRequest != nil,let end=end(loading) else { return }
        let available=validated ? cache.received(handle) : 0
        // Each turn reads at most 2 MiB and has constant call depth. Continuations are
        // queued only after actual progress, never for an empty read or missing byte.
        for _ in 0..<Self.chunksPerTurn {
            guard active(loading),loading.cursor<min(end,available) else { break }
            do {
                let bytes=try cache.read(handle,offset:loading.cursor,count:Int(min(Int64(Self.chunk),min(end,available)-loading.cursor)))
                guard !bytes.isEmpty else { finish(loading,error:URLError(.cannotDecodeContentData));return }
                respond(loading,data:bytes,offset:loading.cursor)
                if !active(loading) { return }
            } catch { finish(loading,error:error);return }
        }
        if loading.cursor<min(end,available) {
            if !loading.scheduled {
                loading.scheduled=true
                queue.async { [weak self,weak loading] in guard let self,let loading else { return };loading.scheduled=false;self.pump(loading) }
            }
            return
        }
        // An existing transfer or a warm stream at this exact boundary owns the next
        // event. Otherwise request the missing range once, at the explicit cursor.
        if loading.transfer != nil { return }
        if let warm,loading.cursor == warm.offset { return }
        startRange(loading)
    }
    @discardableResult private func completeIfReady(_ loading: Loading) -> Bool {
        guard active(loading),let end=end(loading),loading.request.dataRequest == nil || loading.cursor>=end else { return false }
        finish(loading);return true
    }
    public func urlSession(_ session: URLSession,task: URLSessionTask,didCompleteWithError error: Error?) {
        guard !stopped else { return }
        if let transfer=warm,transfer.task === task {
            warm=nil
            if let error { failWaiting(error);return }
            guard transfer.received>0 else { failWaiting(URLError(.zeroByteResource));return }
            if let length,transfer.offset<length,cacheEnabled,cache.received(handle) == transfer.offset { startWarm(offset:transfer.offset,retried:transfer.retried) }
            for loading in Array(pending.values) { pump(loading) }
        } else if let transfer=transfers.removeValue(forKey:task.taskIdentifier),let loading=transfer.loading,active(loading) {
            loading.transfer=nil
            if let error { finish(loading,error:error);return }
            guard transfer.received>0,loading.cursor>transfer.start else { finish(loading,error:URLError(.zeroByteResource));return }
            // A short but progressing 206 is valid. Continue from our cursor, without
            // resending bytes or synchronously chaining network requests.
            pump(loading)
        }
    }
    private func cancelTransfer(_ loading: Loading) {
        if let task=loading.transfer { transfers[task.taskIdentifier]=nil;loading.transfer=nil;task.cancel() }
    }
    private func finish(_ loading: Loading,error: Error?=nil) {
        guard pending.removeValue(forKey:ObjectIdentifier(loading.request)) != nil else { return }
        cancelTransfer(loading)
        if !loading.request.isCancelled { if let error { loading.request.finishLoading(with:error) } else { loading.request.finishLoading() } }
    }
    private func reject(_ task: URLSessionTask,error: Error) {
        if warm?.task === task { warm=nil;failWaiting(error) }
        else if let transfer=transfers.removeValue(forKey:task.taskIdentifier),let loading=transfer.loading { loading.transfer=nil;finish(loading,error:error) }
    }
    private func failWaiting(_ error: Error) { for loading in Array(pending.values) where loading.transfer == nil { finish(loading,error:error) } }
}
