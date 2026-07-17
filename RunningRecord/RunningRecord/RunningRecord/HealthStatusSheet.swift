import SwiftUI
import HealthKit

struct HealthStatusSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var isRequesting = false
    @State private var pulseActive = false
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // 상단 하트 아이콘 영역
                    ZStack {
                        Circle()
                            .fill(Theme.accent.opacity(pulseActive ? 0.2 : 0.08))
                            .frame(width: 90, height: 90)
                            .scaleEffect(pulseActive ? 1.1 : 1.0)
                        
                        Circle()
                            .stroke(Theme.accent.opacity(0.3), lineWidth: 1)
                            .frame(width: 90, height: 90)
                        
                        Image(systemName: "heart.text.square.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(Theme.accent)
                    }
                    .padding(.top, 20)
                    .onAppear {
                        withAnimation(
                            .easeInOut(duration: 1.5)
                            .repeatForever(autoreverses: true)
                        ) {
                            pulseActive = true
                        }
                    }
                    
                    // 상태 정보 텍스트
                    VStack(spacing: 6) {
                        Text(HealthKitManager.shared.authRequested ? "건강 앱 연동 완료" : "건강 앱 미연결")
                            .font(.system(size: 20, weight: .bold))
                        
                        Text(HealthKitManager.shared.authRequested ? "러닝 기록을 자동으로 동기화하는 상태입니다." : "달리기 기록을 동기화하려면 연동이 필요합니다.")
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    
                    // 해결 방법 안내 카드
                    VStack(alignment: .leading, spacing: 16) {
                        Text("연동이 되지 않거나 데이터가 안 보이시나요?")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.primary)
                            .padding(.bottom, 4)
                        
                        GuideRow(
                            icon: "1.circle.fill",
                            text: "아이폰 [설정 > 개인정보 보호 및 보안 > 건강 > RunningRecord]에서 읽기 권한이 허용되어 있는지 확인해 주세요."
                        )
                        
                        GuideRow(
                            icon: "2.circle.fill",
                            text: "애플 건강 앱에 실제 운동(러닝) 기록이 저장되어 있는지 확인해 주세요."
                        )
                        
                        GuideRow(
                            icon: "3.circle.fill",
                            text: "아래의 [연동 권한 다시 요청]을 눌러 권한 승인 창을 다시 띄울 수 있습니다."
                        )
                    }
                    .padding(20)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Theme.cardStroke, lineWidth: 0.5)
                    )
                    
                    // 액션 버튼
                    VStack(spacing: 12) {
                        Button {
                            triggerReAuth()
                        } label: {
                            HStack {
                                if isRequesting {
                                    ProgressView()
                                        .tint(.black)
                                        .padding(.trailing, 6)
                                }
                                Text(isRequesting ? "요청 중..." : "연동 권한 다시 요청")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(.black)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Theme.accent, in: Capsule())
                        }
                        .disabled(isRequesting)
                        
                        Button {
                            openSettings()
                        } label: {
                            Text("아이폰 설정으로 이동")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.primary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(Color(.tertiarySystemFill), in: Capsule())
                        }
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 30)
            }
            .navigationTitle("건강 앱 연동")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") {
                        dismiss()
                    }
                    .font(.system(size: 15, weight: .semibold))
                }
            }
        }
    }
    
    private func triggerReAuth() {
        isRequesting = true
        Task {
            await HealthKitManager.shared.requestAuthorization()
            HealthKitManager.shared.startObserving()
            await HealthKitManager.shared.importNewWorkouts()
            isRequesting = false
            dismiss()
        }
    }
    
    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString),
              UIApplication.shared.canOpenURL(url) else { return }
        UIApplication.shared.open(url)
    }
}

struct GuideRow: View {
    let icon: String
    let text: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .padding(.top, 2)
            
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .lineSpacing(4)
        }
    }
}

#Preview {
    HealthStatusSheet()
}
