import Foundation
public struct SubtitleCue: Equatable { public let id: String; public let startMs: Int; public let endMs: Int; public let text: String }
public enum SRTParser {
    public static func parse(_ source: String) -> [SubtitleCue] {
        let text=source.replacingOccurrences(of:"\u{feff}",with:"").replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n")
        var result: [SubtitleCue]=[]
        var start: Int?,end: Int?,lines: [String]=[]
        func append() {
            if let a=start,let b=end,b>a,!lines.isEmpty { result.append(SubtitleCue(id:"\(a)-\(b)-\(result.count)",startMs:a,endMs:b,text:lines.joined(separator:"\n"))) }
            start=nil; end=nil; lines=[]
        }
        for line in text.components(separatedBy:"\n") {
            if line.contains("-->") {
                append()
                let parts=line.components(separatedBy:"-->")
                start=milliseconds(parts[0]); end=milliseconds(parts[1].trimmingCharacters(in:.whitespaces).components(separatedBy:" ")[0])
            } else if line.trimmingCharacters(in:.whitespaces).isEmpty { append() }
            else if start != nil { lines.append(line) }
        }
        append()
        return result.sorted { $0.startMs<$1.startMs }
    }
    private static func milliseconds(_ raw: String) -> Int? {
        let parts=raw.trimmingCharacters(in:.whitespaces).replacingOccurrences(of:",",with:".").split(separator:":")
        guard parts.count == 2 || parts.count == 3,let seconds=Double(parts.last!),let minutes=Int(parts[parts.count-2]),minutes>=0,minutes<60,seconds>=0,seconds<60 else { return nil }
        let hours=parts.count == 3 ? Int(parts[0]) : 0
        guard let hours,hours>=0 else { return nil }
        return Int(((Double(hours*3600+minutes*60)+seconds)*1000).rounded())
    }
}
