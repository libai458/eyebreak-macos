import AppKit
import CoreGraphics
import Foundation
import ServiceManagement
import UserNotifications

@MainActor
final class FatigueEngine: ObservableObject {
    @Published var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            PersistenceStore.shared.saveSettings(settings)
            if settings.launchAtLogin != oldValue.launchAtLogin {
                updateLaunchAtLogin(settings.launchAtLogin)
            }
            onSettingsChanged?(oldValue, settings)
            publishSnapshot(forceImmediate: true)
        }
    }

    @Published private(set) var phase: EnginePhase = .working
    @Published private(set) var fatigueSeconds: Double = 0
    @Published private(set) var breakRemainingSeconds: Int = 0
    @Published private(set) var breakTotalSeconds: Int = 180
    @Published private(set) var snoozeRemainingSeconds: Int = 0
    @Published private(set) var pauseRemainingSeconds: Int? = nil
    @Published private(set) var idleSeconds: Int = 0
    @Published private(set) var isScreenLocked: Bool = false
    @Published private(set) var statsData: StatsStoreData
    @Published var connectedClientsCount: Int = 0

    // Callbacks wired by AppDelegate
    var onBreakStarted: ((Int, Bool) -> Void)?
    var onBreakEnded: ((BreakOutcome) -> Void)?
    var onSnapshotUpdated: ((SyncSnapshot) -> Void)?
    var onSettingsChanged: ((AppSettings, AppSettings) -> Void)?
    var onStateChanged: (() -> Void)?

    private var timer: Timer?
    private var breakStartTime: Date?
    private var breakPeakFatigue: Int = 0
    private var breakTriggerSource: String = "auto"
    private var lastSaveDate: Date = Date()
    private var wasRecoveringFromHighFatigue: Bool = false
    private var observers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []

    init() {
        let loadedSettings = PersistenceStore.shared.loadSettings()
        self.settings = loadedSettings
        self.statsData = PersistenceStore.shared.loadStats()
        ensureTodayRecord()
        setupSystemObservers()
        requestNotificationPermissionIfNeeded()
        startTimer()
    }

    deinit {
        timer?.invalidate()
        for obs in observers {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        for obs in distributedObservers {
            DistributedNotificationCenter.default().removeObserver(obs)
        }
    }

    var todayStats: DailyStats {
        let key = DateKeyHelper.key()
        return statsData.days[key] ?? DailyStats(dateKey: key)
    }

    var recentDays: [DailyStats] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<7).reversed().map { offset in
            let date = cal.date(byAdding: .day, value: -offset, to: today) ?? today
            let key = DateKeyHelper.key(for: date)
            return statsData.days[key] ?? DailyStats(dateKey: key)
        }
    }

    var last30Days: [DailyStats] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<30).reversed().map { offset in
            let date = cal.date(byAdding: .day, value: -offset, to: today) ?? today
            let key = DateKeyHelper.key(for: date)
            return statsData.days[key] ?? DailyStats(dateKey: key)
        }
    }

    var fatigueRatio: Double {
        min(1.0, max(0.0, fatigueSeconds / Double(settings.thresholdSeconds)))
    }

    var remainingWorkSeconds: Int {
        max(0, settings.thresholdSeconds - Int(fatigueSeconds.rounded()))
    }

    // MARK: - Actions

    func startBreak(source: String = "mac", durationOverride: Int? = nil) {
        guard phase != .breaking else { return }
        let duration = max(10, durationOverride ?? settings.breakDurationSeconds)
        breakTotalSeconds = duration
        breakRemainingSeconds = duration
        breakStartTime = Date()
        breakPeakFatigue = max(Int(fatigueSeconds.rounded()), Int(todayStats.peakFatigueSeconds == 0 ? fatigueSeconds.rounded() : Double(min(Int(fatigueSeconds.rounded()), settings.thresholdSeconds))))
        breakTriggerSource = source
        snoozeRemainingSeconds = 0
        pauseRemainingSeconds = nil
        phase = .breaking

        modifyToday { day in
            day.breaksTriggered += 1
            day.peakFatigueSeconds = max(day.peakFatigueSeconds, Int(fatigueSeconds.rounded()))
        }
        saveStats()

        let isPreview = (source == "preview")
        playSound(name: "Glass")
        if !isPreview && (settings.reminderMode == .notification || settings.reminderMode == .both) {
            sendLocalNotification(
                title: settings.customMessage,
                body: "已连续用机 \(DateKeyHelper.formatDuration(Int(fatigueSeconds.rounded())))，建议休息 \(DateKeyHelper.formatClock(duration))。"
            )
        }

        onBreakStarted?(duration, isPreview)
        onStateChanged?()
        publishSnapshot(forceImmediate: true)
    }

    func previewBreak() {
        startBreak(source: "preview", durationOverride: min(30, settings.breakDurationSeconds))
    }

    func skipBreak(source: String = "mac") {
        guard phase == .breaking else { return }
        let actual = elapsedBreakSeconds()
        let isPreview = (breakTriggerSource == "preview")
        if !isPreview {
            modifyToday { day in
                day.breaksSkipped += 1
                day.events.append(BreakEvent(
                    timestamp: Date(),
                    outcome: .skipped,
                    plannedSeconds: breakTotalSeconds,
                    actualSeconds: actual,
                    peakFatigueSeconds: breakPeakFatigue,
                    source: source
                ))
            }
            saveStats()
        }

        breakRemainingSeconds = 0
        breakStartTime = nil
        if isPreview {
            phase = .working
            snoozeRemainingSeconds = 0
        } else if settings.skipBehavior == .resetCycle {
            // Skip this round completely and restart the work cycle timer from zero.
            fatigueSeconds = 0
            snoozeRemainingSeconds = 0
            wasRecoveringFromHighFatigue = false
            phase = .working
        } else {
            // Schedule repeat reminder after repeatRemindSeconds
            phase = .snoozed
            snoozeRemainingSeconds = max(15, settings.repeatRemindSeconds)
            fatigueSeconds = Double(settings.thresholdSeconds)
        }

        onBreakEnded?(.skipped)
        onStateChanged?()
        publishSnapshot(forceImmediate: true)
    }

    func snoozeBreak(seconds: Int? = nil, source: String = "mac") {
        let wait = max(15, seconds ?? settings.snoozeSeconds)
        if phase == .breaking {
            breakRemainingSeconds = 0
            breakStartTime = nil
            onBreakEnded?(.skipped)
        }
        phase = .snoozed
        snoozeRemainingSeconds = wait
        pauseRemainingSeconds = nil
        onStateChanged?()
        publishSnapshot(forceImmediate: true)
    }

    func pause(minutes: Int?) {
        if phase == .breaking {
            breakRemainingSeconds = 0
            breakStartTime = nil
            onBreakEnded?(.skipped)
        }
        phase = .paused
        if let minutes, minutes > 0 {
            pauseRemainingSeconds = minutes * 60
        } else {
            pauseRemainingSeconds = nil
        }
        snoozeRemainingSeconds = 0
        onStateChanged?()
        publishSnapshot(forceImmediate: true)
    }

    func resume() {
        guard phase == .paused || phase == .snoozed else { return }
        phase = .working
        pauseRemainingSeconds = nil
        snoozeRemainingSeconds = 0
        onStateChanged?()
        publishSnapshot(forceImmediate: true)
    }

    func resetFatigue() {
        if phase == .breaking {
            breakRemainingSeconds = 0
            breakStartTime = nil
            onBreakEnded?(.skipped)
        }
        fatigueSeconds = 0
        snoozeRemainingSeconds = 0
        pauseRemainingSeconds = nil
        wasRecoveringFromHighFatigue = false
        phase = .working
        onStateChanged?()
        publishSnapshot(forceImmediate: true)
    }

    func applyRemoteSettings(_ patch: RemoteSettingsPatch) {
        var updated = settings
        if let v = patch.fatigueThresholdMinutes { updated.fatigueThresholdMinutes = min(120, max(5, v)) }
        if let v = patch.breakDurationSeconds { updated.breakDurationSeconds = min(900, max(20, v)) }
        if let v = patch.repeatRemindSeconds { updated.repeatRemindSeconds = min(600, max(15, v)) }
        if let v = patch.idleThresholdSeconds { updated.idleThresholdSeconds = min(300, max(10, v)) }
        if let v = patch.recoveryMultiplier { updated.recoveryMultiplier = min(5.0, max(0.5, v)) }
        if let v = patch.snoozeSeconds { updated.snoozeSeconds = min(900, max(30, v)) }
        if let v = patch.allowSkip { updated.allowSkip = v }
        if let v = patch.reminderMode { updated.reminderMode = v }
        if let v = patch.playSound { updated.playSound = v }
        if let v = patch.customMessage, !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            updated.customMessage = String(v.prefix(40))
        }
        if let v = patch.customSubMessage {
            updated.customSubMessage = String(v.prefix(80))
        }
        settings = updated
    }

    func handleRemoteAction(_ action: String, payload: [String: Any]? = nil) {
        switch action {
        case "startBreak":
            startBreak(source: "iphone")
        case "skipBreak":
            if settings.allowSkip {
                skipBreak(source: "iphone")
            }
        case "snoozeBreak":
            let sec = payload?["seconds"] as? Int
            snoozeBreak(seconds: sec, source: "iphone")
        case "pause":
            let mins = payload?["minutes"] as? Int
            pause(minutes: mins)
        case "resume":
            resume()
        case "reset":
            resetFatigue()
        case "updateSettings":
            if let dict = payload?["settings"] as? [String: Any],
               let data = try? JSONSerialization.data(withJSONObject: dict),
               let patch = try? JSONDecoder().decode(RemoteSettingsPatch.self, from: data) {
                applyRemoteSettings(patch)
            }
        default:
            break
        }
    }

    func makeSnapshot() -> SyncSnapshot {
        let hostName = Host.current().localizedName ?? "Mac"
        return SyncSnapshot(
            phase: phase,
            phaseLabel: phase.label,
            fatigueSeconds: fatigueSeconds,
            thresholdSeconds: settings.thresholdSeconds,
            fatigueRatio: fatigueRatio,
            breakRemainingSeconds: breakRemainingSeconds,
            breakTotalSeconds: breakTotalSeconds,
            snoozeRemainingSeconds: snoozeRemainingSeconds,
            pauseRemainingSeconds: pauseRemainingSeconds,
            idleSeconds: idleSeconds,
            isScreenLocked: isScreenLocked,
            customMessage: settings.customMessage,
            customSubMessage: settings.customSubMessage,
            allowSkip: settings.allowSkip,
            snoozeSeconds: settings.snoozeSeconds,
            today: todayStats,
            recentDays: recentDays,
            settings: RemoteSettingsView(
                fatigueThresholdMinutes: settings.fatigueThresholdMinutes,
                breakDurationSeconds: settings.breakDurationSeconds,
                repeatRemindSeconds: settings.repeatRemindSeconds,
                idleThresholdSeconds: settings.idleThresholdSeconds,
                recoveryMultiplier: settings.recoveryMultiplier,
                snoozeSeconds: settings.snoozeSeconds,
                allowSkip: settings.allowSkip,
                reminderMode: settings.reminderMode,
                playSound: settings.playSound,
                customMessage: settings.customMessage,
                customSubMessage: settings.customSubMessage
            ),
            connectedClients: connectedClientsCount,
            macName: hostName,
            serverTime: Date().timeIntervalSince1970
        )
    }

    // MARK: - Tick Loop

    private func startTimer() {
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        ensureTodayRecord()

        let currentIdle = Self.systemIdleSeconds()
        idleSeconds = Int(currentIdle)

        switch phase {
        case .paused:
            if let rem = pauseRemainingSeconds {
                if rem <= 1 {
                    pauseRemainingSeconds = nil
                    phase = .working
                } else {
                    pauseRemainingSeconds = rem - 1
                }
            }

        case .breaking:
            if breakRemainingSeconds <= 1 {
                completeBreak()
            } else {
                breakRemainingSeconds -= 1
                if breakTriggerSource != "preview" {
                    modifyToday { day in
                        day.restSeconds += 1
                    }
                }
            }

        case .snoozed:
            if isScreenLocked && settings.autoPauseOnScreenLock {
                recoverFatigue()
            } else if currentIdle >= Double(settings.idleThresholdSeconds) {
                recoverFatigue()
                if fatigueSeconds <= 0 {
                    phase = .working
                    snoozeRemainingSeconds = 0
                }
            } else {
                recordActiveSecond()
                if snoozeRemainingSeconds <= 1 {
                    snoozeRemainingSeconds = 0
                    startBreak(source: "auto")
                } else {
                    snoozeRemainingSeconds -= 1
                }
            }

        case .working, .idleRecovering:
            let lockedAndPaused = isScreenLocked && settings.autoPauseOnScreenLock
            let isIdle = currentIdle >= Double(settings.idleThresholdSeconds) || lockedAndPaused

            if isIdle {
                phase = .idleRecovering
                if fatigueSeconds >= Double(settings.thresholdSeconds) * 0.4 {
                    wasRecoveringFromHighFatigue = true
                }
                recoverFatigue()
                if fatigueSeconds <= 0 && wasRecoveringFromHighFatigue {
                    wasRecoveringFromHighFatigue = false
                    modifyToday { day in
                        day.events.append(BreakEvent(
                            timestamp: Date(),
                            outcome: .naturalRecovery,
                            plannedSeconds: 0,
                            actualSeconds: idleSeconds,
                            peakFatigueSeconds: min(day.peakFatigueSeconds, settings.thresholdSeconds),
                            source: "auto"
                        ))
                    }
                    saveStats()
                }
            } else {
                phase = .working
                wasRecoveringFromHighFatigue = false
                fatigueSeconds = min(Double(settings.thresholdSeconds), fatigueSeconds + 1.0)
                recordActiveSecond()

                if fatigueSeconds >= Double(settings.thresholdSeconds) {
                    startBreak(source: "auto")
                }
            }
        }

        // Persist stats periodically (every 30s)
        if Date().timeIntervalSince(lastSaveDate) >= 30 {
            saveStats()
            lastSaveDate = Date()
        }

        onStateChanged?()
        publishSnapshot(forceImmediate: false)
    }

    private func completeBreak() {
        let actual = elapsedBreakSeconds()
        let isPreview = (breakTriggerSource == "preview")
        if !isPreview {
            modifyToday { day in
                day.breaksCompleted += 1
                day.events.append(BreakEvent(
                    timestamp: Date(),
                    outcome: .completed,
                    plannedSeconds: breakTotalSeconds,
                    actualSeconds: actual,
                    peakFatigueSeconds: breakPeakFatigue,
                    source: breakTriggerSource
                ))
            }
            saveStats()
        }

        breakRemainingSeconds = 0
        breakStartTime = nil
        fatigueSeconds = 0
        wasRecoveringFromHighFatigue = false
        phase = .working

        playSound(name: "Hero")
        if !isPreview && (settings.reminderMode == .notification || settings.reminderMode == .both) {
            sendLocalNotification(title: "休息完成", body: "状态已恢复，可以继续专注工作了。")
        }

        onBreakEnded?(.completed)
        onStateChanged?()
        publishSnapshot(forceImmediate: true)
    }

    private func recoverFatigue() {
        fatigueSeconds = max(0, fatigueSeconds - settings.recoveryMultiplier)
    }

    private func recordActiveSecond() {
        let hour = Calendar.current.component(.hour, from: Date())
        let currentFatigue = Int(fatigueSeconds.rounded())
        modifyToday { day in
            day.activeSeconds += 1
            day.ensureHourlyBuckets()
            if hour >= 0 && hour < 24 {
                day.hourlyActiveSeconds[hour] += 1
            }
            day.peakFatigueSeconds = max(day.peakFatigueSeconds, currentFatigue)
        }
    }

    private func elapsedBreakSeconds() -> Int {
        guard let start = breakStartTime else { return max(0, breakTotalSeconds - breakRemainingSeconds) }
        return max(0, Int(Date().timeIntervalSince(start).rounded()))
    }

    private func ensureTodayRecord() {
        let key = DateKeyHelper.key()
        if statsData.days[key] == nil {
            statsData.days[key] = DailyStats(dateKey: key)
        }
    }

    private func modifyToday(_ body: (inout DailyStats) -> Void) {
        let key = DateKeyHelper.key()
        var day = statsData.days[key] ?? DailyStats(dateKey: key)
        body(&day)
        statsData.days[key] = day
    }

    func saveStats() {
        PersistenceStore.shared.saveStats(statsData)
    }

    private func publishSnapshot(forceImmediate: Bool) {
        onSnapshotUpdated?(makeSnapshot())
    }

    // MARK: - System Idle & Observers

    private static func systemIdleSeconds() -> CFTimeInterval {
        let anyInput = CGEventType(rawValue: ~0)!
        let seconds = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        if seconds.isNaN || seconds.isInfinite || seconds < 0 {
            return 0
        }
        return seconds
    }

    private func setupSystemObservers() {
        let ws = NSWorkspace.shared.notificationCenter
        let lockNames: [Notification.Name] = [
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.willSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification
        ]
        for name in lockNames {
            let obs = ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.isScreenLocked = true
                    self?.saveStats()
                }
            }
            observers.append(obs)
        }

        let unlockNames: [Notification.Name] = [
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.didWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ]
        for name in unlockNames {
            let obs = ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.isScreenLocked = false
                }
            }
            observers.append(obs)
        }

        let dnc = DistributedNotificationCenter.default()
        let o1 = dnc.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.isScreenLocked = true
                self?.saveStats()
            }
        }
        let o2 = dnc.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.isScreenLocked = false
            }
        }
        distributedObservers.append(contentsOf: [o1, o2])
    }

    // MARK: - Sound, Notifications, Launch at Login

    private func playSound(name: String) {
        guard settings.playSound else { return }
        NSSound(named: NSSound.Name(name))?.play()
    }

    private func requestNotificationPermissionIfNeeded() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func sendLocalNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = settings.playSound ? .default : nil
        let req = UNNotificationRequest(identifier: "eyebreak-\(UUID().uuidString)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Silently ignore when running from unsigned/non-Applications path
        }
    }
}
