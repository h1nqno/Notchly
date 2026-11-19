import AppKit
import EventKit
import SwiftUI

/// 오늘과 내일의 남은 일정을 읽는다.
@MainActor
@Observable
final class CalendarStore {
    enum Access { case unknown, granted, denied }

    struct Event: Identifiable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
        let color: Color

        var timeText: String {
            let day = Calendar.current.isDateInToday(start) ? "" : "내일 "
            if isAllDay { return day + "하루 종일" }
            let formatter = Date.FormatStyle.dateTime.hour().minute()
            return day + start.formatted(formatter) + " – " + end.formatted(formatter)
        }
    }

    private(set) var access: Access = .unknown
    private(set) var events: [Event] = []

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var timer: Timer?

    func start() {
        updateAccess()
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        reload()
    }

    func requestAccess() {
        store.requestFullAccessToEvents { [weak self] _, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.updateAccess()
                    self?.reload()
                }
            }
        }
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    private func updateAccess() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: access = .granted
        case .notDetermined: access = .unknown
        default: access = .denied
        }
    }

    private func reload() {
        guard access == .granted else { events = []; return }
        let now = Date()
        let end = Calendar.current.date(byAdding: .day, value: 2, to: Calendar.current.startOfDay(for: now)) ?? now
        let predicate = store.predicateForEvents(withStart: now, end: end, calendars: nil)
        events = store.events(matching: predicate)
            .sorted { $0.startDate < $1.startDate }
            .prefix(8)
            .map {
                Event(
                    id: $0.eventIdentifier ?? UUID().uuidString,
                    title: $0.title ?? "제목 없음",
                    start: $0.startDate,
                    end: $0.endDate,
                    isAllDay: $0.isAllDay,
                    color: Color(nsColor: $0.calendar?.color ?? .systemBlue)
                )
            }
    }
}
