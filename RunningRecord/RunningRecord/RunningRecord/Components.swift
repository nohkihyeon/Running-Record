import SwiftUI
import UIKit

// MARK: - 신발 칩 (할당됨: 액센트 캡슐 / 미할당: 점선 캡슐)

struct ShoeChip: View {
    let shoe: Shoe?

    var body: some View {
        Group {
            if let shoe {
                Text(shoe.shortName)
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(Theme.accent.opacity(0.13), in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.38), lineWidth: 1))
            } else {
                Text("+ 신발 선택")
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .overlay(
                        Capsule()
                            .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .foregroundStyle(.secondary)
                    )
            }
        }
        .font(.system(size: 12.5, weight: .semibold))
        .lineLimit(1)
    }
}

// MARK: - 지도 썸네일 (스냅샷 캐시, 라이브 지도 아님)

struct RouteThumb: View {
    let workout: RunWorkout
    var size: CGFloat = 62
    var cornerRadius: CGFloat = 14

    @Environment(\.colorScheme) private var scheme
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color(.tertiarySystemFill)
                    Image(systemName: "map")
                        .font(.system(size: size * 0.3))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .task(id: workout.hkUUID) {
            image = await MapSnapshotService.shared.thumbnail(
                for: workout,
                size: CGSize(width: size * 2, height: size * 2),
                dark: scheme == .dark
            )
        }
    }
}

// MARK: - 신발 사진

struct ShoePhotoView: View {
    let photoData: Data?
    var size: CGFloat
    var cornerRadius: CGFloat = 16

    var body: some View {
        Group {
            if let photoData, let img = UIImage(data: photoData) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color(.tertiarySystemFill)
                    Image(systemName: "shoe.fill")
                        .font(.system(size: size * 0.3))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

// MARK: - 3열 지표 그리드

struct Metric: Identifiable {
    var id: String { label }
    let value: String
    let unit: String
    let label: String
}

struct MetricGrid: View {
    let metrics: [Metric]

    var body: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .leading), count: 3),
            alignment: .leading,
            spacing: 22
        ) {
            ForEach(metrics) { m in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(m.value)
                            .font(.system(size: 19, weight: .bold))
                            .monospacedDigit()
                        if !m.unit.isEmpty {
                            Text(m.unit)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    Text(m.label)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 22)
        .cardStyle()
    }
}

// MARK: - 미니멀 막대 스트립 (심박/고도 차트)

struct BarsStrip: View {
    /// 정규화된 값 (0...1)
    let values: [Double]
    let color: Color
    let height: CGFloat

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(values.indices, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2)
                    .fill(color)
                    .frame(height: max(4, values[i] * height))
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: height, alignment: .bottom)
    }
}

// MARK: - 얇은 진행 게이지 바

struct GaugeBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.quaternarySystemFill))
                Capsule()
                    .fill(gaugeColor(for: fraction))
                    .frame(width: max(6, geo.size.width * min(fraction, 1)))
            }
        }
        .frame(height: 6)
        .animation(.spring(duration: 0.3), value: fraction)
    }
}
