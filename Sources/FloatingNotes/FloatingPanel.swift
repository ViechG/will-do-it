import AppKit
import SwiftUI

enum Metrics {
    static let collapsedHeight: CGFloat = 46
    static let buttonReserve: CGFloat = 116
    static let minWidth: CGFloat = 300
    static let minExpandedHeight: CGFloat = 360
    static let defaultWidth: CGFloat = 380
    static let defaultHeight: CGFloat = 560
}

private enum PanelKeys {
    static let frame = "panelFrame"
    static let collapsed = "panelCollapsed"
    static let visible = "panelVisible"
}

/// Borderless floating panel. `minSize.height` stays at 46 for the whole
/// lifetime of the window: raising it to the expanded minimum is what makes a
/// later collapse snap back open. Expanded drags enforce 360 themselves.
final class FloatingPanel: NSPanel {
    var onGeometryChange: (() -> Void)?
    private var suppressGeometry = false

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Metrics.defaultWidth, height: Metrics.defaultHeight),
            styleMask: [.borderless, .nonactivatingPanel, .resizable],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovable = true
        isMovableByWindowBackground = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        appearance = NSAppearance(named: .aqua)
        becomesKeyOnlyIfNeeded = false
        minSize = NSSize(width: Metrics.minWidth, height: Metrics.collapsedHeight)
        maxSize = NSSize(width: 1200, height: 1400)
        delegate = self
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown {
            NSApp.activate()
        }
        super.sendEvent(event)
    }

    func install(_ hosting: NSView) {
        hosting.wantsLayer = true
        hosting.layer?.cornerRadius = 14
        hosting.layer?.masksToBounds = true
        hosting.translatesAutoresizingMaskIntoConstraints = false
        let container = NSView()
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor
        contentView = container
        container.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: container.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
    }

    func setProgrammaticFrame(_ frame: NSRect, animate: Bool) {
        suppressGeometry = true
        setFrame(frame, display: true, animate: animate)
        if animate {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                Task { @MainActor in
                    self?.suppressGeometry = false
                }
            }
        } else {
            suppressGeometry = false
        }
    }
}

extension FloatingPanel: NSWindowDelegate {
    func windowDidMove(_ notification: Notification) {
        guard !suppressGeometry else { return }
        onGeometryChange?()
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        guard !suppressGeometry else { return }
        onGeometryChange?()
    }
}

@MainActor
final class PanelChrome: ObservableObject {
    @Published var collapsed = false
    @Published private(set) var isVisible = false
    private weak var panel: FloatingPanel?
    private var expandedHeight = Metrics.defaultHeight
    private let defaults = UserDefaults.standard

    func attach(_ panel: FloatingPanel) {
        self.panel = panel
        panel.onGeometryChange = { [weak self] in
            self?.persist()
        }
    }

    func restore() {
        guard let panel else { return }
        let saved = Self.frame(from: defaults.string(forKey: PanelKeys.frame) ?? "")
        let frame = Self.usable(saved) ?? Self.defaultFrame()
        expandedHeight = frame.height >= Metrics.minExpandedHeight ? frame.height : Metrics.defaultHeight
        collapsed = defaults.bool(forKey: PanelKeys.collapsed)
        var applied = frame
        if collapsed {
            let top = applied.maxY
            applied.size.height = Metrics.collapsedHeight
            applied.origin.y = top - Metrics.collapsedHeight
        } else if applied.height < Metrics.minExpandedHeight {
            let top = applied.maxY
            applied.size.height = expandedHeight
            applied.origin.y = top - expandedHeight
        }
        panel.minSize = NSSize(width: Metrics.minWidth, height: Metrics.collapsedHeight)
        panel.setProgrammaticFrame(Self.clamped(applied), animate: false)
        let visible = (defaults.object(forKey: PanelKeys.visible) as? Bool) ?? true
        if visible {
            show()
        } else {
            hide()
        }
    }

    func toggleCollapsed() {
        guard let panel else { return }
        if collapsed {
            var frame = panel.frame
            let top = frame.maxY
            let height = max(expandedHeight, Metrics.minExpandedHeight)
            frame.size.height = height
            frame.origin.y = top - height
            panel.setProgrammaticFrame(Self.clamped(frame), animate: true)
            collapsed = false
        } else {
            expandedHeight = max(panel.frame.height, Metrics.minExpandedHeight)
            var frame = panel.frame
            let top = frame.maxY
            frame.size.height = Metrics.collapsedHeight
            frame.origin.y = top - Metrics.collapsedHeight
            panel.setProgrammaticFrame(frame, animate: true)
            collapsed = true
        }
        persist()
    }

    func toggleVisible() {
        if isVisible { hide() } else { show() }
    }

    func show() {
        guard let panel else { return }
        if Self.usable(panel.frame) == nil {
            panel.setProgrammaticFrame(Self.defaultFrame(), animate: false)
        }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate()
        isVisible = true
        persist()
    }

    func hide() {
        panel?.orderOut(nil)
        isVisible = false
        persist()
    }

    func ensureOnScreen() {
        guard let panel, Self.usable(panel.frame) == nil else { return }
        var frame = Self.defaultFrame()
        if collapsed {
            let top = frame.maxY
            frame.size.height = Metrics.collapsedHeight
            frame.origin.y = top - Metrics.collapsedHeight
        }
        panel.setProgrammaticFrame(frame, animate: false)
        persist()
    }

    func persist() {
        guard let panel else { return }
        var frame = panel.frame
        if collapsed {
            frame.size.height = max(expandedHeight, Metrics.minExpandedHeight)
            frame.origin.y = panel.frame.maxY - frame.size.height
        } else {
            expandedHeight = max(panel.frame.height, Metrics.minExpandedHeight)
        }
        defaults.set(Self.encode(frame), forKey: PanelKeys.frame)
        defaults.set(collapsed, forKey: PanelKeys.collapsed)
        defaults.set(panel.isVisible, forKey: PanelKeys.visible)
    }

    private static func defaultFrame() -> NSRect {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = NSSize(width: Metrics.defaultWidth, height: Metrics.defaultHeight)
        return NSRect(
            x: screen.maxX - size.width - 24,
            y: screen.maxY - size.height - 24,
            width: size.width,
            height: size.height
        )
    }

    private static func usable(_ frame: NSRect?) -> NSRect? {
        guard let frame else { return nil }
        let values = [frame.origin.x, frame.origin.y, frame.width, frame.height]
        guard values.allSatisfy(\.isFinite) else { return nil }
        guard frame.width >= Metrics.minWidth, frame.width <= 1600,
              frame.height >= Metrics.collapsedHeight, frame.height <= 1400 else { return nil }
        let screens = NSScreen.screens
        if screens.isEmpty { return frame }
        for screen in screens {
            let hit = screen.visibleFrame.intersection(frame)
            if !hit.isNull, hit.width >= 80, hit.height >= Metrics.collapsedHeight {
                return frame
            }
        }
        return nil
    }

    private static func clamped(_ frame: NSRect) -> NSRect {
        var frame = frame
        frame.size.width = min(max(frame.width, Metrics.minWidth), 1200)
        frame.size.height = min(max(frame.height, Metrics.collapsedHeight), 1400)
        return frame
    }

    private static func encode(_ rect: NSRect) -> String {
        "\(rect.origin.x)|\(rect.origin.y)|\(rect.size.width)|\(rect.size.height)"
    }

    private static func frame(from text: String) -> NSRect? {
        let parts = text.split(separator: "|")
        guard parts.count == 4,
              let x = Double(parts[0]), let y = Double(parts[1]),
              let width = Double(parts[2]), let height = Double(parts[3]) else { return nil }
        return NSRect(x: x, y: y, width: width, height: height)
    }
}

struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DragSurface { DragSurface() }
    func updateNSView(_ nsView: DragSurface, context: Context) {}
}

final class DragSurface: NSView {
    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }
}

struct ResizeGrip: NSViewRepresentable {
    func makeNSView(context: Context) -> ResizeGripView { ResizeGripView() }
    func updateNSView(_ nsView: ResizeGripView, context: Context) {}
}

final class ResizeGripView: NSView {
    private var anchor = NSRect.zero
    private var mouse = NSPoint.zero

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        anchor = window?.frame ?? .zero
        mouse = NSEvent.mouseLocation
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let point = NSEvent.mouseLocation
        let width = max(Metrics.minWidth, anchor.width + (point.x - mouse.x))
        let height = max(Metrics.minExpandedHeight, anchor.height - (point.y - mouse.y))
        var frame = anchor
        frame.size = NSSize(width: min(width, 1200), height: min(height, 1400))
        frame.origin.y = anchor.maxY - frame.height
        window.setFrame(frame, display: true)
    }
}
