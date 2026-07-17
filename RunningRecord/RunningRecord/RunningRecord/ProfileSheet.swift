import SwiftUI
import SwiftData

/// 설정은 프로필 시트 (미디엄 디텐트)
struct ProfileSheet: View {
    @Environment(\.modelContext) private var context
    @Query private var shoes: [Shoe]
    @Query private var workouts: [RunWorkout]

    @AppStorage("useMiles") private var useMiles = false
    @State private var defaultShoeId: UUID?
    @State private var showHealthStatus = false

    private var startYear: Int? {
        workouts.map(\.startDate).min().map { Calendar.current.component(.year, from: $0) }
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                // 상단 프로필 헤더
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
                .padding(.top, 20)
                .padding(.bottom, 12)

                List {
                    Section {
                        // 1. 건강 앱 연동 설정
                        HStack {
                            Text("건강 앱 연동")
                                .font(.system(size: 15))
                            Spacer()
                            Text(HealthKitManager.shared.authRequested ? "연결됨" : "미연결")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(HealthKitManager.shared.authRequested ? .green : .secondary)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            showHealthStatus = true
                        }
                        
                        // 2. 단위 선택 (킬로미터 / 마일)
                        Picker("단위", selection: $useMiles) {
                            Text("킬로미터").tag(false)
                            Text("마일").tag(true)
                        }
                        .pickerStyle(.navigationLink)
                        
                        // 3. 기본 신발 선택
                        Picker("기본 신발", selection: $defaultShoeId) {
                            Text("없음").tag(UUID?.none)
                            ForEach(shoes.filter { !$0.isRetired }) { shoe in
                                Text(shoe.shortName).tag(UUID?.some(shoe.id))
                            }
                        }
                        .pickerStyle(.navigationLink)
                        
                        // 4. Supabase 동기화 페이지 연결
                        NavigationLink {
                            SyncView()
                        } label: {
                            HStack {
                                Text("Supabase 동기화")
                                Spacer()
                                Text(SupabaseManager.shared.isLoggedIn ? "연결됨" : "미연결")
                                    .font(.system(size: 13))
                                    .foregroundStyle(SupabaseManager.shared.isLoggedIn ? .green : .secondary)
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                
                // 애플 감성 하단 버전 푸터
                Text("러닝 레코드 v1.0")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 16)
            }
            .presentationDragIndicator(.visible)
            .sheet(isPresented: $showHealthStatus) {
                HealthStatusSheet()
                    .presentationDetents([.medium, .large])
            }
            .onAppear {
                defaultShoeId = shoes.first(where: { $0.isDefault })?.id
            }
            .onChange(of: defaultShoeId) { _, newValue in
                for s in shoes {
                    s.isDefault = (s.id == newValue)
                }
                try? context.save()
            }
        }
    }
}
