import SwiftUI
import UIKit

struct IdentifiableImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct ImageCropSheet: View {
    let originalImage: UIImage
    var onCrop: (Data) -> Void
    var onCancel: () -> Void
    
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    
    private let cropSize = CGSize(width: 280, height: 280)
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                
                GeometryReader { geo in
                    let containerSize = geo.size
                    
                    // 배경 전체 및 이미지 렌더링
                    Image(uiImage: originalImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .scaleEffect(scale)
                        .offset(offset)
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    offset = CGSize(
                                        width: lastOffset.width + value.translation.width,
                                        height: lastOffset.height + value.translation.height
                                    )
                                }
                                .onEnded { _ in
                                    lastOffset = offset
                                }
                        )
                        .gesture(
                            MagnificationGesture()
                                .onChanged { value in
                                    scale = lastScale * value
                                }
                                .onEnded { _ in
                                    // 축소 제한 (1.0 미만 방지)
                                    if scale < 1.0 {
                                        withAnimation(.spring()) {
                                            scale = 1.0
                                        }
                                    }
                                    lastScale = scale
                                }
                        )
                    
                    // 크롭 마스크 오버레이 (Canvas를 사용하여 둥근 사각형 크롭 영역을 투명하게 뚫음)
                    Canvas { context, size in
                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(0.5)))
                        
                        let cropRect = CGRect(
                            x: (size.width - cropSize.width) / 2,
                            y: (size.height - cropSize.height) / 2,
                            width: cropSize.width,
                            height: cropSize.height
                        )
                        context.blendMode = .clear
                        context.fill(Path(roundedRect: cropRect, cornerRadius: 24, style: .continuous), with: .color(.black))
                    }
                    .allowsHitTesting(false)
                    
                    // 가이드 테두리
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Theme.accent, lineWidth: 2)
                        .frame(width: cropSize.width, height: cropSize.height)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .allowsHitTesting(false)
                }
                
                // 하단 줌/이동 안내 팁
                VStack {
                    Spacer()
                    Text("두 손가락으로 확대/축소하고 드래그하여 맞추세요.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.gray)
                        .padding(.bottom, 20)
                }
            }
            .navigationTitle("이미지 자르기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        onCancel()
                    }
                    .foregroundStyle(.white)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") {
                        performCrop()
                    }
                    .foregroundStyle(Theme.accent)
                    .font(.system(size: 16, weight: .bold))
                }
            }
        }
    }
    
    private func performCrop() {
        // 크롭 연산
        let containerSize = CGSize(width: UIScreen.main.bounds.width, height: UIScreen.main.bounds.height)
        
        // 이미지 비율 구하기
        let imageSize = originalImage.size
        let aspectWidth = containerSize.width / imageSize.width
        let aspectHeight = containerSize.height / imageSize.height
        let minAspect = min(aspectWidth, aspectHeight)
        
        // 뷰 상의 이미지 크기
        let displayWidth = imageSize.width * minAspect
        let displayHeight = imageSize.height * minAspect
        
        // 확대 후의 크기
        let zoomedWidth = displayWidth * scale
        let zoomedHeight = displayHeight * scale
        
        // 크롭 영역 원점 구하기 (points 기준)
        let xInPoints = (zoomedWidth - cropSize.width) / 2 - offset.width
        let yInPoints = (zoomedHeight - cropSize.height) / 2 - offset.height
        
        // points -> image pixels 변환 비율
        let ptsToPixels = imageSize.width / zoomedWidth
        
        let cropRect = CGRect(
            x: xInPoints * ptsToPixels,
            y: yInPoints * ptsToPixels,
            width: cropSize.width * ptsToPixels,
            height: cropSize.height * ptsToPixels
        )
        
        guard let cgImage = originalImage.cgImage?.cropping(to: cropRect) else {
            onCancel()
            return
        }
        
        let croppedUIImage = UIImage(cgImage: cgImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        if let data = croppedUIImage.jpegData(compressionQuality: 0.8) {
            onCrop(data)
        } else {
            onCancel()
        }
    }
}
