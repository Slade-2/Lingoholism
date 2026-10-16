import Foundation

public struct WordDefinition: Equatable {
    public let word: String
    public let phonetic: String
    public let partOfSpeech: String
    public let chinese: String
    public let english: String
    public let exchange: String
}
public final class DictionaryService {
    private let database: SQLiteDatabase
    public let maximumPhraseWords: Int
    public init(url: URL) throws {
        database = try SQLiteDatabase(url: url, readOnly: true)
        maximumPhraseWords=Int(try database.rows("SELECT MAX(length(word)-length(replace(word,' ',''))+1) AS count FROM entries").first?["count"] ?? "1") ?? 1
    }
    public var version: String { (try? database.rows("SELECT value FROM metadata WHERE key='version'").first?["value"]) ?? "未知" }
    public static func normalize(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
    }
    public func lookup(_ text: String) throws -> WordDefinition? {
        let word = Self.normalize(text)
        // Derived-form entries (e.g. ran) can exist in ECDICT. Prefer the indexed canonical lemma.
        let forms = try database.rows("SELECT lemma FROM forms WHERE form=? ORDER BY priority,lemma", [word])
        let canonical = forms.first?["lemma"] ?? word
        let rows = try database.rows("SELECT * FROM entries WHERE word=? COLLATE NOCASE LIMIT 1", [canonical])
        guard let row = rows.first else { return nil }
        return WordDefinition(word: row["word"] ?? word, phonetic: row["phonetic"] ?? "", partOfSpeech: Self.partOfSpeech(row), chinese: row["translation"] ?? "", english: row["definition"] ?? "", exchange: row["exchange"] ?? "")
    }
    /// ECDICT often leaves pos blank; retain only explicit labels present in its definitions.
    private static func partOfSpeech(_ row: [String:String]) -> String {
        if let pos=row["pos"],!pos.isEmpty { return pos }
        let text=(row["translation"] ?? "")+"\n"+(row["definition"] ?? "")
        let expression=try! NSRegularExpression(pattern:#"(?m)^\s*(n|vi|vt|v|adj|adv|a|prep|pron|conj|int|num|art)\."#)
        var labels: [String]=[]
        for match in expression.matches(in:text,range:NSRange(text.startIndex...,in:text)) {
            if let range=Range(match.range(at:1),in:text) {
                let label=String(text[range]);if !labels.contains(label) { labels.append(label) }
            }
        }
        return labels.joined(separator:" / ")
    }
    /// Longest contiguous phrase containing the clicked token, then the single word.
    public func lookup(tokens: [String], at index: Int) throws -> WordDefinition? {
        guard tokens.indices.contains(index) else { return nil }
        let clean = tokens.map(Self.normalize)
        for count in stride(from: tokens.count, through: 2, by: -1) {
            let lower = max(0, index-count+1), upper = min(index,tokens.count-count)
            if lower <= upper {
                for start in lower...upper {
                    if let result = try lookup(clean[start..<start+count].joined(separator: " ")) { return result }
                }
            }
        }
        return try lookup(clean[index])
    }
}
