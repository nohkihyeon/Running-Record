import Foundation
import MapKit
import UIKit

/// 디자인 브리프: 셀마다 라이브 지도 금지 — MKMapSnapshotter 정적 이미지 + 디스크 캐시
@MainActor
final class MapSnapshotService {
    static let shared = MapSnapshotService()

    private let dir: URL
    private let memory = NSCache<NSString, UIImage>()

    private init() {
        dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MapThumbs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    /// 경로가 없으면 nil → 뷰에서 플레이스홀더 처리
    func thumbnail(for workout: RunWorkout, size: CGSize, dark: Bool) async -> UIImage? {
        let points = workout.routePoints
        guard points.count > 1 else { return nil }

        let key = "\(workout.hkUUID.uuidString)-\(Int(size.width))x\(Int(size.height))-\(dark ? "d" : "l")"
        if let img = memory.object(forKey: key as NSString) { return img }

        let file = dir.appendingPathComponent(key + ".png")
        if let data = try? Data(contentsOf: file), let img = UIImage(data: data) {
            memory.setObject(img, forKey: key as NSString)
            return img
        }

        guard let img = await render(points: points, size: size, dark: dark) else { return nil }
        memory.setObject(img, forKey: key as NSString)
        try? img.pngData()?.write(to: file)
        return img
    }

    private func render(points: [RoutePoint], size: CGSize, dark: Bool) async -> UIImage? {
        let coords = points.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }

        var rect = MKMapRect.null
        for c in coords {
            let p = MKMapPoint(c)
            rect = rect.union(MKMapRect(x: p.x, y: p.y, width: 0, height: 0))
        }
        let padded = rect.insetBy(
            dx: -(rect.size.width * 0.3 + 800),
            dy: -(rect.size.height * 0.3 + 800)
        )

        let options = MKMapSnapshotter.Options()
        options.mapRect = padded
        options.size = size
        options.showsBuildings = false
        options.pointOfInterestFilter = .excludingAll
        options.traitCollection = UITraitCollection(userInterfaceStyle: dark ? .dark : .light)

        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }

        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            snapshot.image.draw(at: .zero)
            let path = UIBezierPath()
            for (i, c) in coords.enumerated() {
                let pt = snapshot.point(for: c)
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            path.lineWidth = max(2.5, size.width / 44)
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            UIColor(red: 200/255, green: 245/255, blue: 66/255, alpha: 1).setStroke()
            path.stroke()
        }
    }
}
