//import SwiftUI
//import SwiftData
//
//@main
//struct RunningRecordApp: App {
//    let container: ModelContainer = {
//        do {
//            return try ModelContainer(for: Shoe.self, RunWorkout.self)
//        } catch {
//            fatalError("SwiftData 컨테이너 생성 실패: \(error)")
//        }
//    }()
//
//    var body: some Scene {
//        WindowGroup {
//            RootView()
//                .tint(Theme.accent)
//        }
//        .modelContainer(container)
//    }
//}
