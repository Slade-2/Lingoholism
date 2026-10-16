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

public struct BilingualCue: Identifiable, Equatable {
    public let id: String
    public let startMs: Int
    public let endMs: Int
    public let english: String
    public let chinese: String
}
public enum SubtitleTimeline {
    public static func merge(english: [SubtitleCue],chinese: [SubtitleCue]) -> [BilingualCue] {
        let primary=english.isEmpty ? chinese : english
        var first=0
        return primary.map { cue in
            while first<chinese.count && chinese[first].endMs<=cue.startMs { first+=1 }
            var matched: [String]=[],index=first
            while index<chinese.count && chinese[index].startMs<cue.endMs {
                if chinese[index].endMs>cue.startMs { matched.append(chinese[index].text) };index+=1
            }
            let translation=matched.joined(separator:"\n")
            return BilingualCue(id:cue.id,startMs:cue.startMs,endMs:cue.endMs,english:english.isEmpty ? "" : cue.text,chinese:english.isEmpty ? cue.text : translation)
        }
    }
    public static func activeIndex(at ms: Int,in cues: [BilingualCue]) -> Int? {
        var low=0,high=cues.count
        while low<high { let mid=(low+high)/2;if cues[mid].startMs<=ms { low=mid+1 } else { high=mid } }
        guard low>0,ms<cues[low-1].endMs else { return nil };return low-1
    }
}
