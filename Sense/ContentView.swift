import SwiftUI
import Observation

struct ContentView: View {
    @AppStorage("healthy.selectedFeeling") private var selectedFeeling = 2
    @AppStorage("healthy.feelingCheckInTimestamp") private var feelingCheckInTimestamp = 0.0
    @State private var selectedTab = AppTab.today
    @State private var navigationState = AppNavigationState()
    @State private var isShowingSettings = false
    @AppStorage("healthy.appearance") private var appearance = "system"
    @AppStorage("healthy.accentColor") private var accentColor = "blue"
    @AppStorage(SenseLanguage.preferenceKey) private var appLanguage = "system"
    @AppStorage("healthy.introductionCompleted") private var introductionCompleted = false
    @AppStorage("healthy.lastSeenBuild") private var lastSeenBuild = ""
    @State private var isShowingWhatsNew = false

    var body: some View {
        Group {
            if introductionCompleted {
                ZStack {
                    tabContent(.today) { todayView }
                    tabContent(.data) { DataOverviewView(isActive: selectedTab == .data) }
                    tabContent(.training) { TrainingView(isActive: selectedTab == .training) }
                    tabContent(.nutrition) { FoodDiaryView() }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if !navigationState.isTabBarHidden {
                        TeslaBottomNavigation(selection: $selectedTab)
                    }
                }
            } else {
                IntroductionView {
                    withAnimation(.smooth(duration: 0.45)) {
                        introductionCompleted = true
                    }
                }
            }
        }
        .tint(SensePalette.accent)
        .animation(.easeInOut(duration: 0.2), value: accentColor)
        .preferredColorScheme(colorScheme)
        .environment(\.locale, appLocale)
        .environment(navigationState)
        .sheet(isPresented: $isShowingWhatsNew) {
            WhatsNewView(release: SenseReleaseHistory.latest)
        }
        .task { checkForAppUpdate() }
        .task { await SleepAlarmService.removeLegacyWakeNotifications() }
    }

    private func tabContent<Content: View>(_ tab: AppTab, @ViewBuilder view: () -> Content) -> some View {
        view()
            .opacity(selectedTab == tab ? 1 : 0)
            .allowsHitTesting(selectedTab == tab)
            .accessibilityHidden(selectedTab != tab)
            .zIndex(selectedTab == tab ? 1 : 0)
    }

    private var colorScheme: ColorScheme? {
        switch appearance {
        case "hell": .light
        case "system": nil
        default: .dark
        }
    }

    private var appLocale: Locale {
        Locale(identifier: appLanguage == "system"
               ? SenseLanguage.deviceLanguageCode
               : appLanguage)
    }

    private func checkForAppUpdate() {
        let installedBuild = "\(SenseReleaseHistory.currentVersion)-\(SenseReleaseHistory.currentBuild)"
        if lastSeenBuild.isEmpty {
            lastSeenBuild = installedBuild
            // Show this release once to existing users who are upgrading from before
            // the release-history feature was introduced. Fresh installs see onboarding.
            isShowingWhatsNew = introductionCompleted
        } else if lastSeenBuild != installedBuild {
            lastSeenBuild = installedBuild
            isShowingWhatsNew = introductionCompleted
        }
    }

    private var todayView: some View {
        NavigationStack {
            ZStack {
                SensePalette.background.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        DashboardHeader { isShowingSettings = true }
                        DailyRecommendation(selectedFeeling: selectedFeeling, isActive: selectedTab == .today)
                        SleepPlanCard()
                        FeelingCheckIn(
                            selectedFeeling: $selectedFeeling,
                            lastCheckInTimestamp: $feelingCheckInTimestamp
                        )
                        HealthMetricsSection(isActive: selectedTab == .today)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    // Extra scroll room lets the final health cards clear the custom tab bar.
                    .padding(.bottom, 112)
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                }
            }
            .settingsSheet(isPresented: $isShowingSettings)
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

@MainActor
@Observable
final class AppNavigationState {
    private var visibleSettingsScreens: Set<UUID> = []
    private var visibleChatScreens: Set<UUID> = []

    var isTabBarHidden: Bool { !visibleSettingsScreens.isEmpty || !visibleChatScreens.isEmpty }

    func setSettingsScreen(_ id: UUID, visible: Bool) {
        if visible { visibleSettingsScreens.insert(id) }
        else { visibleSettingsScreens.remove(id) }
    }

    func setChatScreen(_ id: UUID, visible: Bool) {
        if visible { visibleChatScreens.insert(id) }
        else { visibleChatScreens.remove(id) }
    }
}

enum AppTab: Hashable {
    case today
    case data
    case training
    case nutrition
}

#Preview {
    ContentView()
}
