import SwiftUI
import FirebaseCore
import GoogleMobileAds
import SwiftData

@main
struct SendadvApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var isSplashDone = false
    @State private var isSetupDone = false
    @Environment(\.scenePhase) private var scenePhase
    
    // SceneDelegate의 기능을 SwiftUI ObservableObject로 마이그레이션
    @StateObject private var adManager = SwiftUIAdManager()
    @StateObject private var reviewManager = ReviewManager()
    @StateObject private var analyticsManager = AnalyticsManager()

    init() {
        Self.configureFirebaseIfNeeded()
    }
    
    var body: some Scene {
        WindowGroup {
            TranslationScreen()
            .environmentObject(adManager)
            .environmentObject(reviewManager)
            .environmentObject(analyticsManager)
            .onAppear {
                setupAds()
            }
            .onChange(of: scenePhase) { oldPhase, newPhase in
                handleScenePhaseChange(from: oldPhase, to: newPhase)
            }
        }
        .modelContainer(for: TranslationEntry.self)
    }
    
    static func configureFirebaseIfNeeded() {
        guard FirebaseApp.app() == nil else {
            return
        }
        FirebaseApp.configure()
    }

    private func setupAds() {
        guard !isSetupDone else {
            return
        }
        guard !SwiftUIAdManager.isDisabled else {
            isSetupDone = true
            return
        }

        MobileAds.shared.start { [weak adManager] status in
            guard let adManager = adManager else { return }
            
            adManager.setup()
            
            MobileAds.shared.requestConfiguration.testDeviceIdentifiers = ["8a00796a760e384800262e0b7c3d08fe"]

            adManager.prepare(interstitialUnit: .full, interval: 60.0)
        #if DEBUG
            adManager.prepare(openingUnit: .launch, interval: 60.0)
        #else
            adManager.prepare(interstitialUnit: .full, interval: 60.0 * 60)
            adManager.prepare(openingUnit: .launch, interval: 60.0 * 5)
        #endif
            adManager.prepare(rewardUnit: .rewarded)
            adManager.canShowFirstTime = true
        }
        
        isSetupDone = true
    }
    
    private func handleScenePhaseChange(from oldPhase: ScenePhase, to newPhase: ScenePhase) {
        switch newPhase {
        case .active:
            handleAppDidBecomeActive()
        case .inactive:
            // 앱이 비활성화될 때의 처리
            break
        case .background:
            // 앱이 백그라운드로 갈 때의 처리
            break
        @unknown default:
            break
        }
    }
    
	private func handleAppDidBecomeActive() {
		print("scene become active")
		Task { @MainActor in
			defer {
				LSDefaults.increaseLaunchCount()
			}

			guard !SwiftUIAdManager.isDisabled else {
				checkPendingReview()
				return
			}

			adManager.refreshAdFreeStatus()

			if !adManager.isAdFree {
				await adManager.show(unit: .launch)
			}
			checkPendingReview()
		}
	}

    private func checkPendingReview() {
        guard LSDefaults.pendingReviewRequest else { return }
        LSDefaults.pendingReviewRequest = false
        reviewManager.show()
    }
}
