import Foundation

// MARK: - 기간 (7일 / 30일 / 월 / 연)

enum StatsPeriod: String, CaseIterable, Identifiable {
    case week7, month, year, all
    var id: Self { self }

    var short: String {
        switch self {
        case .week7: "주"
        case .month: "월"
        case .year: "년"
        case .all: "전체"
        }
    }
}

struct BarDatum: Identifiable {
    let id: Int
    let label: String
    let km: Double
}

struct PeriodSummary {
    var label: String
    var totalKm: Double
    var deltaPct: Double?
    var deltaSub: String
    var bars: [BarDatum]
    var runCount: Int
    var totalDuration: TimeInterval
    var avgPace: Double?
    var avgHR: Double?
    var avgPower: Double?
    var avgCadence: Double?
    var kcal: Double
    var elevation: Double
}

// MARK: - 집계

func summarize(
    _ workouts: [RunWorkout],
    period: StatsPeriod,
    now: Date = .now,
    calendar cal: Calendar = .current
) -> PeriodSummary {
    let today = cal.startOfDay(for: now)
    let tomorrow = cal.date(byAdding: .day, value: 1, to: today)!

    var label = ""
    var deltaSub = ""
    var bars: [BarDatum] = []
    var range: Range<Date>
    var prevRange: Range<Date>

    func dailyBars(days: Int, labelFor: (Int, Date) -> String) -> [BarDatum] {
        (0..<days).map { i in
            let day = cal.date(byAdding: .day, value: i - (days - 1), to: today)!
            let next = cal.date(byAdding: .day, value: 1, to: day)!
            let km = workouts
                .filter { $0.startDate >= day && $0.startDate < next }
                .reduce(0) { $0 + $1.distanceKm }
            return BarDatum(id: i, label: labelFor(i, day), km: km)
        }
    }

    switch period {
    case .week7:
        label = "지난 7일"
        deltaSub = "지난주 대비"
        let start = cal.date(byAdding: .day, value: -6, to: today)!
        range = start..<tomorrow
        prevRange = cal.date(byAdding: .day, value: -7, to: start)!..<start
        let symbols = cal.veryShortWeekdaySymbols
        bars = dailyBars(days: 7) { _, day in
            symbols[cal.component(.weekday, from: day) - 1]
        }

    case .all:
        label = "전체"
        deltaSub = ""
        
        let workoutYears = workouts.map { cal.component(.year, from: $0.startDate) }
        let minYear = workoutYears.min() ?? cal.component(.year, from: now)
        let maxYear = workoutYears.max() ?? cal.component(.year, from: now)
        
        let years = Array(minYear...maxYear)
        let yrStart = cal.date(from: DateComponents(year: minYear, month: 1, day: 1))!
        range = yrStart..<tomorrow
        prevRange = now..<now
        
        bars = years.map { yr in
            let yStart = cal.date(from: DateComponents(year: yr, month: 1, day: 1))!
            let yEnd = cal.date(byAdding: .year, value: 1, to: yStart)!
            let km = workouts
                .filter { $0.startDate >= yStart && $0.startDate < yEnd }
                .reduce(0) { $0 + $1.distanceKm }
            return BarDatum(id: yr, label: "\(yr)년", km: km)
        }

    case .month:
        let monthNum = cal.component(.month, from: now)
        label = "\(monthNum)월"
        let prevMonthNum = monthNum == 1 ? 12 : monthNum - 1
        deltaSub = "\(prevMonthNum)월 대비"
        let interval = cal.dateInterval(of: .month, for: now)!
        let isCurrentMonth = cal.isDate(now, equalTo: .now, toGranularity: .month)
        let end = isCurrentMonth ? tomorrow : interval.end
        range = interval.start..<end
        
        let prevInterval = cal.dateInterval(of: .month, for: cal.date(byAdding: .month, value: -1, to: now)!)!
        if isCurrentMonth {
            let dayCount = cal.component(.day, from: now)
            let prevEnd = cal.date(byAdding: .day, value: dayCount, to: prevInterval.start)!
            prevRange = prevInterval.start..<prevEnd
        } else {
            prevRange = prevInterval.start..<prevInterval.end
        }
        
        let daysRange = cal.range(of: .day, in: .month, for: now)!
        let dayCount = isCurrentMonth ? cal.component(.day, from: now) : daysRange.count
        bars = (1...dayCount).map { day in
            let dayStart = cal.date(byAdding: .day, value: day - 1, to: interval.start)!
            let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart)!
            let km = workouts
                .filter { $0.startDate >= dayStart && $0.startDate < dayEnd }
                .reduce(0) { $0 + $1.distanceKm }
            let showLabel = day == 1 || day % 5 == 0
            return BarDatum(id: day, label: showLabel ? "\(day)" : "", km: km)
        }

    case .year:
        let yearNum = cal.component(.year, from: now)
        label = "\(yearNum)년"
        deltaSub = "지난해 대비"
        let interval = cal.dateInterval(of: .year, for: now)!
        let isCurrentYear = cal.isDate(now, equalTo: .now, toGranularity: .year)
        let end = isCurrentYear ? tomorrow : interval.end
        range = interval.start..<end
        
        let prevInterval = cal.dateInterval(of: .year, for: cal.date(byAdding: .year, value: -1, to: now)!)!
        if isCurrentYear {
            let daysInThisYear = cal.dateComponents([.day], from: interval.start, to: tomorrow).day ?? 1
            let prevEnd = cal.date(byAdding: .day, value: daysInThisYear, to: prevInterval.start)!
            prevRange = prevInterval.start..<prevEnd
        } else {
            prevRange = prevInterval.start..<prevInterval.end
        }
        
        bars = (1...12).map { m in
            let mStart = cal.date(byAdding: .month, value: m - 1, to: interval.start)!
            let mEnd = cal.date(byAdding: .month, value: 1, to: mStart)!
            let km = workouts
                .filter { $0.startDate >= mStart && $0.startDate < mEnd }
                .reduce(0) { $0 + $1.distanceKm }
            return BarDatum(id: m, label: "\(m)월", km: km)
        }
    }

    let inRange = workouts.filter { range.contains($0.startDate) }
    let prev = workouts.filter { prevRange.contains($0.startDate) }

    let totalKm = inRange.reduce(0) { $0 + $1.distanceKm }
    let prevKm = prev.reduce(0) { $0 + $1.distanceKm }
    let deltaPct: Double? = prevKm > 0 ? (totalKm - prevKm) / prevKm * 100 : nil

    let totalDur = inRange.reduce(0.0) { $0 + $1.duration }
    let hrRuns = inRange.filter { $0.avgHeartRate != nil }
    let avgHR: Double? = hrRuns.isEmpty ? nil :
        hrRuns.reduce(0.0) { $0 + ($1.avgHeartRate ?? 0) } / Double(hrRuns.count)

    let pwrRuns = inRange.filter { $0.avgPower != nil }
    let avgPower: Double? = pwrRuns.isEmpty ? nil :
        pwrRuns.reduce(0.0) { $0 + ($1.avgPower ?? 0) } / Double(pwrRuns.count)
        
    let cadRuns = inRange.filter { $0.avgCadence != nil }
    let avgCadence: Double? = cadRuns.isEmpty ? nil :
        cadRuns.reduce(0.0) { $0 + ($1.avgCadence ?? 0) } / Double(cadRuns.count)

    return PeriodSummary(
        label: label,
        totalKm: totalKm,
        deltaPct: deltaPct,
        deltaSub: deltaSub,
        bars: bars,
        runCount: inRange.count,
        totalDuration: totalDur,
        avgPace: totalKm > 0 ? totalDur / totalKm : nil,
        avgHR: avgHR,
        avgPower: avgPower,
        avgCadence: avgCadence,
        kcal: inRange.reduce(0.0) { $0 + ($1.calories ?? 0) },
        elevation: inRange.reduce(0.0) { $0 + ($1.elevationGainM ?? 0) }
    )
}

// MARK: - 주간 연속 (스트릭)

func weeklyStreak(_ workouts: [RunWorkout], now: Date = .now, calendar cal: Calendar = .current) -> Int {
    guard !workouts.isEmpty else { return 0 }
    var streak = 0
    var ref = now
    var isCurrentWeek = true
    while streak < 1000 {
        guard let week = cal.dateInterval(of: .weekOfYear, for: ref) else { break }
        let has = workouts.contains { week.contains($0.startDate) }
        if has {
            streak += 1
        } else if !isCurrentWeek {
            break
        }
        // 이번 주에 아직 안 뛰었어도 스트릭은 깨지 않음
        isCurrentWeek = false
        guard let prev = cal.date(byAdding: .second, value: -1, to: week.start) else { break }
        ref = prev
    }
    return streak
}
