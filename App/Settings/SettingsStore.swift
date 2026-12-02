import ClipCore
import Foundation
import Observation
import os

/// The capture and retention settings: saved in `UserDefaults` and applied to
/// `ClipHistory` as soon as they change. The hotkey is saved separately by
/// KeyboardShortcuts, and launch at login lives with the system (`LaunchAtLogin`).
@MainActor
@Observable
final class SettingsStore {
    var settings: ClipSettings {
        didSet {
            guard settings != oldValue else { return }
            Self.save(settings, changedFrom: oldValue, to: defaults)
            updates.yield(settings)
        }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let updates: AsyncStream<ClipSettings>.Continuation
    @ObservationIgnored private let consumer: Task<Void, Never>

    /// - Parameter settings: what `history` was created with, normally `load(from:)`.
    init(settings: ClipSettings, history: ClipHistory, defaults: UserDefaults = .standard) {
        self.settings = settings
        self.defaults = defaults
        // One consumer applies changes in order; only the newest pending one matters.
        let (stream, continuation) = AsyncStream<ClipSettings>.makeStream(bufferingPolicy: .bufferingNewest(1))
        updates = continuation
        consumer = Task {
            for await settings in stream {
                do {
                    try await history.update(settings: settings)
                } catch {
                    Log.app.error("Could not apply settings: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    deinit {
        updates.finish()
        consumer.cancel()
    }

    private enum Key {
        static let historyLimit = "historyLimit"
        static let maxAge = "maxAge"
        static let sizeCap = "sizeCap"
        static let ignoredBundleIDs = "ignoredBundleIDs"
        static let skipConcealedAndTransient = "skipConcealedAndTransient"
    }

    /// The saved settings, with `ClipSettings` defaults for anything never saved.
    static func load(from defaults: UserDefaults = .standard) -> ClipSettings {
        var settings = ClipSettings()
        if let limit = defaults.object(forKey: Key.historyLimit) as? Int { settings.historyLimit = limit }
        // Absent means off.
        settings.maxAge = defaults.object(forKey: Key.maxAge) as? TimeInterval
        if let cap = defaults.object(forKey: Key.sizeCap) as? Int { settings.sizeCap = cap }
        if let ids = defaults.stringArray(forKey: Key.ignoredBundleIDs) { settings.ignoredBundleIDs = Set(ids) }
        if let skip = defaults.object(forKey: Key.skipConcealedAndTransient) as? Bool {
            settings.skipConcealedAndTransient = skip
        }
        return settings
    }

    /// Saves only what changed, so settings the user never touched keep
    /// following the built-in defaults (such as new default ignored apps).
    private static func save(_ settings: ClipSettings, changedFrom old: ClipSettings, to defaults: UserDefaults) {
        if settings.historyLimit != old.historyLimit {
            defaults.set(settings.historyLimit, forKey: Key.historyLimit)
        }
        if settings.maxAge != old.maxAge {
            if let maxAge = settings.maxAge {
                defaults.set(maxAge, forKey: Key.maxAge)
            } else {
                defaults.removeObject(forKey: Key.maxAge)
            }
        }
        if settings.sizeCap != old.sizeCap {
            defaults.set(settings.sizeCap, forKey: Key.sizeCap)
        }
        if settings.ignoredBundleIDs != old.ignoredBundleIDs {
            defaults.set(settings.ignoredBundleIDs.sorted(), forKey: Key.ignoredBundleIDs)
        }
        if settings.skipConcealedAndTransient != old.skipConcealedAndTransient {
            defaults.set(settings.skipConcealedAndTransient, forKey: Key.skipConcealedAndTransient)
        }
    }
}
