import BackgroundTasks
import UIKit

// Keep the iOS 26 types behind the scheduler boundary. A task is granted only
// when the launch handler runs, not when submit() returns.
protocol ContinuedTask: AnyObject, ProgressReporting {
  var expirationHandler: (() -> Void)? { get set }
  func updateTitle(_ title: String, subtitle: String)
  func setTaskCompleted(success: Bool)
}

@MainActor
protocol ContinuedTaskScheduling {
  func register(_ launch: @escaping (ContinuedTask) -> Void) -> Bool
  func submit(title: String, subtitle: String, rejected: @escaping @MainActor (Error) -> Void)
}

@available(iOS 26.0, *)
extension BGContinuedProcessingTask: ContinuedTask {}

@available(iOS 26.0, *)
@MainActor
private struct SystemContinuedTaskScheduler: ContinuedTaskScheduling {
  // One concrete identifier for the app's single group of active chats.
  // Registrations live for the whole process and cannot be removed.
  let identifier: String

  func register(_ launch: @escaping (ContinuedTask) -> Void) -> Bool {
    BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { task in
      guard let continued = task as? BGContinuedProcessingTask else {
        task.setTaskCompleted(success: false)
        return
      }
      launch(continued)
    }
  }

  func submit(title: String, subtitle: String, rejected: @escaping @MainActor (Error) -> Void) {
    DispatchQueue.global(qos: .userInitiated).async { [identifier] in
      let request = BGContinuedProcessingTaskRequest(identifier: identifier, title: title, subtitle: subtitle)
      request.strategy = .fail
      do {
        try BGTaskScheduler.shared.submit(request)
      } catch {
        DispatchQueue.main.async { rejected(error) }
      }
    }
  }
}

@MainActor
final class ContinuedProcessing {
  static func systemScheduler() -> ContinuedTaskScheduling? {
    guard #available(iOS 26.0, *), !ProcessInfo.processInfo.isiOSAppOnMac,
          let bundle = Bundle.main.bundleIdentifier else { return nil }
    return SystemContinuedTaskScheduler(identifier: bundle + ".continued.chat")
  }

  private let scheduler: ContinuedTaskScheduling
  private var registered = false
  private var pending = false
  private var attempted = false
  private var task: ContinuedTask?
  private var members: [String: Int] = [:]
  private var stopping: Set<String> = []
  private var title = ""
  private var subtitle = ""
  var active: Bool { task != nil }
  var hasWork: Bool { !members.isEmpty }
  var needsAssertion: Bool { hasWork || !stopping.isEmpty }
  var onChange: (() -> Void)?
  var onInterruption: (([String]) -> Void)?
  var onError: ((String) -> Void)?

  init(scheduler: ContinuedTaskScheduling) {
    self.scheduler = scheduler
  }

  func sync(_ tasks: [BackgroundGenerationTask], batches: [String] = [],
            tasksLabel: String, working: String = "Kelivo", success: Bool) {
    // A stopped turn may still be saving its last checkpoint when a new one
    // starts. Never attach it to the new card, even on overlapping snapshots.
    if !stopping.isEmpty {
      stopping.formIntersection(tasks.map(\.id) + batches)
    }
    var next: [String: Int] = [:]
    var first: BackgroundGenerationTask?
    for item in tasks {
      guard let progress = item.continuedProgress, !stopping.contains(item.id) else { continue }
      if first == nil { first = item }
      next[item.id] = progress
    }
    let count = next.count
    // Keep the same grant through the gaps between queued workers and their
    // automatic report without counting the delegation as another chat.
    for id in batches where !stopping.contains(id) { next[id] = 0 }
    guard !next.isEmpty else {
      if hasWork { finish(success: success) }
      return
    }
    let changed = members != next
    members = next
    let newTitle = count > 1 ? "\(count) \(tasksLabel)" : first?.title ?? "Kelivo"
    let newSubtitle = first?.detail ?? working
    if title != newTitle || subtitle != newSubtitle {
      title = newTitle
      subtitle = newSubtitle
      task?.updateTitle(title, subtitle: subtitle)
    }
    if changed, let task { advance(task) }
  }

  func requestIfNeeded(foreground: Bool) {
    guard foreground, hasWork, !attempted, !pending else { return }
    attempted = true
    if !registered {
      registered = scheduler.register { [weak self] task in
        guard let self else { task.setTaskCompleted(success: false); return }
        self.start(task)
      }
    }
    guard registered else { onError?("continued_processing_registration_failed"); return }
    pending = true
    scheduler.submit(title: title, subtitle: subtitle) { [weak self] error in
      guard let self, self.pending else { return }
      self.pending = false
      if self.attempted {
        self.onError?("continued_processing_unavailable: \(error.localizedDescription)")
      }
      self.onChange?()
    }
  }

  private func start(_ granted: ContinuedTask) {
    // .fail never queues work for later. Drain an accepted request even when
    // the chat ended before delivery, without attaching it to a newer run.
    guard pending, attempted, !members.isEmpty else {
      pending = false
      granted.setTaskCompleted(success: false)
      onChange?()
      return
    }
    pending = false
    task = granted
    granted.expirationHandler = { [weak self, weak granted] in
      DispatchQueue.main.async {
        guard let self, let granted, self.task === granted else { return }
        let ids = self.interruptMembers()
        self.task = nil
        granted.expirationHandler = nil
        // Expiry and Stop share this handler. Reacquire the short UIKit
        // assertions for cancellation and checkpointing before releasing iOS.
        self.onChange?()
        self.onInterruption?(ids)
        granted.setTaskCompleted(success: false)
      }
    }
    granted.updateTitle(title, subtitle: subtitle)
    advance(granted)
    onChange?()
  }

  func interruptMembers() -> [String] {
    let ids = Array(members.keys)
    stopping.formUnion(ids)
    members.removeAll()
    attempted = false
    return ids
  }

  private func advance(_ task: ContinuedTask) {
    // The number of tool rounds / streamed chunks isn't known in advance.
    // Advance only on actual updates and leave room for subsequent work.
    let progress = task.progress
    let completed = progress.completedUnitCount + 1
    progress.totalUnitCount = completed + 100
    progress.completedUnitCount = completed
  }

  func finish(success: Bool) {
    attempted = false
    members.removeAll()
    title = ""
    subtitle = ""
    guard let task else { return }
    self.task = nil
    task.expirationHandler = nil
    if success { task.progress.completedUnitCount = task.progress.totalUnitCount }
    task.setTaskCompleted(success: success)
  }
}
