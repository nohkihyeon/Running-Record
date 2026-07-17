import SwiftUI
import SwiftData

/// 정보 구조: 3탭(홈 대시보드 / 운동 목록 / 신발장) + 설정은 프로필 시트.
/// 탭바는 시스템 것 그대로 — iOS 26 Liquid Glass 자동 적용, 커스텀 크롬 금지.
struct RootView: View {
    @AppStorage("onboarded") private var onboarded = false
    @Environment(\.modelContext) private var context

    var body: some View {
        TabView {
            Tab("요약", systemImage: "chart.bar.fill") {
                HomeView()
            }
            Tab("운동", systemImage: "list.bullet") {
                RunsListView()
            }
            Tab("신발장", systemImage: "shoe.2.fill") {
                ShoesView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .fullScreenCover(isPresented: Binding(
            get: { !onboarded },
            set: { if !$0 { onboarded = true } }
        )) {
            OnboardingView()
        }
        .task {
            let manager = HealthKitManager.shared
            manager.modelContainer = context.container
            if manager.authRequested {
                manager.startObserving()
                await manager.importNewWorkouts()
            }
        }
    }
}

#Preview {
    RootView()
        .modelContainer(for: [Shoe.self, RunWorkout.self], inMemory: true)
        .tint(Theme.accent)
}
