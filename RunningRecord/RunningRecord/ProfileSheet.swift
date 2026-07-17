import SwiftUI
import SwiftData

/// 설정은 프로필 시트 (미디엄 디텐트)
struct ProfileSheet: View {
    @Query private var shoes: [Shoe]
    @Query private var workouts: [RunWorkout]

    private var startYear: Int? {
        workouts.map(\.startDate).min().map { Calendar.current.component(.year, from: $0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Theme.accent.opacity(0.15))
                        .overlay(Circle().strokeBorder(Theme.accent.opacity(0.3), lineWidth: 1))
                    Image(systemName: "person.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 56, height: 56)

                VStack(alignment: .leading, spacing: 2) {
                    Text("러너")
                        .font(.system(size: 19, weight: .bold))
                    Text(startYear.map { "\($0)년부터 달리는 중" } ?? "달릴 준비 완료")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 28)
            .padding(.bottom, 12)

            List {
                LabeledContent("건강 앱 연동") {
                    Text(HealthKitManager.shared.authRequested ? "연결됨" : "미연결")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(HealthKitManager.shared.authRequested ? .green : .secondary)
                }
                LabeledContent("단위", value: "킬로미터")
                LabeledContent("기본 신발", value: shoes.first(where: { $0.isDefault })?.shortName ?? "없음")
                LabeledContent("버전", value: "1.0")
            }
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
        }
        .presentationDragIndicator(.visible)
    }
}
