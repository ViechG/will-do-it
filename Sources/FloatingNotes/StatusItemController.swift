import AppKit
import Combine

@MainActor
final class StatusItemController: NSObject {
    private let item: NSStatusItem
    private let model: AppModel
    private let chrome: PanelChrome
    private var bag = Set<AnyCancellable>()

    init(model: AppModel, chrome: PanelChrome) {
        self.model = model
        self.chrome = chrome
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        let image = NSImage(systemSymbolName: "checklist", accessibilityDescription: "Will Do It")
        image?.isTemplate = true
        item.button?.image = image
        item.button?.imagePosition = .imageLeading
        item.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        item.button?.target = self
        item.button?.action = #selector(click(_:))
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        apply(count: model.incompleteCount)
        model.$tasks
            .receive(on: RunLoop.main)
            .sink { [weak self] tasks in
                let count = tasks.reduce(0) { $0 + ($1.done ? 0 : 1) }
                self?.apply(count: count)
            }
            .store(in: &bag)
    }

    private func apply(count: Int) {
        guard let button = item.button else { return }
        if count > 99 {
            button.title = " 99+"
        } else if count > 0 {
            button.title = " \(count)"
        } else {
            button.title = ""
        }
        button.toolTip = count > 0 ? "Will Do It · 未完成 \(count) · ⌥X" : "Will Do It · ⌥X"
    }

    @objc private func click(_ sender: Any?) {
        let event = NSApp.currentEvent
        let right = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        if right {
            showMenu()
        } else {
            chrome.toggleVisible()
        }
    }

    private func showMenu() {
        let menu = NSMenu()
        let toggle = menu.addItem(
            withTitle: chrome.isVisible ? "隐藏面板" : "显示面板",
            action: #selector(togglePanel),
            keyEquivalent: ""
        )
        toggle.target = self
        let sync = menu.addItem(withTitle: "同步日历", action: #selector(syncNow), keyEquivalent: "")
        sync.target = self
        let settings = menu.addItem(withTitle: "设置", action: #selector(openSettings), keyEquivalent: "")
        settings.target = self
        menu.addItem(.separator())
        let quit = menu.addItem(
            withTitle: "退出 Will Do It",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        quit.target = NSApp
        guard let button = item.button else { return }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 2), in: button)
    }

    @objc private func togglePanel() { chrome.toggleVisible() }
    @objc private func syncNow() { model.sync() }
    @objc private func openSettings() {
        if chrome.collapsed { chrome.toggleCollapsed() }
        chrome.show()
        model.showSettings = true
    }
}
