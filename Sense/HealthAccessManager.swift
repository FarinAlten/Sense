import Foundation
import HealthKit
import Observation

struct HealthSamplePoint: Identifiable, Sendable {
    let id: UUID
    let date: Date
    let value: Double
}

struct HealthPersonalDetails: Sendable {
    var dateOfBirth: Date?
    var biologicalSex: String?
}

struct HealthSnapshot: Sendable {
    var sleepHours: Double?
    var sleepPhases: [HealthSleepPhase] = []
    var hrvMilliseconds: Double?
    var restingHeartRate: Double?
    var heartRate: Double?
    var walkingHeartRate: Double?
    var oxygenSaturation: Double?
    var steps: Double?
    var walkingDistanceMeters: Double?
    var activeEnergyKilocalories: Double?
    var exerciseMinutes: Double?
    var standHours: Double?
    var activitySummary: HealthActivitySummary?
    var flights: Double?
    var mindfulMinutes: Double?
    var bodyMassKilograms: Double?
    var bodyFatPercentage: Double?
    var heightMeters: Double?
    var history: [HealthMetric: [HealthSamplePoint]] = [:]
    var catalogHistory: [String: [HealthSamplePoint]] = [:]
    var workouts: [HealthWorkout] = []
    var foods: [HealthFoodEntry] = []
    var lastUpdated: Date?
}

struct HealthActivitySummary: Sendable {
    let moveKilocalories: Double
    let moveGoalKilocalories: Double
    let exerciseMinutes: Double
    let exerciseGoalMinutes: Double
    let standHours: Double
    let standGoalHours: Double
}

struct HealthWorkout: Identifiable, Sendable {
    let id: UUID
    let name: String
    let startDate: Date
    let durationMinutes: Double
    let distanceMeters: Double?
    let energyKilocalories: Double?
}

struct HealthFoodEntry: Identifiable, Sendable {
    let id: UUID
    let name: String
    let date: Date
    let energyKilocalories: Double?
    let carbohydratesGrams: Double?
    let proteinGrams: Double?
    let fatGrams: Double?
}

enum HealthSleepStage: String, Sendable {
    case inBed, awake, unspecified, core, deep, rem, other

    init(healthValue: Int) {
        switch healthValue {
        case HKCategoryValueSleepAnalysis.inBed.rawValue: self = .inBed
        case HKCategoryValueSleepAnalysis.awake.rawValue: self = .awake
        case HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue: self = .unspecified
        case HKCategoryValueSleepAnalysis.asleepCore.rawValue: self = .core
        case HKCategoryValueSleepAnalysis.asleepDeep.rawValue: self = .deep
        case HKCategoryValueSleepAnalysis.asleepREM.rawValue: self = .rem
        default: self = .other
        }
    }

    var title: String {
        switch self {
        case .inBed: "Im Bett"
        case .awake: "Wach"
        case .unspecified: "Schlaf"
        case .core: "Kernschlaf"
        case .deep: "Tiefschlaf"
        case .rem: "REM-Schlaf"
        case .other: "Weitere Phase"
        }
    }
}

struct HealthSleepPhase: Identifiable, Sendable {
    let id: UUID
    let stage: HealthSleepStage
    let startDate: Date
    let endDate: Date
    var durationMinutes: Double { endDate.timeIntervalSince(startDate) / 60 }
}

private struct HealthSleepResult: Sendable {
    let hours: Double?
    let phases: [HealthSleepPhase]
}

private let asleepSleepStageValues: Set<Int> = [
    HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
    HKCategoryValueSleepAnalysis.asleepCore.rawValue,
    HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
    HKCategoryValueSleepAnalysis.asleepREM.rawValue
]

private struct SleepInterval: Sendable {
    var start: Date
    var end: Date
}

private struct SleepSessionSummary: Sendable {
    let start: Date
    let end: Date
    let duration: TimeInterval
}

private func mergedAsleepIntervals(_ samples: [HKCategorySample]) -> [SleepInterval] {
    let intervals = samples
        .filter { asleepSleepStageValues.contains($0.value) && $0.endDate > $0.startDate }
        .map { SleepInterval(start: $0.startDate, end: $0.endDate) }
        .sorted { $0.start < $1.start }

    guard var current = intervals.first else { return [] }
    var merged: [SleepInterval] = []
    for interval in intervals.dropFirst() {
        if interval.start <= current.end {
            current.end = max(current.end, interval.end)
        } else {
            merged.append(current)
            current = interval
        }
    }
    merged.append(current)
    return merged
}

private func mergedSleepDuration(_ samples: [HKCategorySample]) -> TimeInterval {
    mergedAsleepIntervals(samples).reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
}

private func latestSleepSession(_ samples: [HKCategorySample]) -> SleepSessionSummary? {
    let intervals = mergedAsleepIntervals(samples)
    guard let first = intervals.first else { return nil }

    var start = first.start
    var end = first.end
    var duration = first.end.timeIntervalSince(first.start)
    let awakeGapLimit: TimeInterval = 2 * 60 * 60

    for interval in intervals.dropFirst() {
        if interval.start.timeIntervalSince(end) <= awakeGapLimit {
            duration += interval.end.timeIntervalSince(interval.start)
            end = interval.end
        } else {
            start = interval.start
            end = interval.end
            duration = interval.end.timeIntervalSince(interval.start)
        }
    }
    return SleepSessionSummary(start: start, end: end, duration: duration)
}

enum HealthMetric: String, CaseIterable, Sendable {
    case sleep, hrv, restingHeartRate, heartRate, walkingHeartRate, oxygenSaturation
    case steps, walkingDistance, activeEnergy, exercise, stand, flights, mindfulness
    case bodyMass, bodyFat, height
}

enum HealthAccessState: Equatable {
    case unavailable
    case ready
    case error(String)
}

@MainActor
@Observable
final class HealthAccessManager {
    static let shared = HealthAccessManager()

    private let store = HKHealthStore()
    @ObservationIgnored private var inFlightRefresh: Task<Void, Never>?
    @ObservationIgnored private var inFlightHistoryRefresh: Task<Void, Never>?
    @ObservationIgnored private var historyRefreshToken: UUID?
    @ObservationIgnored private var inFlightCatalogRefresh: Task<Void, Never>?
    @ObservationIgnored private var authorizationTask: Task<Void, Error>?
    @ObservationIgnored private var waterWriteAuthorizationTask: Task<Void, Error>?
    private(set) var snapshot = HealthSnapshot()
    private(set) var personalDetails = HealthPersonalDetails(dateOfBirth: nil, biologicalSex: nil)
    private(set) var state: HealthAccessState = HKHealthStore.isHealthDataAvailable() ? .ready : .unavailable
    private(set) var isLoading = false
    private(set) var isLoadingCatalog = false
    @ObservationIgnored private var catalogLoadedAt: Date?
    @ObservationIgnored private var nutritionCatalogLoadedAt: Date?
    @ObservationIgnored private var foodEntriesLoadedAt: Date?
    @ObservationIgnored private var historyLoadedAt: [HealthMetric: Date] = [:]

    private init() { }

    func requestReadAccess() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthAccessError.unavailable }

        if let authorizationTask {
            try await authorizationTask.value
        } else {
            let task = Task { @MainActor [store] in
                try await store.requestAuthorization(toShare: [], read: Self.readTypes)
            }
            authorizationTask = task
            do {
                try await task.value
                authorizationTask = nil
            } catch {
                authorizationTask = nil
                throw error
            }
        }

        // Reading permissions are requested separately from writing. This avoids
        // requesting a write type in the general Health connection flow.
        refreshPersonalDetails()
        Task { @MainActor [weak self] in
            await self?.refresh(force: true)
        }
    }

    func refreshPersonalDetails() {
        guard HKHealthStore.isHealthDataAvailable() else { return }

        let birthDate: Date? = {
            guard let components = try? store.dateOfBirthComponents() else { return nil }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .current
            return calendar.date(from: components)
        }()

        let sex: String? = { () -> String? in
            guard let biologicalSex = try? store.biologicalSex().biologicalSex else { return nil }
            switch biologicalSex {
            case .female: return "female"
            case .male: return "male"
            case .other: return "diverse"
            case .notSet: return nil
            @unknown default: return nil
            }
        }()

        personalDetails = HealthPersonalDetails(dateOfBirth: birthDate, biologicalSex: sex)
    }

    func saveWaterEntry(_ entry: NutritionEntry) async throws {
        guard entry.kind == .drink,
              entry.title == DrinkKind.water.rawValue,
              let amount = entry.amountMilliliters,
              amount > 0 else { return }
        guard HKHealthStore.isHealthDataAvailable() else { return }
        guard let waterType = HKObjectType.quantityType(forIdentifier: .dietaryWater) else {
            throw HealthAccessError.unavailable
        }

        try await requestWaterWriteAccess()
        try await saveWaterSample(entry, type: waterType)
        await syncWaterEntries(from: NutritionStore.load(), type: waterType)
    }

    /// Reads Sense's own water samples from HealthKit, which Apple can sync across devices.
    func senseWaterEntries(on date: Date) async throws -> [NutritionEntry] {
        guard HKHealthStore.isHealthDataAvailable(),
              let waterType = HKObjectType.quantityType(forIdentifier: .dietaryWater) else {
            throw HealthAccessError.unavailable
        }

        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let samples: [HKQuantitySample] = try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: waterType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]
            ) { _, results, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: results as? [HKQuantitySample] ?? [])
                }
            }
            store.execute(query)
        }

        return samples.compactMap { sample in
            guard let syncIdentifier = sample.metadata?[HKMetadataKeySyncIdentifier] as? String,
                  syncIdentifier.hasPrefix("sense.water."),
                  let id = UUID(uuidString: String(syncIdentifier.dropFirst("sense.water.".count))) else {
                return nil
            }
            return NutritionEntry(
                id: id,
                kind: .drink,
                title: DrinkKind.water.rawValue,
                detail: "",
                amountMilliliters: Int(sample.quantity.doubleValue(for: .literUnit(with: .milli)).rounded()),
                date: sample.startDate
            )
        }
    }

    func deleteSenseWaterEntry(_ entry: NutritionEntry) async throws {
        guard entry.kind == .drink, entry.title == DrinkKind.water.rawValue,
              let waterType = HKObjectType.quantityType(forIdentifier: .dietaryWater) else { return }
        let syncIdentifier = "sense.water.\(entry.id.uuidString)"
        let predicate = HKQuery.predicateForObjects(
            withMetadataKey: HKMetadataKeySyncIdentifier,
            allowedValues: [syncIdentifier]
        )
        let samples: [HKSample] = try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: waterType, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, results, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: results ?? [])
                }
            }
            store.execute(query)
        }
        guard !samples.isEmpty else { return }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            store.delete(samples) { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: HealthAccessError.saveFailed)
                }
            }
        }
    }

    private func requestWaterWriteAccess() async throws {
        guard let waterType = HKObjectType.quantityType(forIdentifier: .dietaryWater) else {
            throw HealthAccessError.unavailable
        }
        if let waterWriteAuthorizationTask {
            try await waterWriteAuthorizationTask.value
            return
        }
        let task = Task { @MainActor [store] in
            try await store.requestAuthorization(toShare: [waterType], read: [])
        }
        waterWriteAuthorizationTask = task
        do {
            try await task.value
            waterWriteAuthorizationTask = nil
        } catch {
            waterWriteAuthorizationTask = nil
            throw error
        }
    }

    private func saveWaterSample(_ entry: NutritionEntry, type: HKQuantityType) async throws {
        guard let amount = entry.amountMilliliters, amount > 0 else { return }
        let syncIdentifier = "sense.water.\(entry.id.uuidString)"
        if await hasWaterEntry(syncIdentifier: syncIdentifier, type: type) { return }

        let sample = HKQuantitySample(
            type: type,
            quantity: HKQuantity(unit: .literUnit(with: .milli), doubleValue: Double(amount)),
            start: entry.date,
            end: entry.date,
            metadata: [
                HKMetadataKeySyncIdentifier: syncIdentifier,
                HKMetadataKeySyncVersion: 1
            ]
        )
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            store.save(sample) { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: HealthAccessError.saveFailed)
                }
            }
        }
    }

    private func syncWaterEntries(from entries: [NutritionEntry], type: HKQuantityType) async {
        for entry in entries where entry.kind == .drink && entry.title == DrinkKind.water.rawValue {
            do {
                try await saveWaterSample(entry, type: type)
            } catch {
                // Keep the diary usable; a later Health authorization attempt can retry.
                continue
            }
        }
    }

    private func hasWaterEntry(syncIdentifier: String, type: HKQuantityType) async -> Bool {
        let predicate = HKQuery.predicateForObjects(
            withMetadataKey: HKMetadataKeySyncIdentifier,
            allowedValues: [syncIdentifier]
        )
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: 1, sortDescriptors: nil) { _, samples, _ in
                continuation.resume(returning: !(samples ?? []).isEmpty)
            }
            store.execute(query)
        }
    }

    func sleepPhases(for date: Date) async -> [HealthSleepPhase] {
        if Calendar.current.isDateInToday(date) { return snapshot.sleepPhases }
        return await querySleep(on: date).phases
    }

    func refresh(force: Bool = false) async {
        if !force, let lastUpdated = snapshot.lastUpdated, Date.now.timeIntervalSince(lastUpdated) < 300 { return }
        guard HKHealthStore.isHealthDataAvailable() else {
            state = .unavailable
            return
        }
        if let inFlightRefresh {
            await inFlightRefresh.value
            if !force { return }
        }
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.loadSnapshot()
        }
        inFlightRefresh = task
        await task.value
        inFlightRefresh = nil
    }

    private func loadSnapshot() async {
        isLoading = true
        defer { isLoading = false }
        async let sleep = querySleep()
        async let hrv = latestQuantity(.heartRateVariabilitySDNN, unit: .secondUnit(with: .milli))
        async let resting = latestQuantity(.restingHeartRate, unit: .count().unitDivided(by: .minute()))
        async let heartRate = latestQuantity(.heartRate, unit: .count().unitDivided(by: .minute()))
        async let walkingHeart = latestQuantity(.walkingHeartRateAverage, unit: .count().unitDivided(by: .minute()))
        async let oxygen = latestQuantity(.oxygenSaturation, unit: .percent())
        async let steps = aggregate(.stepCount, unit: .count())
        async let distance = aggregate(.distanceWalkingRunning, unit: .meter())
        async let energy = aggregate(.activeEnergyBurned, unit: .kilocalorie())
        async let exercise = aggregate(.appleExerciseTime, unit: .minute())
        async let stand = aggregate(.appleStandTime, unit: .minute())
        async let flights = aggregate(.flightsClimbed, unit: .count())
        async let mindfulness = aggregateCategory(.mindfulSession)
        async let bodyMass = latestQuantity(.bodyMass, unit: .gramUnit(with: .kilo))
        async let bodyFat = latestQuantity(.bodyFatPercentage, unit: .percent())
        async let height = latestQuantity(.height, unit: .meter())
        async let workouts = queryWorkouts()
        async let activitySummary = queryActivitySummary()
        let result = await (sleep, hrv, resting, heartRate, walkingHeart, oxygen, steps, distance,
                            energy, exercise, stand, flights, mindfulness, bodyMass, bodyFat, height, workouts, activitySummary)
        snapshot.sleepHours = result.0.hours
        snapshot.sleepPhases = result.0.phases
        snapshot.hrvMilliseconds = result.1
        snapshot.restingHeartRate = result.2
        snapshot.heartRate = result.3
        snapshot.walkingHeartRate = result.4
        snapshot.oxygenSaturation = result.5.map { $0 * 100 }
        snapshot.steps = result.6
        snapshot.walkingDistanceMeters = result.7
        snapshot.activeEnergyKilocalories = result.8
        snapshot.exerciseMinutes = result.9
        snapshot.standHours = result.10.map { $0 / 60 }
        snapshot.flights = result.11
        snapshot.mindfulMinutes = result.12
        snapshot.bodyMassKilograms = result.13
        snapshot.bodyFatPercentage = result.14.map { $0 * 100 }
        snapshot.heightMeters = result.15
        snapshot.workouts = result.16
        snapshot.activitySummary = result.17
        snapshot.lastUpdated = .now
        state = .ready

    }

    private func queryActivitySummary(for date: Date = .now) async -> HealthActivitySummary? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        var components = calendar.dateComponents([.era, .year, .month, .day], from: date)
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        let predicate = HKQuery.predicateForActivitySummary(with: components)

        return await withCheckedContinuation { continuation in
            let query = HKActivitySummaryQuery(predicate: predicate) { _, summaries, _ in
                guard let summary = summaries?.first else {
                    continuation.resume(returning: nil)
                    return
                }

                let exerciseGoal = summary.exerciseTimeGoal?.doubleValue(for: .minute())
                    ?? summary.appleExerciseTimeGoal.doubleValue(for: .minute())
                let standGoal = summary.standHoursGoal?.doubleValue(for: .count())
                    ?? summary.appleStandHoursGoal.doubleValue(for: .count())
                continuation.resume(returning: HealthActivitySummary(
                    moveKilocalories: summary.activeEnergyBurned.doubleValue(for: .kilocalorie()),
                    moveGoalKilocalories: summary.activeEnergyBurnedGoal.doubleValue(for: .kilocalorie()),
                    exerciseMinutes: summary.appleExerciseTime.doubleValue(for: .minute()),
                    exerciseGoalMinutes: exerciseGoal,
                    standHours: summary.appleStandHours.doubleValue(for: .count()),
                    standGoalHours: standGoal
                ))
            }
            store.execute(query)
        }
    }

    func refreshMetricHistories(for requestedMetrics: Set<HealthMetric> = Set(HealthMetric.allCases)) async {
        while true {
            if let inFlightHistoryRefresh {
                await inFlightHistoryRefresh.value
                continue
            }

            let now = Date.now
            let staleMetrics = Set(requestedMetrics.filter { metric in
                guard let loadedAt = historyLoadedAt[metric] else { return true }
                return now.timeIntervalSince(loadedAt) >= 900
            })
            guard !staleMetrics.isEmpty else { return }

            let token = UUID()
            historyRefreshToken = token
            let task = Task(priority: .utility) { @MainActor [weak self] in
                guard let self else { return }
                let histories = await self.loadMetricHistories(for: staleMetrics)
                self.snapshot.history.merge(histories) { _, refreshed in refreshed }
                let loadedAt = Date.now
                for metric in staleMetrics { self.historyLoadedAt[metric] = loadedAt }
                if self.historyRefreshToken == token {
                    self.inFlightHistoryRefresh = nil
                    self.historyRefreshToken = nil
                }
            }
            inFlightHistoryRefresh = task
            await task.value
            return
        }
    }

    private func loadMetricHistories(for requestedMetrics: Set<HealthMetric>) async -> [HealthMetric: [HealthSamplePoint]] {
        var histories: [HealthMetric: [HealthSamplePoint]] = [:]
        let metrics = HealthMetric.allCases.filter(requestedMetrics.contains)
        let batchSize = 4

        for startIndex in stride(from: 0, to: metrics.count, by: batchSize) {
            let batch = metrics.dropFirst(startIndex).prefix(batchSize)
            let tasks = batch.map { metric in
                Task { @MainActor [weak self] in
                    guard let self else { return (metric, [HealthSamplePoint]()) }
                    let points = (try? await self.history(for: metric, days: 180)) ?? []
                    return (metric, points)
                }
            }
            for task in tasks {
                let (metric, points) = await task.value
                histories[metric] = points
            }
            await Task.yield()
        }

        return histories
    }

    func refreshCatalog(force: Bool = false) async {
        if !force, let catalogLoadedAt, Date.now.timeIntervalSince(catalogLoadedAt) < 300 { return }
        guard HKHealthStore.isHealthDataAvailable() else { return }
        if let inFlightCatalogRefresh {
            await inFlightCatalogRefresh.value
            if !force { return }
        }
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.loadCatalog()
        }
        inFlightCatalogRefresh = task
        await task.value
        inFlightCatalogRefresh = nil
    }

    func refreshNutritionCatalog(force: Bool = false) async {
        if !force, let catalogLoadedAt, Date.now.timeIntervalSince(catalogLoadedAt) < 300 { return }
        if !force, let nutritionCatalogLoadedAt, Date.now.timeIntervalSince(nutritionCatalogLoadedAt) < 300 { return }
        guard HKHealthStore.isHealthDataAvailable() else { return }

        let visibleNutritionIDs: Set<String> = [
            "HKQuantityTypeIdentifierDietaryEnergyConsumed",
            "HKQuantityTypeIdentifierDietaryCarbohydrates",
            "HKQuantityTypeIdentifierDietaryProtein",
            "HKQuantityTypeIdentifierDietaryFatTotal",
            "HKQuantityTypeIdentifierDietaryFiber",
            "HKQuantityTypeIdentifierDietarySugar",
            "HKQuantityTypeIdentifierDietaryWater"
        ]
        var nutritionHistory: [String: [HealthSamplePoint]] = [:]
        for metric in HealthCatalogMetric.metrics(for: .nutrition) where visibleNutritionIDs.contains(metric.id) {
            guard let type = metric.type else { continue }
            nutritionHistory[metric.id] = await history(for: metric, type: type, days: 180)
        }
        snapshot.catalogHistory.merge(nutritionHistory) { _, latest in latest }
        nutritionCatalogLoadedAt = .now
    }

    func refreshFoodEntries(force: Bool = false) async {
        if !force, let foodEntriesLoadedAt, Date.now.timeIntervalSince(foodEntriesLoadedAt) < 300 { return }
        guard HKHealthStore.isHealthDataAvailable(),
              let type = HKObjectType.correlationType(forIdentifier: .food) else { return }

        let from = Calendar.current.date(byAdding: .day, value: -180, to: .now) ?? .distantPast
        let predicate = HKQuery.predicateForSamples(withStart: from, end: .now)
        let foodEntries: [HealthFoodEntry] = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: type,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]
            ) { _, samples, _ in
                let entries = (samples as? [HKCorrelation] ?? []).compactMap { correlation -> HealthFoodEntry? in
                    guard let name = correlation.metadata?[HKMetadataKeyFoodType] as? String,
                          !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                    var nutrients: [String: Double] = [:]
                    for sample in correlation.objects.compactMap({ $0 as? HKQuantitySample }) {
                        switch sample.quantityType.identifier {
                        case "HKQuantityTypeIdentifierDietaryEnergyConsumed":
                            nutrients[sample.quantityType.identifier] = sample.quantity.doubleValue(for: .kilocalorie())
                        case "HKQuantityTypeIdentifierDietaryCarbohydrates",
                             "HKQuantityTypeIdentifierDietaryProtein",
                             "HKQuantityTypeIdentifierDietaryFatTotal":
                            nutrients[sample.quantityType.identifier] = sample.quantity.doubleValue(for: .gram())
                        default:
                            continue
                        }
                    }
                    return HealthFoodEntry(
                        id: correlation.uuid,
                        name: name,
                        date: correlation.startDate,
                        energyKilocalories: nutrients["HKQuantityTypeIdentifierDietaryEnergyConsumed"],
                        carbohydratesGrams: nutrients["HKQuantityTypeIdentifierDietaryCarbohydrates"],
                        proteinGrams: nutrients["HKQuantityTypeIdentifierDietaryProtein"],
                        fatGrams: nutrients["HKQuantityTypeIdentifierDietaryFatTotal"]
                    )
                }
                continuation.resume(returning: entries)
            }
            store.execute(query)
        }
        snapshot.foods = foodEntries
        foodEntriesLoadedAt = .now
    }

    private func loadCatalog() async {
        isLoadingCatalog = true
        defer {
            isLoadingCatalog = false
            catalogLoadedAt = .now
        }
        for batchStart in stride(from: 0, to: HealthCatalogMetric.all.count, by: 6) {
            let batch = HealthCatalogMetric.all.dropFirst(batchStart).prefix(6)
            let jobs = batch.compactMap { metric -> Task<(String, [HealthSamplePoint]), Never>? in
                guard let type = metric.type else { return nil }
                return Task(priority: .utility) { @MainActor [weak self] in
                    guard let self else { return (metric.id, []) }
                    let points = await self.history(for: metric, type: type, days: 180)
                    return (metric.id, points)
                }
            }
            var batchResults: [String: [HealthSamplePoint]] = [:]
            for job in jobs {
                let (metricID, points) = await job.value
                batchResults[metricID] = points
            }
            snapshot.catalogHistory.merge(batchResults) { _, latest in latest }
            await Task.yield()
        }
    }

    private static var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = Set([
            HKObjectType.categoryType(forIdentifier: .sleepAnalysis),
            HKObjectType.categoryType(forIdentifier: .mindfulSession),
            HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN),
            HKObjectType.quantityType(forIdentifier: .heartRate),
            HKObjectType.quantityType(forIdentifier: .restingHeartRate),
            HKObjectType.quantityType(forIdentifier: .walkingHeartRateAverage),
            HKObjectType.quantityType(forIdentifier: .oxygenSaturation),
            HKObjectType.quantityType(forIdentifier: .stepCount),
            HKObjectType.quantityType(forIdentifier: .distanceWalkingRunning),
            HKObjectType.quantityType(forIdentifier: .activeEnergyBurned),
            HKObjectType.quantityType(forIdentifier: .appleExerciseTime),
            HKObjectType.quantityType(forIdentifier: .appleStandTime),
            HKObjectType.quantityType(forIdentifier: .flightsClimbed),
            HKObjectType.quantityType(forIdentifier: .bodyMass),
            HKObjectType.quantityType(forIdentifier: .bodyFatPercentage),
            HKObjectType.quantityType(forIdentifier: .height),
            HKObjectType.quantityType(forIdentifier: .dietaryWater)
        ].compactMap { $0 })
        types.formUnion(HealthCatalogMetric.all.compactMap(\.type))
        // HealthKit doesn't allow requesting read authorization for food
        // correlations. Including this type raises an Objective-C exception
        // during requestAuthorization instead of returning a Swift error.
        types.insert(HKObjectType.workoutType())
        types.insert(HKObjectType.activitySummaryType())
        if let dateOfBirth = HKObjectType.characteristicType(forIdentifier: .dateOfBirth) {
            types.insert(dateOfBirth)
        }
        if let biologicalSex = HKObjectType.characteristicType(forIdentifier: .biologicalSex) {
            types.insert(biologicalSex)
        }
        return types
    }

    private func latestQuantity(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { return nil }
        let predicate = HKQuery.predicateForSamples(withStart: .distantPast, end: .now)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: 1,
                                      sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]) { _, samples, _ in
                let value = (samples?.first as? HKQuantitySample)?.quantity.doubleValue(for: unit)
                continuation.resume(returning: value)
            }
            store.execute(query)
        }
    }

    private func queryWorkouts() async -> [HealthWorkout] {
        let predicate = HKQuery.predicateForSamples(withStart: .distantPast, end: .now)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: HKObjectType.workoutType(), predicate: predicate, limit: HKObjectQueryNoLimit,
                                      sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]) { _, samples, _ in
                let workouts = (samples as? [HKWorkout] ?? []).map { workout in
                    HealthWorkout(
                        id: workout.uuid,
                        name: Self.workoutName(workout.workoutActivityType),
                        startDate: workout.startDate,
                        durationMinutes: workout.duration / 60,
                        distanceMeters: HKObjectType.quantityType(forIdentifier: .distanceWalkingRunning)
                            .flatMap { workout.statistics(for: $0)?.sumQuantity()?.doubleValue(for: .meter()) },
                        energyKilocalories: HKObjectType.quantityType(forIdentifier: .activeEnergyBurned)
                            .flatMap { workout.statistics(for: $0)?.sumQuantity()?.doubleValue(for: .kilocalorie()) }
                    )
                }
                continuation.resume(returning: workouts)
            }
            store.execute(query)
        }
    }

    nonisolated private static func workoutName(_ activity: HKWorkoutActivityType) -> String {
        switch activity {
        case .running: "Laufen"
        case .walking: "Gehen"
        case .cycling: "Radfahren"
        case .swimming: "Schwimmen"
        case .hiking: "Wandern"
        case .yoga: "Yoga"
        case .pilates: "Pilates"
        case .traditionalStrengthTraining, .functionalStrengthTraining: "Krafttraining"
        case .highIntensityIntervalTraining: "Intervalltraining"
        case .rowing: "Rudern"
        case .dance: "Tanzen"
        case .elliptical: "Crosstrainer"
        case .stairClimbing: "Treppensteigen"
        case .tennis: "Tennis"
        case .soccer: "Fußball"
        case .basketball: "Basketball"
        case .volleyball: "Volleyball"
        case .badminton: "Badminton"
        case .crossCountrySkiing: "Skilanglauf"
        case .downhillSkiing: "Abfahrtslauf"
        case .snowboarding: "Snowboarden"
        case .skatingSports: "Eislaufen & Skaten"
        case .climbing: "Klettern"
        case .golf: "Golf"
        case .paddleSports: "Paddelsport"
        case .surfingSports: "Surfen"
        case .sailing: "Segeln"
        case .boxing: "Boxen"
        case .kickboxing: "Kickboxen"
        case .martialArts: "Kampfsport"
        case .taiChi: "Tai Chi"
        case .jumpRope: "Seilspringen"
        case .baseball: "Baseball"
        case .cricket: "Cricket"
        case .hockey: "Hockey"
        case .rugby: "Rugby"
        case .handball: "Handball"
        case .americanFootball: "American Football"
        case .flexibility: "Beweglichkeit"
        default: "Training"
        }
    }

    private func aggregate(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { return nil }
        let interval = DateComponents(day: 1)
        let anchor = Calendar.current.startOfDay(for: .now)
        let query = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: nil,
                                                options: .cumulativeSum, anchorDate: anchor,
                                                intervalComponents: interval)
        return await withCheckedContinuation { continuation in
            query.initialResultsHandler = { _, collection, _ in
                guard let collection else { continuation.resume(returning: nil); return }
                let start = Calendar.current.startOfDay(for: .now)
                let value = collection.statistics(for: start)?.sumQuantity()?.doubleValue(for: unit)
                continuation.resume(returning: value)
            }
            store.execute(query)
        }
    }

    private func aggregateCategory(_ identifier: HKCategoryTypeIdentifier) async -> Double? {
        guard let type = HKObjectType.categoryType(forIdentifier: identifier) else { return nil }
        let start = Calendar.current.startOfDay(for: .now)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: .now)
        return await withCheckedContinuation { continuation in
        let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                let minutes = (samples as? [HKCategorySample])?.reduce(0.0) { $0 + $1.endDate.timeIntervalSince($1.startDate) / 60 }
                continuation.resume(returning: minutes)
            }
            store.execute(query)
        }
    }

    private func querySleep() async -> HealthSleepResult {
        await querySleep(on: .now)
    }

    private func querySleep(on date: Date) async -> HealthSleepResult {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            return HealthSleepResult(hours: nil, phases: [])
        }
        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: date)
        let start = calendar.date(byAdding: .day, value: -1, to: dayStart) ?? dayStart
        let end = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? date
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                let allSamples = (samples as? [HKCategorySample] ?? []).filter { $0.endDate < end }
                guard let session = latestSleepSession(allSamples) else {
                    continuation.resume(returning: HealthSleepResult(hours: nil, phases: []))
                    return
                }

                var seen = Set<String>()
                let phases = allSamples
                    .filter { $0.startDate < session.end && $0.endDate > session.start }
                    .sorted { $0.startDate < $1.startDate }
                    .compactMap { sample -> HealthSleepPhase? in
                        let key = "\(sample.value)-\(sample.startDate.timeIntervalSince1970)-\(sample.endDate.timeIntervalSince1970)"
                        guard seen.insert(key).inserted else { return nil }
                        return HealthSleepPhase(id: sample.uuid, stage: HealthSleepStage(healthValue: sample.value),
                                                startDate: sample.startDate, endDate: sample.endDate)
                    }
                continuation.resume(returning: HealthSleepResult(hours: session.duration / 3600, phases: phases))
            }
            store.execute(query)
        }
    }

    private func history(for metric: HealthMetric, days: Int) async throws -> [HealthSamplePoint] {
        if metric == .sleep { return await sleepHistory(days: days) }
        if metric == .mindfulness { return await mindfulnessHistory(days: days) }
        guard let type = quantityType(for: metric) else { return [] }
        let sampleUnit = unit(for: metric)
        let aggregation = aggregationOption(for: metric)
        let from = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast
        let predicate = HKQuery.predicateForSamples(withStart: from, end: .now)
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: predicate,
                                                    options: aggregation,
                                                    anchorDate: Calendar.current.startOfDay(for: .now),
                                                    intervalComponents: DateComponents(day: 1))
            query.initialResultsHandler = { _, collection, _ in
                guard let collection else { continuation.resume(returning: []); return }
                let points = collection.statistics().compactMap { statistics -> HealthSamplePoint? in
                    let quantity = aggregation.contains(.cumulativeSum) ? statistics.sumQuantity() : statistics.averageQuantity()
                    guard let quantity else { return nil }
                    let rawValue = quantity.doubleValue(for: sampleUnit)
                    let value = (metric == .oxygenSaturation || metric == .bodyFat) ? rawValue * 100 : rawValue
                    return HealthSamplePoint(id: UUID(), date: statistics.startDate,
                                             value: value)
                }
                continuation.resume(returning: points)
            }
            store.execute(query)
        }
    }

    private func history(for metric: HealthCatalogMetric, type: HKQuantityType, days: Int) async -> [HealthSamplePoint] {
        let from = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast
        let predicate = HKQuery.predicateForSamples(withStart: from, end: .now)
        let options: HKStatisticsOptions = metric.isCumulative ? .cumulativeSum : .discreteAverage
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: predicate,
                                                    options: options,
                                                    anchorDate: Calendar.current.startOfDay(for: .now),
                                                    intervalComponents: DateComponents(day: 1))
            query.initialResultsHandler = { _, collection, _ in
                guard let collection else { continuation.resume(returning: []); return }
                let points = collection.statistics().compactMap { statistic -> HealthSamplePoint? in
                    let quantity = metric.isCumulative ? statistic.sumQuantity() : statistic.averageQuantity()
                    guard let quantity else { return nil }
                    return HealthSamplePoint(id: UUID(), date: statistic.startDate,
                                             value: quantity.doubleValue(for: metric.unit))
                }
                continuation.resume(returning: points)
            }
            store.execute(query)
        }
    }

    private func sleepHistory(days: Int) async -> [HealthSamplePoint] {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return [] }
        let from = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast
        let predicate = HKQuery.predicateForSamples(withStart: from, end: .now)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit,
                                      sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)]) { _, samples, _ in
                let grouped = Dictionary(grouping: (samples as? [HKCategorySample] ?? []).filter { asleepSleepStageValues.contains($0.value) }) {
                    Calendar.current.startOfDay(for: $0.endDate)
                }
                let points = grouped.map { date, samples in
                    HealthSamplePoint(id: UUID(), date: date,
                                      value: mergedSleepDuration(samples) / 3600)
                }.sorted { $0.date < $1.date }
                continuation.resume(returning: points)
            }
            store.execute(query)
        }
    }

    private func mindfulnessHistory(days: Int) async -> [HealthSamplePoint] {
        guard let type = HKObjectType.categoryType(forIdentifier: .mindfulSession) else { return [] }
        let from = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast
        let predicate = HKQuery.predicateForSamples(withStart: from, end: .now)
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit,
                                      sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)]) { _, samples, _ in
                let grouped = Dictionary(grouping: samples as? [HKCategorySample] ?? []) {
                    Calendar.current.startOfDay(for: $0.endDate)
                }
                let points = grouped.map { date, samples in
                    HealthSamplePoint(id: UUID(), date: date,
                                      value: samples.reduce(0) { $0 + $1.endDate.timeIntervalSince($1.startDate) } / 60)
                }.sorted { $0.date < $1.date }
                continuation.resume(returning: points)
            }
            store.execute(query)
        }
    }

    private func quantityType(for metric: HealthMetric) -> HKQuantityType? {
        let identifier: HKQuantityTypeIdentifier? = switch metric {
        case .sleep, .mindfulness: nil
        case .hrv: .heartRateVariabilitySDNN
        case .restingHeartRate: .restingHeartRate
        case .heartRate: .heartRate
        case .walkingHeartRate: .walkingHeartRateAverage
        case .oxygenSaturation: .oxygenSaturation
        case .steps: .stepCount
        case .walkingDistance: .distanceWalkingRunning
        case .activeEnergy: .activeEnergyBurned
        case .exercise: .appleExerciseTime
        case .stand: .appleStandTime
        case .flights: .flightsClimbed
        case .bodyMass: .bodyMass
        case .bodyFat: .bodyFatPercentage
        case .height: .height
        }
        return identifier.flatMap(HKObjectType.quantityType(forIdentifier:))
    }

    private func unit(for metric: HealthMetric) -> HKUnit {
        switch metric {
        case .hrv: .secondUnit(with: .milli)
        case .restingHeartRate, .heartRate, .walkingHeartRate: .count().unitDivided(by: .minute())
        case .oxygenSaturation, .bodyFat: .percent()
        case .steps, .flights: .count()
        case .walkingDistance, .height: .meter()
        case .activeEnergy: .kilocalorie()
        case .exercise, .stand: .minute()
        case .bodyMass: .gramUnit(with: .kilo)
        case .sleep, .mindfulness: .count()
        }
    }

    private func normalized(_ value: Double, metric: HealthMetric) -> Double {
        switch metric {
        case .oxygenSaturation, .bodyFat: value * 100
        default: value
        }
    }

    private func aggregationOption(for metric: HealthMetric) -> HKStatisticsOptions {
        switch metric {
        case .steps, .walkingDistance, .activeEnergy, .exercise, .stand, .flights:
            .cumulativeSum
        default:
            .discreteAverage
        }
    }
}

enum HealthAccessError: LocalizedError {
    case unavailable
    case saveFailed
    var errorDescription: String? {
        switch self {
        case .unavailable: SenseLanguage.text("Apple Health ist auf diesem Gerät nicht verfügbar.")
        case .saveFailed: SenseLanguage.text("Der Eintrag konnte nicht in Apple Health gespeichert werden.")
        }
    }
}
