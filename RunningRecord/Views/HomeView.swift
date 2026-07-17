import SwiftUI
import SwiftData

/// 홈 대시보드 — 히어로 총거리(화면당 큰 숫자 하나), 미니멀 막대 차트, 지표 그리드, 스트릭, 레벨
struct HomeView: View {
    @Query(sort: \RunWorkout.startDate, order: .reverse) private var workouts: [RunWorkout]
    @State private var period: StatsPeriod = .week7
    @State private var selectedBar: [StatsPeriod: Int] = [:]
    @State private var showProfile = false
    @State private var showHealthKitStatus = false
    @State private var selectedDate: Date = .now
    /// 단위(km/mi) 변경 시 이 뷰가 다시 그려지도록 구독 (Fmt는 UserDefaults 직접 참조라 자체 갱신 안 됨)
    @AppStorage("useMiles") private var useMiles = false

    private var summary: PeriodSummary { summarize(workouts, period: period, now: selectedDate) }

    private struct SelectedBarSummary {
        let label: String
        let km: Double
        let runCount: Int
        let duration: TimeInterval
    }

    private var runsPerWeekString: String {
        let runCount = summary.runCount
        let cal = Calendar.current
        let days: Double

        switch period {
        case .week7:
            days = 7
        case .month:
            let range = cal.range(of: .day, in: .month, for: selectedDate)
            days = Double(range?.count ?? 30)
        case .year:
            days = 365
        case .all:
            if let first = workouts.map(\.startDate).min() {
                let diff = cal.dateComponents([.day], from: first, to: .now).day ?? 1
                days = max(7, Double(diff))
            } else {
                days = 365
            }
        }

        let weeks = days / 7.0
        let avg = Double(runCount) / weeks
        return String(format: "%.1f", avg)
    }

    private func getSelectedBarSummary(selection: Int) -> SelectedBarSummary? {
        let cal = Calendar.current
        let yearNum = cal.component(.year, from: selectedDate)

        switch period {
        case .week7:
            let today = cal.startOfDay(for: selectedDate)
            let start = cal.date(byAdding: .day, value: -6, to: today)!
            guard let day = cal.date(byAdding: .day, value: selection, to: start) else { return nil }
            let dayStart = cal.startOfDay(for: day)
            let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart)!
            let filtered = workouts.filter { $0.startDate >= dayStart && $0.startDate < dayEnd }

            let df = DateFormatter()
            df.dateFormat = "M월 d일"
            let label = df.string(from: day)
            let km = filtered.reduce(0.0) { $0 + $1.distanceKm }
            let duration = filtered.reduce(0.0) { $0 + $1.duration }
            return SelectedBarSummary(label: label, km: km, runCount: filtered.count, duration: duration)

        case .month:
            let interval = cal.dateInterval(of: .month, for: selectedDate)!
            guard let dayStart = cal.date(byAdding: .day, value: selection - 1, to: interval.start) else { return nil }
            let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart)!
            let filtered = workouts.filter { $0.startDate >= dayStart && $0.startDate < dayEnd }

            let df = DateFormatter()
            df.dateFormat = "M월 d일"
            let label = df.string(from: dayStart)
            let km = filtered.reduce(0.0) { $0 + $1.distanceKm }
            let duration = filtered.reduce(0.0) { $0 + $1.duration }
            return SelectedBarSummary(label: label, km: km, runCount: filtered.count, duration: duration)

        case .year:
            let interval = cal.dateInterval(of: .year, for: selectedDate)!
            guard let mStart = cal.date(byAdding: .month, value: selection - 1, to: interval.start) else { return nil }
            let mEnd = cal.date(byAdding: .month, value: 1, to: mStart)!
            let filtered = workouts.filter { $0.startDate >= mStart && $0.startDate < mEnd }

            let label = "\(yearNum)년 \(selection)월"
            let km = filtered.reduce(0.0) { $0 + $1.distanceKm }
            let duration = filtered.reduce(0.0) { $0 + $1.duration }
            return SelectedBarSummary(label: label, km: km, runCount: filtered.count, duration: duration)

        case .all:
            let filtered = workouts.filter { cal.component(.year, from: $0.startDate) == selection }
            let label = "\(selection)년"
            let km = filtered.reduce(0.0) { $0 + $1.distanceKm }
            let duration = filtered.reduce(0.0) { $0 + $1.duration }
            return SelectedBarSummary(label: label, km: km, runCount: filtered.count, duration: duration)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    segmented
                    dateNavigator
                    hero
                    barChart

                    // 활동 통계 타이틀 및 주간 빈도 카드
                    Text(navigatorLabel.isEmpty ? "전체 통계" : "\(navigatorLabel) 통계")
                        .font(.system(size: 20, weight: .bold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                        .padding(.top, 16)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("러닝")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)

                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(runsPerWeekString)
                                .font(.system(size: 34, weight: .black))
                                .italic()
                                .monospacedDigit()
                            Text("러닝/주")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.primary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .cardStyle()

                    MetricGrid(metrics: metrics)

                    if workouts.isEmpty {
                        emptyCard
                    } else {
                        streakCard
                        levelCard
                        prCard
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            .background(Color(.systemBackground))
            .navigationTitle("활동")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showProfile = true
                    } label: {
                        Image(systemName: "person.crop.circle")
                    }
                }
            }
            .sheet(isPresented: $showProfile) {
                ProfileSheet()
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showHealthKitStatus) {
                HealthStatusSheet()
                    .presentationDetents([.medium, .large])
            }
            .refreshable {
                await HealthKitManager.shared.importNewWorkouts()
            }
        }
    }

    // MARK: - 기간 세그먼트

    private var segmented: some View {
        HStack(spacing: 4) {
            ForEach(StatsPeriod.allCases) { p in
                Button {
                    withAnimation(.spring(duration: 0.25)) {
                        period = p
                        selectedBar[period] = -1
                        selectedDate = .now
                    }
                } label: {
                    Text(p.short)
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(period == p ? Theme.accent : .clear, in: Capsule())
                        .foregroundStyle(period == p ? .black : Color.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Color(.tertiarySystemFill), in: Capsule())
        .padding(.bottom, 12)
    }

    // MARK: - 히어로 숫자

    private var hero: some View {
        let selection = selectedBar[period] ?? -1
        return Group {
            if selection != -1, let detail = getSelectedBarSummary(selection: selection) {
                // 선택된 막대의 상세 데이터 팝업 카드 (검은색 테두리)
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(detail.label)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                        Spacer()
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white.opacity(0.8))
                    }

                    HStack(spacing: 0) {
                        metricColumnWhite(value: "\(detail.runCount)", label: "러닝")
                        metricColumnWhite(value: Fmt.km(detail.km, digits: detail.km >= 100 ? 0 : 2), label: Fmt.distanceLabel())
                        metricColumnWhite(value: Fmt.duration(detail.duration), label: "시간")
                    }
                }
                .padding(16)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
                )
                .onTapGesture {
                    withAnimation(.spring(duration: 0.2)) {
                        selectedBar[period] = -1
                    }
                }
            } else {
                // 기본 기간 합계 뷰
                VStack(alignment: .leading, spacing: 6) {
                    Text(Fmt.km(summary.totalKm, digits: 1))
                        .font(.system(size: 64, weight: .black))
                        .italic()
                        .monospacedDigit()

                    Text(Fmt.distanceLabel())
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, -2)

                    HStack(spacing: 0) {
                        metricColumn(value: "\(summary.runCount)", label: "러닝")
                        metricColumn(value: Fmt.pace(summary.avgPace) == "-'--\"" ? "–" : Fmt.pace(summary.avgPace), label: "평균 페이스")
                        metricColumn(value: Fmt.duration(summary.totalDuration), label: "시간")
                    }
                    .padding(.top, 16)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .padding(.vertical, 8)
    }

    private func metricColumn(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 20, weight: .black))
                .monospacedDigit()
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func metricColumnWhite(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 20, weight: .black))
                .foregroundStyle(.white)
                .monospacedDigit()
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var barChart: some View {
        let bars = summary.bars
        let isMiles = Fmt.useMiles
        let factor = isMiles ? 1.60934 : 1.0
        let barsData = bars.map { BarDatum(id: $0.id, label: $0.label, km: $0.km / factor) }

        let rawMaxVal = barsData.map(\.km).max() ?? 0
        let maxVal = max(rawMaxVal > 0 ? ceil(rawMaxVal / 10) * 10 : 10, 1.0)
        let selection = selectedBar[period] ?? -1
        let dense = bars.count > 14

        let activeBars = barsData.filter { $0.km > 0 }
        let avgVal = activeBars.isEmpty ? 0 : (barsData.map(\.km).reduce(0, +) / Double(barsData.count))
        let unit = Fmt.distanceUnit().lowercased()

        return VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                // 1. 배경 가이드 격자선 & 우측 라벨 (122 높이로 바와 완벽 정렬)
                GeometryReader { gridGeo in
                    let w = gridGeo.size.width
                    let plotH: CGFloat = 100 // 실제 막대 그래프 플롯 영역 높이 고정
                    let labelW: CGFloat = 35
                    let lineW = w - labelW - 10

                    ZStack(alignment: .leading) {
                        // Y = 0 (100% - Top)
                        drawGridRow(y: 0, val: "\(Int(maxVal))", lineW: lineW, w: w)

                        // Y = 100 * 1/3 = 33.3 (66.6%)
                        drawGridRow(y: plotH / 3, val: "\(Int(maxVal * 2 / 3))", lineW: lineW, w: w)

                        // Y = 100 * 2/3 = 66.6 (33.3%)
                        drawGridRow(y: plotH * 2 / 3, val: "\(Int(maxVal / 3))", lineW: lineW, w: w)

                        // Y = 100 (0% - Bottom)
                        drawGridRow(y: plotH, val: "0\(unit)", lineW: lineW, w: w)
                    }
                }
                .frame(height: 122)

                // 2. 평균 점선 (avgVal > 0 일 때 표시)
                if avgVal > 0 {
                    let avgRatio = avgVal / maxVal
                    GeometryReader { geo in
                        let plotH: CGFloat = 100
                        let y = plotH * (1.0 - CGFloat(avgRatio))
                        ZStack {
                            Path { path in
                                path.move(to: CGPoint(x: 0, y: y))
                                path.addLine(to: CGPoint(x: geo.size.width - 45, y: y))
                            }
                            .stroke(Color.secondary.opacity(0.35), style: StrokeStyle(lineWidth: 0.8, lineCap: .round, dash: [3, 3]))

                            Text(String(format: "%.1f", avgVal))
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.secondary)
                                .frame(width: 35, alignment: .leading)
                                .position(x: geo.size.width - 20, y: y)
                        }
                    }
                    .frame(height: 122)
                }

                // 3. 차트 막대 그래프
                HStack(alignment: .bottom, spacing: dense ? 3 : 6) {
                    ForEach(barsData) { bar in
                        VStack(spacing: 0) {
                            // 세로 지시선 (선택된 막대 위에만 표시)
                            if bar.id == selection {
                                Color.primary.opacity(0.8)
                                   .frame(width: 1.5)
                                   .frame(maxHeight: .infinity)
                            } else {
                                Spacer(minLength: 0)
                            }

                            Capsule()
                                .fill(bar.km == 0
                                      ? Color(.quaternarySystemFill)
                                      : bar.id == selection ? Color.primary : Theme.accent)
                                .frame(width: dense ? 6 : 14)
                                .frame(height: bar.km > 0 ? max(8, bar.km / maxVal * 100) : 3)

                            // 아래의 라벨 슬롯 (ZStack 내부 높이 맞춤용)
                            Color.clear.frame(height: 22)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            guard bar.km > 0 else { return }
                            withAnimation(.spring(duration: 0.2)) {
                                if selectedBar[period] == bar.id {
                                    selectedBar[period] = -1 // Deselect
                                } else {
                                    selectedBar[period] = bar.id // Select
                                }
                            }
                        }
                    }
                    // 우측 Y축 라벨 배치를 위한 Spacer 패딩
                    Color.clear.frame(width: 40)
                }
                .frame(height: 122)
            }
            .frame(height: 122)

            // 4. X축 기간 라벨 (막대 아래에 정밀 매치)
            HStack(spacing: dense ? 3 : 6) {
                ForEach(barsData) { bar in
                    Text(bar.label)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
                Color.clear.frame(width: 40)
            }
            .padding(.top, 6)
        }
        .frame(height: 160)
        .padding(.horizontal, 4)
        .padding(.bottom, 16)
    }

    private func drawGridRow(y: CGFloat, val: String, lineW: CGFloat, w: CGFloat) -> some View {
        Group {
            Path { path in
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: lineW, y: y))
            }
            .stroke(Color.secondary.opacity(0.12), lineWidth: 0.5)

            Text(val)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary.opacity(0.8))
                .monospacedDigit()
                .frame(width: 35, alignment: .trailing)
                .position(x: w - 17.5, y: y)
        }
    }

    // MARK: - 지표

    private var metrics: [Metric] {
        let s = summary
        return [
            Metric(value: "\(s.runCount)", unit: "", label: "달리기"),
            Metric(value: Fmt.duration(s.totalDuration), unit: "", label: "시간"),
            Metric(value: Fmt.pace(s.avgPace), unit: "/" + Fmt.distanceUnit(), label: "평균 페이스"),
            Metric(value: s.avgHR.map { Fmt.int($0) } ?? "–", unit: "BPM", label: "평균 심박수"),
            Metric(value: s.avgPower.map { Fmt.int($0) } ?? "–", unit: "W", label: "평균 파워"),
            Metric(value: s.avgCadence.map { Fmt.int($0) } ?? "–", unit: "SPM", label: "평균 케이던스"),
            Metric(value: Fmt.int(s.kcal), unit: "KCAL", label: "칼로리"),
            Metric(value: Fmt.int(s.elevation), unit: "M", label: "상승 고도"),
        ]
    }

    // MARK: - 스트릭 카드

    private var streakCard: some View {
        let cal = Calendar.current
        let streak = weeklyStreak(workouts)
        let week = cal.dateInterval(of: .weekOfYear, for: .now)!
        let days = (0..<7).map { cal.date(byAdding: .day, value: $0, to: week.start)! }
        let symbols = cal.veryShortWeekdaySymbols

        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("주간 연속")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(streak)")
                            .font(.system(size: 34, weight: .heavy))
                            .monospacedDigit()
                        Text("주")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: "flame.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Theme.accent)
            }
            HStack(spacing: 8) {
                ForEach(days, id: \.self) { day in
                    let ran = workouts.contains { cal.isDate($0.startDate, inSameDayAs: day) }
                    let future = day > .now
                    VStack(spacing: 5) {
                        Circle()
                            .fill(ran ? Theme.accent : Color(.quaternarySystemFill))
                            .overlay {
                                if future {
                                    Circle().strokeBorder(
                                        style: StrokeStyle(lineWidth: 1, dash: [3, 3])
                                    )
                                    .foregroundStyle(.tertiary)
                                }
                            }
                            .frame(width: 26, height: 26)
                        Text(symbols[cal.component(.weekday, from: day) - 1])
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 20)
        .cardStyle()
    }

    // MARK: - 레벨 카드 (1,000km당 1레벨)

    private var levelCard: some View {
        let lifetimeKm = workouts.reduce(0) { $0 + $1.distanceKm }
        let level = Int(lifetimeKm / 1000) + 1
        let progress = (lifetimeKm.truncatingRemainder(dividingBy: 1000)) / 1000
        let remain = 1000 - lifetimeKm.truncatingRemainder(dividingBy: 1000)

        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text("레벨 \(level)")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("다음 레벨까지 \(Fmt.km(remain, digits: 1)) \(Fmt.distanceUnit().lowercased())")
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(Fmt.km(lifetimeKm, digits: 1))
                    .font(.system(size: 34, weight: .heavy))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("\(Fmt.distanceUnit().lowercased()) 누적")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            ZStack(alignment: .leading) {
                GeometryReader { geo in
                    Capsule().fill(Color(.quaternarySystemFill))
                    Capsule()
                        .fill(Theme.accent)
                        .frame(width: max(6, geo.size.width * progress))
                }
            }
            .frame(height: 6)
            .padding(.top, 16)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 20)
        .cardStyle()
    }

    // MARK: - 개인 기록 (PR)

    private var prCard: some View {
        let longest = workouts.max(by: { $0.distanceKm < $1.distanceKm })
        let best5 = workouts.filter { $0.distanceKm >= 5 }.compactMap(\.paceSecPerKm).min()
        let best10 = workouts.filter { $0.distanceKm >= 10 }.compactMap(\.paceSecPerKm).min()

        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("개인 기록")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "trophy.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(Theme.accent)
            }
            HStack(spacing: 0) {
                prItem(
                    value: longest.map { Fmt.km($0.distanceKm, digits: 1) } ?? "–",
                    unit: Fmt.distanceUnit().lowercased(),
                    label: "최장 거리"
                )
                prItem(
                    value: best5.map { Fmt.pace($0) } ?? "–",
                    unit: "",
                    label: "5K+ 최고 페이스"
                )
                prItem(
                    value: best10.map { Fmt.pace($0) } ?? "–",
                    unit: "",
                    label: "10K+ 최고 페이스"
                )
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 20)
        .cardStyle()
    }

    private func prItem(value: String, unit: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 20, weight: .heavy))
                    .monospacedDigit()
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                }
            }
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 빈 상태

    private var emptyCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "figure.run")
                .font(.system(size: 34))
                .foregroundStyle(Theme.accent)
            Text("아직 러닝 기록이 없어요")
                .font(.system(size: 16, weight: .semibold))
            Text("건강 앱에 러닝이 기록되면\n자동으로 여기에 나타납니다.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                if HealthKitManager.shared.authRequested {
                    showHealthKitStatus = true
                } else {
                    Task {
                        await HealthKitManager.shared.requestAuthorization()
                        HealthKitManager.shared.startObserving()
                        await HealthKitManager.shared.importNewWorkouts()
                    }
                }
            } label: {
                Text(HealthKitManager.shared.authRequested ? "건강 앱 연동 상태 확인" : "건강 앱 연동")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 10)
                    .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .cardStyle()
    }

    // MARK: - 기간 상세 네비게이터

    private var dateNavigator: some View {
        Group {
            if period == .month || period == .year {
                HStack(spacing: 12) {
                    Button {
                        navigateDate(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Theme.accent)
                            .padding(8)
                            .background(Color(.tertiarySystemFill), in: Circle())
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Menu {
                        ForEach(availableDates, id: \.self) { date in
                            Button {
                                selectedDate = date
                            } label: {
                                let cal = Calendar.current
                                if period == .month {
                                    let year = cal.component(.year, from: date)
                                    let month = cal.component(.month, from: date)
                                    Text("\(year)년 \(month)월")
                                } else {
                                    let year = cal.component(.year, from: date)
                                    Text("\(year)년")
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(navigatorLabel)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.primary)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                    }

                    Spacer()

                    Button {
                        navigateDate(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(isNextDateAvailable ? Theme.accent : .secondary.opacity(0.3))
                            .padding(8)
                            .background(Color(.tertiarySystemFill), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!isNextDateAvailable)
                }
                .padding(.horizontal, 4)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    private var navigatorLabel: String {
        let cal = Calendar.current
        if period == .month {
            let year = cal.component(.year, from: selectedDate)
            let month = cal.component(.month, from: selectedDate)
            return "\(year)년 \(month)월"
        } else if period == .year {
            let year = cal.component(.year, from: selectedDate)
            return "\(year)년"
        }
        return ""
    }

    private var isNextDateAvailable: Bool {
        let cal = Calendar.current
        if period == .month {
            return cal.compare(selectedDate, to: .now, toGranularity: .month) == .orderedAscending
        } else if period == .year {
            return cal.compare(selectedDate, to: .now, toGranularity: .year) == .orderedAscending
        }
        return false
    }

    private func navigateDate(by value: Int) {
        let cal = Calendar.current
        if period == .month {
            selectedDate = cal.date(byAdding: .month, value: value, to: selectedDate) ?? selectedDate
        } else if period == .year {
            selectedDate = cal.date(byAdding: .year, value: value, to: selectedDate) ?? selectedDate
        }
    }

    private var availableDates: [Date] {
        let cal = Calendar.current
        let dates = workouts.map { $0.startDate }
        guard !dates.isEmpty else { return [Date()] }

        var uniqueComponents = Set<DateComponents>()
        var result: [Date] = []

        // Always include current date as an option
        let currentComponents = cal.dateComponents(period == .month ? [.year, .month] : [.year], from: .now)
        uniqueComponents.insert(currentComponents)
        result.append(cal.date(from: currentComponents) ?? .now)

        for d in dates {
            let comp = cal.dateComponents(period == .month ? [.year, .month] : [.year], from: d)
            if !uniqueComponents.contains(comp) {
                uniqueComponents.insert(comp)
                if let date = cal.date(from: comp) {
                    result.append(date)
                }
            }
        }

        return result.sorted(by: >)
    }
}
