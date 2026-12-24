import Flutter
import EventKit
import UIKit
import XCTest
import HealthKit
import ActivityKit
import UserNotifications
import CoreLocation
@testable import Runner

final class RemindersToolTests: XCTestCase {
  func testDateOnlyRemindersHaveNoTimeOrAlarm() throws {
    let store = EKEventStore()
    let calendar = Calendar(identifier: .iso8601)
    for raw in ["2026-12-02", "2026-12-2", "2026/12/02"] {
      let reminder = EKReminder(eventStore: store)
      XCTAssertTrue(RemindersToolHandler.setDue(raw, on: reminder, calendar: calendar), raw)
      let due = try XCTUnwrap(reminder.dueDateComponents)
      XCTAssertEqual(due.day, 2, raw)
      XCTAssertNil(due.hour, raw)
      XCTAssertFalse(reminder.hasAlarms, raw)
    }
  }

  func testTimedRemindersFireAtMidnightAndBothOccurrencesOfARepeatedHour() throws {
    var calendar = Calendar(identifier: .iso8601)
    calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
    let store = EKEventStore()
    let inputs = ["2027-11-07T00:00:00-07:00", "2027-11-07T01:30:00-07:00", "2027-11-07T01:30:00-08:00"]
    for raw in inputs {
      let expected = try XCTUnwrap(ISO8601DateFormatter().date(from: raw))
      let reminder = EKReminder(eventStore: store)
      XCTAssertTrue(RemindersToolHandler.setDue(raw, on: reminder, calendar: calendar), raw)
      let start = try XCTUnwrap(reminder.startDateComponents)
      let due = try XCTUnwrap(reminder.dueDateComponents)
      XCTAssertEqual(calendar.date(from: start), expected, raw)
      XCTAssertEqual(calendar.date(from: due), expected, raw)
      let alarms = try XCTUnwrap(reminder.alarms)
      XCTAssertEqual(alarms.count, 1, raw)
      let alarm = try XCTUnwrap(alarms.first)
      XCTAssertNil(alarm.absoluteDate, raw)
      XCTAssertEqual(alarm.relativeOffset, 0, raw)
    }
  }
}

private final class MethodTestMessenger: NSObject, FlutterBinaryMessenger {
  var calls: [FlutterMethodCall] = []
  var handler: FlutterBinaryMessageHandler?
  func send(onChannel channel: String, message: Data?) {
    if let message { calls.append(FlutterStandardMethodCodec.sharedInstance().decodeMethodCall(message)) }
  }
  func send(onChannel channel: String, message: Data?, binaryReply callback: FlutterBinaryReply?) {
    send(onChannel: channel, message: message)
    callback?(nil)
  }
  func setMessageHandlerOnChannel(_ channel: String, binaryMessageHandler handler: FlutterBinaryMessageHandler?) -> FlutterBinaryMessengerConnection {
    self.handler = handler
    return 0
  }
  func cleanUpConnection(_ connection: FlutterBinaryMessengerConnection) {}
}

final class SafeLaunchShortcutTests: XCTestCase {
  func testInstalledShortcutIsConsumedOnceAndWarmShortcutCallsDart() throws {
    let items = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "UIApplicationShortcutItems") as? [[String: Any]])
    let item = try XCTUnwrap(items.first { $0["UIApplicationShortcutItemType"] as? String == "kelivo.safeLaunch" })
    let shortcut = UIApplicationShortcutItem(type: "kelivo.safeLaunch", localizedTitle: try XCTUnwrap(item["UIApplicationShortcutItemTitle"] as? String))
    let bridge = SafeLaunchShortcut()
    let messenger = MethodTestMessenger()
    let codec = FlutterStandardMethodCodec.sharedInstance()
    func takeInitial() throws -> Bool {
      let handler = try XCTUnwrap(messenger.handler)
      var value: Bool?
      handler(codec.encode(FlutterMethodCall(methodName: "takeInitial", arguments: nil))) { data in
        if let data { value = codec.decodeEnvelope(data) as? Bool }
      }
      return try XCTUnwrap(value)
    }
    XCTAssertFalse(bridge.receive(UIApplicationShortcutItem(type: "other", localizedTitle: "Other")))
    XCTAssertTrue(bridge.receive(shortcut))
    bridge.register(messenger: messenger)
    XCTAssertTrue(try takeInitial())
    XCTAssertFalse(try takeInitial())
    XCTAssertTrue(messenger.calls.isEmpty)
    XCTAssertTrue(bridge.receive(shortcut))
    XCTAssertEqual(messenger.calls.map(\.method), ["show"])
    XCTAssertFalse(try takeInitial())
  }
}

@available(iOS 26.0, *)
private final class SelectionMenuTestAnimator: NSObject, UIEditMenuInteractionAnimating {
  var completion: (() -> Void)?
  func addAnimations(_ animations: @escaping () -> Void) { animations() }
  func addCompletion(_ completion: @escaping () -> Void) { self.completion = completion }
}

@MainActor
final class IosSelectionMenuTests: XCTestCase {
  func testReadOnlyViewUsesAppActionsAndOneInteraction() throws {
    guard #available(iOS 26.0, *) else { throw XCTSkip("Native selection menus require iOS 26") }
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    let view = UIView(frame: window.bounds)
    window.addSubview(view)
    let messenger = MethodTestMessenger()
    let handler = IosSelectionMenuHandler(view: view, channel: FlutterMethodChannel(name: "test", binaryMessenger: messenger))
    let args: [String: Any] = ["session": 1, "revision": 1, "rect": [100.0, 200.0, 1.0, 20.0],
                             "items": [["title": "Copy as Markdown", "enabled": true], ["title": "Disabled", "enabled": false]]]
    var shown: Any?
    handler.handle(FlutterMethodCall(methodName: "show", arguments: args)) { shown = $0 }
    XCTAssertEqual(shown as? Bool, true)
    XCTAssertFalse(view.isFirstResponder)
    let interaction = try XCTUnwrap(view.interactions.first as? UIEditMenuInteraction)
    let config = UIEditMenuConfiguration(identifier: NSNumber(value: 1), sourcePoint: .zero)
    let menu = try XCTUnwrap(handler.editMenuInteraction(interaction, menuFor: config, suggestedActions: [UIAction(title: "Wrong responder action", handler: { _ in })]))
    XCTAssertEqual(menu.children.map(\.title), ["Copy as Markdown", "Disabled"])
    XCTAssertTrue(try XCTUnwrap(menu.children[1] as? UIAction).attributes.contains(.disabled))
    handler.handle(FlutterMethodCall(methodName: "show", arguments: args)) { _ in }
    XCTAssertEqual(view.interactions.filter { $0 is UIEditMenuInteraction }.count, 1)
    handler.handle(FlutterMethodCall(methodName: "hide", arguments: ["session": 1])) { _ in }
  }

  func testOldDismissalAndHideCannotRetireNewSelection() throws {
    guard #available(iOS 26.0, *) else { throw XCTSkip("Native selection menus require iOS 26") }
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    let view = UIView(frame: window.bounds)
    window.addSubview(view)
    let messenger = MethodTestMessenger()
    let handler = IosSelectionMenuHandler(view: view, channel: FlutterMethodChannel(name: "test", binaryMessenger: messenger))
    func show(_ session: Int) {
      handler.handle(FlutterMethodCall(methodName: "show", arguments: [
        "session": session, "revision": 1, "rect": [100.0, 200.0, 1.0, 20.0],
        "items": [["title": "Copy", "enabled": true]],
      ])) { XCTAssertEqual($0 as? Bool, true) }
    }
    show(1)
    let interaction = try XCTUnwrap(view.interactions.first as? UIEditMenuInteraction)
    let animator = SelectionMenuTestAnimator()
    handler.editMenuInteraction(interaction, willDismissMenuFor: UIEditMenuConfiguration(identifier: NSNumber(value: 1), sourcePoint: .zero), animator: animator)
    show(2)
    handler.handle(FlutterMethodCall(methodName: "hide", arguments: ["session": 1])) { _ in }
    animator.completion?()
    let rect = handler.editMenuInteraction(interaction, targetRectFor: UIEditMenuConfiguration(identifier: NSNumber(value: 2), sourcePoint: .zero))
    XCTAssertEqual(rect, CGRect(x: 100, y: 200, width: 1, height: 20))
    XCTAssertTrue(messenger.calls.isEmpty)
    handler.handle(FlutterMethodCall(methodName: "hide", arguments: ["session": 2])) { _ in }
  }

  func testDetachedViewCannotAcceptPresentation() throws {
    guard #available(iOS 26.0, *) else { throw XCTSkip("Native selection menus require iOS 26") }
    let view = UIView()
    let handler = IosSelectionMenuHandler(view: view, channel: FlutterMethodChannel(name: "test", binaryMessenger: MethodTestMessenger()))
    handler.handle(FlutterMethodCall(methodName: "show", arguments: [
      "session": 1, "revision": 1, "rect": [100.0, 200.0, 1.0, 20.0],
      "items": [["title": "Copy", "enabled": true]],
    ])) { XCTAssertEqual($0 as? Bool, false) }
    XCTAssertTrue(view.interactions.isEmpty)
  }
}

private final class TestContinuedTask: NSObject, ContinuedTask {
  let progress = Progress(totalUnitCount: 0)
  var expirationHandler: (() -> Void)?
  var completions: [Bool] = []
  var title = ""
  var subtitle = ""

  func updateTitle(_ title: String, subtitle: String) {
    self.title = title
    self.subtitle = subtitle
  }

  func setTaskCompleted(success: Bool) { completions.append(success) }
}

@MainActor
private final class TestContinuedScheduler: ContinuedTaskScheduling {
  var launch: ((ContinuedTask) -> Void)?
  var registrations = 0
  var submissions = 0
  var reject = false

  func register(_ launch: @escaping (ContinuedTask) -> Void) -> Bool {
    registrations += 1
    self.launch = launch
    return true
  }

  func submit(title: String, subtitle: String, rejected: @escaping @MainActor (Error) -> Void) {
    submissions += 1
    if reject { rejected(NSError(domain: "test", code: 4)) }
  }
}

private final class BackgroundTestMessenger: NSObject, FlutterBinaryMessenger {
  func send(onChannel channel: String, message: Data?) {}
  func send(onChannel channel: String, message: Data?, binaryReply callback: FlutterBinaryReply?) { callback?(nil) }
  func setMessageHandlerOnChannel(_ channel: String, binaryMessageHandler handler: FlutterBinaryMessageHandler?) -> FlutterBinaryMessengerConnection { 0 }
  func cleanUpConnection(_ connection: FlutterBinaryMessengerConnection) {}
}

private final class IncomingShareTestMessenger: NSObject, FlutterBinaryMessenger {
  var calls: [FlutterMethodCall] = []

  func send(onChannel channel: String, message: Data?) {
    if channel == "app.incoming_share", let message {
      calls.append(FlutterStandardMethodCodec.sharedInstance().decodeMethodCall(message))
    }
  }
  func send(onChannel channel: String, message: Data?, binaryReply callback: FlutterBinaryReply?) {
    send(onChannel: channel, message: message)
    callback?(nil)
  }
  func setMessageHandlerOnChannel(_ channel: String, binaryMessageHandler handler: FlutterBinaryMessageHandler?) -> FlutterBinaryMessengerConnection { 0 }
  func cleanUpConnection(_ connection: FlutterBinaryMessengerConnection) {}
}

class IncomingShareHandlerTests: XCTestCase {
  func testShareTextIsPreservedAlongsideFileAndImageAttachments() {
    for type in ["public.file-url", "public.png"] {
      let item = NSExtensionItem()
      item.attributedContentText = NSAttributedString(string: "请总结这份文件")
      item.attachments = [NSItemProvider(item: NSData(), typeIdentifier: type)]

      XCTAssertEqual(IncomingShareInbox.textContents(in: [item]), ["请总结这份文件"])
      XCTAssertEqual(item.attachments?.count, 1)
    }
  }

  func testShareTextKeepsItemOrderAndSkipsMissingOrEmptyText() {
    let items = ["第一段", nil, "", "第二段"].map { text in
      let item = NSExtensionItem()
      item.attributedContentText = text.map { NSAttributedString(string: $0) }
      return item
    }

    XCTAssertEqual(IncomingShareInbox.textContents(in: items), ["第一段", "第二段"])
  }

  @MainActor
  func testShareHandoffWakesFlutterWithoutImportingTheActivationURL() {
    let messenger = IncomingShareTestMessenger()
    let handler = IosIncomingShareHandler()
    handler.register(messenger: messenger)

    XCTAssertTrue(handler.receive(IncomingShareInbox.activationURL))
    XCTAssertEqual(messenger.calls.map { $0.method }, ["changed"])
    XCTAssertNil(messenger.calls.first?.arguments)
  }

  @MainActor
  func testShareHandoffIsAcceptedBeforeFlutterRegisters() {
    let handler = IosIncomingShareHandler()
    XCTAssertTrue(handler.receive(IncomingShareInbox.activationURL))
  }

  @MainActor
  func testOtherDeepLinksDoNotTriggerShareImport() {
    let messenger = IncomingShareTestMessenger()
    let handler = IosIncomingShareHandler()
    handler.register(messenger: messenger)
    for url in ["kelivo://oauth-return", "kelivo://conversation/chat", "https://share", "kelivo://share/file"] {
      XCTAssertFalse(handler.receive(URL(string: url)!))
    }
    XCTAssertTrue(messenger.calls.isEmpty)
  }
}

@MainActor
final class AppBackupPolicyTests: XCTestCase {
  private func withContainer(_ body: (URL) throws -> Void) throws {
    let container = FileManager.default.temporaryDirectory
      .appendingPathComponent("backup-policy-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: container) }
    for name in ["Documents", "Library"] {
      try FileManager.default.createDirectory(
        at: container.appendingPathComponent(name), withIntermediateDirectories: true)
    }
    try body(container)
  }

  private func isExcluded(_ directory: URL) throws -> Bool {
    try URL(fileURLWithPath: directory.path)
      .resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true
  }

  func testExistingDatabasesSnapshotsAndFilesArePreserved() throws {
    try withContainer { container in
      let paths = [
        "Documents/kelivo 2.db", "Documents/kelivo 2.db-wal",
        "Documents/snapshots 2/kelivo-snapshot-1.zip", "Documents/images/old.png",
        "Documents/upload/attachment.pdf",
        "Library/Application Support/kelivo-data/kelivo.db",
        "Library/Application Support/kelivo-data/kelivo.db-wal",
        "Library/Application Support/.kelivo_database_history.json",
        "Library/Preferences/app.plist",
      ]
      for path in paths {
        let file = container.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(path.utf8).write(to: file)
      }
      try AppBackupPolicy.apply(in: container)
      for name in ["Documents", "Library"] {
        XCTAssertTrue(try isExcluded(container.appendingPathComponent(name)))
      }
      for path in paths {
        XCTAssertEqual(try Data(contentsOf: container.appendingPathComponent(path)), Data(path.utf8))
      }
    }
  }

  func testNewFilesAndAtomicReplacementKeepRootExclusion() throws {
    try withContainer { container in
      try AppBackupPolicy.apply(in: container)
      for name in ["Documents", "Library"] {
        let directory = container.appendingPathComponent(name)
        let file = directory.appendingPathComponent("restored.db")
        try Data("original".utf8).write(to: file)
        try Data("restored".utf8).write(to: file, options: .atomic)
        XCTAssertTrue(try isExcluded(directory))
        XCTAssertEqual(try Data(contentsOf: file), Data("restored".utf8))
        // A directory returned by a system restore may lack the attribute.
        var mutableDirectory = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = false
        try mutableDirectory.setResourceValues(values)
      }
      try AppBackupPolicy.apply(in: container)
      for name in ["Documents", "Library"] {
        XCTAssertTrue(try isExcluded(container.appendingPathComponent(name)))
      }
    }
  }

  func testInvalidRootIsPreservedAndOtherRootStillExcluded() throws {
    try withContainer { container in
      let invalid = container.appendingPathComponent("Documents")
      try FileManager.default.removeItem(at: invalid)
      try Data("preserve me".utf8).write(to: invalid)
      XCTAssertThrowsError(try AppBackupPolicy.apply(in: container))
      XCTAssertEqual(try Data(contentsOf: invalid), Data("preserve me".utf8))
      XCTAssertTrue(try isExcluded(container.appendingPathComponent("Library")))
    }
  }

  func testDoesNotFollowRootSymlinks() throws {
    try withContainer { container in
      let external = container.appendingPathComponent("external", isDirectory: true)
      try FileManager.default.createDirectory(at: external, withIntermediateDirectories: true)
      try FileManager.default.removeItem(at: container.appendingPathComponent("Documents"))
      try FileManager.default.createSymbolicLink(
        at: container.appendingPathComponent("Documents"), withDestinationURL: external)
      XCTAssertThrowsError(try AppBackupPolicy.apply(in: container))
      XCTAssertFalse(try isExcluded(external))
      XCTAssertTrue(try isExcluded(container.appendingPathComponent("Library")))
    }
  }

  func testMissingRootIsNotRecreatedAndReturnedDataCanBeExcluded() throws {
    try withContainer { container in
      let documents = container.appendingPathComponent("Documents")
      let returning = container.appendingPathComponent("returning-documents")
      let fileName = "kelivo 2.db"
      let original = Data("old database that returns later".utf8)
      try original.write(to: documents.appendingPathComponent(fileName))
      try FileManager.default.moveItem(at: documents, to: returning)
      XCTAssertThrowsError(try AppBackupPolicy.apply(in: container))
      XCTAssertFalse(FileManager.default.fileExists(atPath: documents.path))
      XCTAssertTrue(try isExcluded(container.appendingPathComponent("Library")))
      try FileManager.default.moveItem(at: returning, to: documents)
      try AppBackupPolicy.apply(in: container)
      XCTAssertTrue(try isExcluded(documents))
      XCTAssertEqual(try Data(contentsOf: documents.appendingPathComponent(fileName)), original)
    }
  }

  func testAppLaunchExcludesTheActualContainer() throws {
    let container = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
    for name in ["Documents", "Library"] {
      XCTAssertTrue(try isExcluded(container.appendingPathComponent(name)))
    }
  }

  func testForegroundReappliesTheActualContainerPolicy() throws {
    let container = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
    defer { try? AppBackupPolicy.apply(in: container) }
    var documents = container.appendingPathComponent("Documents")
    var values = URLResourceValues()
    values.isExcludedFromBackup = false
    try documents.setResourceValues(values)
    XCTAssertFalse(try isExcluded(documents))
    let delegate = try XCTUnwrap(UIApplication.shared.delegate as? AppDelegate)
    delegate.applicationDidBecomeActive(UIApplication.shared)
    XCTAssertTrue(try isExcluded(documents))
  }
}

class RunnerTests: XCTestCase {

  @MainActor
  func testNotificationCallbacksAreForwardedByTheApplicationDelegate() {
    XCTAssertTrue(UNUserNotificationCenter.current().delegate is AppDelegate)
  }

  func testBackgroundTaskUsesMillisecondsAndBoundsPresentationText() {
    let task = BackgroundGenerationTask([
      "id": "run", "conversationId": "chat", "startedAt": 1_700_000_000_000,
      "finishedAt": 1_700_000_060_000, "title": String(repeating: "a", count: 200),
      "detail": String(repeating: "b", count: 300), "tokens": 15,
    ])
    XCTAssertEqual(task.startedAt.timeIntervalSince1970, 1_700_000_000)
    XCTAssertEqual(task.finishedAt?.timeIntervalSince1970, 1_700_000_060)
    XCTAssertEqual(task.title.count, 120)
    XCTAssertEqual(task.detail.count, 180)
    XCTAssertEqual(task.conversationId, "chat")
  }

  @MainActor
  private func backgroundCall(_ handler: MobileBackgroundHandler, _ method: String,
                              _ args: Any? = nil) async -> Any? {
    await withCheckedContinuation { continuation in
      handler.handle(FlutterMethodCall(methodName: method, arguments: args)) { value in
        continuation.resume(returning: value)
      }
    }
  }

  @MainActor
  private func backgroundSnapshot(_ revision: Int, _ ids: [String], enabled: Bool = false, live: Bool = false) -> [String: Any] {
    ["revision": revision, "settings": ["iosEnabled": enabled, "liveActivitiesEnabled": live],
     "tasks": ids.map { ["id": $0, "conversationId": "chat-\($0)", "startedAt": 1_700_000_000_000] as [String: Any] }]
  }

  @MainActor
  func testContinuedProcessingRequiresOptInAndAnActualGrant() async throws {
    let permitted = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String])
    let bundle = try XCTUnwrap(Bundle.main.bundleIdentifier)
    XCTAssertTrue(permitted.contains(bundle + ".continued.*"))
    let scheduler = TestContinuedScheduler()
    let handler = MobileBackgroundHandler(scheduler: scheduler)
    defer { handler.prepareForTermination() }
    var covered: [Bool] = []
    handler.onContinuedProcessingChanged = { covered.append($0) }
    var snapshot = backgroundSnapshot(1, ["chat"])
    snapshot["tasks"] = [["id": "chat", "continuedProgress": 0]]
    _ = await backgroundCall(handler, "sync", snapshot)
    XCTAssertEqual(scheduler.registrations, 0)
    snapshot["settings"] = ["continuedProcessingEnabled": true]
    snapshot["revision"] = 2
    let pending = await backgroundCall(handler, "sync", snapshot) as! [String: Any]
    XCTAssertEqual(pending["continuedProcessingSupported"] as? Bool, true)
    XCTAssertEqual(pending["continuedProcessingActive"] as? Bool, false)
    XCTAssertEqual(pending["backgroundTaskActive"] as? Bool, true)
    XCTAssertTrue(covered.isEmpty)
    XCTAssertEqual(scheduler.submissions, 1)

    let grant = TestContinuedTask()
    scheduler.launch?(grant)
    let running = await backgroundCall(handler, "getStatus") as! [String: Any]
    XCTAssertEqual(running["continuedProcessingActive"] as? Bool, true)
    XCTAssertEqual(running["backgroundTaskActive"] as? Bool, false)
    XCTAssertEqual(covered, [true])
    let disabled = await backgroundCall(handler, "sync", backgroundSnapshot(3, ["chat"], enabled: true)) as! [String: Any]
    XCTAssertEqual(disabled["continuedProcessingActive"] as? Bool, false)
    XCTAssertEqual(disabled["backgroundTaskActive"] as? Bool, true)
    XCTAssertEqual(covered, [true, false])
    XCTAssertEqual(grant.completions, [true])
    XCTAssertNil(grant.expirationHandler)
  }

  @MainActor
  func testContinuedProcessingPreservesConcurrentLocationConsumer() async throws {
    let authorization = CLLocationManager().authorizationStatus
    guard authorization == .authorizedAlways || authorization == .authorizedWhenInUse else {
      throw XCTSkip("Requires existing location authorization")
    }
    let scheduler = TestContinuedScheduler()
    let handler = MobileBackgroundHandler(scheduler: scheduler)
    handler.configure(messenger: BackgroundTestMessenger())
    defer { handler.prepareForTermination() }
    let chat: [String: Any] = ["id": "chat", "continuedProgress": 0]
    let video: [String: Any] = ["id": "video"]
    let settings = ["iosEnabled": true, "continuedProcessingEnabled": true, "locationEnabled": true]
    _ = await backgroundCall(handler, "sync", ["revision": 1, "tasks": [chat], "settings": settings])
    let task = TestContinuedTask()
    scheduler.launch?(task)
    NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
    await Task.yield()
    let onlyChat = await backgroundCall(handler, "getStatus") as! [String: Any]
    XCTAssertEqual(onlyChat["locationActive"] as? Bool, false)
    let both = await backgroundCall(handler, "sync", ["revision": 2, "tasks": [chat, video], "settings": settings]) as! [String: Any]
    XCTAssertEqual(both["continuedProcessingActive"] as? Bool, true)
    XCTAssertEqual(both["locationActive"] as? Bool, true)
    let videoOnly = await backgroundCall(handler, "sync", ["revision": 3, "tasks": [video], "settings": settings]) as! [String: Any]
    XCTAssertEqual(task.completions, [true])
    XCTAssertEqual(videoOnly["locationActive"] as? Bool, true)
  }

  @MainActor
  func testContinuedProcessingRejectsLateGrantsAndNeverRegistersTwice() {
    let scheduler = TestContinuedScheduler()
    let controller = ContinuedProcessing(scheduler: scheduler)
    let chat = BackgroundGenerationTask(["id": "a", "continuedProgress": 0])
    controller.sync([chat], tasksLabel: "Tasks", success: true)
    controller.requestIfNeeded(foreground: false)
    XCTAssertEqual(scheduler.registrations, 0)
    scheduler.reject = true
    controller.requestIfNeeded(foreground: true)
    controller.requestIfNeeded(foreground: true)
    XCTAssertEqual(scheduler.submissions, 1)
    XCTAssertFalse(controller.active)
    controller.finish(success: true)

    scheduler.reject = false
    controller.sync([chat], tasksLabel: "Tasks", success: true)
    controller.requestIfNeeded(foreground: true)
    controller.finish(success: false)
    let late = TestContinuedTask()
    controller.sync([chat], tasksLabel: "Tasks", success: true)
    controller.requestIfNeeded(foreground: true)
    scheduler.launch?(late)
    XCTAssertEqual(late.completions, [false])
    XCTAssertFalse(controller.active)
    controller.requestIfNeeded(foreground: true)
    let current = TestContinuedTask()
    scheduler.launch?(current)
    XCTAssertTrue(controller.active)
    controller.finish(success: true)
    controller.finish(success: false)
    XCTAssertEqual(current.completions, [true])
    XCTAssertEqual(current.progress.fractionCompleted, 1)
    XCTAssertEqual(scheduler.registrations, 1)
    XCTAssertEqual(scheduler.submissions, 3)
  }

  @MainActor
  func testContinuedProcessingSpansWorkersAndReportWithoutAnotherSubmission() {
    let scheduler = TestContinuedScheduler()
    let controller = ContinuedProcessing(scheduler: scheduler)
    let parent = BackgroundGenerationTask(["id": "parent", "continuedProgress": 0])
    let report = BackgroundGenerationTask(["id": "report", "continuedProgress": 0])
    controller.sync([parent], tasksLabel: "Tasks", success: true)
    controller.requestIfNeeded(foreground: true)
    let grant = TestContinuedTask()
    scheduler.launch?(grant)
    controller.sync([], batches: ["batch"], tasksLabel: "Tasks", working: "Working", success: true)
    XCTAssertTrue(controller.active)
    XCTAssertEqual(grant.subtitle, "Working")
    controller.sync([report], tasksLabel: "Tasks", success: true)
    controller.requestIfNeeded(foreground: false)
    XCTAssertTrue(controller.active)
    XCTAssertEqual(scheduler.submissions, 1)
    controller.sync([], tasksLabel: "Tasks", success: true)
    XCTAssertEqual(grant.completions, [true])
  }

  @MainActor
  func testContinuedProgressAndStopOnlyCoverParticipatingRuns() async {
    let scheduler = TestContinuedScheduler()
    let controller = ContinuedProcessing(scheduler: scheduler)
    let a = BackgroundGenerationTask(["id": "a", "title": "Chat", "continuedProgress": 0])
    let b = BackgroundGenerationTask(["id": "b", "title": "Private", "detail": "shell", "continuedProgress": 1])
    let other = BackgroundGenerationTask(["id": "scheduled"])
    controller.sync([a, b, other], tasksLabel: "Tasks", success: true)
    controller.requestIfNeeded(foreground: true)
    let task = TestContinuedTask()
    scheduler.launch?(task)
    XCTAssertEqual(task.title, "2 Tasks")
    let progress = task.progress.completedUnitCount
    controller.sync([a, b, other], tasksLabel: "Tasks", success: true)
    XCTAssertEqual(task.progress.completedUnitCount, progress)
    controller.sync([b, other], tasksLabel: "Tasks", success: true)
    XCTAssertEqual(task.subtitle, "shell")
    let privateB = BackgroundGenerationTask(["id": "b", "title": "Kelivo", "detail": "Working", "continuedProgress": 2])
    controller.sync([privateB, other], tasksLabel: "Tasks", success: true)
    XCTAssertEqual(task.title, "Kelivo")
    XCTAssertEqual(task.subtitle, "Working")
    XCTAssertGreaterThan(task.progress.completedUnitCount, progress)
    let stopped = expectation(description: "system stop")
    controller.onInterruption = { ids in
      XCTAssertEqual(ids, ["b"])
      XCTAssertTrue(task.completions.isEmpty)
      XCTAssertTrue(controller.needsAssertion)
      stopped.fulfill()
    }
    let expire = task.expirationHandler
    expire?()
    await fulfillment(of: [stopped], timeout: 2)
    controller.requestIfNeeded(foreground: true)
    XCTAssertEqual(scheduler.submissions, 1)
    XCTAssertEqual(task.completions, [false])
    XCTAssertNil(task.expirationHandler)
    controller.sync([privateB, a, other], tasksLabel: "Tasks", success: false)
    controller.requestIfNeeded(foreground: true)
    let next = TestContinuedTask()
    scheduler.launch?(next)
    XCTAssertEqual(next.title, "Chat")
    expire?()
    await Task.yield()
    XCTAssertTrue(controller.active)
    controller.finish(success: false)
    XCTAssertEqual(next.completions, [false])
  }

  @MainActor
  func testBackgroundDefaultsDoNotAcquireResourcesOrAcceptOlderSnapshots() async {
    let handler = MobileBackgroundHandler()
    let first = await backgroundCall(handler, "sync", backgroundSnapshot(2, ["a", "b"])) as! [String: Any]
    XCTAssertEqual(first["activeTasks"] as? Int, 2)
    XCTAssertEqual(first["backgroundTaskActive"] as? Bool, false)
    XCTAssertEqual(first["locationActive"] as? Bool, false)
    XCTAssertEqual(first["silentAudioActive"] as? Bool, false)
    XCTAssertEqual(first["liveActivityActive"] as? Bool, false)
    let stale = await backgroundCall(handler, "sync", backgroundSnapshot(1, ["old"], enabled: true)) as! [String: Any]
    XCTAssertEqual(stale["activeTasks"] as? Int, 2)
    XCTAssertEqual(stale["backgroundTaskActive"] as? Bool, false)
    _ = await backgroundCall(handler, "sync", backgroundSnapshot(3, []))
    handler.prepareForTermination()
  }

  @MainActor
  func testBackgroundAssertionLivesUntilLastTaskAndStopsWhenDisabled() async {
    let handler = MobileBackgroundHandler()
    let started = await backgroundCall(handler, "sync", backgroundSnapshot(1, ["a", "b"], enabled: true)) as! [String: Any]
    XCTAssertEqual(started["backgroundTaskActive"] as? Bool, true)
    let one = await backgroundCall(handler, "sync", backgroundSnapshot(2, ["b"], enabled: true)) as! [String: Any]
    XCTAssertEqual(one["activeTasks"] as? Int, 1)
    XCTAssertEqual(one["backgroundTaskActive"] as? Bool, true)
    let disabled = await backgroundCall(handler, "sync", backgroundSnapshot(3, ["b"])) as! [String: Any]
    XCTAssertEqual(disabled["backgroundTaskActive"] as? Bool, false)
    let ended = await backgroundCall(handler, "sync", backgroundSnapshot(4, [], enabled: true)) as! [String: Any]
    XCTAssertEqual(ended["backgroundTaskActive"] as? Bool, false)
    handler.prepareForTermination()
  }

  @MainActor
  func testConcurrentTerminalAndRetrySnapshotsKeepTheNewerRun() async {
    let handler = MobileBackgroundHandler()
    let drained = expectation(description: "serial snapshots drained")
    handler.handle(FlutterMethodCall(methodName: "sync", arguments: backgroundSnapshot(1, ["old"]))) { _ in }
    handler.handle(FlutterMethodCall(methodName: "sync", arguments: backgroundSnapshot(3, ["retry"]))) { _ in }
    handler.handle(FlutterMethodCall(methodName: "sync", arguments: backgroundSnapshot(2, []))) { value in
      XCTAssertEqual((value as? [String: Any])?["activeTasks"] as? Int, 1)
      drained.fulfill()
    }
    await fulfillment(of: [drained], timeout: 5)
    _ = await backgroundCall(handler, "sync", backgroundSnapshot(4, []))
    handler.prepareForTermination()
  }

  @MainActor
  func testNarrationBufferingLeaseIsIndependentAndReleasedOnPause() async {
    let handler = MobileBackgroundHandler()
    _ = await backgroundCall(handler, "sync", ["revision": 1, "tasks": [], "settings": ["backgroundSpeechEnabled": true]])
    _ = await backgroundCall(handler, "audioOwner", ["owner": "speechBuffering", "active": true])
    let buffering = await backgroundCall(handler, "getStatus") as! [String: Any]
    XCTAssertEqual(buffering["backgroundTaskActive"] as? Bool, true)
    XCTAssertEqual(buffering["silentAudioActive"] as? Bool, false)
    _ = await backgroundCall(handler, "audioOwner", ["owner": "speechBuffering", "active": false])
    let paused = await backgroundCall(handler, "getStatus") as! [String: Any]
    XCTAssertEqual(paused["backgroundTaskActive"] as? Bool, false)
    handler.prepareForTermination()
  }

  @MainActor
  func testNarrationTakesOverGenerationResourcesUntilPause() async throws {
    let authorization = CLLocationManager().authorizationStatus
    guard authorization == .authorizedAlways || authorization == .authorizedWhenInUse else {
      throw XCTSkip("Requires existing location authorization; this test never requests permission")
    }
    let handler = MobileBackgroundHandler()
    handler.configure(messenger: BackgroundTestMessenger())
    defer { handler.prepareForTermination() }
    let settings: [String: Any] = ["iosEnabled": true, "backgroundSpeechEnabled": true, "locationEnabled": true]
    var snapshot = backgroundSnapshot(1, ["generation"])
    snapshot["settings"] = settings
    _ = await backgroundCall(handler, "sync", snapshot)
    NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
    await Task.yield()
    let generating = await backgroundCall(handler, "getStatus") as! [String: Any]
    XCTAssertEqual(generating["backgroundTaskActive"] as? Bool, true)
    XCTAssertEqual(generating["locationActive"] as? Bool, true)
    _ = await backgroundCall(handler, "audioOwner", ["owner": "speechBuffering", "active": true])
    let narration = await backgroundCall(handler, "sync", ["revision": 2, "tasks": [], "settings": settings]) as! [String: Any]
    XCTAssertEqual(narration["activeTasks"] as? Int, 0)
    XCTAssertEqual(narration["backgroundTaskActive"] as? Bool, true)
    XCTAssertEqual(narration["locationActive"] as? Bool, true)
    XCTAssertEqual(narration["silentAudioActive"] as? Bool, false)
    _ = await backgroundCall(handler, "audioOwner", ["owner": "speechBuffering", "active": false])
    let paused = await backgroundCall(handler, "getStatus") as! [String: Any]
    XCTAssertEqual(paused["backgroundTaskActive"] as? Bool, false)
    XCTAssertEqual(paused["locationActive"] as? Bool, false)
  }

  @MainActor
  func testActivityConversationLinkIsBufferedForColdStartAndConsumedOnce() async {
    let handler = MobileBackgroundHandler()
    XCTAssertFalse(handler.receive(URL(string: "kelivo://unrelated/chat")!))
    XCTAssertTrue(handler.receive(URL(string: "kelivo://conversation/chat-123")!))
    let pending = await backgroundCall(handler, "takePendingConversation")
    XCTAssertEqual(pending as? String, "chat-123")
    let again = await backgroundCall(handler, "takePendingConversation")
    XCTAssertNil(again)
    handler.prepareForTermination()
  }

  @MainActor
  func testLiveActivityCreationCompletionAndRetryAreSerialized() async throws {
    guard #available(iOS 16.2, *), MobileBackgroundHandler.liveActivitiesSupported,
          ActivityAuthorizationInfo().areActivitiesEnabled else {
      throw XCTSkip("ActivityKit is not authorized on this test device")
    }
    let handler = MobileBackgroundHandler()
    let drained = expectation(description: "ActivityKit operations completed")
    handler.handle(FlutterMethodCall(methodName: "sync", arguments: backgroundSnapshot(1, ["old"], live: true))) { value in
      XCTAssertEqual((value as? [String: Any])?["liveActivityActive"] as? Bool, true,
                     "\(String(describing: value))")
    }
    handler.handle(FlutterMethodCall(methodName: "sync", arguments: backgroundSnapshot(2, [], live: true))) { value in
      XCTAssertEqual((value as? [String: Any])?["liveActivityActive"] as? Bool, false)
    }
    handler.handle(FlutterMethodCall(methodName: "sync", arguments: backgroundSnapshot(3, ["retry", "second"], live: true))) { value in
      XCTAssertEqual((value as? [String: Any])?["activeTasks"] as? Int, 2)
      XCTAssertEqual((value as? [String: Any])?["liveActivityActive"] as? Bool, true,
                     "\(String(describing: value))")
      drained.fulfill()
    }
    await fulfillment(of: [drained], timeout: 10)
    let one = await backgroundCall(handler, "sync", backgroundSnapshot(4, ["second"], live: true)) as! [String: Any]
    XCTAssertEqual(one["liveActivityActive"] as? Bool, true)
    _ = await backgroundCall(handler, "sync", backgroundSnapshot(5, []))
    XCTAssertFalse(Activity<KelivoGenerationActivityAttributes>.activities.contains { $0.activityState == .active })
    handler.prepareForTermination()
  }

  @MainActor
  func testOrphanedLiveActivitiesAreEndedWhenRuntimeStartsDisabled() async throws {
    guard #available(iOS 16.2, *), MobileBackgroundHandler.liveActivitiesSupported,
          ActivityAuthorizationInfo().areActivitiesEnabled else {
      throw XCTSkip("ActivityKit is not authorized on this test device")
    }
    let state = KelivoGenerationActivityAttributes.ContentState(
      displayTitle: "Orphan", detail: "Generating", tokenCount: 0, startedAt: Date(),
      finishedAt: nil, activeTaskCount: 1, conversationId: "orphan", outcome: "", staleMessage: "Stale")
    let orphan = try Activity.request(attributes: KelivoGenerationActivityAttributes(groupId: UUID().uuidString),
      content: ActivityContent(state: state, staleDate: Date().addingTimeInterval(60)), pushType: nil)
    let handler = MobileBackgroundHandler()
    _ = await backgroundCall(handler, "sync", backgroundSnapshot(1, []))
    XCTAssertTrue(orphan.activityState == .ended || orphan.activityState == .dismissed)
    handler.prepareForTermination()
  }

  @MainActor
  func testSystemEndedActivityDoesNotReappearUntilANewRunStarts() async throws {
    guard #available(iOS 16.2, *), MobileBackgroundHandler.liveActivitiesSupported,
          ActivityAuthorizationInfo().areActivitiesEnabled else {
      throw XCTSkip("ActivityKit is not authorized on this test device")
    }
    let handler = MobileBackgroundHandler()
    _ = await backgroundCall(handler, "sync", backgroundSnapshot(1, ["removed"], live: true))
    let activity = try XCTUnwrap(Activity<KelivoGenerationActivityAttributes>.activities.first {
      $0.content.state.conversationId == "chat-removed"
    })
    await activity.end(nil, dismissalPolicy: .immediate)
    let removed = await backgroundCall(handler, "sync", backgroundSnapshot(2, ["removed"], live: true)) as! [String: Any]
    XCTAssertEqual(removed["liveActivityActive"] as? Bool, false)
    let next = await backgroundCall(handler, "sync", backgroundSnapshot(3, ["new"], live: true)) as! [String: Any]
    XCTAssertEqual(next["liveActivityActive"] as? Bool, true)
    _ = await backgroundCall(handler, "sync", backgroundSnapshot(4, []))
    handler.prepareForTermination()
  }

  private let start = Date(timeIntervalSince1970: 1_700_000_000)
  private let end = Date(timeIntervalSince1970: 1_700_086_400)

  private func sample(_ flow: Int, cycleStart: Bool = false) -> HKCategorySample {
    let metadata = [HKMetadataKeyMenstrualCycleStart: cycleStart]
    return HKCategorySample(
      type: HKObjectType.categoryType(forIdentifier: .menstrualFlow)!,
      value: flow, start: start, end: end, metadata: metadata
    )
  }

  func testMissingMenstrualDataIsNotNoFlow() {
    let missing = HealthToolHandler.menstrualFlowSummary([], start: start, end: end)
    XCTAssertEqual(missing["status"] as? String, "unavailable")
    XCTAssertEqual((missing["records"] as? [[String: Any]])?.count, 0)
    let noFlow = HealthToolHandler.menstrualFlowSummary([sample(5)], start: start, end: end)
    XCTAssertEqual(noFlow["status"] as? String, "ok")
    XCTAssertEqual((noFlow["records"] as? [[String: Any]])?.first?["flow"] as? String, "none")
  }

  func testMenstrualRecordsPreserveFlowDatesAndCycleMarkers() {
    let samples = [sample(1, cycleStart: true), sample(2, cycleStart: false),
                   sample(3), sample(4), sample(5)]
    let summary = HealthToolHandler.menstrualFlowSummary(
      samples, start: start.addingTimeInterval(3600), end: end
    )
    let records = summary["records"] as! [[String: Any]]
    XCTAssertEqual(records.compactMap { $0["flow"] as? String },
                   ["unspecified", "light", "medium", "heavy", "none"])
    XCTAssertEqual(records[0]["start"] as? String, DeviceToolsSupport.formatDateTime(start))
    XCTAssertEqual(records[0]["end"] as? String, DeviceToolsSupport.formatDateTime(end))
    XCTAssertEqual(records[0]["is_cycle_start"] as? Bool, true)
    XCTAssertEqual(records[1]["is_cycle_start"] as? Bool, false)
    XCTAssertEqual(records[2]["is_cycle_start"] as? Bool, false)
    XCTAssertEqual(summary["truncated"] as? Bool, false)
  }

  func testMenstrualRecordLimitReportsOmittedRecords() {
    let samples = Array(repeating: sample(2), count: 181)
    let summary = HealthToolHandler.menstrualFlowSummary(samples, start: start, end: end)
    XCTAssertEqual((summary["records"] as? [[String: Any]])?.count, 180)
    XCTAssertEqual(summary["truncated"] as? Bool, true)
    let exactLimit = HealthToolHandler.menstrualFlowSummary(Array(samples.prefix(180)), start: start, end: end)
    XCTAssertEqual(exactLimit["truncated"] as? Bool, false)
  }

  private func sleepSample(_ value: Int, from: Double, to: Double) -> HKCategorySample {
    HKCategorySample(
      type: HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!, value: value,
      start: start.addingTimeInterval(from * 60), end: start.addingTimeInterval(to * 60)
    )
  }

  func testInBedOnlyReturnsRecordedTimeWithoutInventingSleep() {
    let summary = HealthToolHandler.sleepSummary(
      [sleepSample(0, from: 0, to: 420)], start: start, end: end
    )
    XCTAssertEqual(summary["status"] as? String, "ok")
    let bed = summary["in_bed"] as! [String: Any]
    XCTAssertEqual(bed["duration_minutes"] as? Int, 420)
    let asleep = summary["asleep"] as! [String: Any]
    XCTAssertEqual(asleep["status"] as? String, "unavailable")
    XCTAssertNil(asleep["duration_minutes"])
    XCTAssertEqual((summary["awake"] as? [String: Any])?["status"] as? String, "unavailable")
  }

  func testSleepStagesAndDaytimeNapAreSeparateAndDeduplicated() throws {
    guard #available(iOS 16.0, *) else { throw XCTSkip("Sleep stages require iOS 16") }
    // Bed, awake, core, deep, REM, and unspecified sleep, including two sources
    // covering the same sleep and a separate daytime nap.
    let samples = [
      sleepSample(0, from: 0, to: 480), sleepSample(2, from: 0, to: 30),
      sleepSample(3, from: 30, to: 180), sleepSample(3, from: 60, to: 180),
      sleepSample(4, from: 180, to: 240), sleepSample(5, from: 240, to: 300),
      sleepSample(1, from: 30, to: 360), sleepSample(3, from: 900, to: 930),
    ]
    let summary = HealthToolHandler.sleepSummary(samples, start: start, end: end)
    let asleep = summary["asleep"] as! [String: Any]
    XCTAssertEqual(asleep["duration_minutes"] as? Int, 360)
    XCTAssertEqual((asleep["intervals"] as? [[String: Any]])?.count, 2)
    XCTAssertEqual((summary["in_bed"] as? [String: Any])?["duration_minutes"] as? Int, 480)
    XCTAssertEqual((summary["awake"] as? [String: Any])?["duration_minutes"] as? Int, 30)
    let stages = summary["stages"] as! [String: [String: Any]]
    XCTAssertEqual(stages["unspecified"]?["duration_minutes"] as? Int, 330)
    if #available(iOS 16.0, *) {
      XCTAssertEqual(stages["core"]?["duration_minutes"] as? Int, 180)
      XCTAssertEqual(stages["deep"]?["duration_minutes"] as? Int, 60)
      XCTAssertEqual(stages["rem"]?["duration_minutes"] as? Int, 60)
    }
    XCTAssertTrue(JSONSerialization.isValidJSONObject(summary))
  }

  func testSleepClipsOverlappingSamplesToWindowAndKeepsGaps() {
    let windowEnd = start.addingTimeInterval(120 * 60)
    let samples = [
      sleepSample(1, from: -120, to: -60), sleepSample(1, from: -30, to: 30),
      sleepSample(1, from: 10, to: 60), sleepSample(1, from: 90, to: 150),
      sleepSample(1, from: 150, to: 180),
    ]
    let summary = HealthToolHandler.sleepSummary(samples, start: start, end: windowEnd)
    let asleep = summary["asleep"] as! [String: Any]
    XCTAssertEqual(asleep["duration_minutes"] as? Int, 90)
    let intervals = asleep["intervals"] as! [[String: String]]
    XCTAssertEqual(intervals.count, 2)
    XCTAssertEqual(intervals[0]["start"], DeviceToolsSupport.formatDateTime(start))
    XCTAssertEqual(intervals[0]["end"], DeviceToolsSupport.formatDateTime(start.addingTimeInterval(3600)))
    XCTAssertEqual(intervals[1]["end"], DeviceToolsSupport.formatDateTime(windowEnd))
  }

  func testMissingSleepAndAwakeOnlyDoNotImplyZeroSleep() {
    let missing = HealthToolHandler.sleepSummary([], start: start, end: end)
    XCTAssertEqual(missing["status"] as? String, "unavailable")
    let awakeOnly = HealthToolHandler.sleepSummary(
      [sleepSample(2, from: 30, to: 45)], start: start, end: end
    )
    XCTAssertEqual(awakeOnly["status"] as? String, "ok")
    XCTAssertEqual((awakeOnly["awake"] as? [String: Any])?["duration_minutes"] as? Int, 15)
    let asleep = awakeOnly["asleep"] as! [String: Any]
    XCTAssertEqual(asleep["status"] as? String, "unavailable")
    XCTAssertNil(asleep["duration_minutes"])
  }

}

final class CalendarEventEditorTests: XCTestCase {
  private let calendar = DeviceToolsSupport.isoCalendar()
  private let store = EKEventStore()

  private func makeEvent() throws -> EKEvent {
    let event = EKEvent(eventStore: store)
    event.title = "Original"
    event.startDate = try XCTUnwrap(DeviceToolsSupport.parseTime("2026-12-24T09:00", calendar: calendar))
    event.endDate = event.startDate.addingTimeInterval(3600)
    event.location = "Office"
    event.notes = "Bring notes"
    event.addAlarm(EKAlarm(relativeOffset: -600))
    return event
  }

  func testPartialEditPreservesOmittedFieldsAndCanClearReminders() throws {
    let event = try makeEvent()
    let start = event.startDate
    let end = event.endDate
    XCTAssertTrue(CalendarEventEditor.apply(["title": "Edited", "location": ""], to: event, calendar: calendar))
    XCTAssertEqual(event.title, "Edited")
    XCTAssertNil(event.location)
    XCTAssertEqual(event.notes, "Bring notes")
    XCTAssertEqual(event.startDate, start)
    XCTAssertEqual(event.endDate, end)
    XCTAssertEqual(CalendarEventEditor.details(event, calendar: calendar)["reminders"] as? [Int], [10])
    XCTAssertTrue(CalendarEventEditor.apply(["reminders": [30, 0]], to: event, calendar: calendar))
    XCTAssertEqual(CalendarEventEditor.details(event, calendar: calendar)["reminders"] as? [Int], [0, 30])
    XCTAssertTrue(CalendarEventEditor.apply(["reminders": []], to: event, calendar: calendar))
    XCTAssertFalse(event.hasAlarms)
  }

  func testAllDayExclusiveEndAndBackToTimedEvent() throws {
    let event = try makeEvent()
    XCTAssertTrue(CalendarEventEditor.apply([
      "all_day": true, "start": "2026-12-24", "end": "2026-12-26",
    ], to: event, calendar: calendar))
    let details = CalendarEventEditor.details(event, calendar: calendar)
    XCTAssertEqual(details["start"] as? String, "2026-12-24")
    XCTAssertEqual(details["end"] as? String, "2026-12-26")
    XCTAssertEqual(details["all_day"] as? Bool, true)
    XCTAssertTrue(CalendarEventEditor.apply([
      "all_day": false, "start": "2026-12-24T11:00:00.000Z", "end": "2026-12-24T12:00:00.000Z",
    ], to: event, calendar: calendar))
    XCTAssertFalse(event.isAllDay)
    XCTAssertEqual(event.endDate.timeIntervalSince(event.startDate), 3600)
    XCTAssertFalse(CalendarEventEditor.apply(["start": "invalid"], to: event, calendar: calendar))
  }

  func testReminderResultReportsTruncationAndFailedVerification() {
    let result = CalendarEventEditor.reminderResult(requested: [30, 10], saved: [EKAlarm(relativeOffset: -600)])
    XCTAssertEqual(result["reminders"] as? [Int], [10])
    XCTAssertEqual(result["reminders_requested"] as? [Int], [30, 10])
    XCTAssertNotNil(result["warning"])
    XCTAssertNotNil(CalendarEventEditor.reminderResult(requested: [], saved: nil)["warning"])
    XCTAssertNil(CalendarEventEditor.reminderResult(requested: [], saved: [])["warning"])
  }

  func testRecurringEventsAndSpecialAlarmsAreMarked() throws {
    let event = try makeEvent()
    event.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil))
    event.addAlarm(EKAlarm(absoluteDate: event.startDate))
    let details = CalendarEventEditor.details(event, calendar: calendar)
    XCTAssertEqual(details["recurring"] as? Bool, true)
    XCTAssertEqual(details["has_other_reminders"] as? Bool, true)
    XCTAssertEqual(details["reminders"] as? [Int], [10])
  }
}
