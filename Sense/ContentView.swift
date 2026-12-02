import SwiftUI
import Observation
import FoundationModels

struct ContentView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("healthy.selectedFeeling") private var selectedFeeling = 2
    @AppStorage("healthy.feelingCheckInTimestamp") private var feelingCheckInTimestamp = 0.0
    @State private var selectedTab = AppTab.today
    @State private var navigationState = AppNavigationState()
    @State private var isShowingSettings = false
    @State private var isHeaderCompact = false
    @AppStorage("healthy.appearance") private var appearance = "system"
    @AppStorage("healthy.accentColor") private var accentColor = "red"
    @AppStorage(SenseLanguage.preferenceKey) private var appLanguage = "system"
    @AppStorage("healthy.introductionCompleted") private var introductionCompleted = false
    @State private var aiAvailability = SystemLanguageModel.default.availability

    var body: some View {
        Group {
            if case .available = aiAvailability {
                if introductionCompleted {
                    appTabs
                } else {
                    IntroductionView {
                        withAnimation(reduceMotion ? nil : .smooth(duration: 0.45)) {
                            introductionCompleted = true
                        }
                    }
                }
            } else {
                AppleIntelligenceRequiredView(availability: aiAvailability) {
                    refreshAIAvailability()
                }
            }
        }
        .tint(SensePalette.accent)
        .transaction { transaction in
            if reduceMotion {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: accentColor)
        .preferredColorScheme(colorScheme)
        .environment(\.locale, appLocale)
        .environment(navigationState)
        .task { ICloudSettingsSync.shared.start() }
        .task { await SleepAlarmService.removeLegacyWakeNotifications() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshAIAvailability() }
        }
    }

    private func refreshAIAvailability() {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            aiAvailability = SystemLanguageModel.default.availability
        }
    }

    @ViewBuilder
    private var appTabs: some View {
        nativeTabWorkspace
            .settingsSheet(isPresented: $isShowingSettings)
            .sensoryFeedback(.selection, trigger: selectedTab)
    }

    #if os(iOS)
    private var nativeTabWorkspace: some View {
        TabView(selection: $selectedTab) {
            Tab(SenseLanguage.text("Heute"), systemImage: "sun.max", value: .today) {
                todayView
            }
            Tab(SenseLanguage.text("Daten"), systemImage: "chart.xyaxis.line", value: .data) {
                DataOverviewView(isActive: selectedTab == .data)
            }
            Tab(SenseLanguage.text("Training"), systemImage: "figure.run", value: .training) {
                TrainingView(isActive: selectedTab == .training)
            }
            Tab(SenseLanguage.text("Trinken"), systemImage: "drop.fill", value: .nutrition) {
                FoodDiaryView()
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .defaultAdaptableTabBarPlacement(.tabBar)
        .defaultTabBarPlacement(.tabBar)
        .toolbar(navigationState.isTabBarHidden ? .hidden : .visible, for: .tabBar)
    }
    #endif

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

    private var todayView: some View {
        NavigationStack {
            ZStack {
                TodayNatureBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        DashboardHeader(isCompact: isHeaderCompact) { isShowingSettings = true }
                        DailyRecommendation(selectedFeeling: selectedFeeling, isActive: selectedTab == .today)
                        HealthTrendsSection(isActive: selectedTab == .today)
                        HealthMetricsSection(isActive: selectedTab == .today)
                        DuoAdaptiveColumns(spacing: 18) {
                            SleepPlanCard()
                        } trailing: {
                            VStack(alignment: .leading, spacing: 10) {
                                todaySectionTitle("Check-in")
                                FeelingCheckIn(
                                    selectedFeeling: $selectedFeeling,
                                    lastCheckInTimestamp: $feelingCheckInTimestamp
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    // Keep the final cards clear of the tab bar on compact and expanded displays.
                    .padding(.bottom, horizontalSizeClass == .regular ? 24 : 112)
                    .frame(maxWidth: horizontalSizeClass == .regular ? 1120 : 680)
                    .frame(maxWidth: .infinity)
                }
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y > 32
                } action: { _, isScrolled in
                    guard isHeaderCompact != isScrolled else { return }
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) {
                        isHeaderCompact = isScrolled
                    }
                }
                .scrollEdgeEffectStyle(.soft, for: .top)
                .scrollEdgeEffectStyle(.soft, for: .bottom)
            }
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
        }
    }

    private func todaySectionTitle(_ title: String, detail: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(SenseLanguage.text(title))
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
            Spacer(minLength: 8)
            if let detail {
                Text(SenseLanguage.text(detail))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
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
