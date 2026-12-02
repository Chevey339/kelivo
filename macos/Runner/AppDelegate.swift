import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var loginLaunch: Bool?
  private var launchCallbacks: [(Bool) -> Void] = []
  private var defaultsObserver: NSObjectProtocol?
  private var appearanceObserver: NSKeyValueObservation?
  private var usingDarkDockIcon = false

  override func applicationDidFinishLaunching(_ notification: Notification) {
    let event = NSAppleEventManager.shared().currentAppleEvent
    let launchedAtLogin = event?.eventID == kAEOpenApplication
      && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    loginLaunch = launchedAtLogin
    for callback in launchCallbacks { callback(launchedAtLogin) }
    launchCallbacks.removeAll()

    defaultsObserver = NotificationCenter.default.addObserver(
      forName: UserDefaults.didChangeNotification, object: UserDefaults.standard, queue: .main
    ) { [weak self] _ in self?.updateDockIcon() }
    appearanceObserver = NSApp.observe(\.effectiveAppearance, options: [.initial, .new]) {
      [weak self] _, _ in self?.updateDockIcon()
    }
  }

  deinit {
    if let defaultsObserver { NotificationCenter.default.removeObserver(defaultsObserver) }
  }

  private func updateDockIcon() {
    // SharedPreferences stores BusinessKeyRegistry's device-local key with a flutter. prefix.
    let followsAppearance = UserDefaults.standard.bool(forKey: "flutter.macos_dock_icon_follows_appearance_v1")
    let useDarkIcon = followsAppearance
      && NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    guard useDarkIcon != usingDarkDockIcon else { return }
    usingDarkDockIcon = useDarkIcon
    NSApp.applicationIconImage = useDarkIcon ? NSImage(named: "DockIconDark") : nil
  }

  func readLoginLaunch(_ completion: @escaping (Bool) -> Void) {
    if let value = loginLaunch {
      completion(value)
    } else {
      launchCallbacks.append(completion)
    }
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    let mainWindow = sender.windows.first { $0 is MainFlutterWindow }
      ?? sender.windows.first { $0.canBecomeKey }

    if let window = mainWindow {
      if window.isMiniaturized {
        window.deminiaturize(self)
      }
      window.orderFrontRegardless()
      window.makeKeyAndOrderFront(self)
    }

    sender.activate(ignoringOtherApps: true)
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
