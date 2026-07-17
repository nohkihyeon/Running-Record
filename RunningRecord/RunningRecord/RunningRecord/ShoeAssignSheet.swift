import SwiftUI
import SwiftData
import UIKit

/// 신발 할당 — 미디엄 시트, 원탭 할당 + 성공 햅틱
struct ShoeAssignSheet: View {
    let workout: RunWorkout
    @Query(sort: \Shoe.createdAt) private var shoes: [Shoe]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    private var activeShoes: [Shoe] { shoes.filter { !$0.isRetired } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("신발 선택")
                    .font(.system(size: 20, weight: .bold))
                Text(Fmt.dateWithWeekday(workout.startDate) + " 러닝에 할당")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 22)
            .padding(.top, 24)
            .padding(.bottom, 8)
 
            ScrollView {
                VStack(spacing: 8) {
                    // 신발 선택 안 함 옵션 (할당 해제)
                    Button {
                        unassign()
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color.primary.opacity(0.045))
                                Image(systemName: "xmark.circle")
                                    .font(.system(size: 20))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(width: 52, height: 52)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("신발 선택 안 함")
                                    .font(.system(size: 15, weight: .semibold))
                                Text("이 러닝에 할당된 신발을 해제합니다.")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            
                            Spacer()
                            
                            if workout.shoe == nil {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 22))
                                    .foregroundStyle(.black, Theme.accent)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            workout.shoe == nil ? Theme.accent.opacity(0.09) : Color.primary.opacity(0.045),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 4)

                    ForEach(activeShoes) { shoe in
                        Button {
                            assign(shoe)
                        } label: {
                            row(shoe)
                        }
                        .buttonStyle(.plain)
                    }
                    if activeShoes.isEmpty {
                        ContentUnavailableView(
                            "신발 없음",
                            systemImage: "shoe.2",
                            description: Text("신발장 탭에서 먼저 신발을 등록하세요.")
                        )
                        .padding(.top, 20)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 30)
            }
        }
        .presentationDragIndicator(.visible)
    }

    private func row(_ shoe: Shoe) -> some View {
        let picked = workout.shoe?.id == shoe.id
        return HStack(spacing: 12) {
            ShoePhotoView(photoData: shoe.photoData, size: 52, cornerRadius: 12)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(shoe.shortName)
                        .font(.system(size: 15, weight: .semibold))
                    if shoe.isDefault {
                        Text("기본")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.4), lineWidth: 1))
                    }
                }
                Text("누적 \(Fmt.km(shoe.totalKm, digits: 1)) km")
                    .font(.system(size: 12.5))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if picked {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.black, Theme.accent)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            picked ? Theme.accent.opacity(0.09) : Color.primary.opacity(0.045),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
    }

    private func assign(_ shoe: Shoe) {
        guard workout.shoe?.id != shoe.id else {
            dismiss()
            return
        }
        workout.shoe = shoe
        try? context.save()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }

    private func unassign() {
        guard workout.shoe != nil else {
            dismiss()
            return
        }
        workout.shoe = nil
        try? context.save()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}
