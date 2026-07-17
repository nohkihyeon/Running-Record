import SwiftUI
import HealthKit
import SwiftData

struct SyncView: View {
    @Query(sort: \RunWorkout.startDate, order: .forward) private var workouts: [RunWorkout]
    @StateObject private var sb = SupabaseManager.shared
    @State private var email = ""
    @State private var password = ""
    
    // UI 로컬 상태
    @State private var isSyncing = false
    @State private var isLoggingIn = false
    @State private var errorMessage: String? = nil
    @State private var successMessage: String? = nil
    
    // 금일 건강 데이터 상태
    @State private var todayActive: Double = 0
    @State private var todayBasal: Double = 0
    @State private var weeklyHistory: [HealthKitManager.DailyEnergyData] = []
    
    @State private var selectedRange: SyncRange = .days30
    
    enum SyncRange: Int, CaseIterable, Identifiable {
        case days7 = 7
        case days30 = 30
        case days90 = 90
        case year1 = 365
        case all = 99999
        
        var id: Int { self.rawValue }
        var label: String {
            switch self {
            case .days7: "최근 7일"
            case .days30: "최근 30일"
            case .days90: "최근 90일"
            case .year1: "최근 1년"
            case .all: "전체 기간"
            }
        }
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // 1. 오늘의 활동 대시보드
                    todayDashboard
                    
                    // 2. 주간 칼로리 내역
                    weeklyHistorySection
                    
                    // 3. Supabase 연동 상태 및 설정
                    supabaseSection
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .background(Color(.systemBackground))
            .navigationTitle("활동 & 동기화")
            .navigationBarTitleDisplayMode(.inline)
            .alert("안내", isPresented: Binding(
                get: { errorMessage != nil || successMessage != nil },
                set: { _ in errorMessage = nil; successMessage = nil }
            )) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(errorMessage ?? successMessage ?? "")
            }
            .task {
                sb.loadConfig()
                await refreshLocalHealthData()
            }
            .refreshable {
                await refreshLocalHealthData()
            }
        }
    }
    
    // MARK: - 오늘의 대시보드
    
    private var todayDashboard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("오늘의 에너지 소비량")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            
            HStack(spacing: 16) {
                // 원형 링 게이지
                let total = todayActive + todayBasal
                let progress = total > 0 ? min(todayActive / 1000.0, 1.0) : 0
                
                ZStack {
                    Circle()
                        .stroke(Color.secondary.opacity(0.12), lineWidth: 10)
                    Circle()
                        .trim(from: 0, to: CGFloat(progress))
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    
                    VStack(spacing: 2) {
                        Text("\(Int(total.rounded()))")
                            .font(.system(size: 26, weight: .black))
                            .monospacedDigit()
                        Text("KCAL")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 100, height: 100)
                .padding(.vertical, 8)
                .padding(.leading, 8)
                
                VStack(alignment: .leading, spacing: 10) {
                    energyRow(title: "활동 칼로리", value: todayActive, color: Theme.accent)
                    energyRow(title: "기초 대사량", value: todayBasal, color: .secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(18)
            .cardStyle()
        }
    }
    
    private func energyRow(title: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            Text("\(Int(value.rounded())) kcal")
                .font(.system(size: 18, weight: .bold))
                .monospacedDigit()
        }
    }
    
    // MARK: - 주간 내역
    
    private var weeklyHistoryDateFormatter: DateFormatter {
        let df = DateFormatter()
        df.dateFormat = "M/d (E)"
        df.locale = Locale(identifier: "ko_KR")
        return df
    }
    
    private var weeklyHistorySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("최근 활동 분석")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            
            VStack(spacing: 12) {
                if weeklyHistory.isEmpty {
                    Text("최근 기록이 없거나 권한이 없습니다.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 20)
                } else {
                    ForEach(weeklyHistory) { item in
                        HStack {
                            Text(weeklyHistoryDateFormatter.string(from: item.date))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 70, alignment: .leading)
                            
                            Spacer()
                            
                            // 활동 칼로리 바
                            HStack(spacing: 4) {
                                Text("\(Int(item.active.rounded())) kcal")
                                    .font(.system(size: 12, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.accent)
                                
                                Text("/")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.tertiary)
                                
                                Text("\(Int((item.active + item.basal).rounded())) kcal")
                                    .font(.system(size: 12, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Divider()
                    }
                }
            }
            .padding(18)
            .cardStyle()
        }
    }
    
    // MARK: - Supabase 설정 및 동기화
    
    private var supabaseSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Supabase 연동")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            
            VStack(spacing: 16) {
                if sb.isLoggedIn {
                    // 로그인 상태
                    VStack(spacing: 14) {
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Text("연동 성공")
                                .font(.system(size: 15, weight: .bold))
                            Spacer()
                        }
                        
                        VStack(alignment: .leading, spacing: 6) {
                            infoRow(label: "계정 이메일", value: sb.sessionEmail ?? "–")
                            infoRow(label: "마지막 동기화", value: lastSyncString)
                        }
                        .padding(.vertical, 4)
                        
                        Picker("동기화 기간", selection: $selectedRange) {
                            ForEach(SyncRange.allCases) { r in
                                Text(r.label).tag(r)
                            }
                        }
                        .pickerStyle(.segmented)
                        .padding(.vertical, 6)
                        
                        Button {
                            Task {
                                await runSync()
                            }
                        } label: {
                            HStack {
                                if isSyncing {
                                    ProgressView()
                                        .tint(.black)
                                        .padding(.trailing, 6)
                                } else {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                }
                                Text("지금 Supabase로 동기화")
                                    .font(.system(size: 15, weight: .bold))
                            }
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                        .disabled(isSyncing)
                        
                        Button {
                            sb.logout()
                        } label: {
                            Text("로그아웃")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    // 로그아웃 상태: 로그인 폼
                    VStack(alignment: .leading, spacing: 12) {
                        Text("웹앱과 동기화하기 위해 Supabase 정보를 입력하고 로그인해 주세요.")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                            .padding(.bottom, 4)
                        
                        customTextField(title: "Supabase Project URL", placeholder: "https://xxxx.supabase.co", text: $sb.clientURL)
                        customTextField(title: "Anon Public API Key", placeholder: "eyJhbGciOi...", text: $sb.anonAPIKey)
                        customTextField(title: "계정 이메일", placeholder: "email@example.com", text: $email, keyboardType: .emailAddress)
                        customSecureField(title: "비밀번호", placeholder: "Password", text: $password)
                        
                        Button {
                            Task {
                                await runLogin()
                            }
                        } label: {
                            HStack {
                                if isLoggingIn {
                                    ProgressView()
                                        .tint(.black)
                                        .padding(.trailing, 6)
                                }
                                Text("Supabase 로그인 및 연동")
                                    .font(.system(size: 15, weight: .bold))
                            }
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                        .disabled(isLoggingIn || sb.clientURL.isEmpty || sb.anonAPIKey.isEmpty || email.isEmpty || password.isEmpty)
                        .padding(.top, 8)
                    }
                }
            }
            .padding(18)
            .cardStyle()
        }
    }
    
    private func infoRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold))
        }
    }
    
    private var lastSyncString: String {
        guard let date = sb.lastSyncDate else { return "기록 없음" }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }
    
    @ViewBuilder
    private func customTextField(title: String, placeholder: String, text: Binding<String>, keyboardType: UIKeyboardType = .default) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .font(.system(size: 13))
                .keyboardType(keyboardType)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.none)
                .padding(10)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
        }
    }
    
    @ViewBuilder
    private func customSecureField(title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.secondary)
            SecureField(placeholder, text: text)
                .font(.system(size: 13))
                .padding(10)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
        }
    }
    
    // MARK: - 로직 호출
    
    private func refreshLocalHealthData() async {
        let manager = HealthKitManager.shared
        // 권한 보장 및 강제 요청
        await manager.requestAuthorization()
        
        todayActive = await manager.dailyEnergyBurned(on: Date(), typeIdentifier: .activeEnergyBurned, unit: .kilocalorie())
        todayBasal = await manager.dailyEnergyBurned(on: Date(), typeIdentifier: .basalEnergyBurned, unit: .kilocalorie())
        
        weeklyHistory = await manager.fetchDailyEnergyHistory(daysCount: 7)
    }
    
    private func runLogin() async {
        isLoggingIn = true
        errorMessage = nil
        do {
            try await sb.login(email: email, password: password)
            successMessage = "로그인 및 Supabase 연동에 성공했습니다!"
            password = "" // 패스워드 리셋
            await refreshLocalHealthData()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoggingIn = false
    }
    
    private func runSync() async {
        isSyncing = true
        errorMessage = nil
        do {
            let days: Int
            if selectedRange == .all {
                let start = workouts.first?.startDate ?? Calendar.current.date(byAdding: .year, value: -5, to: Date())!
                let cal = Calendar.current
                days = (cal.dateComponents([.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: Date())).day ?? 365) + 1
            } else {
                days = selectedRange.rawValue
            }
            
            let history = await HealthKitManager.shared.fetchDailyEnergyHistory(daysCount: days)
            try await sb.syncEnergyData(history: history)
            successMessage = "\(selectedRange.label)의 활동 칼로리 데이터가 Supabase로 성공적으로 동기화되었습니다!"
        } catch {
            errorMessage = error.localizedDescription
        }
        isSyncing = false
    }
}
