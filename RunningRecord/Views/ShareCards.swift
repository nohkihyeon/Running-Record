import SwiftUI
import UIKit

// MARK: - 공유 이미지 렌더링 유틸

/// SwiftUI 뷰를 공유용 UIImage로 렌더 (3x 스케일)
@MainActor
func renderShareImage<V: View>(_ view: V, width: CGFloat, scheme: ColorScheme) -> UIImage? {
    let renderer = ImageRenderer(
        content: view
            .frame(width: width)
            .environment(\.colorScheme, scheme)
    )
    renderer.scale = 3
    return renderer.uiImage
}

/// 최상단 뷰 컨트롤러에서 공유 시트 표시 (풀스크린 커버 위에서도 동작)
@MainActor
func presentShareSheet(items: [Any]) {
    let av = UIActivityViewController(activityItems: items, applicationActivities: nil)

    guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
          let rootVC = windowScene.windows.first?.rootViewController else { return }
    var top = rootVC
    while let presented = top.presentedViewController {
        top = presented
    }

    // iPad support
    if let popover = av.popoverPresentationController {
        popover.sourceView = top.view
        popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
        popover.permittedArrowDirections = []
    }
    top.present(av, animated: true)
}

// MARK: - 공용 지표 열

private func shareMetric(value: String, label: String) -> some View {
    VStack(alignment: .leading, spacing: 3) {
        Text(value)
            .font(.system(size: 18, weight: .heavy))
            .monospacedDigit()
        Text(label)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
}

// MARK: - 러닝 기록 공유 카드 (지도 + 지표)

struct WorkoutShareCard: View {
    let workout: RunWorkout
    let mapImage: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let mapImage {
                Image(uiImage: mapImage)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 230)
                    .clipped()
            }

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Fmt.dateTimeWithWeekday(workout.startDate))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(Fmt.km(workout.distanceKm))
                            .font(.system(size: 44, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                        Text(Fmt.distanceUnit().lowercased())
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 0) {
                    shareMetric(value: Fmt.pace(workout.paceSecPerKm), label: "평균 페이스")
                    shareMetric(value: Fmt.duration(workout.duration), label: "시간")
                    shareMetric(value: workout.avgHeartRate.map { Fmt.int($0) + " BPM" } ?? "–", label: "평균 심박수")
                }

                HStack {
                    Spacer()
                    Text("Running Record")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(20)
        }
        .background(Color(.systemBackground))
    }
}

// MARK: - 신발 공유 카드 (신발장 카드 레이아웃 그대로)

struct ShoeShareCard: View {
    let shoe: Shoe

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 14) {
                ShoePhotoView(photoData: shoe.photoData, size: 76, cornerRadius: 16)

                VStack(alignment: .leading, spacing: 6) {
                    Text(shoe.name)
                        .font(.system(size: 17, weight: .bold))
                        .lineLimit(2)

                    HStack(spacing: 6) {
                        Circle()
                            .stroke(Color.secondary.opacity(0.15), lineWidth: 2.5)
                            .overlay(
                                Circle()
                                    .trim(from: 0.0, to: CGFloat(shoe.progress))
                                    .stroke(gaugeColor(for: shoe.progress), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                            )
                            .frame(width: 14, height: 14)

                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text("\(Fmt.km(shoe.totalKm, digits: shoe.totalKm.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 1))")
                                .font(.system(size: 13.5, weight: .bold))
                            Text("/ \(Fmt.intKm(shoe.goalKm)) \(Fmt.distanceUnit())")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                        .monospacedDigit()
                    }
                }

                Spacer()
            }

            HStack(spacing: 0) {
                shareMetric(value: "\(shoe.runCount)", label: "달리기")
                shareMetric(value: shoe.averagePaceString, label: "평균 페이스")
                shareMetric(value: shoe.totalDurationString, label: "시간")
            }

            Divider()

            HStack {
                Text(shoe.activePeriodString)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Running Record")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(20)
        .background(Color(.secondarySystemBackground))
    }
}
