import SwiftUI
import SwiftData

/// 홈 대시보드 — 히어로 총거리(화면당 큰 숫자 하나), 미니멀 막대 차트, 지표 그리드, 스트릭, 레벨
struct HomeView: View {
    @Query(sort: \RunWorkout.startDate, order: .reverse) private var workouts: [RunWorkout]
    @State private var period: StatsPeriod = .week7
    @State private var selectedBar: [StatsPeriod: Int] = [:]
    @State private var showProfile = false

    private var summary: PeriodSummary { summarize(workouts, period: period) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    segmented
                    hero
                    barChart
                    MetricGrid(metrics: metrics)
                    if workouts.isEmpty {
                        emptyCard
                    } else {
                        streakCard
                        levelCard
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            .background(Color(.systemBackground))
            .navigationTitle("요약")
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
                    .presentationDetents([.medium])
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
                    withAnimation(.spring(duration: 0.25)) { period = p }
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
        VStack(alignment: .leading, spacing: 6) {
            Text("총 거리 · \(summary.label)")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Fmt.km(summary.totalKm, digits: period == .year ? 1 : 2))
                    .font(.system(size: 72, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text("KM")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.secondary)
            }

            deltaPill
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .animation(.spring(duration: 0.35), value: period)
    }

    @ViewBuilder
    private var deltaPill: some View {
        if let d = summary.deltaPct {
            let up = d >= 0
            HStack(spacing: 4) {
                Image(systemName: up ? "arrow.up.right" : "arrow.down.right")
                    .font(.system(size: 11, weight: .bold))
                Text(String(format: "%+.1f%%", d))
                    .font(.system(size: 13, weight: .bold))
                    .monospacedDigit()
                Text(summary.deltaSub)
                    .font(.system(size: 13, weight: .medium))
                    .opacity(0.75)
            }
            .foregroundStyle(up ? .green : .red)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background((up ? Color.green : Color.red).opacity(0.12), in: Capsule())
        }
    }

    // MARK: - 막대 차트 (탭한 막대만 하이라이트 + 값 표시)

    private var barChart: some View {
        let bars = summary.bars
        let maxKm = max(bars.map(\.km).max() ?? 1, 0.01)
        let defaultSelection = bars.last(where: { $0.km > 0 })?.id ?? -1
        let selection = selectedBar[period] ?? defaultSelection
        let dense = bars.count > 14

        return HStack(alignment: .bottom, spacing: dense ? 3 : 5) {
            ForEach(bars) { bar in
                VStack(spacing: 6) {
                    Spacer(minLength: 0)
                    Text(bar.id == selection && bar.km > 0
                         ? Fmt.km(bar.km, digits: bar.km >= 100 ? 0 : 1)
                         : " ")
                        .font(.system(size: 11, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.accent)
                        .frame(height: 14)
                        .fixedSize()
                    Capsule()
                        .fill(bar.km == 0
                              ? Color(.quaternarySystemFill)
                              : bar.id == selection ? Theme.accent : Theme.accent.opacity(0.28))
                        .frame(maxWidth: dense ? .infinity : 26)
                        .frame(height: bar.km > 0 ? max(8, bar.km / maxKm * 150) : 3)
                    Text(bar.label)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .frame(height: 12)
                        .fixedSize()
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onTapGesture {
                    guard bar.km > 0 else { return }
                    withAnimation(.spring(duration: 0.2)) {
                        selectedBar[period] = bar.id
                    }
                }
            }
        }
        .frame(height: 190)
        .padding(.horizontal, 4)
        .padding(.bottom, 16)
    }

    // MARK: - 지표

    private var metrics: [Metric] {
        let s = summary
        return [
            Metric(value: "\(s.runCount)", unit: "", label: "달리기"),
            Metric(value: Fmt.duration(s.totalDuration), unit: "", label: "시간"),
            Metric(value: Fmt.pace(s.avgPace), unit: "/KM", label: "평균 페이스"),
            Metric(value: s.avgHR.map { Fmt.int($0) } ?? "–", unit: "BPM", label: "평균 심박수"),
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
                Text("다음 레벨까지 \(Fmt.km(remain, digits: 1)) km")
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(Fmt.km(lifetimeKm, digits: 1))
                    .font(.system(size: 34, weight: .heavy))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("km 누적")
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
            if !HealthKitManager.shared.authRequested {
                Button {
                    Task {
                        await HealthKitManager.shared.requestAuthorization()
                        HealthKitManager.shared.startObserving()
                        await HealthKitManager.shared.importNewWorkouts()
                    }
                } label: {
                    Text("건강 앱 연동")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .cardStyle()
    }
}
