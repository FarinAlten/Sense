import Foundation
import Observation

/// Syncs presentation preferences only. Health and other sensitive records stay in Apple Health or on-device.
@MainActor
@Observable
final class ICloudSettingsSync {
    static let shared = ICloudSettingsSync()

    private let cloudStore = NSUbiquitousKeyValueStore.default
    private let defaults = UserDefaults.standard
    private let keys = [
        "healthy.appearance",
        "healthy.accentColor",
        "healthy.darkModeColorBackgroundEnabled",
        SenseLanguage.preferenceKey,
        "healthy.profileName"
    ]
    private var localObserver: NSObjectProtocol?
    private var cloudObserver: NSObjectProtocol?
    private var localSnapshot: [String: Any] = [:]
    private var started = false

    private(set) var isAvailable = FileManager.default.ubiquityIdentityToken != nil

    var statusTitle: String {
        SenseLanguage.text(isAvailable ? "iCloud-Konto verfügbar" : "iCloud nicht verfügbar")
    }

    var statusDetail: String {
        SenseLanguage.text(isAvailable
            ? "Sprache, Darstellung, Akzentfarbe und Name werden synchronisiert. Gesundheitsangaben bleiben lokal oder in Apple Health."
            : "Melde dich bei iCloud an, um Sprache, Darstellung, Akzentfarbe und Name auf deinen Geräten abzugleichen.")
    }

    private init() { }

    func start() {
        guard !started else {
            refreshAvailability()
            return
        }
        started = true
        refreshAvailability()

        cloudObserver = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: cloudStore,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.applyCloudValues() }
        }
        localObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: defaults,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.pushLocalChanges() }
        }

        guard isAvailable else { return }
        cloudStore.synchronize()
        let hasRemoteValues = keys.contains { cloudStore.object(forKey: $0) != nil }
        if hasRemoteValues {
            applyCloudValues()
            pushLocalChanges()
        } else {
            pushLocalChanges()
        }
    }

    func refreshAvailability() {
        isAvailable = FileManager.default.ubiquityIdentityToken != nil
        if isAvailable, started {
            cloudStore.synchronize()
            let hasRemoteValues = keys.contains { cloudStore.object(forKey: $0) != nil }
            if hasRemoteValues {
                applyCloudValues()
                pushLocalChanges()
            } else {
                pushLocalChanges()
            }
        }
    }

    private func localValues() -> [String: Any] {
        Dictionary(uniqueKeysWithValues: keys.compactMap { key in
            defaults.object(forKey: key).map { (key, $0) }
        })
    }

    private func applyCloudValues() {
        refreshAvailabilityWithoutApplying()
        guard isAvailable else { return }

        for key in keys {
            guard let value = cloudStore.object(forKey: key) else { continue }
            defaults.set(value, forKey: key)
            localSnapshot[key] = value
        }
    }

    private func pushLocalChanges() {
        guard isAvailable else { return }
        let current = localValues()
        for key in keys {
            guard let value = current[key], !Self.valuesEqual(value, localSnapshot[key]) else { continue }
            cloudStore.set(value, forKey: key)
            localSnapshot[key] = value
        }
        cloudStore.synchronize()
    }

    private func refreshAvailabilityWithoutApplying() {
        isAvailable = FileManager.default.ubiquityIdentityToken != nil
    }

    private static func valuesEqual(_ lhs: Any, _ rhs: Any?) -> Bool {
        guard let rhs else { return false }
        if let lhs = lhs as? NSNumber, let rhs = rhs as? NSNumber { return lhs == rhs }
        return (lhs as? NSObject)?.isEqual(rhs) ?? false
    }
}
