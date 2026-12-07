import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    let chrome = PanelChrome()
    let hotkey = HotkeyCenter()
    private var panel: FloatingPanel?
    private var status: StatusItemController?
    private var screenObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .aqua)
        MainMenu.install(aboutTarget: self)

        let panel = FloatingPanel()
        self.panel = panel
        chrome.attach(panel)

        let hosting = NSHostingView(rootView: RootView(model: model, chrome: chrome))
        // Empty sizing options keep SwiftUI from pushing minSize above the
        // collapsed height of 46. See FloatingPanel.
        hosting.sizingOptions = []
        hosting.appearance = NSAppearance(named: .aqua)
        panel.install(hosting)

        status = StatusItemController(model: model, chrome: chrome)
        hotkey.onFire = { [weak chrome] in
            chrome?.toggleVisible()
        }
        hotkey.register()
        chrome.restore()
        model.start()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak chrome] _ in
            Task { @MainActor in
                chrome?.ensureOnScreen()
            }
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        model.refreshIfNeeded()
    }

    func applicationWillTerminate(_ notification: Notification) {
        chrome.persist()
        model.flush()
        hotkey.unregister()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    @objc func showAbout(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "Will Do It Preview"
        alert.informativeText = "菜单栏任务面板的预览版。任务保存在独立的 WillDoItPreview 目录，不会读写正式版 Will Do It 的数据。这个预览只读系统日历，不会修改任何日历。"
        alert.addButton(withTitle: "好")
        alert.runModal()
    }
}

@main
@MainActor
enum AppLauncher {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        // NSApplication.delegate is weak; keep the instance for the run loop.
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
