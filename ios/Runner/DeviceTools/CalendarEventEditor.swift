import EventKit
import Foundation

enum CalendarEventEditor {
  private static func reminderMinutes(_ alarms: [EKAlarm]) -> [Int] {
    alarms.compactMap { alarm -> Int? in
      guard alarm.absoluteDate == nil, alarm.structuredLocation == nil,
            alarm.relativeOffset <= 0, alarm.relativeOffset.truncatingRemainder(dividingBy: 60) == 0
      else { return nil }
      return Int(exactly: -alarm.relativeOffset / 60)
    }.sorted()
  }

  /// The query and approval must describe the same event in the same time zone.
  static func details(_ event: EKEvent, calendar: Calendar) -> [String: Any] {
    let alarms = event.alarms ?? []
    let minutes = reminderMinutes(alarms)
    var item: [String: Any] = [
      "id": event.eventIdentifier ?? "",
      "title": event.title ?? "",
      "description": event.notes ?? "",
      "location": event.location ?? "",
      "all_day": event.isAllDay,
      "calendar": event.calendar?.title ?? "",
      "recurring": event.hasRecurrenceRules || event.isDetached,
      "reminders": minutes,
    ]
    if minutes.count != alarms.count { item["has_other_reminders"] = true }
    if event.isAllDay {
      item["start"] = DeviceToolsSupport.formatDateOnly(event.startDate, calendar: calendar)
      item["end"] = event.endDate.map {
        DeviceToolsSupport.formatDateOnly($0.addingTimeInterval(1), calendar: calendar)
      } ?? ""
    } else {
      item["start"] = DeviceToolsSupport.formatDateTime(event.startDate)
      item["end"] = event.endDate.map(DeviceToolsSupport.formatDateTime) ?? ""
    }
    return item
  }

  static func handle(_ method: String, args: [String: Any], store: EKEventStore) -> String {
    guard let id = args["event_id"] as? String, !id.isEmpty,
          let event = store.event(withIdentifier: id), event.eventIdentifier == id,
          event.status != .canceled else {
      return DeviceToolsSupport.errorPayload("EVENT_NOT_FOUND", "Event not found. Run calendar_query again.")
    }
    guard !event.hasRecurrenceRules, !event.isDetached else {
      return DeviceToolsSupport.errorPayload("RECURRING_EVENT", "Manage recurring events in the calendar app.")
    }
    guard let target = event.calendar, target.allowsContentModifications, !target.isSubscribed else {
      return DeviceToolsSupport.errorPayload("READ_ONLY", "This calendar is read-only.")
    }

    let calendar = DeviceToolsSupport.isoCalendar()
    var snapshot = details(event, calendar: calendar)
    snapshot["calendar_id"] = target.calendarIdentifier
    snapshot["modified"] = event.lastModifiedDate.map { Int64($0.timeIntervalSince1970 * 1000) }
    if method == "getCalendarEvent" { return DeviceToolsSupport.jsonString(snapshot) }
    let expected = DeviceToolsSupport.parseArgs(args["expected"])
    guard (snapshot as NSDictionary).isEqual(to: expected) else {
      return DeviceToolsSupport.errorPayload("EVENT_CHANGED", "Event changed. Run calendar_query again before retrying.")
    }
    var result: [String: Any] = ["success": true, "event_id": id]
    do {
      switch method {
      case "deleteCalendarEvent":
        try store.remove(event, span: .thisEvent, commit: true)
      case "updateCalendarEvent":
        guard let patch = args["changes"] as? [String: Any],
              apply(patch, to: event, calendar: calendar) else {
          return DeviceToolsSupport.errorPayload("INVALID_ARGUMENT", "Invalid calendar event changes.")
        }
        try store.save(event, span: .thisEvent, commit: true)
        result["event_id"] = event.eventIdentifier ?? id
        if let requested = patch["reminders"] as? [Int] {
          // EventKit may silently truncate alarms to the account's limit.
          let saved = event.refresh() ? (event.alarms ?? []) : nil
          result.merge(reminderResult(requested: requested, saved: saved)) { _, value in value }
        }
      default:
        return DeviceToolsSupport.errorPayload("INVALID_ARGUMENT", "Unknown calendar operation.")
      }
    } catch {
      event.rollback()
      return DeviceToolsSupport.errorPayload("CALENDAR_WRITE_FAILED", error.localizedDescription)
    }
    return DeviceToolsSupport.jsonString(result)
  }

  static func reminderResult(requested: [Int], saved: [EKAlarm]?) -> [String: Any] {
    guard let saved else {
      return ["reminders_requested": requested,
              "warning": "Event updated, but reminders could not be verified. Run calendar_query again."]
    }
    let actual = reminderMinutes(saved)
    if actual == requested.sorted() && actual.count == saved.count { return ["reminders": actual] }
    return ["reminders": actual, "reminders_requested": requested,
            "warning": "Event updated, but reminders differ. Tell the user which reminders were saved."]
  }

  /// Dates from Dart are either UTC instants or local all-day dates. EventKit
  /// stores the final second of an all-day event, matching calendar_create.
  static func apply(_ patch: [String: Any], to event: EKEvent, calendar: Calendar) -> Bool {
    let allDay = patch["all_day"] as? Bool ?? event.isAllDay
    let start = (patch["start"] as? String).flatMap { DeviceToolsSupport.parseTime($0, calendar: calendar) }
    let end = (patch["end"] as? String).flatMap { DeviceToolsSupport.parseTime($0, calendar: calendar) }
    guard (patch["start"] == nil || start != nil), (patch["end"] == nil || end != nil),
          (allDay == event.isAllDay || (start != nil && end != nil)) else { return false }
    if allDay != event.isAllDay { event.isAllDay = allDay }
    if let start { event.startDate = start }
    if let end { event.endDate = allDay ? end.addingTimeInterval(-1) : end }
    if let title = patch["title"] as? String { event.title = title }
    if let notes = patch["description"] as? String { event.notes = notes.isEmpty ? nil : notes }
    if let location = patch["location"] as? String { event.location = location.isEmpty ? nil : location }
    if let minutes = patch["reminders"] as? [Int] {
      event.alarms = minutes.map { EKAlarm(relativeOffset: -TimeInterval($0) * 60) }
    }
    return true
  }
}
