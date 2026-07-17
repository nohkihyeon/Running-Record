import SwiftUI
import SwiftData
import PhotosUI

/// 첫 실행 온보딩 — 2장 이내: 권한 허용 → 기본 신발 등록 → 끝
struct OnboardingView: View {
    @AppStorage("onboarded") private var onboarded = false
    @Environment(\.modelContext) private var context

    @State private var step = 1
    @State private var name = ""
    @State private var goal = 500.0
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var cropImageItem: IdentifiableImage?

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            if step == 1 {
                permissionPage
                    .transition(.opacity)
            } else {
                shoePage
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: step)
    }

    // MARK: - 1장: 권한

    private var permissionPage: some View {
        VStack {
            Spacer()
            VStack(spacing: 12) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(Theme.accent)
                Text("건강 앱과 연동")
                    .font(.system(size: 28, weight: .heavy))
                    .padding(.top, 16)
                Text("러닝 기록을 자동으로 가져옵니다.\n동기화 버튼도, 기다림도 없습니다.")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }
            Spacer()
            VStack(spacing: 6) {
                Button {
                    Task {
                        await HealthKitManager.shared.requestAuthorization()
                        step = 2
                    }
                } label: {
                    Text("건강 앱 접근 허용")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)

                Button("나중에") {
                    finish(createShoe: false)
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(height: 48)
            }
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 24)
    }

    // MARK: - 2장: 기본 신발

    private var shoePage: some View {
        VStack {
            Spacer()
            VStack(spacing: 12) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    ShoePhotoView(photoData: photoData, size: 150, cornerRadius: 28)
                }
                Text("기본 신발 등록")
                    .font(.system(size: 28, weight: .heavy))
                    .padding(.top, 14)
                Text("모든 러닝에 자동으로 할당됩니다.\n언제든 목록에서 바꿀 수 있어요.")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)

                VStack(spacing: 0) {
                    TextField("신발 이름 (예: 나이키 페가수스 41)", text: $name)
                        .font(.system(size: 15, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 14)
                    Divider()
                    Stepper(value: $goal, in: 100...1500, step: 50) {
                        Text("목표 \(Fmt.int(goal)) km")
                            .font(.system(size: 13))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Theme.cardStroke, lineWidth: 0.5)
                )
                .padding(.top, 10)
            }
            Spacer()
            Button {
                finish(createShoe: true)
            } label: {
                Text("시작하기")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 24)
        .onChange(of: photoItem) {
            Task {
                if let data = try? await photoItem?.loadTransferable(type: Data.self),
                   let uiImage = UIImage(data: data) {
                    cropImageItem = IdentifiableImage(image: uiImage)
                }
            }
        }
        .fullScreenCover(item: $cropImageItem) { item in
            ImageCropSheet(originalImage: item.image) { croppedData in
                photoData = croppedData
                cropImageItem = nil
            } onCancel: {
                cropImageItem = nil
            }
        }
    }

    // MARK: - 완료

    private func finish(createShoe: Bool) {
        if createShoe {
            let trimmed = name.trimmingCharacters(in: .whitespaces)
            let shoe = Shoe(
                name: trimmed.isEmpty ? "기본 신발" : trimmed,
                goalKm: goal,
                isDefault: true
            )
            shoe.photoData = photoData
            context.insert(shoe)
            try? context.save()
        }
        onboarded = true
        let manager = HealthKitManager.shared
        manager.startObserving()
        Task { await manager.importNewWorkouts() }
    }
}
