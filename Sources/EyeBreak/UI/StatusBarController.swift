import AppKit
import Combine
import SwiftUI

@MainActor
final class StatusBarController: NSObject {
    private let engine: FatigueEngine
    private let dashboardState: DashboardState
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private var dashboardWindow: NSWindow?
    private var eventMonitor: Any?

    init(engine: FatigueEngine, dashboardState: DashboardState) {
        self.engine = engine
        self.dashboardState = dashboardState
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover)
            button.imagePosition = .imageLeading
        }

        popover.behavior = .transient
        popover.contentSize = NSSize(width: 296, height: 340)
        popover.contentViewController = NSHostingController(
            rootView: MenuBarPopoverView(
                engine: engine,
                onOpenDashboard: { [weak self] tab in
                    self?.popover.performClose(nil)
                    self?.openDashboard(tab: tab)
                },
                onQuit: {
                    NSApp.terminate(nil)
                }
            )
        )

        updateStatusButton()
    }

    func updateStatusButton() {
        guard let button = statusItem.button else { return }
        button.image = drawMeterIcon(ratio: engine.fatigueRatio, phase: engine.phase)

        if engine.settings.showCountdownInMenuBar {
            switch engine.phase {
            case .breaking:
                button.title = " \(DateKeyHelper.formatClock(engine.breakRemainingSeconds))"
            case .paused:
                button.title = " 暂停"
            case .snoozed:
                button.title = " \(DateKeyHelper.formatClock(engine.snoozeRemainingSeconds))"
            case .working, .idleRecovering:
                let rem = engine.remainingWorkSeconds
                if rem < 60 {
                    button.title = " \(rem)s"
                } else {
                    button.title = " \(rem / 60)m"
                }
            }
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        } else {
            button.title = ""
        }
    }

    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func openDashboard(tab: DashboardTab = .stats) {
        dashboardState.selectedTab = tab
        if let win = dashboardWindow {
            NSApp.activate(ignoringOtherApps: true)
            win.makeKeyAndOrderFront(nil)
            return
        }

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 880, height: 620),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = "EyeBreak — 护眼监控与同步设置"
        win.center()
        win.isReleasedWhenClosed = false
        win.contentViewController = NSHostingController(
            rootView: DashboardView(engine: engine, dashboardState: dashboardState)
        )
        dashboardWindow = win
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }

    /// Minimalist vertical segmented meter inspired by Eye Monitor's iconic status bar icon.
    private func drawMeterIcon(ratio: Double, phase: EnginePhase) -> NSImage {
        let size = NSSize(width: 14, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let housingRect = NSRect(x: 3.0, y: 1.5, width: 8.0, height: 15.0)
            let housingPath = NSBezierPath(roundedRect: housingRect, xRadius: 2.2, yRadius: 2.2)
            NSColor.labelColor.withAlphaComponent(0.18).setFill()
            housingPath.fill()
            NSColor.labelColor.withAlphaComponent(0.82).setStroke()
            housingPath.lineWidth = 1.1
            housingPath.stroke()

            let segCount = 5
            let insetX: CGFloat = 1.8
            let insetY: CGFloat = 2.0
            let gap: CGFloat = 1.0
            let innerH = housingRect.height - insetY * 2
            let segH = (innerH - gap * CGFloat(segCount - 1)) / CGFloat(segCount)
            let segW = housingRect.width - insetX * 2

            let fillColor: NSColor
            switch phase {
            case .breaking:
                fillColor = .systemRed
            case .paused, .snoozed:
                fillColor = .systemOrange
            case .idleRecovering:
                fillColor = .systemCyan
            case .working:
                if ratio >= 0.85 {
                    fillColor = .systemRed
                } else if ratio >= 0.6 {
                    fillColor = .systemOrange
                } else {
                    fillColor = .systemTeal
                }
            }

            let litCount: Int
            if phase == .breaking {
                litCount = segCount
            } else if ratio <= 0.01 {
                litCount = 0
            } else {
                litCount = max(1, min(segCount, Int(ceil(ratio * Double(segCount)))))
            }

            for i in 0..<segCount {
                let y = housingRect.minY + insetY + CGFloat(i) * (segH + gap)
                let segRect = NSRect(x: housingRect.minX + insetX, y: y, width: segW, height: segH)
                let path = NSBezierPath(roundedRect: segRect, xRadius: 0.6, yRadius: 0.6)
                if i < litCount {
                    fillColor.setFill()
                } else {
                    NSColor.labelColor.withAlphaComponent(0.18).setFill()
                }
                path.fill()
            }
            return true
        }
        image.isTemplate = false
        return image
    }
}
