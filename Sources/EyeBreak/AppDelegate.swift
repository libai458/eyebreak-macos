import AppKit
import Foundation

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var engine: FatigueEngine!
    private var overlay: BreakOverlayController!
    private var syncServer: LocalSyncServer!
    private var statusBar: StatusBarController!
    private var dashboardState: DashboardState!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        engine = FatigueEngine()
        dashboardState = DashboardState()
        overlay = BreakOverlayController(engine: engine)
        syncServer = LocalSyncServer()
        statusBar = StatusBarController(engine: engine, dashboardState: dashboardState)

        wireCallbacks()
        applySyncSettings(engine.settings)

        // Broadcast initial state immediately
        syncServer.broadcast(snapshot: engine.makeSnapshot())

        // Open dashboard on first launch so user sees QR code & rules right away
        if !FileManager.default.fileExists(atPath: PersistenceStore.shared.statsURL.path) {
            statusBar.openDashboard(tab: .sync)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.saveStats()
        syncServer.stop()
    }

    private func wireCallbacks() {
        engine.onStateChanged = { [weak self] in
            self?.statusBar.updateStatusButton()
        }

        engine.onSnapshotUpdated = { [weak self] snapshot in
            self?.syncServer.broadcast(snapshot: snapshot)
        }

        engine.onBreakStarted = { [weak self] duration, isPreview in
            guard let self else { return }
            let mode = self.engine.settings.reminderMode
            if isPreview || mode == .fullscreen || mode == .both {
                self.overlay.show()
            }

            if !isPreview && self.engine.settings.barkEnabled && self.engine.settings.barkNotifyOnBreakStart {
                let url = self.engine.settings.syncEnabled ? NetworkInfo.primaryURL(settings: self.engine.settings) : nil
                BarkClient.shared.sendPush(
                    settings: self.engine.settings,
                    title: self.engine.settings.customMessage,
                    body: "已连续用机一段时间，建议休息 \(DateKeyHelper.formatClock(duration))。",
                    clickURL: url
                )
            }
        }

        engine.onBreakEnded = { [weak self] outcome in
            guard let self else { return }
            self.overlay.hide()
            if outcome == .completed && self.engine.settings.barkEnabled && self.engine.settings.barkNotifyOnBreakEnd {
                BarkClient.shared.sendPush(
                    settings: self.engine.settings,
                    title: "休息完成",
                    body: "眼睛已得到放松，可以继续专注工作了。"
                )
            }
        }

        engine.onSettingsChanged = { [weak self] old, new in
            guard let self else { return }
            self.statusBar.updateStatusButton()
            if old.syncEnabled != new.syncEnabled || old.syncPort != new.syncPort {
                self.applySyncSettings(new)
            } else if old.syncRequireToken != new.syncRequireToken || old.syncToken != new.syncToken {
                self.syncServer.updateAuth(requireToken: new.syncRequireToken, token: new.syncToken)
            }
        }

        syncServer.onAction = { [weak self] action, payload in
            self?.engine.handleRemoteAction(action, payload: payload)
        }

        syncServer.onClientsChanged = { [weak self] clients in
            guard let self else { return }
            self.dashboardState.connectedClients = clients
            self.engine.connectedClientsCount = clients.count
        }

        syncServer.onServerError = { [weak self] message in
            self?.dashboardState.syncServerError = message
        }

        syncServer.statsExportCSVProvider = { [weak self] in
            guard let self else { return "" }
            return PersistenceStore.shared.generateCSV(from: self.engine.statsData)
        }
    }

    private func applySyncSettings(_ settings: AppSettings) {
        if settings.syncEnabled {
            syncServer.start(
                port: settings.syncPort,
                requireToken: settings.syncRequireToken,
                token: settings.syncToken
            )
        } else {
            syncServer.stop()
        }
    }
}
