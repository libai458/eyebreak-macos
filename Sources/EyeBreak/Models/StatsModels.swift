import Foundation

enum BreakOutcome: String, Codable {
    case completed
    case skipped
    case naturalRecovery

    var label: String {
        switch self {
        case .completed: return "已完成"
        case .skipped: return "已跳过"
        case .naturalRecovery: return "自然恢复"
        }
    }
}

struct BreakEvent: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var timestamp: Date
    var outcome: BreakOutcome
    var plannedSeconds: Int
    var actualSeconds: Int
    var peakFatigueSeconds: Int
    var source: String // "mac" | "iphone" | "auto"
}

struct DailyStats: Codable, Identifiable, Equatable {
    var dateKey: String // "YYYY-MM-DD"
    var activeSeconds: Int = 0
    var restSeconds: Int = 0
    var breaksTriggered: Int = 0
    var breaksCompleted: Int = 0
    var breaksSkipped: Int = 0
    var peakFatigueSeconds: Int = 0
    var hourlyActiveSeconds: [Int] = Array(repeating: 0, count: 24)
    var events: [BreakEvent] = []

    var id: String { dateKey }

    var completionRate: Double {
        let total = breaksCompleted + breaksSkipped
        guard total > 0 else { return 0 }
        return Double(breaksCompleted) / Double(total)
    }

    mutating func ensureHourlyBuckets() {
        if hourlyActiveSeconds.count != 24 {
            var fixed = Array(repeating: 0, count: 24)
            for i in 0..<min(24, hourlyActiveSeconds.count) {
                fixed[i] = hourlyActiveSeconds[i]
            }
            hourlyActiveSeconds = fixed
        }
    }
}

struct StatsStoreData: Codable {
    var days: [String: DailyStats] = [:]
}

enum EnginePhase: String, Codable {
    case working
    case idleRecovering
    case breaking
    case snoozed
    case paused

    var label: String {
        switch self {
        case .working: return "工作中"
        case .idleRecovering: return "离开恢复中"
        case .breaking: return "休息中"
        case .snoozed: return "稍后提醒"
        case .paused: return "已暂停"
        }
    }
}

/// Real-time payload pushed over WebSocket and GET /api/state to the iPhone PWA.
struct SyncSnapshot: Codable {
    var phase: EnginePhase
    var phaseLabel: String
    var fatigueSeconds: Double
    var thresholdSeconds: Int
    var fatigueRatio: Double
    var breakRemainingSeconds: Int
    var breakTotalSeconds: Int
    var snoozeRemainingSeconds: Int
    var pauseRemainingSeconds: Int?
    var idleSeconds: Int
    var isScreenLocked: Bool
    var customMessage: String
    var customSubMessage: String
    var allowSkip: Bool
    var snoozeSeconds: Int
    var today: DailyStats
    var recentDays: [DailyStats]
    var settings: RemoteSettingsView
    var connectedClients: Int
    var macName: String
    var serverTime: TimeInterval
}

struct RemoteSettingsView: Codable {
    var fatigueThresholdMinutes: Int
    var breakDurationSeconds: Int
    var repeatRemindSeconds: Int
    var idleThresholdSeconds: Int
    var recoveryMultiplier: Double
    var snoozeSeconds: Int
    var allowSkip: Bool
    var reminderMode: ReminderMode
    var playSound: Bool
    var customMessage: String
    var customSubMessage: String
}

enum DateKeyHelper {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    static func key(for date: Date = Date()) -> String {
        formatter.string(from: date)
    }

    static func shortLabel(for dateKey: String) -> String {
        guard let d = formatter.date(from: dateKey) else { return dateKey }
        let out = DateFormatter()
        out.dateFormat = "M/d"
        return out.string(from: d)
    }

    static func formatDuration(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600
        let m = (s % 3600) / 60
        if h > 0 {
            return "\(h)小时\(m)分"
        } else if m > 0 {
            return "\(m)分钟"
        } else {
            return "\(s)秒"
        }
    }

    static func formatClock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let m = s / 60
        let rem = s % 60
        return String(format: "%d:%02d", m, rem)
    }
}
