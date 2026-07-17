# 🏃‍♂️ RunningRecord

**RunningRecord**는 디자인 브리프의 사용자 경험과 프로토타입 설계를 기반으로 구현된 **SwiftUI 네이티브 iOS 러닝 마일리지 트래커 앱**입니다.   
서버 없이 **100% 온디바이스(SwiftData + HealthKit)**로 동작하며, 사용자의 러닝 페이스, 심박수, 케이던스, 경로 데이터 등 종합적인 분석과 더불어 **신발별 누적 마일리지(수명) 관리** 기능을 제공합니다.

---

## 📸 스크린샷

| 1. 활동 대시보드 | 2. 러닝 기록 목록 | 3. 신발장 관리 |
| :---: | :---: | :---: |
| <img src="Screenshots/screenshot_1.png" width="250"> | <img src="Screenshots/screenshot_2.png" width="250"> | <img src="Screenshots/screenshot_3.png" width="250"> |
| 누적 거리, 차트, 스트릭 & 레벨 | 간편한 러닝 이력 조회 및 신발 매핑 | 등록된 러닝 슈즈 정보 및 수명 게이지 |

---

## ✨ 핵심 기능

1. **HealthKit 백그라운드 딜리버리 및 자동 동기화**
   - 별도의 동기화 배너나 대기 시간 없이, Apple Watch나 건강 앱에 새 러닝 데이터가 기록되면 `HKObserverQuery`와 백그라운드 딜리버리를 통해 앱 실행 시 자동으로 즉각 반영됩니다.
   - 수동 동기화를 위한 **당겨서 새로고침(Pull-to-Refresh)** 기능도 함께 지원합니다.

2. **온디바이스 SwiftData 로컬 캐시**
   - 네트워크 연결 여부에 구애받지 않고 로컬에 캐시된 러닝 데이터를 즉시 렌더링하며, 건강 데이터 변경 사항은 앵커 쿼리를 통해 효율적으로 부분 업데이트됩니다.

3. **신발 마일리지 트래킹 및 수명 경고 시스템**
   - 새 운동 기록이 동기화되면 사전에 지정된 **기본 신발(Default Shoe)에 마일리지가 자동으로 누적**됩니다.
   - 러닝 기록 목록에서 칩을 탭하면, 간편하게 해당 러닝에 사용한 신발을 변경할 수 있습니다.
   - 각 신발의 누적 마일리지에 따라 **수명 경고 게이지**를 다이나믹하게 표시합니다:
     - 🟢 **70% 미만**: 안전 (초록색)
     - 🟡 **90% 미만**: 경고 (노란색)
     - 🔴 **90% 이상**: 교체 요망 (빨간색)

4. **정적 지도 썸네일 캐싱 (MapSnapshotService)**
   - 셀 목록에서는 무거운 라이브 지도 대신 `MKMapSnapshotter`를 활용한 정적 이미지 썸네일을 렌더링하고, 메모리 및 디스크 캐시를 통해 스크롤 시 부드러운 프레임 레이트를 유지합니다. 라이브 지도는 상세 화면에서만 렌더링됩니다.

5. **게이미피케이션 요소 (스트릭 & 레벨)**
   - **주간 스트릭(Streak)**: 매주 연속으로 러닝을 지속한 주차를 불꽃 아이콘과 함께 직관적으로 추적합니다.
   - **누적 레벨**: 1,000km 누적 달성 시마다 레벨이 상승하여 러닝 의욕을 북돋아 줍니다.

6. **모던 iOS 디자인 및 최신 타이포그래피**
   - **Liquid Glass TabBar**: 스크롤 다운 시 자동으로 바가 최소화되는 모던 탭바 동작을 지원합니다.
   - **SF Rounded & Tabular Figures**: 페이스, 시간, 거리 등 주요 데이터 숫자는 고정폭 서체(`monospacedDigit()`) 및 SF Rounded를 적용하여 가독성을 높이고, 숫자가 바뀔 때 자연스러운 트랜지션 애니메이션을 연출합니다.

---

## 🛠 기술 스택

- **Language**: Swift 6.0
- **Framework**: SwiftUI
- **Database**: SwiftData (Local 100% On-device)
- **Data Integration**: HealthKit (Background Delivery)
- **Map Utility**: MapKit (`MKMapSnapshotter`)
- **Compatibility**: iOS 26.0+ (iOS 18~25 호환 시 일부 레이아웃 코드 조정 필요)

---

## 🚀 프로젝트 설정 및 빌드 방법

Xcode 세팅 및 HealthKit Capabilities 연동에 관한 상세 내용은 아래 가이드 문서를 확인해 주세요.

👉 **[Xcode 프로젝트 세팅 가이드 (SETUP.md)](SETUP.md)**

1. **Signing & Capabilities**: Xcode Target에서 `HealthKit`을 추가하고 `Background Delivery`를 반드시 활성화해야 합니다.
2. **Info.plist**: 건강 데이터 조회 권한 목적 메시지(`NSHealthShareUsageDescription`)가 설정되어야 합니다.
3. **실기기 실행 권장**: GPS 경로 및 심박수, 센서 데이터는 실기기(iPhone + Apple Watch) 기록을 통해 테스트할 때 가장 잘 작동합니다. 시뮬레이터에서는 건강 앱을 통해 가상 데이터를 추가하여 테스트할 수 있습니다.
