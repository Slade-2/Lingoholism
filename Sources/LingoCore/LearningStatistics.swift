import Foundation

public struct LearningStatistics: Equatable {
    public let weekSeconds: Double
    public let lastSevenDays: [Double]
    public let streak: Int
    public var todaySeconds: Double { lastSevenDays.last ?? 0 }
    public init(daily: [String: Double], now: Date = Date(), calendar: Calendar = .current) {
        let formatter=DateFormatter(); formatter.calendar=calendar; formatter.timeZone=calendar.timeZone; formatter.locale=Locale(identifier:"en_US_POSIX"); formatter.dateFormat="yyyy-MM-dd"
        func seconds(_ date: Date) -> Double { max(0,daily[formatter.string(from:date)] ?? 0) }
        let today=calendar.startOfDay(for:now)
        lastSevenDays=(-6...0).map { seconds(calendar.date(byAdding:.day,value:$0,to:today)!) }
        let start=calendar.dateInterval(of:.weekOfYear,for:now)!.start
        var day=start, sum=0.0
        while day <= today { sum+=seconds(day); day=calendar.date(byAdding:.day,value:1,to:day)! }
        weekSeconds=sum
        // A streak remains active through yesterday until today's first study session.
        var cursor=seconds(today)>0 ? today : calendar.date(byAdding:.day,value:-1,to:today)!
        var length=0
        while seconds(cursor)>0 { length+=1; cursor=calendar.date(byAdding:.day,value:-1,to:cursor)! }
        streak=length
    }
}
