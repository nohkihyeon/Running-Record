import SwiftUI
import MapKit
import HealthKit

// MARK: - 구간 데이터

struct SplitData: Identifiable {
    /// km/mile 인덱스 (1부터)
    let id: Int
    let paceSec: Double
    let elevDelta: Double
    var avgHR: Int?
    var avgPower: Int?
    var avgCadence: Int?
}

func makeSplits(
    points: [RoutePoint],
    hr: [(t: Double, bpm: Double)],
    power: [(t: Double, val: Double)],
    steps: [(t: Double, val: Double)]
) -> [SplitData] {
    guard points.count > 1 else { return [] }
    var result: [SplitData] = []
    var acc = 0.0
    var lastT = 0.0
    var lastAlt = points[0].alt
    var kmIndex = 1

    // 단위 선택에 따른 스플릿 임계 거리 계산 (마일이면 1609.34m, 킬로미터면 1000m)
    let threshold = Fmt.useMiles ? 1609.34 : 1000.0

    for i in 1..<points.count {
        acc += haversineMeters(points[i - 1], points[i])
        if acc >= Double(kmIndex) * threshold {
            let t = points[i].t
            let splitDur = t - lastT

            // 평균 심박수
            let hrSeg = hr.filter { $0.t > lastT && $0.t <= t }
            let avgHR = hrSeg.isEmpty ? nil : Int((hrSeg.map(\.bpm).reduce(0, +) / Double(hrSeg.count)).rounded())

            // 평균 파워 (W)
            let pwrSeg = power.filter { $0.t > lastT && $0.t <= t }
            let avgPwr = pwrSeg.isEmpty ? nil : Int((pwrSeg.map(\.val).reduce(0, +) / Double(pwrSeg.count)).rounded())

            // 평균 케이던스 (SPM)
            let stepsSeg = steps.filter { $0.t > lastT && $0.t <= t }
            let totalSteps = stepsSeg.reduce(0) { $0 + $1.val }
            let avgCad = splitDur > 0 ? Int((totalSteps / (splitDur / 60.0)).rounded()) : nil

            result.append(SplitData(
                id: kmIndex,
                paceSec: splitDur,
                elevDelta: points[i].alt - lastAlt,
                avgHR: avgHR,
                avgPower: avgPwr,
                avgCadence: avgCad
            ))
            lastT = t
            lastAlt = points[i].alt
            kmIndex += 1
        }
    }
    return result
}

func haversineMeters(_ a: RoutePoint, _ b: RoutePoint) -> Double {
    let r = 6371000.0
    let dLat = (b.lat - a.lat) * .pi / 180
    let dLon = (b.lon - a.lon) * .pi / 180
    let la = a.lat * .pi / 180
    let lb = b.lat * .pi / 180
    let h = sin(dLat / 2) * sin(dLat / 2) + cos(la) * cos(lb) * sin(dLon / 2) * sin(dLon / 2)
    return 2 * r * asin(min(1, sqrt(h)))
}

/// 시계열을 count개 버킷으로 평균 (빈 버킷은 직전 값 유지)
func bucketize(_ series: [(t: Double, v: Double)], count: Int, duration: Double) -> [Double] {
    guard !series.isEmpty, duration > 0 else { return [] }
    var sums = [Double](repeating: 0, count: count)
    var ns = [Int](repeating: 0, count: count)
    for s in series {
        let i = min(count - 1, max(0, Int(s.t / duration * Double(count))))
        sums[i] += s.v
        ns[i] += 1
    }
    var out: [Double] = []
    var last = series[0].v
    for i in 0..<count {
        if ns[i] > 0 { last = sums[i] / Double(ns[i]) }
        out.append(last)
    }
    return out
}

/// 값 배열 → 0.2...1 정규화 (차트 높이용)
func normalize(_ values: [Double]) -> [Double] {
    guard let lo = values.min(), let hi = values.max(), hi > lo else {
        return values.map { _ in 0.6 }
    }
    return values.map { 0.2 + 0.8 * ($0 - lo) / (hi - lo) }
}

// MARK: - 운동 상세

struct WorkoutDetailView: View {
    let workout: RunWorkout
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var assignSheet = false
    @State private var showFullMap = false
    /// 단위(km/mi) 변경 시 뷰 갱신용 구독
    @AppStorage("useMiles") private var useMiles = false
    @State private var hrSeries: [(t: Double, bpm: Double)] = []
    @State private var powerSeries: [(t: Double, val: Double)] = []
    @State private var stepSeries: [(t: Double, val: Double)] = []
    @State private var selectedSplit: Int?

    private var points: [RoutePoint] { workout.routePoints }
    private var splits: [SplitData] {
        makeSplits(points: points, hr: hrSeries, power: powerSeries, steps: stepSeries)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    MetricGrid(metrics: metrics)
                        .padding(.top, 24)

                    if points.count > 1 {
                        routeMap
                        splitsSection
                    }
                    if !hrSeries.isEmpty {
                        heartRateSection
                    }
                    if points.count > 1 {
                        elevationSection
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
            }
            .background(Color(.systemBackground))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        shareWorkout()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
            .sheet(isPresented: $assignSheet) {
                ShoeAssignSheet(workout: workout)
                    .presentationDetents([.medium])
            }
            .fullScreenCover(isPresented: $showFullMap) {
                FullRouteMapView(workout: workout)
            }
            .task {
                async let hr = HealthKitManager.shared.heartRateSeries(from: workout.startDate, to: workout.endDate)
                async let pwr = HealthKitManager.shared.quantitySeries(for: .runningPower, from: workout.startDate, to: workout.endDate, unit: .watt())
                async let steps = HealthKitManager.shared.quantitySeries(for: .stepCount, from: workout.startDate, to: workout.endDate, unit: .count())

                let (hrRes, pwrRes, stepsRes) = await (hr, pwr, steps)
                hrSeries = hrRes
                powerSeries = pwrRes
                stepSeries = stepsRes
            }
        }
    }

    // MARK: 공유 (지도 + 지표 이미지 렌더)

    private func shareWorkout() {
        Task {
            let mapImage = await MapSnapshotService.shared.thumbnail(
                for: workout,
                size: CGSize(width: 760, height: 460),
                dark: scheme == .dark
            )
            let card = WorkoutShareCard(workout: workout, mapImage: mapImage)
            guard let image = renderShareImage(card, width: 380, scheme: scheme) else { return }
            presentShareSheet(items: [image])
        }
    }

    // MARK: 헤더

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Fmt.dateTimeWithWeekday(workout.startDate))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)

            Text("실외 달리기")
                .font(.system(size: 17, weight: .semibold))

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Fmt.km(workout.distanceKm))
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(Fmt.distanceUnit())
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 14)

            Button {
                assignSheet = true
            } label: {
                ShoeChip(shoe: workout.shoe)
            }
            .buttonStyle(.plain)
            .padding(.bottom, 12)
        }
    }

    private var metrics: [Metric] {
        [
            Metric(value: Fmt.pace(workout.paceSecPerKm), unit: "/" + Fmt.distanceUnit(), label: "평균 페이스"),
            Metric(value: Fmt.duration(workout.duration), unit: "", label: "시간"),
            Metric(value: workout.avgHeartRate.map { Fmt.int($0) } ?? "–", unit: "BPM", label: "평균 심박수"),
            Metric(value: workout.avgSpeedKmh.map { Fmt.km($0, digits: 1) } ?? "–", unit: Fmt.useMiles ? "MPH" : "KM/H", label: "평균 속도"),
            Metric(value: workout.avgPower.map { Fmt.int($0) } ?? "–", unit: "W", label: "평균 파워"),
            Metric(value: workout.avgCadence.map { Fmt.int($0) } ?? "–", unit: "SPM", label: "평균 케이던스"),
            Metric(value: workout.calories.map { Fmt.int($0) } ?? "–", unit: "KCAL", label: "칼로리"),
            Metric(value: workout.elevationGainM.map { Fmt.int($0) } ?? "–", unit: "M", label: "상승 고도"),
        ]
    }

    // MARK: 지도 (상세는 라이브 지도 허용, 인터랙션은 끔 — 탭하면 풀스크린)

    private var routeMap: some View {
        let coords = points.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
        return Map(initialPosition: .automatic, interactionModes: []) {
            MapPolyline(coordinates: coords)
                .stroke(Theme.accent, lineWidth: 4)
        }
        .frame(height: 260)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Theme.cardStroke, lineWidth: 0.5)
        )
        .overlay(alignment: .topTrailing) {
            // 풀스크린 확대 가능 어포던스
            Image(systemName: "arrow.down.left.and.arrow.up.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.primary)
                .padding(9)
                .background(.thinMaterial, in: Circle())
                .padding(10)
        }
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onTapGesture { showFullMap = true }
        .padding(.top, 14)
    }

    // MARK: 구간

    @ViewBuilder
    private var splitsSection: some View {
        let data = splits
        if !data.isEmpty {
            let maxSec = data.map(\.paceSec).max() ?? 1
            let minSec = data.map(\.paceSec).min() ?? 1
            let selection = selectedSplit ?? (data.map(\.paceSec).firstIndex(of: minSec).map { data[$0].id } ?? data[0].id)

            sectionTitle("구간")

            HStack {
                Text(Fmt.distanceUnit()).frame(width: 26, alignment: .leading)
                Text("페이스").frame(maxWidth: .infinity, alignment: .leading)
                Text("심박").frame(width: 38, alignment: .trailing)
                Text("파워").frame(width: 38, alignment: .trailing)
                Text("케이던스").frame(width: 50, alignment: .trailing)
                Text("고도").frame(width: 38, alignment: .trailing)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 4)
            .padding(.vertical, 10)

            VStack(spacing: 8) {
                ForEach(data) { split in
                    let frac = maxSec > minSec
                        ? 0.42 + 0.5 * (maxSec - split.paceSec) / (maxSec - minSec)
                        : 0.7
                    let active = split.id == selection

                    HStack(spacing: 0) {
                        Text("\(split.id)")
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .frame(width: 26, alignment: .leading)

                        GeometryReader { geo in
                            Button {
                                withAnimation(.spring(duration: 0.2)) { selectedSplit = split.id }
                            } label: {
                                HStack(spacing: 2) {
                                    Text(Fmt.paceColon(split.paceSec))
                                        .font(.system(size: 13, weight: .bold))
                                        .monospacedDigit()
                                    Text("/" + Fmt.distanceUnit())
                                        .font(.system(size: 9))
                                        .opacity(0.7)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .frame(width: geo.size.width * frac, alignment: .leading)
                                .background(
                                    active ? Theme.accent : Theme.accent.opacity(0.16),
                                    in: Capsule()
                                )
                                .foregroundStyle(active ? .black : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                        .frame(height: 28)

                        Text(split.avgHR.map { "\($0)" } ?? "–")
                            .frame(width: 38, alignment: .trailing)
                        Text(split.avgPower.map { "\($0)" } ?? "–")
                            .frame(width: 38, alignment: .trailing)
                        Text(split.avgCadence.map { "\($0)" } ?? "–")
                            .frame(width: 50, alignment: .trailing)
                        Text(String(format: "%+.0f", split.elevDelta))
                            .frame(width: 38, alignment: .trailing)
                    }
                    .font(.system(size: 12.5))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 4)
                }
            }
        }
    }

    // MARK: 심박수

    private var heartRateSection: some View {
        let duration = workout.endDate.timeIntervalSince(workout.startDate)
        let buckets = bucketize(hrSeries.map { (t: $0.t, v: $0.bpm) }, count: 64, duration: duration)
        let lo = hrSeries.map(\.bpm).min() ?? 0
        let hi = hrSeries.map(\.bpm).max() ?? 0

        return VStack(alignment: .leading, spacing: 0) {
            sectionTitle("심박수")
            HStack {
                Text("평균 \(workout.avgHeartRate.map { Fmt.int($0) } ?? "–") BPM")
                Spacer()
                Text("\(Fmt.int(lo))–\(Fmt.int(hi)) BPM")
            }
            .font(.system(size: 13))
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
            .padding(.top, 4)
            .padding(.bottom, 12)

            BarsStrip(values: normalize(buckets), color: Color(red: 1, green: 105/255, blue: 97/255).opacity(0.85), height: 90)
                .padding(.horizontal, 4)

            HStack {
                Text("0:00")
                Spacer()
                Text(Fmt.duration(workout.duration))
            }
            .font(.system(size: 11))
            .monospacedDigit()
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 4)
            .padding(.top, 8)
        }
    }

    // MARK: 고도

    private var elevationSection: some View {
        let duration = max(points.last?.t ?? 1, 1)
        let series = points.map { (t: $0.t, v: $0.alt) }
        let buckets = bucketize(series, count: 64, duration: duration)
        let lo = points.map(\.alt).min() ?? 0
        let hi = points.map(\.alt).max() ?? 0
        let avg = points.map(\.alt).reduce(0, +) / Double(max(points.count, 1))

        return VStack(alignment: .leading, spacing: 0) {
            sectionTitle("고도")
            HStack {
                Text("평균 \(Fmt.num(avg, digits: 1)) M")
                Spacer()
                Text("\(Fmt.num(lo, digits: 1))–\(Fmt.num(hi, digits: 1)) M")
            }
            .font(.system(size: 13))
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
            .padding(.top, 4)
            .padding(.bottom, 12)

            BarsStrip(values: normalize(buckets), color: .primary.opacity(0.3), height: 70)
                .padding(.horizontal, 4)
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 20, weight: .bold))
            .padding(.horizontal, 4)
            .padding(.top, 32)
    }
}
