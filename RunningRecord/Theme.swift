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

/// 신발 수명 게이지 시맨틱 컬러: 초록 → 노랑 → 빨강
func gaugeColor(for fraction: Double) -> Color {
    if fraction < 0.7 { return .green }
    if fraction < 0.9 { return .yellow }
    return .red
}

// MARK: - 포매터

enum Fmt {
    /// 초/km → "6'33\""
    static func pace(_ secPerKm: Double?) -> String {
        guard let s = secPerKm, s.isFinite, s > 0 else { return "-'--\"" }
        let m = Int(s) / 60
        let sec = Int(s) % 60
        return "\(m)'\(String(format: "%02d", sec))\""
    }

    /// 초/km → "6:33" (구간 표기)
    static func paceColon(_ secPerKm: Double) -> String {
        let m = Int(secPerKm) / 60
        let sec = Int(secPerKm) % 60
        return "\(m):\(String(format: "%02d", sec))"
    }

    /// 65:41 또는 3:20:06
    static func duration(_ t: TimeInterval) -> String {
        let total = Int(t.rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }

    /// 천 단위 구분 + 소수점 자리 지정
    static func km(_ v: Double, digits: Int = 2) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        return f.string(from: NSNumber(value: v)) ?? "0"
    }

    static func int(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: v)) ?? "0"
    }
}
