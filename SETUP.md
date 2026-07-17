# RunningRecord — Xcode 세팅 가이드

디자인 브리프 + `Run Mileage Tracker.dc.html` 프로토타입을 그대로 옮긴 iOS 네이티브 앱.
Xcode 26.6 / iOS 26 기준. 서버 없음, 100% 온디바이스 (SwiftData + HealthKit).

## 1. 열기

저장소 루트의 `RunningRecord.xcodeproj`를 열면 끝. 프로젝트/타겟 설정(HealthKit capability, Background Delivery entitlement, Info.plist 권한 문구)이 전부 저장소에 포함되어 있어 별도 세팅이 필요 없다.

- Signing & Capabilities에서 **팀만 본인 것으로** 바꾸면 실기기 빌드 가능
- Minimum Deployment: **iOS 26**

## 2. 디렉토리 구조

폴더 동기화 그룹(File System Synchronized Group)이라 파일을 추가하면 자동으로 타겟에 포함된다.

```
Running-Record/
├── RunningRecord.xcodeproj
└── RunningRecord/
    ├── App/        앱 엔트리(RunningRecordApp), 탭 루트(RootView), 테마·포매터(Theme)
    ├── Models/     SwiftData 모델(Models), 기간 집계·스트릭(PeriodStats)
    ├── Services/   HealthKit 연동, 지도 스냅샷 캐시, Supabase 동기화
    ├── Views/      홈·운동 목록·운동 상세·풀스크린 지도·신발장·시트·온보딩·공유 카드
    ├── Assets.xcassets
    └── RunningRecord.entitlements  (healthkit + background-delivery)
```

## 3. 실행

- **실기기 권장.** 경로(지도)·심박수는 Apple Watch/실기기 러닝 기록에서만 나옴
- 시뮬레이터로 볼 땐: 건강 앱 열고 → 활동 → 운동 데이터를 수동 추가하면 목록/통계는 확인 가능 (지도 썸네일은 플레이스홀더로 표시)
- 첫 실행 흐름: 온보딩 1장(권한) → 2장(기본 신발 등록) → 홈

## 동작 방식 (브리프 반영 사항)

- **동기화 배너 없음**: `HKObserverQuery` + `enableBackgroundDelivery(.immediate)`로 새 러닝이 백그라운드에서 미리 들어옴. 당겨서 새로고침도 지원
- **즉시 렌더**: SwiftData 로컬 캐시를 먼저 그리고 앵커 쿼리 델타만 조용히 삽입
- **지도 썸네일**: 셀은 전부 `MKMapSnapshotter` 정적 이미지 + 메모리/디스크 캐시. 라이브 지도는 상세 화면 한 곳뿐 (인터랙션 꺼짐)
- **기본 신발 자동 할당**: 새 운동이 들어오면 기본 신발에 자동 배정, 목록에서 칩 탭 → 미디엄 시트 원탭 변경 (성공 햅틱)
- **신발 수명 게이지**: 70% 미만 초록 → 90% 미만 노랑 → 이후 빨강
- **탭바**: 시스템 TabView 그대로 → iOS 26 Liquid Glass 자동. `.tabBarMinimizeBehavior(.onScrollDown)` 적용
- **숫자**: 전부 tabular figures(`monospacedDigit`), 히어로 숫자는 SF Rounded + `contentTransition(.numericText())`

## 알려진 조정 포인트

- iOS 18~25도 지원하려면: `RootView.swift`의 `.tabBarMinimizeBehavior`, `RunsListView`·`ShoesView`의 `.navigationSubtitle` 세 줄만 지우면 됨
- 신발 삭제 시 러닝 기록은 유지되고 할당만 해제됨 (SwiftData nullify 기본 규칙)
