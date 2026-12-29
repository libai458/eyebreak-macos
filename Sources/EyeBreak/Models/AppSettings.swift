import Foundation

enum BackgroundMode: String, Codable, CaseIterable, Identifiable {
    case blur
    case gradient
    case image

    var id: String { rawValue }

    var label: String {
        switch self {
        case .blur: return "毛玻璃"
        case .gradient: return "柔和渐变"
        case .image: return "自定义图片"
        }
    }
}

enum ReminderMode: String, Codable, CaseIterable, Identifiable {
    case both
    case fullscreen
    case notification

    var id: String { rawValue }

    var label: String {
        switch self {
        case .both: return "全屏 + 通知"
        case .fullscreen: return "仅全屏遮罩"
        case .notification: return "仅系统通知"
        }
    }
}

enum BarkLevel: String, Codable, CaseIterable, Identifiable {
    case active
    case timeSensitive
    case passive

    var id: String { rawValue }

    var label: String {
        switch self {
        case .active: return "默认亮屏"
        case .timeSensitive: return "时效性（穿透专注模式）"
        case .passive: return "静默通知"
        }
    }
}

enum SkipBehavior: String, Codable, CaseIterable, Identifiable {
    case resetCycle
    case repeatRemind

    var id: String { rawValue }

    var label: String {
        switch self {
        case .resetCycle: return "跳过本轮（重置并重新计时）"
        case .repeatRemind: return "稍后再次提醒"
        }
    }
}

struct AppSettings: Codable, Equatable {
    // 休息规则
    var fatigueThresholdMinutes: Int = 25
    var breakDurationSeconds: Int = 180
    var skipBehavior: SkipBehavior = .resetCycle
    var repeatRemindSeconds: Int = 60
    var idleThresholdSeconds: Int = 30
    var recoveryMultiplier: Double = 2.0
    var snoozeSeconds: Int = 120
    var allowSkip: Bool = true
    var reminderMode: ReminderMode = .both
    var playSound: Bool = true
    var autoPauseOnScreenLock: Bool = true
    var showCountdownInMenuBar: Bool = true
    var launchAtLogin: Bool = false

    // 提示与外观
    var customMessage: String = "休息一下"
    var customSubMessage: String = "起身活动一下，眺望远处让眼睛放松片刻"
    var backgroundMode: BackgroundMode = .blur
    var customImageFilename: String? = nil
    var backgroundOpacity: Double = 0.72

    // 局域网 PWA 同步
    var syncEnabled: Bool = true
    var syncPort: Int = 8765
    var syncRequireToken: Bool = true
    var syncToken: String = AppSettings.generateToken()

    // Bark 锁屏推送
    var barkEnabled: Bool = false
    var barkServerURL: String = "https://api.day.app"
    var barkKey: String = ""
    var barkSound: String = "minuet"
    var barkLevel: BarkLevel = .timeSensitive
    var barkNotifyOnBreakStart: Bool = true
    var barkNotifyOnBreakEnd: Bool = true

    static func generateToken() -> String {
        let chars = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        return String((0..<6).compactMap { _ in chars.randomElement() })
    }

    var thresholdSeconds: Int {
        max(60, fatigueThresholdMinutes * 60)
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        fatigueThresholdMinutes = try c.decodeIfPresent(Int.self, forKey: .fatigueThresholdMinutes) ?? d.fatigueThresholdMinutes
        breakDurationSeconds = try c.decodeIfPresent(Int.self, forKey: .breakDurationSeconds) ?? d.breakDurationSeconds
        skipBehavior = try c.decodeIfPresent(SkipBehavior.self, forKey: .skipBehavior) ?? d.skipBehavior
        repeatRemindSeconds = try c.decodeIfPresent(Int.self, forKey: .repeatRemindSeconds) ?? d.repeatRemindSeconds
        idleThresholdSeconds = try c.decodeIfPresent(Int.self, forKey: .idleThresholdSeconds) ?? d.idleThresholdSeconds
        recoveryMultiplier = try c.decodeIfPresent(Double.self, forKey: .recoveryMultiplier) ?? d.recoveryMultiplier
        snoozeSeconds = try c.decodeIfPresent(Int.self, forKey: .snoozeSeconds) ?? d.snoozeSeconds
        allowSkip = try c.decodeIfPresent(Bool.self, forKey: .allowSkip) ?? d.allowSkip
        reminderMode = try c.decodeIfPresent(ReminderMode.self, forKey: .reminderMode) ?? d.reminderMode
        playSound = try c.decodeIfPresent(Bool.self, forKey: .playSound) ?? d.playSound
        autoPauseOnScreenLock = try c.decodeIfPresent(Bool.self, forKey: .autoPauseOnScreenLock) ?? d.autoPauseOnScreenLock
        showCountdownInMenuBar = try c.decodeIfPresent(Bool.self, forKey: .showCountdownInMenuBar) ?? d.showCountdownInMenuBar
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? d.launchAtLogin

        customMessage = try c.decodeIfPresent(String.self, forKey: .customMessage) ?? d.customMessage
        customSubMessage = try c.decodeIfPresent(String.self, forKey: .customSubMessage) ?? d.customSubMessage
        backgroundMode = try c.decodeIfPresent(BackgroundMode.self, forKey: .backgroundMode) ?? d.backgroundMode
        customImageFilename = try c.decodeIfPresent(String.self, forKey: .customImageFilename)
        backgroundOpacity = try c.decodeIfPresent(Double.self, forKey: .backgroundOpacity) ?? d.backgroundOpacity

        syncEnabled = try c.decodeIfPresent(Bool.self, forKey: .syncEnabled) ?? d.syncEnabled
        syncPort = try c.decodeIfPresent(Int.self, forKey: .syncPort) ?? d.syncPort
        syncRequireToken = try c.decodeIfPresent(Bool.self, forKey: .syncRequireToken) ?? d.syncRequireToken
        syncToken = try c.decodeIfPresent(String.self, forKey: .syncToken) ?? d.syncToken

        barkEnabled = try c.decodeIfPresent(Bool.self, forKey: .barkEnabled) ?? d.barkEnabled
        barkServerURL = try c.decodeIfPresent(String.self, forKey: .barkServerURL) ?? d.barkServerURL
        barkKey = try c.decodeIfPresent(String.self, forKey: .barkKey) ?? d.barkKey
        barkSound = try c.decodeIfPresent(String.self, forKey: .barkSound) ?? d.barkSound
        barkLevel = try c.decodeIfPresent(BarkLevel.self, forKey: .barkLevel) ?? d.barkLevel
        barkNotifyOnBreakStart = try c.decodeIfPresent(Bool.self, forKey: .barkNotifyOnBreakStart) ?? d.barkNotifyOnBreakStart
        barkNotifyOnBreakEnd = try c.decodeIfPresent(Bool.self, forKey: .barkNotifyOnBreakEnd) ?? d.barkNotifyOnBreakEnd
    }
}

/// Safe subset of settings exposed to and editable from the iPhone PWA.
struct RemoteSettingsPatch: Codable {
    var fatigueThresholdMinutes: Int?
    var breakDurationSeconds: Int?
    var repeatRemindSeconds: Int?
    var idleThresholdSeconds: Int?
    var recoveryMultiplier: Double?
    var snoozeSeconds: Int?
    var allowSkip: Bool?
    var reminderMode: ReminderMode?
    var playSound: Bool?
    var customMessage: String?
    var customSubMessage: String?
}
