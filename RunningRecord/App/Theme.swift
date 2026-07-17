import SwiftUI

/// 디자인 브리프: 시그니처 액센트 1개(볼트 그린) + 시스템 그레이 스케일.
/// 다크모드 퍼스트 — 시맨틱 컬러 사용으로 라이트 모드 자동 대응.
enum Theme {
    /// 볼트 그린 #C8F542
    static let accent = Color(red: 200/255, green: 245/255, blue: 66/255)
    /// 카드 배경 (다크: #1C1C1E 계열, 라이트: 자동)
    static let card = Color(.secondarySystemBackground)
    static let cardStroke = Color.primary.opacity(0.06)
}

extension View {
    /// 대시보드 카드 공통 스타일 (radius 24 + 헤어라인 스트로크)
    func cardStyle() -> some View {
        self
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Theme.cardStroke, lineWidth: 0.5)
            )
    }
}

/// 신발 수명 게이지 시맨틱 컬러: 안전(액센트) → 경고(노랑) → 교체 요망(빨강)
func gaugeColor(for fraction: Double) -> Color {
    if fraction < 0.7 { return Theme.accent }
    if fraction < 0.9 { return .yellow }
    return .red
}

// MARK: - 포매터

enum Fmt {
    static var useMiles: Bool {
        UserDefaults.standard.bool(forKey: "useMiles")
    }

    static func distanceUnit() -> String {
        useMiles ? "MI" : "KM"
    }

    static func distanceLabel() -> String {
        useMiles ? "마일" : "킬로미터"
    }

    /// 초/km 또는 초/mile → "6'33\""
    static func pace(_ secPerKm: Double?) -> String {
        guard let s = secPerKm, s.isFinite, s > 0 else { return "-'--\"" }
        let val = useMiles ? s * 1.60934 : s
        let m = Int(val) / 60
        let sec = Int(val) % 60
        return "\(m)'\(String(format: "%02d", sec))\""
    }

    /// 초/km 또는 초/mile → "6:33" (구간 표기)
    static func paceColon(_ secPerKm: Double) -> String {
        let val = useMiles ? secPerKm * 1.60934 : secPerKm
        let m = Int(val) / 60
        let sec = Int(val) % 60
        return "\(m):\(String(format: "%02d", sec))"
    }

    /// 65:41 또는 3:20:06
    static func duration(_ t: TimeInterval) -> String {
        let total = Int(t.rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }

    /// 천 단위 구분 + 소수점 자리 지정 (자동 단위 변환 적용)
    static func km(_ v: Double, digits: Int = 2) -> String {
        let val = useMiles ? v / 1.60934 : v
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        return f.string(from: NSNumber(value: val)) ?? "0"
    }

    /// 순수 정수 포매터 — 단위 변환 없음 (심박수·파워·케이던스·칼로리·고도 등)
    static func int(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: v)) ?? "0"
    }

    /// 거리(km 저장값) 전용 정수 포매터 — 마일 모드 시 자동 변환
    static func intKm(_ v: Double) -> String {
        int(useMiles ? v / 1.60934 : v)
    }

    /// 순수 소수 포매터 — 단위 변환 없음 (고도 m 등)
    static func num(_ v: Double, digits: Int = 1) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        return f.string(from: NSNumber(value: v)) ?? "0"
    }

    static func dateWithWeekday(_ date: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy년 M월 d일 E요일"
        df.locale = Locale(identifier: "ko_KR")
        return df.string(from: date)
    }

    static func dateTimeWithWeekday(_ date: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy년 M월 d일 E요일 HH:mm"
        df.locale = Locale(identifier: "ko_KR")
        return df.string(from: date)
    }
}
