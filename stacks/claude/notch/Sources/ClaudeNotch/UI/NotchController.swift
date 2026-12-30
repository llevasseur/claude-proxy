import AppKit
import Combine
import NotchCore
import SwiftUI

/// The notch's physical size on the screen it lives on.
struct NotchGeometry: Equatable {
    var notchWidth: CGFloat
    var notchHeight: CGFloat
    /// Screen-space x of the notch's centre, and the screen's top edge.
    var centerX: CGFloat
    var screenTop: CGFloat
    var isSynthetic: Bool

    static func resolve() -> (NotchGeometry, NSScreen?) {
        if let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) {
            let f = screen.frame
            let leftW = screen.auxiliaryTopLeftArea?.width ?? (f.width - Theme.syntheticNotchWidth) / 2
            let rightW = screen.auxiliaryTopRightArea?.width ?? (f.width - Theme.syntheticNotchWidth) / 2
            let width = max(80, f.width - leftW - rightW)
            return (
                NotchGeometry(
                    notchWidth: width, notchHeight: screen.safeAreaInsets.top,
                    centerX: f.minX + leftW + width / 2, screenTop: f.maxY, isSynthetic: false
                ),
                screen
            )
        }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            return (NotchGeometry(notchWidth: Theme.syntheticNotchWidth, notchHeight: 24, centerX: 0, screenTop: 0, isSynthetic: true), nil)
        }
        let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
        return (
            NotchGeometry(
                notchWidth: Theme.syntheticNotchWidth, notchHeight: menuBar > 0 ? menuBar : 24,
                centerX: screen.frame.midX, screenTop: screen.frame.maxY, isSynthetic: true
            ),
            screen
        )
    }
}

/// Owns the panel and its open/closed state. Hover is decided here from mouse monitors
/// rather than by SwiftUI, because the window spends most of its life ignoring the mouse:
/// it only accepts events while the pointer is over the visible black shape.
@MainActor
final class NotchController: ObservableObject {
    @Published private(set) var geometry: NotchGeometry
    @Published private(set) var isExpanded = false
    @Published private(set) var isPinned = false
    /// Measured by the content; the expanded shape's height.
    @Published var contentHeight: CGFloat = Theme.Panel.defaultHeight {
        didSet { if contentHeight != oldValue { refreshHitTesting() } }
    }

    /// The tab the open panel shows, remembered across launches.
    @Published var provider: UsageProvider = NotchController.rememberedProvider() {
        didSet { if remembersProvider { UserDefaults.standard.set(provider.rawValue, forKey: Self.providerKey) } }
    }
    private var remembersProvider = true
    private static let providerKey = "selectedProvider"

    private static func rememberedProvider() -> UsageProvider {
        UserDefaults.standard.string(forKey: providerKey).flatMap(UsageProvider.init) ?? .claude
    }

    /// Open on `provider` for this run only; `--provider` uses it for snapshots.
    func showWithoutRemembering(_ provider: UsageProvider) {
        remembersProvider = false
        self.provider = provider
    }

    var onOpen: () -> Void = {}
    var onClose: () -> Void = {}

    private(set) var panel: NotchPanel!
    private var monitors: [Any] = []
    private var observers: [NSObjectProtocol] = []
    private var expandWork: DispatchWorkItem?
    private var collapseWork: DispatchWorkItem?
    /// Menus or popovers belonging to the panel that are open right now.
    private var menuDepth = 0
    private var popoverCount = 0
    /// After an explicit dismissal the pointer must leave before hover can reopen.
    private var awaitingExit = false

    init() {
        geometry = NotchGeometry.resolve().0
    }

    func install<Content: View>(rootView: Content) {
        let panel = NotchPanel(contentRect: windowFrame())
        let host = NotchHostingView(rootView: rootView)
        host.sizingOptions = []
        panel.contentView = host
        self.panel = panel
        panel.orderFrontRegardless()
        installMonitors()
    }

    // MARK: Geometry

    private var windowSize: CGSize {
        CGSize(
            width: Theme.Panel.width + 2 * Theme.Panel.shoulder + 2 * Theme.Panel.shadowMargin,
            height: Theme.Panel.maxHeight + Theme.Panel.shadowMargin
        )
    }

    private func windowFrame() -> NSRect {
        let size = windowSize
        return NSRect(x: geometry.centerX - size.width / 2, y: geometry.screenTop - size.height, width: size.width, height: size.height)
    }

    /// Whether the collapsed shape currently carries ears. Without them the hover target
    /// is the bare notch, so nothing invisible sits over the menu bar.
    var earsVisible = false {
        didSet { if earsVisible != oldValue { refreshHitTesting() } }
    }

    /// The collapsed shape — the hover target while idle.
    private var collapsedRect: NSRect {
        let w = geometry.notchWidth + (earsVisible ? 2 * Theme.Collapsed.ear : 0)
        return NSRect(x: geometry.centerX - w / 2, y: geometry.screenTop - geometry.notchHeight, width: w, height: geometry.notchHeight + 1)
    }

    private var expandedRect: NSRect {
        let w = Theme.Panel.width + 2 * Theme.Panel.shoulder
        return NSRect(x: geometry.centerX - w / 2, y: geometry.screenTop - contentHeight, width: w, height: contentHeight + 1)
    }

    private var notchRect: NSRect {
        NSRect(
            x: geometry.centerX - geometry.notchWidth / 2, y: geometry.screenTop - geometry.notchHeight,
            width: geometry.notchWidth, height: geometry.notchHeight + 1
        )
    }

    private var hotRect: NSRect { isExpanded ? expandedRect : collapsedRect }

    private func reposition() {
        geometry = NotchGeometry.resolve().0
        panel?.setFrame(windowFrame(), display: true)
        refreshHitTesting()
    }

    // MARK: Monitors

    private func installMonitors() {
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: moves, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: moves, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.pointerMoved() }
            return event
        }) { monitors.append(m) }
        // A click anywhere else on the system dismisses, unless the panel is pinned.
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.clickedOutside() }
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown], handler: { [weak self] event in
            MainActor.assumeIsolated { self?.clickedInside(event) }
            return event
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.keyDown], handler: { [weak self] event in
            guard event.keyCode == 53 else { return event }
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.isExpanded, self.menuDepth == 0, self.popoverCount == 0 else { return false }
                self.dismiss()
                return true
            }
            return handled ? nil : event
        }) { monitors.append(m) }

        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reposition() }
        })
        observers.append(nc.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.menuDepth += 1 }
        })
        observers.append(nc.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.menuDepth = max(0, self.menuDepth - 1)
                self.pointerMoved()
            }
        })
    }

    // MARK: Hover state machine

    private var holdsOpen: Bool { isPinned || menuDepth > 0 || popoverCount > 0 }

    private func refreshHitTesting() {
        guard let panel else { return }
        let inside = hotRect.contains(NSEvent.mouseLocation)
        let ignore = !(inside || (isExpanded && holdsOpen && popoverCount > 0))
        if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }
    }

    private func pointerMoved() {
        let point = NSEvent.mouseLocation
        let inside = hotRect.contains(point)
        refreshHitTesting()
        if inside {
            collapseWork?.cancel()
            collapseWork = nil
            guard !isExpanded, !awaitingExit, expandWork == nil else { return }
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.expandWork = nil
                    if self.collapsedRect.contains(NSEvent.mouseLocation) { self.expand() }
                }
            }
            expandWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Theme.Motion.hoverIntent, execute: work)
        } else {
            awaitingExit = awaitingExit && collapsedRect.contains(point)
            expandWork?.cancel()
            expandWork = nil
            guard isExpanded, !holdsOpen, collapseWork == nil else { return }
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.collapseWork = nil
                    if !self.holdsOpen, !self.hotRect.contains(NSEvent.mouseLocation) { self.collapse() }
                }
            }
            collapseWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Theme.Motion.leaveGrace, execute: work)
        }
    }

    private func clickedOutside() {
        guard isExpanded, !holdsOpen else { return }
        if hotRect.contains(NSEvent.mouseLocation) { return }
        collapse()
    }

    private func clickedInside(_ event: NSEvent) {
        guard event.window === panel else { return }
        let point = NSEvent.mouseLocation
        if !isExpanded, collapsedRect.contains(point) {
            expand()
            pin(true)
        } else if isExpanded, notchRect.contains(point) {
            pin(!isPinned)
        }
    }

    // MARK: Transitions

    func expand() {
        expandWork?.cancel()
        expandWork = nil
        collapseWork?.cancel()
        collapseWork = nil
        guard !isExpanded else { return }
        isExpanded = true
        refreshHitTesting()
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        onOpen()
    }

    func collapse() {
        collapseWork?.cancel()
        collapseWork = nil
        guard isExpanded else { return }
        isPinned = false
        isExpanded = false
        releaseKey()
        awaitingExit = collapsedRect.contains(NSEvent.mouseLocation)
        refreshHitTesting()
        onClose()
    }

    /// Esc, or an explicit close: collapse and do not reopen until the pointer leaves.
    func dismiss() {
        collapse()
    }

    func pin(_ on: Bool) {
        isPinned = on
        if on {
            panel?.makeKey()
        } else {
            releaseKey()
            pointerMoved()
        }
    }

    /// Pinning takes key so Esc reaches the panel. Give it back afterwards, or the user's
    /// keystrokes keep landing on a panel they can no longer see.
    private func releaseKey() {
        guard let panel, panel.isKeyWindow else { return }
        panel.resignKey()
        NSWorkspace.shared.frontmostApplication?.activate()
    }

    func openPinned() {
        expand()
        pin(true)
    }

    /// Renders the panel's view hierarchy into a PNG on a dark backdrop (standing in for
    /// the menu bar), for visual checks without screen-recording permission.
    func writeSnapshot(to url: URL) {
        guard let view = panel?.contentView else { return }
        let bounds = view.bounds
        guard let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else { return }
        view.cacheDisplay(in: bounds, to: rep)
        let image = NSImage(size: bounds.size)
        image.lockFocus()
        NSColor(white: 0.22, alpha: 1).setFill()
        bounds.fill()
        rep.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation, let out = NSBitmapImageRep(data: tiff),
              let png = out.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
        FileHandle.standardError.write(Data("snapshot written: \(url.path) expanded=\(isExpanded) pinned=\(isPinned) height=\(contentHeight)\n".utf8))
    }

    /// A menu or popover belonging to the panel opened or closed.
    func setTransientOpen(_ open: Bool) {
        popoverCount = max(0, popoverCount + (open ? 1 : -1))
        if !open { pointerMoved() }
    }
}
