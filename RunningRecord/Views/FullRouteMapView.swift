import SwiftUI
import MapKit

// MARK: - 스크럽 정보

fileprivate struct ScrubInfo {
    let coord: CLLocationCoordinate2D
    let label: String
    let time: Double
}

// MARK: - 경로 모델 (한 번만 계산해 캐시)

fileprivate struct RouteModel {
    struct Seg: Identifiable {
        let id: Int
        let coords: [CLLocationCoordinate2D]
        let color: Color
    }
    struct KmMark: Identifiable {
        let id: Int
        let label: String
        let coord: CLLocationCoordinate2D
    }

    let coords: [CLLocationCoordinate2D]
    let cum: [Double]        // 누적 거리 (m)
    let times: [Double]      // 경과 초
    let totalM: Double
    let duration: Double
    let unitMeters: Double
    let segments: [Seg]
    let kmMarks: [KmMark]
    let paceNorm: [Double]   // 0...1 (1 = 가장 느림, 차트 위쪽)
    let altNorm: [Double]
    let axisTicks: [Int]
    let fastest: (frac: Double, sec: Double)?
    let slowest: (frac: Double, sec: Double)?

    init?(points: [RoutePoint]) {
        guard points.count > 1 else { return nil }

        var cumDist: [Double] = [0]
        cumDist.reserveCapacity(points.count)
        for i in 1..<points.count {
            cumDist.append(cumDist[i - 1] + haversineMeters(points[i - 1], points[i]))
        }
        let total = cumDist.last ?? 0
        guard total > 50 else { return nil }

        self.cum = cumDist
        self.totalM = total
        self.coords = points.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
        self.times = points.map(\.t)
        self.duration = max(points.last?.t ?? 1, 1)
        let unit = Fmt.useMiles ? 1609.34 : 1000.0
        self.unitMeters = unit

        // 1. 단위 거리 마커 (선형 보간)
        var marks: [KmMark] = []
        let unitLabel = Fmt.useMiles ? "mi" : "km"
        var k = 1
        for i in 1..<points.count {
            while cumDist[i] >= Double(k) * unit {
                let d0 = cumDist[i - 1], d1 = cumDist[i]
                let f = d1 > d0 ? (Double(k) * unit - d0) / (d1 - d0) : 0
                let lat = points[i - 1].lat + (points[i].lat - points[i - 1].lat) * f
                let lon = points[i - 1].lon + (points[i].lon - points[i - 1].lon) * f
                marks.append(KmMark(
                    id: k,
                    label: "\(k) \(unitLabel)",
                    coord: CLLocationCoordinate2D(latitude: lat, longitude: lon)
                ))
                k += 1
            }
        }
        self.kmMarks = marks

        // 2. 페이스 색상 세그먼트 (빠름: 초록 → 느림: 빨강)
        let chunk = max(2, points.count / 48)
        var segRanges: [(range: ClosedRange<Int>, pace: Double)] = []
        var validPaces: [Double] = []
        var i = 0
        while i < points.count - 1 {
            let end = min(i + chunk, points.count - 1)
            let dd = cumDist[end] - cumDist[i]
            let dt = points[end].t - points[i].t
            let pace = dd > 1 ? dt / (dd / 1000) : Double.infinity
            segRanges.append((i...end, pace))
            if pace.isFinite { validPaces.append(pace) }
            i = end
        }
        let sortedPaces = validPaces.sorted()
        let loP = sortedPaces.isEmpty ? 0 : sortedPaces[Int(Double(sortedPaces.count - 1) * 0.15)]
        let hiP = sortedPaces.isEmpty ? 1 : sortedPaces[Int(Double(sortedPaces.count - 1) * 0.85)]
        var segs: [Seg] = []
        let allCoords = self.coords
        for (idx, sr) in segRanges.enumerated() {
            let ratio: Double
            if hiP > loP, sr.pace.isFinite {
                ratio = min(max((sr.pace - loP) / (hiP - loP), 0), 1)
            } else {
                ratio = 0.5
            }
            let color = Color(hue: 0.33 * (1 - ratio), saturation: 0.8, brightness: 0.8)
            segs.append(Seg(id: idx, coords: Array(allCoords[sr.range]), color: color))
        }
        self.segments = segs

        // 3. 차트 버킷 (거리 도메인, 72칸)
        let n = 72
        var pSum = [Double](repeating: 0, count: n)
        var pCnt = [Int](repeating: 0, count: n)
        var aSum = [Double](repeating: 0, count: n)
        var aCnt = [Int](repeating: 0, count: n)
        for j in 1..<points.count {
            let dd = cumDist[j] - cumDist[j - 1]
            let dt = points[j].t - points[j - 1].t
            let mid = (cumDist[j] + cumDist[j - 1]) / 2
            let idx = min(n - 1, max(0, Int(mid / total * Double(n))))
            if dd > 0.5, dt > 0 {
                pSum[idx] += dt / (dd / 1000)
                pCnt[idx] += 1
            }
            aSum[idx] += points[j].alt
            aCnt[idx] += 1
        }
        func filled(_ sums: [Double], _ counts: [Int]) -> [Double] {
            var out: [Double] = []
            var last = Double.nan
            for idx in 0..<n {
                if counts[idx] > 0 { last = sums[idx] / Double(counts[idx]) }
                out.append(last)
            }
            if let firstValid = out.first(where: { !$0.isNaN }) {
                return out.map { $0.isNaN ? firstValid : $0 }
            }
            return out.map { _ in 0 }
        }
        let paceVals = filled(pSum, pCnt)
        let altVals = filled(aSum, aCnt)

        // 페이스 정규화 (5~95 퍼센타일 클램프, 느릴수록 1)
        let ps = paceVals.sorted()
        let lo5 = ps[Int(Double(ps.count - 1) * 0.05)]
        let hi95 = ps[Int(Double(ps.count - 1) * 0.95)]
        if hi95 > lo5 {
            self.paceNorm = paceVals.map { 0.06 + 0.88 * min(max(($0 - lo5) / (hi95 - lo5), 0), 1) }
        } else {
            self.paceNorm = paceVals.map { _ in 0.5 }
        }

        // 고도 정규화
        let aLo = altVals.min() ?? 0
        let aHi = altVals.max() ?? 0
        if aHi > aLo {
            self.altNorm = altVals.map { 0.06 + 0.88 * ($0 - aLo) / (aHi - aLo) }
        } else {
            self.altNorm = altVals.map { _ in 0.5 }
        }

        // 최고/최저 페이스 위치
        if let minP = paceVals.min(), let maxP = paceVals.max(),
           let minIdx = paceVals.firstIndex(of: minP), let maxIdx = paceVals.firstIndex(of: maxP) {
            self.fastest = (frac: (Double(minIdx) + 0.5) / Double(n), sec: minP)
            self.slowest = (frac: (Double(maxIdx) + 0.5) / Double(n), sec: maxP)
        } else {
            self.fastest = nil
            self.slowest = nil
        }

        // 4. X축 거리 눈금
        let totalUnits = Int(total / unit)
        let step = totalUnits >= 4 ? 2 : 1
        self.axisTicks = totalUnits >= 1 ? Array(stride(from: step, through: totalUnits, by: step)) : []
    }

    func fracOfUnit(_ k: Int) -> CGFloat {
        CGFloat(Double(k) * unitMeters / totalM)
    }

    /// 거리 비율(0...1) 위치의 좌표·거리 라벨·경과 시간
    func info(atDistanceFraction frac: Double) -> ScrubInfo? {
        let target = min(max(frac, 0), 1) * totalM
        var i = 1
        while i < cum.count - 1 && cum[i] < target { i += 1 }
        let d0 = cum[i - 1], d1 = cum[i]
        let f = d1 > d0 ? (target - d0) / (d1 - d0) : 0
        let lat = coords[i - 1].latitude + (coords[i].latitude - coords[i - 1].latitude) * f
        let lon = coords[i - 1].longitude + (coords[i].longitude - coords[i - 1].longitude) * f
        let t = times[i - 1] + (times[i] - times[i - 1]) * f
        let label = Fmt.km(target / 1000, digits: 2) + (Fmt.useMiles ? "mi" : "km")
        return ScrubInfo(coord: CLLocationCoordinate2D(latitude: lat, longitude: lon), label: label, time: t)
    }
}

// MARK: - 풀스크린 인터랙티브 경로 지도

/// 운동 상세의 지도를 탭하면 열리는 전체 화면 지도.
/// 단위 거리 마커 + 페이스 색상 경로 + 하단 차트 드래그 스크럽(지도 말풍선 연동).
struct FullRouteMapView: View {
    let workout: RunWorkout
    @Environment(\.dismiss) private var dismiss

    @State private var model: RouteModel?
    @State private var scrubFrac: Double?   // 거리 기준 0...1, nil이면 스크럽 없음

    private var scrub: ScrubInfo? {
        guard let model, let frac = scrubFrac else { return nil }
        return model.info(atDistanceFraction: frac)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                mapView
                bottomPanel
            }

            // 닫기 버튼
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Color.black.opacity(0.85), in: Circle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 20)
            .padding(.top, 6)
        }
        .background(Color(.systemBackground))
        .onAppear {
            if model == nil {
                model = RouteModel(points: workout.routePoints)
            }
        }
    }

    // MARK: 지도

    private var mapView: some View {
        Map(initialPosition: .automatic, interactionModes: [.pan, .zoom]) {
            if let model {
                ForEach(model.segments) { seg in
                    MapPolyline(coordinates: seg.coords)
                        .stroke(seg.color, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                }

                ForEach(model.kmMarks) { mark in
                    Annotation("", coordinate: mark.coord) {
                        Text(mark.label)
                            .font(.system(size: 12, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.black)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(.white, in: Capsule())
                            .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                    }
                }

                if let start = model.coords.first {
                    Annotation("", coordinate: start) {
                        Circle()
                            .fill(.green)
                            .frame(width: 13, height: 13)
                            .overlay(Circle().strokeBorder(.white, lineWidth: 2.5))
                    }
                }
                if let end = model.coords.last {
                    Annotation("", coordinate: end) {
                        Circle()
                            .fill(.red)
                            .frame(width: 15, height: 15)
                            .overlay(Circle().strokeBorder(.white, lineWidth: 2.5))
                    }
                }

                // 스크럽 말풍선
                if let scrub {
                    Annotation("", coordinate: scrub.coord, anchor: .bottom) {
                        VStack(spacing: -1) {
                            Text(scrub.label)
                                .font(.system(size: 15, weight: .heavy))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.black, in: Capsule())
                            Circle()
                                .fill(Color.black)
                                .frame(width: 9, height: 9)
                                .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                                .padding(.top, 4)
                        }
                        .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                    }
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .ignoresSafeArea(edges: .top)
    }

    // MARK: 하단 패널

    private var bottomPanel: some View {
        VStack(spacing: 14) {
            Capsule()
                .fill(Color(.tertiarySystemFill))
                .frame(width: 40, height: 5)
                .padding(.top, 10)

            statCards
            chart
                .frame(height: 150)
                .padding(.horizontal, 20)
                .padding(.bottom, 14)
        }
    }

    private var statCards: some View {
        HStack(spacing: 10) {
            statCard(value: Fmt.pace(workout.paceSecPerKm), label: "평균 페이스", accent: true)
            statCard(value: workout.elevationGainM.map { "\(Fmt.int($0)) m" } ?? "--", label: "고도", accent: false)
            statCard(value: workout.avgHeartRate.map { Fmt.int($0) } ?? "--", label: "BPM", accent: false)
        }
        .padding(.horizontal, 20)
    }

    private func statCard(value: String, label: String, accent: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.system(size: 21, weight: .heavy))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .opacity(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            accent ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color(.secondarySystemBackground)),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .foregroundStyle(accent ? Color.black : Color.primary)
    }

    // MARK: 페이스 차트 + 스크럽

    private var chart: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let topPad: CGFloat = 48
            let plotH = geo.size.height - topPad

            if let model {
                ZStack(alignment: .topLeading) {
                    // 거리 눈금
                    ForEach(model.axisTicks, id: \.self) { k in
                        Text("\(k)")
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.tertiary)
                            .position(x: min(max(model.fracOfUnit(k) * w, 10), w - 10), y: 8)
                    }

                    // 고도(회색) & 페이스(초록) 라인
                    linePath(values: model.altNorm, w: w, h: plotH)
                        .stroke(Color.secondary.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                        .offset(y: topPad)
                    linePath(values: model.paceNorm, w: w, h: plotH)
                        .stroke(Color.green, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .offset(y: topPad)

                    if let frac = scrubFrac, let scrub {
                        // 스크럽 세로선 + 경과 시간
                        Rectangle()
                            .fill(Color.primary)
                            .frame(width: 1, height: plotH)
                            .position(x: CGFloat(frac) * w, y: topPad + plotH / 2)
                        Text(Fmt.duration(scrub.time))
                            .font(.system(size: 15, weight: .bold))
                            .monospacedDigit()
                            .position(x: min(max(CGFloat(frac) * w, 30), w - 30), y: 30)
                    } else {
                        // 최고/최저 페이스 라벨
                        if let fastest = model.fastest {
                            VStack(spacing: 0) {
                                Text(Fmt.pace(fastest.sec))
                                Text("최대")
                            }
                            .font(.system(size: 12, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.green)
                            .position(x: min(max(CGFloat(fastest.frac) * w, 26), w - 26), y: topPad + 16)
                        }
                        if let slowest = model.slowest {
                            VStack(spacing: 0) {
                                Text(Fmt.pace(slowest.sec))
                                Text("최소")
                            }
                            .font(.system(size: 12, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.green)
                            .position(x: min(max(CGFloat(slowest.frac) * w, 26), w - 26), y: topPad + plotH - 16)
                        }
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            scrubFrac = Double(min(max(v.location.x / w, 0), 1))
                        }
                        .onEnded { _ in
                            scrubFrac = nil
                        }
                )
            }
        }
    }

    private func linePath(values: [Double], w: CGFloat, h: CGFloat) -> Path {
        Path { p in
            guard values.count > 1 else { return }
            for (i, v) in values.enumerated() {
                let x = CGFloat(i) / CGFloat(values.count - 1) * w
                let y = h * (1 - CGFloat(v))
                if i == 0 {
                    p.move(to: CGPoint(x: x, y: y))
                } else {
                    p.addLine(to: CGPoint(x: x, y: y))
                }
            }
        }
    }
}
