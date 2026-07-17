import Foundation
import HealthKit
import CoreLocation
import SwiftData
import Observation

/// 디자인 브리프 성능 원칙:
/// - 로딩 스피너·동기화 배너 금지 → 백그라운드 앵커 쿼리로 앱 열기 전 동기화 완료
/// - 로컬 SwiftData 캐시를 먼저 그리고 델타만 조용히 갱신
@MainActor
@Observable
final class HealthKitManager {
    static let shared = HealthKitManager()

    let store = HKHealthStore()
    var modelContainer: ModelContainer?

    /// 권한 요청을 한 번이라도 했는지 (온보딩 분기용)
    var authRequested: Bool = UserDefaults.standard.bool(forKey: "hk-auth-requested")
    private(set) var lastImportDate: Date?

    private var observerQuery: HKObserverQuery?
    private let anchorKey = "hk-workout-anchor"
    private let backfillKey = "hk-backfill-done-v1"

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private init() {}

    // MARK: - 권한

    func requestAuthorization() async {
        guard isAvailable else { return }
        let read: Set<HKObjectType> = [
            HKObjectType.workoutType(),
            HKQuantityType(.heartRate),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.basalEnergyBurned),
            HKQuantityType(.distanceWalkingRunning),
            HKQuantityType(.runningPower),
            HKQuantityType(.stepCount),
            HKSeriesType.workoutRoute(),
        ]
        do {
            try await store.requestAuthorization(toShare: [], read: read)
        } catch {
            // 권한 시트 실패는 조용히 무시 — 다음 기회에 다시
        }
        authRequested = true
        UserDefaults.standard.set(true, forKey: "hk-auth-requested")
    }

    // MARK: - 백그라운드 옵저버

    /// 새 러닝이 기록되면 백그라운드에서도 즉시 가져오도록 등록.
    /// (HealthKit capability의 Background Delivery 체크 필요)
    func startObserving() {
        guard isAvailable, observerQuery == nil else { return }
        let type = HKObjectType.workoutType()
        let query = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, completion, _ in
            Task { @MainActor in
                await self?.importNewWorkouts()
                completion()
            }
        }
        store.execute(query)
        observerQuery = query
        Task {
            try? await store.enableBackgroundDelivery(for: type, frequency: .immediate)
        }
    }

    // MARK: - 앵커 기반 델타 임포트

    func importNewWorkouts() async {
        guard isAvailable, let container = modelContainer else { return }
        let context = container.mainContext

        // 1. 기존 로컬 운동 기록 중 파워/케이던스가 누락된 것들 백필 처리 (1회만)
        //    — 원천적으로 데이터가 없는 운동(트레드밀 등)은 영원히 nil이므로,
        //      매 임포트마다 전체 HK 재조회하지 않도록 완료 플래그로 가드
        if !UserDefaults.standard.bool(forKey: backfillKey) {
            let localFetch = FetchDescriptor<RunWorkout>()
            if let localWorkouts = try? context.fetch(localFetch) {
                let needsBackfill = localWorkouts.contains { $0.avgPower == nil || $0.avgCadence == nil }
                if needsBackfill {
                    await backfillExistingWorkouts(localWorkouts: localWorkouts, context: context)
                }
                UserDefaults.standard.set(true, forKey: backfillKey)
            }
        }

        let isInitialImport = loadAnchor() == nil

        let descriptor = HKAnchoredObjectQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForWorkouts(with: .running))],
            anchor: loadAnchor()
        )
        do {
            let result = try await descriptor.result(for: store)

            for workout in result.addedSamples {
                await insert(workout: workout, into: context, isInitialImport: isInitialImport)
            }

            // 건강 앱에서 삭제된 기록 반영
            let deletedIDs = result.deletedObjects.map(\.uuid)
            if !deletedIDs.isEmpty {
                let fetch = FetchDescriptor<RunWorkout>(
                    predicate: #Predicate { deletedIDs.contains($0.hkUUID) }
                )
                if let gone = try? context.fetch(fetch) {
                    gone.forEach { context.delete($0) }
                }
            }

            saveAnchor(result.newAnchor)
            try? context.save()
            lastImportDate = Date()
        } catch {
            // 네트워크/권한 문제 등 — 조용히 실패, 다음 트리거에서 재시도
        }
    }

    private func backfillExistingWorkouts(localWorkouts: [RunWorkout], context: ModelContext) async {
        let descriptor = HKAnchoredObjectQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForWorkouts(with: .running))],
            anchor: nil
        )
        guard let result = try? await descriptor.result(for: store) else { return }

        for workout in result.addedSamples {
            if let matched = localWorkouts.first(where: { $0.hkUUID == workout.uuid }) {
                if matched.avgPower == nil {
                    matched.avgPower = workout.statistics(for: HKQuantityType(.runningPower))?
                        .averageQuantity()?.doubleValue(for: .watt())
                }
                if matched.avgCadence == nil {
                    if let steps = workout.statistics(for: HKQuantityType(.stepCount))?
                        .sumQuantity()?.doubleValue(for: .count()), workout.duration > 0 {
                        matched.avgCadence = steps / (workout.duration / 60.0)
                    }
                }
            }
        }
        try? context.save()
    }

    private func insert(workout: HKWorkout, into context: ModelContext, isInitialImport: Bool) async {
        let uuid = workout.uuid
        let existing = FetchDescriptor<RunWorkout>(predicate: #Predicate { $0.hkUUID == uuid })
        if let found = try? context.fetch(existing), !found.isEmpty { return }

        let meters = workout.statistics(for: HKQuantityType(.distanceWalkingRunning))?
            .sumQuantity()?.doubleValue(for: .meter()) ?? 0
        guard meters > 0 else { return }

        let run = RunWorkout(
            hkUUID: uuid,
            startDate: workout.startDate,
            endDate: workout.endDate,
            distanceKm: meters / 1000,
            duration: workout.duration
        )
        run.avgHeartRate = workout.statistics(for: HKQuantityType(.heartRate))?
            .averageQuantity()?.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
        run.calories = workout.statistics(for: HKQuantityType(.activeEnergyBurned))?
            .sumQuantity()?.doubleValue(for: .kilocalorie())
        run.avgPower = workout.statistics(for: HKQuantityType(.runningPower))?
            .averageQuantity()?.doubleValue(for: .watt())
        if let steps = workout.statistics(for: HKQuantityType(.stepCount))?
            .sumQuantity()?.doubleValue(for: .count()), workout.duration > 0 {
            run.avgCadence = steps / (workout.duration / 60.0)
        }
        if let elev = workout.metadata?[HKMetadataKeyElevationAscended] as? HKQuantity {
            run.elevationGainM = elev.doubleValue(for: .meter())
        }
        if let points = try? await fetchRoute(for: workout), !points.isEmpty {
            run.routeData = try? JSONEncoder().encode(points)
        }

        // 기본 신발 자동 할당 (초기 동기화 시에는 할당하지 않음)
        if !isInitialImport {
            let defaultFetch = FetchDescriptor<Shoe>(
                predicate: #Predicate { $0.isDefault && !$0.isRetired }
            )
            run.shoe = (try? context.fetch(defaultFetch))?.first
        }

        context.insert(run)
    }

    // MARK: - 경로

    private func fetchRoute(for workout: HKWorkout) async throws -> [RoutePoint] {
        let pred = HKSamplePredicate.sample(
            type: HKSeriesType.workoutRoute(),
            predicate: HKQuery.predicateForObjects(from: workout)
        )
        let desc = HKSampleQueryDescriptor(predicates: [pred], sortDescriptors: [])
        guard let route = try await desc.result(for: store).first as? HKWorkoutRoute else { return [] }

        var locations: [CLLocation] = []
        let routeDesc = HKWorkoutRouteQueryDescriptor(route)
        for try await location in routeDesc.results(for: store) {
            locations.append(location)
        }
        guard locations.count > 1 else { return [] }

        // 300포인트 정도로 다운샘플해 저장 (스냅샷/구간 계산에 충분)
        let start = workout.startDate
        let step = max(1, locations.count / 300)
        var points: [RoutePoint] = []
        for (i, loc) in locations.enumerated() where i % step == 0 {
            points.append(RoutePoint(
                lat: loc.coordinate.latitude,
                lon: loc.coordinate.longitude,
                t: loc.timestamp.timeIntervalSince(start),
                alt: loc.altitude
            ))
        }
        return points
    }

    // MARK: - 상세 화면용 심박 시계열

    func heartRateSeries(from start: Date, to end: Date) async -> [(t: Double, bpm: Double)] {
        guard isAvailable else { return [] }
        let type = HKQuantityType(.heartRate)
        let pred = HKSamplePredicate.quantitySample(
            type: type,
            predicate: HKQuery.predicateForSamples(withStart: start, end: end)
        )
        let desc = HKSampleQueryDescriptor(predicates: [pred], sortDescriptors: [SortDescriptor(\.startDate)])
        guard let samples = try? await desc.result(for: store) else { return [] }
        let unit = HKUnit.count().unitDivided(by: .minute())
        return samples.map { ($0.startDate.timeIntervalSince(start), $0.quantity.doubleValue(for: unit)) }
    }

    func quantitySeries(for typeIdentifier: HKQuantityTypeIdentifier, from start: Date, to end: Date, unit: HKUnit) async -> [(t: Double, val: Double)] {
        guard isAvailable else { return [] }
        guard let type = HKQuantityType.quantityType(forIdentifier: typeIdentifier) else { return [] }
        let pred = HKSamplePredicate.quantitySample(
            type: type,
            predicate: HKQuery.predicateForSamples(withStart: start, end: end)
        )
        let desc = HKSampleQueryDescriptor(predicates: [pred], sortDescriptors: [SortDescriptor(\.startDate)])
        guard let samples = try? await desc.result(for: store) else { return [] }
        return samples.map { ($0.startDate.timeIntervalSince(start), $0.quantity.doubleValue(for: unit)) }
    }

    // MARK: - 앵커 영속화

    private func loadAnchor() -> HKQueryAnchor? {
        guard let data = UserDefaults.standard.data(forKey: anchorKey) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: data)
    }

    private func saveAnchor(_ anchor: HKQueryAnchor) {
        guard let data = try? NSKeyedArchiver.archivedData(withRootObject: anchor, requiringSecureCoding: true) else { return }
        UserDefaults.standard.set(data, forKey: anchorKey)
    }

    // MARK: - 일별 활동 칼로리 및 기초대사량 쿼리

    struct DailyEnergyData: Identifiable {
        let id = UUID()
        let date: Date
        let active: Double
        let basal: Double
    }

    func dailyEnergyBurned(on date: Date, typeIdentifier: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double {
        guard isAvailable else { return 0 }
        guard let type = HKQuantityType.quantityType(forIdentifier: typeIdentifier) else { return 0 }

        let cal = Calendar.current
        let start = cal.startOfDay(for: date)
        let end = cal.date(byAdding: .day, value: 1, to: start)!
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)

        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate, options: .cumulativeSum) { _, stats, _ in
                let val = stats?.sumQuantity()?.doubleValue(for: unit) ?? 0
                continuation.resume(returning: val)
            }
            store.execute(query)
        }
    }

    func fetchDailyEnergyHistory(daysCount: Int) async -> [DailyEnergyData] {
        guard isAvailable else { return [] }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())

        return await withTaskGroup(of: DailyEnergyData.self) { group in
            for i in 0..<daysCount {
                let targetDate = cal.date(byAdding: .day, value: -i, to: today)!
                group.addTask {
                    let active = await self.dailyEnergyBurned(on: targetDate, typeIdentifier: .activeEnergyBurned, unit: .kilocalorie())
                    let basal = await self.dailyEnergyBurned(on: targetDate, typeIdentifier: .basalEnergyBurned, unit: .kilocalorie())
                    return DailyEnergyData(date: targetDate, active: active, basal: basal)
                }
            }

            var list: [DailyEnergyData] = []
            for await item in group {
                list.append(item)
            }
            return list.sorted(by: { $0.date < $1.date })
        }
    }
}
