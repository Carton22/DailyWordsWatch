import Combine
import Foundation
import UserNotifications

final class DailyWordStore: ObservableObject {
    @Published private(set) var words: [VocabWord]
    @Published private(set) var syncState: VocabularySyncState = .idle
    @Published var rememberedIDs: Set<String> = [] {
        didSet { save() }
    }
    @Published var removedIDs: Set<String> = [] {
        didSet { save() }
    }

    private let defaults: UserDefaults
    private let stateKey: String
    private let date: Date
    private let reminderScheduler = DailyWordReminderScheduler()

    init(date: Date = Date(), defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.date = date
        self.words = VocabularyBank.words(from: VocabularyBank.initialWords(), for: date)
        self.stateKey = "daily-word-state-\(VocabularyBank.dayKey(for: date))"
        load()
    }

    var visibleWords: [VocabWord] {
        words.filter { !removedIDs.contains($0.id) }
    }

    var rememberedCount: Int {
        let todayIDs = Set(words.map(\.id))
        return rememberedIDs.intersection(todayIDs).count
    }

    var progress: Double {
        guard !words.isEmpty else { return 0 }
        return Double(rememberedCount) / Double(words.count)
    }

    func toggleRemembered(_ word: VocabWord) {
        if rememberedIDs.contains(word.id) {
            rememberedIDs.remove(word.id)
        } else {
            rememberedIDs.insert(word.id)
        }
    }

    func remove(_ word: VocabWord) {
        removedIDs.insert(word.id)
    }

    func restoreToday() {
        rememberedIDs.removeAll()
        removedIDs.removeAll()
    }

    @MainActor
    func refreshVocabulary() async {
        guard syncState != .refreshing else { return }
        syncState = .refreshing
        let fallbackVocabulary = VocabularyBank.initialWords()
        await reminderScheduler.scheduleReminders(from: fallbackVocabulary)

        do {
            guard let refreshedWords = try await VocabularyBank.refreshRemoteWords() else {
                syncState = .notConfigured
                return
            }

            let nextWords = VocabularyBank.words(from: refreshedWords, for: date)
            if nextWords != words {
                words = nextWords
                removedIDs = removedIDs.intersection(Set(nextWords.map(\.id)))
                rememberedIDs = rememberedIDs.intersection(Set(nextWords.map(\.id)))
            }
            await reminderScheduler.scheduleReminders(from: refreshedWords)
            syncState = .synced(Date())
        } catch {
            syncState = .failed(error.localizedDescription)
        }
    }

    private func load() {
        guard let data = defaults.data(forKey: stateKey),
              let state = try? JSONDecoder().decode(DailyWordState.self, from: data) else {
            return
        }

        rememberedIDs = Set(state.rememberedIDs)
        removedIDs = Set(state.removedIDs)
    }

    private func save() {
        let state = DailyWordState(
            rememberedIDs: Array(rememberedIDs).sorted(),
            removedIDs: Array(removedIDs).sorted()
        )

        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: stateKey)
    }
}

private struct DailyWordState: Codable {
    let rememberedIDs: [String]
    let removedIDs: [String]
}

enum VocabularySyncState: Equatable {
    case idle
    case refreshing
    case synced(Date)
    case notConfigured
    case failed(String)
}

private final class DailyWordReminderScheduler {
    private let center = UNUserNotificationCenter.current()
    private let identifierPrefix = "daily-words-reminder-"
    private let testIdentifier = "daily-words-test-reminder"
    private let calendar = Calendar.current
    private let reminderHour = 9
    private let reminderMinute = 0
    private let scheduledDayCount = 14

    func scheduleReminders(from vocabulary: [VocabWord]) async {
        guard !vocabulary.isEmpty else { return }

        do {
            let granted = try await requestPermissionIfNeeded()
            guard granted else { return }

            let pendingRequests = await center.pendingNotificationRequests()
            let oldIdentifiers = pendingRequests
                .map(\.identifier)
                .filter { $0.hasPrefix(identifierPrefix) }
            center.removePendingNotificationRequests(withIdentifiers: oldIdentifiers)

            for offset in 0..<scheduledDayCount {
                guard let date = reminderDate(daysFromToday: offset) else { continue }
                let words = VocabularyBank.words(from: vocabulary, for: date)
                guard !words.isEmpty else { continue }

                let content = UNMutableNotificationContent()
                content.title = "Daily 5 words"
                content.body = words.map(\.term).joined(separator: ", ")
                content.sound = .default
                content.categoryIdentifier = "daily-words"

                let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                let request = UNNotificationRequest(
                    identifier: "\(identifierPrefix)\(VocabularyBank.dayKey(for: date, calendar: calendar))",
                    content: content,
                    trigger: trigger
                )

                try await center.add(request)
            }

            try await scheduleTodayTestReminderIfNeeded(from: vocabulary)
        } catch {
            return
        }
    }

    private func requestPermissionIfNeeded() async throws -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional:
            return true
        case .notDetermined:
            return try await center.requestAuthorization(options: [.alert, .sound])
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    private func reminderDate(daysFromToday offset: Int) -> Date? {
        guard let day = calendar.date(byAdding: .day, value: offset, to: Date()) else { return nil }
        var components = calendar.dateComponents([.year, .month, .day], from: day)
        components.hour = reminderHour
        components.minute = reminderMinute

        guard let date = calendar.date(from: components) else { return nil }
        if offset == 0, date <= Date() {
            return nil
        }

        return date
    }

    private func scheduleTodayTestReminderIfNeeded(from vocabulary: [VocabWord]) async throws {
        let words = VocabularyBank.words(from: vocabulary, for: Date())
        guard !words.isEmpty else { return }

        center.removePendingNotificationRequests(withIdentifiers: [testIdentifier])

        let content = UNMutableNotificationContent()
        content.title = "Daily 5 words"
        content.body = words.map(\.term).joined(separator: ", ")
        content.sound = .default
        content.categoryIdentifier = "daily-words"

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 20, repeats: false)
        let request = UNNotificationRequest(
            identifier: testIdentifier,
            content: content,
            trigger: trigger
        )

        try await center.add(request)
    }
}
