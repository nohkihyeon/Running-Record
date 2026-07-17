import SwiftUI
import SwiftData

struct ShoeDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    
    let shoe: Shoe
    
    @State private var assignTarget: RunWorkout?
    @State private var detail: RunWorkout?
    
    // 이 신발의 운동 기록 필터링 (최신 날짜순)
    var shoeWorkouts: [RunWorkout] {
        (shoe.workouts ?? []).sorted(by: { $0.startDate > $1.startDate })
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // 상단 신발 상세 정보 (ShoeCard와 비슷한 상세 레이아웃을 패딩 없이 보여줌)
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .center, spacing: 14) {
                        ShoePhotoView(photoData: shoe.photoData, size: 76, cornerRadius: 16)
                        
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Text(shoe.name)
                                    .font(.system(size: 18, weight: .bold))
                                    .lineLimit(1)
                                if shoe.isDefault {
                                    badge("기본", color: Theme.accent)
                                }
                                if shoe.isRetired {
                                    badge("은퇴", color: .secondary)
                                }
                            }
                            
                            // 진행률
                            HStack(spacing: 6) {
                                Circle()
                                    .stroke(Color.secondary.opacity(0.2), lineWidth: 3)
                                    .overlay(
                                        Circle()
                                            .trim(from: 0.0, to: CGFloat(shoe.progress))
                                            .stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                            .rotationEffect(.degrees(-90))
                                    )
                                    .frame(width: 16, height: 16)
                                
                                HStack(alignment: .firstTextBaseline, spacing: 2) {
                                    Text("\(Fmt.km(shoe.totalKm, digits: shoe.totalKm.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 1))")
                                        .font(.system(size: 14, weight: .bold))
                                    Text("/ \(Fmt.int(shoe.goalKm)) \(Fmt.distanceUnit())")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.secondary)
                                }
                                .monospacedDigit()
                            }
                        }
                        Spacer()
                    }
                    
                    // 누적 지표 그리드
                    HStack(spacing: 0) {
                        metricItem(value: "\(shoe.runCount)", label: "달리기")
                        metricItem(value: shoe.averagePaceString, label: "평균 페이스")
                        metricItem(value: shoe.totalDurationString, label: "시간")
                    }
                    
                    Divider()
                    
                    Text(shoe.activePeriodString)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .padding(20)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Theme.cardStroke, lineWidth: 0.5)
                )
                
                // 해당 신발의 러닝 기록 헤더
                HStack {
                    Text("러닝 기록")
                        .font(.system(size: 17, weight: .bold))
                    Spacer()
                    Text("\(shoeWorkouts.count)회")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
                .padding(.top, 8)
                
                // 러닝 기록 목록
                LazyVStack(spacing: 10) {
                    ForEach(shoeWorkouts) { workout in
                        RunCell(workout: workout) {
                            assignTarget = workout
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            detail = workout
                        }
                    }
                }
                
                if shoeWorkouts.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "figure.run")
                            .font(.system(size: 30))
                            .foregroundStyle(.secondary.opacity(0.5))
                        Text("아직 이 신발을 신고 달린 기록이 없습니다.")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 40)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
        }
        .background(Color(.systemBackground))
        .navigationTitle(shoe.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $assignTarget) { workout in
            ShoeAssignSheet(workout: workout)
                .presentationDetents([.medium])
        }
        .fullScreenCover(item: $detail) { workout in
            WorkoutDetailView(workout: workout)
        }
    }
    
    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .overlay(Capsule().strokeBorder(color.opacity(0.4), lineWidth: 1))
    }
    
    private func metricItem(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 22, weight: .heavy))
                .monospacedDigit()
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
