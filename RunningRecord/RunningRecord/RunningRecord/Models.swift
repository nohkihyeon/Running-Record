import Foundation
import SwiftData

/// 저장용 GPS 포인트 (다운샘플된 경로)
struct RoutePoint: Codable {
    var lat: Double
    var lon: Double
    /// 운동 시작 기준 경과 초
    var t: Double
    /// 고도 (m)
    var alt: Double
}

// MARK: - 신발

@Model
final class Shoe {
    var id: UUID = UUID()
    var name: String = ""
    /// 칩에 표시되는 짧은 이름
    var shortName: String = ""
    var goalKm: Double = 500
    var isDefault: Bool = false
    var isRetired: Bool = false
    var createdAt: Date = Date()
    var retiredAt: Date?
    @Attribute(.externalStorage) var photoData: Data?
    var workouts: [RunWorkout]? = []

    init(name: String, shortName: String? = nil, goalKm: Double = 500, isDefault: Bool = false) {
        self.id = UUID()
        self.name = name
        let short = shortName?.trimmingCharacters(in: .whitespaces) ?? ""
        self.shortName = short.isEmpty ? name : short
        self.goalKm = goalKm
        self.isDefault = isDefault
        self.createdAt = Date()
    }

    var totalKm: Double { (workouts ?? []).reduce(0) { $0 + $1.distanceKm } }
    var runCount: Int { (workouts ?? []).count }

    var averagePaceSecPerKm: Double? {
        let km = totalKm
        guard km > 0 else { return nil }
        let t = (workouts ?? []).reduce(0.0) { $0 + $1.duration }
        return t / km
    }

    /// 누적/목표 진행률 (0...1)
    var progress: Double { goalKm > 0 ? min(totalKm / goalKm, 1) : 0 }

    var activePeriodString: String {
        let df = DateFormatter()
        df.dateFormat = "yyyy. M. d."
        let start = (workouts ?? []).map(\.startDate).min() ?? createdAt
        let startStr = df.string(from: start)
        if isRetired {
            let end = retiredAt ?? Date()
            let endStr = df.string(from: end)
            return "활동 기간: \(startStr) – \(endStr)"
        } else {
            return "\(startStr)부터"
        }
    }

    var averagePaceString: String {
        guard let pace = averagePaceSecPerKm, pace.isFinite, pace > 0 else { return "-:--" }
        let m = Int(pace) / 60
        let sec = Int(pace) % 60
        return String(format: "%d:%02d", m, sec)
    }

    var totalDurationString: String {
        let total = (workouts ?? []).reduce(0.0) { $0 + $1.duration }
        let totalSec = Int(total.rounded())
        let h = totalSec / 3600
        let m = (totalSec % 3600) / 60
        let s = totalSec % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        } else {
            return String(format: "%d:%02d", m, s)
        }
    }
}

// MARK: - 러닝 기록

@Model
final class RunWorkout {
    /// HealthKit 원본 UUID — 중복 방지
    @Attribute(.unique) var hkUUID: UUID = UUID()
    var startDate: Date = Date()
    var endDate: Date = Date()
    var distanceKm: Double = 0
    var duration: TimeInterval = 0
    var avgHeartRate: Double?
    var calories: Double?
    var elevationGainM: Double?
    var avgPower: Double?
    var avgCadence: Double?
    /// JSON 인코딩된 [RoutePoint]
    @Attribute(.externalStorage) var routeData: Data?
    @Relationship(inverse: \Shoe.workouts) var shoe: Shoe?

    init(hkUUID: UUID, startDate: Date, endDate: Date, distanceKm: Double, duration: TimeInterval) {
        self.hkUUID = hkUUID
        self.startDate = startDate
        self.endDate = endDate
        self.distanceKm = distanceKm
        self.duration = duration
    }

    var paceSecPerKm: Double? { distanceKm > 0 ? duration / distanceKm : nil }
    var avgSpeedKmh: Double? { duration > 0 ? distanceKm / (duration / 3600) : nil }

    var routePoints: [RoutePoint] {
        guard let routeData else { return [] }
        return (try? JSONDecoder().decode([RoutePoint].self, from: routeData)) ?? []
    }
}
