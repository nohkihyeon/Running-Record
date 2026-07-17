import SwiftUI
import SwiftData

/// 운동 목록 — [지도 썸네일] [날짜·거리·시간·페이스] [신발 칩]
struct RunsListView: View {
    @Query(sort: \RunWorkout.startDate, order: .reverse) private var workouts: [RunWorkout]
    @State private var assignTarget: RunWorkout?
    @State private var detail: RunWorkout?
    /// 단위(km/mi) 변경 시 뷰 갱신용 구독
    @AppStorage("useMiles") private var useMiles = false

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(workouts) { workout in
                        RunCell(workout: workout) {
                            assignTarget = workout
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { detail = workout }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 20)

                if workouts.isEmpty {
                    ContentUnavailableView(
                        "기록 없음",
                        systemImage: "figure.run",
                        description: Text("건강 앱에 러닝이 기록되면 자동으로 나타납니다.")
                    )
                    .padding(.top, 80)
                }
            }
            .background(Color(.systemBackground))
            .navigationTitle("운동")
            .navigationSubtitle("\(Calendar.current.component(.year, from: .now))년 · \(workouts.count)회")
            .refreshable {
                await HealthKitManager.shared.importNewWorkouts()
            }
            .sheet(item: $assignTarget) { workout in
                ShoeAssignSheet(workout: workout)
                    .presentationDetents([.medium])
            }
            .fullScreenCover(item: $detail) { workout in
                WorkoutDetailView(workout: workout)
            }
        }
    }
}

// MARK: - 셀

struct RunCell: View {
    let workout: RunWorkout
    var onChipTap: () -> Void

    private var title: String {
        Fmt.dateWithWeekday(workout.startDate) + " 달리기"
    }

    private var subtitle: String {
        let unit = Fmt.distanceUnit().lowercased()
        return "\(Fmt.km(workout.distanceKm)) \(unit) · \(Fmt.duration(workout.duration)) · \(Fmt.pace(workout.paceSecPerKm))/\(unit)"
    }

    var body: some View {
        HStack(spacing: 12) {
            RouteThumb(workout: workout, size: 62)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 12.5))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            Spacer(minLength: 8)

            // 칩 탭 → 미디엄 시트로 신발장이 올라와 원탭 할당
            Button(action: onChipTap) {
                ShoeChip(shoe: workout.shoe)
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .cardStyle()
    }
}
