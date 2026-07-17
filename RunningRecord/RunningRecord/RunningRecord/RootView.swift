import SwiftUI
import SwiftData

/// 정보 구조: 3탭(홈 대시보드 / 운동 목록 / 신발장) + 설정은 프로필 시트.
/// 탭바는 시스템 것 그대로 — iOS 26 Liquid Glass 자동 적용, 커스텀 크롬 금지.
struct RootView: View {
    @AppStorage("onboarded") private var onboarded = false
    @Environment(\.modelContext) private var context

    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("요약", systemImage: "chart.bar.fill", value: 0) {
                HomeView()
            }
            Tab("운동", systemImage: "list.bullet", value: 1) {
                RunsListView()
            }
            Tab("신발장", systemImage: "shoe.2.fill", value: 2) {
                ShoesView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .simultaneousGesture(
            DragGesture(minimumDistance: 40)
                .onEnded { value in
                    let horizontal = value.translation.width
                    let vertical = value.translation.height
                    
                    // 수평 스와이프 감지 (가로 움직임이 세로보다 크고 가로 방향으로 충분히 스와이프했을 때)
                    if abs(horizontal) > abs(vertical) * 1.5 {
                        if horizontal < -50 {
                            // 왼쪽으로 스와이프 (손가락을 왼쪽으로 끎) -> 다음 탭
                            if selectedTab < 2 {
                                withAnimation(.spring(duration: 0.25)) {
                                    selectedTab += 1
                                }
                            }
                        } else if horizontal > 50 {
                            // 오른쪽으로 스와이프 (손가락을 오른쪽으로 끎) -> 이전 탭
                            if selectedTab > 0 {
                                withAnimation(.spring(duration: 0.25)) {
                                    selectedTab -= 1
                                }
                            }
                        }
                    }
                }
        )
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
