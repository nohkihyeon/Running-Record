import SwiftUI
import SwiftData
import PhotosUI

/// 신발장 — 카드(사진·이름·게이지), 컨텍스트 메뉴로 기본/은퇴/삭제
struct ShoesView: View {
    @Query(sort: \Shoe.createdAt) private var shoes: [Shoe]
    @Environment(\.modelContext) private var context
    @State private var showAdd = false
    @State private var deleteTarget: Shoe?

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(shoes) { shoe in
                        ShoeCard(shoe: shoe)
                            .contextMenu {
                                menuItems(for: shoe)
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
                ShoeEditSheet()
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

    @ViewBuilder
    private func menuItems(for shoe: Shoe) -> some View {
        Button {
            for s in shoes { s.isDefault = (s.id == shoe.id) }
            try? context.save()
        } label: {
            Label("기본 신발로 설정", systemImage: "star")
        }
        Button {
            shoe.isRetired.toggle()
            if shoe.isRetired { shoe.isDefault = false }
            try? context.save()
        } label: {
            Label(shoe.isRetired ? "은퇴 해제" : "은퇴", systemImage: "moon.zzz")
        }
        Button(role: .destructive) {
            deleteTarget = shoe
        } label: {
            Label("삭제", systemImage: "trash")
        }
    }
}

// MARK: - 신발 카드

struct ShoeCard: View {
    let shoe: Shoe

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ShoePhotoView(photoData: shoe.photoData, size: 84, cornerRadius: 16)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(shoe.name)
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1)
                    if shoe.isDefault {
                        badge("기본", color: Theme.accent)
                    }
                    if shoe.isRetired {
                        badge("은퇴", color: .secondary)
                    }
                }
                Text("\(shoe.runCount)회 러닝 · 평균 \(Fmt.pace(shoe.averagePaceSecPerKm))/km")
                    .font(.system(size: 12.5))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    GaugeBar(fraction: shoe.progress)
                    Text("\(Fmt.km(shoe.totalKm, digits: 1)) / \(Fmt.int(shoe.goalKm)) km")
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
                .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .cardStyle()
        .opacity(shoe.isRetired ? 0.45 : 1)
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
}

// MARK: - 신발 등록/편집 시트

struct ShoeEditSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var shoes: [Shoe]

    @State private var name = ""
    @State private var shortName = ""
    @State private var goal = 500.0
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?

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
            .navigationTitle("새 신발")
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
            .onChange(of: photoItem) {
                Task {
                    photoData = try? await photoItem?.loadTransferable(type: Data.self)
                }
            }
        }
    }

    private func save() {
        let shoe = Shoe(
            name: name.trimmingCharacters(in: .whitespaces),
            shortName: shortName,
            goalKm: goal,
            isDefault: shoes.isEmpty  // 첫 신발은 자동으로 기본
        )
        shoe.photoData = photoData
        context.insert(shoe)
        try? context.save()
        dismiss()
    }
}
