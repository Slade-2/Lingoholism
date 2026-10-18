import Foundation

/// One lazily opened read-only dictionary connection, isolated from UI updates.
public actor DictionaryWorker {
    private var service: DictionaryService?
    private let url: URL?
    public init(url: URL? = nil) { self.url=url }
    private func open(_ requestedURL: URL?) throws -> DictionaryService {
        guard let url=requestedURL ?? url else { throw LingoError.message("词典未安装，请重新构建词典。") }
        if service == nil { service=try DictionaryService(url:url) }
        return service!
    }
    public func match(url: URL?,sentence: String,offset: Int) throws -> LookupMatch {
        try open(url).match(sentence:sentence,offset:offset)
    }
    public func lookup(_ word: String) throws -> WordDefinition? { try open(nil).lookup(word) }
}
