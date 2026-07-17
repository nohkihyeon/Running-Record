import SwiftUI
import SwiftData
import PhotosUI

/// 신발장 — 카드(사진·이름·게이지), 컨텍스트 메뉴로 기본/은퇴/삭제
struct ShoesView: View {
    @Query(sort: \Shoe.createdAt) private var shoes: [Shoe]
    @Environment(\.modelContext) private var context
    @State private var showAdd = false
    @State private var shoeToEdit: Shoe?
    @State private var deleteTarget: Shoe?
    @State private var selectedDetailShoe: Shoe?

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    ForEach(shoes) { shoe in
                        ShoeCard(
                            shoe: shoe,
                            onEdit: {
                                shoeToEdit = shoe
                            },
                            onWorkouts: {
                                selectedDetailShoe = shoe
                            },
                            onShare: {
                                shareShoe(shoe)
                            },
                            onToggleDefault: {
                                for s in shoes { s.isDefault = (s.id == shoe.id) }
                                try? context.save()
                            },
                            onToggleRetire: {
                                shoe.isRetired.toggle()
                                if shoe.isRetired {
                                    shoe.isDefault = false
                                    shoe.retiredAt = Date()
                                } else {
                                    shoe.retiredAt = nil
                                }
                                try? context.save()
                            },
                            onDelete: {
                                deleteTarget = shoe
                            }
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedDetailShoe = shoe
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 20)

                if shoes.isEmpty {
                    ContentUnavailableView(
                        "신발 없음",
                        systemImage: "shoe.2",
                        description: Text("오른쪽 위 + 버튼으로 신발을 등록하세요.")
                    )
                    .padding(.top, 80)
                }
            }
            .background(Color(.systemBackground))
            .navigationTitle("신발장")
            .navigationSubtitle("\(shoes.filter { !$0.isRetired }.count)켤레 사용 중")
            .navigationDestination(item: $selectedDetailShoe) { shoe in
                ShoeDetailView(shoe: shoe)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAdd) {
                ShoeEditSheet(shoe: nil)
            }
            .sheet(item: $shoeToEdit) { shoe in
                ShoeEditSheet(shoe: shoe)
            }
            .confirmationDialog(
                "\(deleteTarget?.name ?? "") 삭제",
                isPresented: Binding(
                    get: { deleteTarget != nil },
                    set: { if !$0 { deleteTarget = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("삭제", role: .destructive) {
                    if let shoe = deleteTarget {
                        context.delete(shoe)
                        try? context.save()
                    }
                    deleteTarget = nil
                }
                Button("취소", role: .cancel) { deleteTarget = nil }
            } message: {
                Text("러닝 기록은 남고 신발 할당만 해제됩니다.")
            }
        }
    }

    private func shareShoe(_ shoe: Shoe) {
        let text = """
        👟 내 러닝 신발: \(shoe.name)
        🏃‍♂️ 누적 거리: \(Fmt.km(shoe.totalKm, digits: 1)) km
        🔢 달리기 횟수: \(shoe.runCount)회
        ⏱️ 평균 페이스: \(shoe.averagePaceString)/km
        📅 \(shoe.isRetired ? shoe.activePeriodString : "\(shoe.activePeriodString) (사용 중)")
        """
        let av = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootVC = windowScene.windows.first?.rootViewController {
            // iPad support
            if let popover = av.popoverPresentationController {
                popover.sourceView = rootVC.view
                popover.sourceRect = CGRect(x: rootVC.view.bounds.midX, y: rootVC.view.bounds.midY, width: 0, height: 0)
                popover.permittedArrowDirections = []
            }
            rootVC.present(av, animated: true, completion: nil)
        }
    }
}

// MARK: - 신발 카드

struct ShoeCard: View {
    let shoe: Shoe
    var onEdit: () -> Void
    var onWorkouts: () -> Void
    var onShare: () -> Void
    var onToggleDefault: () -> Void
    var onToggleRetire: () -> Void
    var onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 상단 레이아웃 (이미지, 이름, 프로그레스, 메뉴 버튼)
            HStack(alignment: .center, spacing: 14) {
                ShoePhotoView(photoData: shoe.photoData, size: 76, cornerRadius: 16)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(shoe.name)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if shoe.isDefault {
                            badge("기본", color: Theme.accent)
                        }
                        if shoe.isRetired {
                            badge("은퇴", color: .secondary)
                        }
                    }

                    // 프로그레스
                    HStack(spacing: 6) {
                        Circle()
                            .stroke(Color.secondary.opacity(0.15), lineWidth: 2.5)
                            .overlay(
                                Circle()
                                    .trim(from: 0.0, to: CGFloat(shoe.progress))
                                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                            )
                            .frame(width: 14, height: 14)

                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text("\(Fmt.km(shoe.totalKm, digits: shoe.totalKm.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 1))")
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundStyle(.primary)
                            Text("/ \(Fmt.int(shoe.goalKm)) \(Fmt.distanceUnit())")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                        .monospacedDigit()
                    }
                }

                Spacer()

                // ... 메뉴 버튼
                Menu {
                    Button {
                        onEdit()
                    } label: {
                        Label("편집", systemImage: "pencil")
                    }
                    Button {
                        onToggleDefault()
                    } label: {
                        Label("기본으로 설정", systemImage: "star")
                    }
                    Button {
                        onWorkouts()
                    } label: {
                        Label("운동", systemImage: "figure.run")
                    }
                    Button {
                        onShare()
                    } label: {
                        Label("공유", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        onToggleRetire()
                    } label: {
                        Label(shoe.isRetired ? "은퇴 해제" : "은퇴", systemImage: "clock")
                    }
                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Label("제거", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 18))
                        .foregroundStyle(.secondary)
                        .padding(8)
                        .contentShape(Rectangle())
                }
            }

            // 하단 3열 통계 그리드
            HStack(spacing: 0) {
                metricItem(value: "\(shoe.runCount)", label: "달리기")
                metricItem(value: shoe.averagePaceString, label: "평균 페이스")
                metricItem(value: shoe.totalDurationString, label: "시간")
            }
            .padding(.top, 2)

            Divider()

            // 활동 기간
            Text(shoe.activePeriodString)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .cardStyle()
        .opacity(shoe.isRetired ? 0.55 : 1)
        .animation(.easeInOut(duration: 0.3), value: shoe.isRetired)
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
                .foregroundStyle(.primary)
                .monospacedDigit()
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 신발 등록/편집 시트

struct ShoeEditSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var shoes: [Shoe]

    let shoe: Shoe? // 편집 모드인 경우 전달됨

    @State private var name = ""
    @State private var shortName = ""
    @State private var goal = 500.0
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var cropImageItem: IdentifiableImage?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            ShoePhotoView(photoData: photoData, size: 110, cornerRadius: 22)
                        }
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }
                Section("이름") {
                    TextField("예: 나이키 페가수스 41", text: $name)
                    TextField("짧은 이름 (칩 표시용, 선택)", text: $shortName)
                }
                Section("목표 거리") {
                    Stepper(value: $goal, in: 100...1500, step: 50) {
                        Text("\(Fmt.int(goal)) km")
                            .monospacedDigit()
                    }
                }
            }
            .navigationTitle(shoe == nil ? "새 신발" : "신발 편집")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let shoe {
                    name = shoe.name
                    shortName = shoe.shortName
                    goal = shoe.goalKm
                    photoData = shoe.photoData
                }
            }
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
    }

    private func save() {
        if let shoe {
            shoe.name = name.trimmingCharacters(in: .whitespaces)
            let short = shortName.trimmingCharacters(in: .whitespaces)
            shoe.shortName = short.isEmpty ? name : short
            shoe.goalKm = goal
            shoe.photoData = photoData
        } else {
            let newShoe = Shoe(
                name: name.trimmingCharacters(in: .whitespaces),
                shortName: shortName,
                goalKm: goal,
                isDefault: shoes.isEmpty  // 첫 신발은 자동으로 기본
            )
            newShoe.photoData = photoData
            context.insert(newShoe)
        }
        try? context.save()
        dismiss()
    }
}
