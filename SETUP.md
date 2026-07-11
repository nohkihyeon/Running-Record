# RunningRecord — Xcode 세팅 가이드

디자인 브리프 + `Run Mileage Tracker.dc.html` 프로토타입을 그대로 옮긴 iOS 네이티브 앱.
Xcode 26.6 / iOS 26 기준. 서버 없음, 100% 온디바이스 (SwiftData + HealthKit).

## 1. 프로젝트 생성

1. Xcode → **File → New → Project → iOS → App**
2. Product Name: `RunningRecord` / Interface: **SwiftUI** / Language: **Swift** / Storage: **None** (SwiftData 체크 안 함 — 코드에서 직접 설정)
3. Minimum Deployment: **iOS 26.0**

## 2. 파일 추가

1. 자동 생성된 `ContentView.swift`와 `RunningRecordApp.swift`를 **삭제**
2. 이 폴더의 `RunningRecord/` 안 Swift 파일 13개를 전부 프로젝트 네비게이터로 드래그
   (Copy items if needed 체크, 타겟 체크 확인)

| 파일 | 역할 |
|---|---|
| RunningRecordApp.swift | 앱 엔트리 + SwiftData 컨테이너 |
| RootView.swift | 3탭 구조 + 온보딩 분기 |
| Models.swift | Shoe / RunWorkout SwiftData 모델 |
| Theme.swift | 볼트 그린 액센트, 카드 스타일, 포매터 |
| HealthKitManager.swift | 앵커 쿼리 + 백그라운드 딜리버리 + 심박/경로 |
| MapSnapshotService.swift | 지도 썸네일 스냅샷 + 디스크 캐시 |
| PeriodStats.swift | 7일/30일/월/연 집계 + 스트릭 |
| Components.swift | 신발 칩, 썸네일, 지표 그리드, 게이지 등 |
| HomeView.swift | 홈 대시보드 |
| RunsListView.swift | 운동 목록 |
| WorkoutDetailView.swift | 운동 상세 (구간/심박/고도) |
| ShoesView.swift | 신발장 + 등록 시트 |
| ShoeAssignSheet.swift / ProfileSheet.swift / OnboardingView.swift | 시트·온보딩 |

## 3. Capabilities

타겟 → **Signing & Capabilities → + Capability → HealthKit** 추가 후:

- ✅ **Background Delivery** 체크 (필수 — 앱 열기 전 백그라운드 동기화의 핵심)

## 4. Info.plist

타겟 → Info 탭에 키 추가:

| Key | Value |
|---|---|
| `NSHealthShareUsageDescription` | 러닝 기록(거리·시간·심박수·경로)을 자동으로 가져오기 위해 건강 데이터 읽기 권한이 필요합니다. |

## 5. 실행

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
