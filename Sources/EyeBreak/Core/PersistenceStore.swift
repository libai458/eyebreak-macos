import AppKit
import Foundation

final class PersistenceStore {
    static let shared = PersistenceStore()

    let baseDirectory: URL
    let settingsURL: URL
    let statsURL: URL
    let wallpapersDirectory: URL

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private init() {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        baseDirectory = appSupport.appendingPathComponent("EyeBreak", isDirectory: true)
        wallpapersDirectory = baseDirectory.appendingPathComponent("Wallpapers", isDirectory: true)
        settingsURL = baseDirectory.appendingPathComponent("settings.json")
        statsURL = baseDirectory.appendingPathComponent("stats.json")
        try? fm.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: wallpapersDirectory, withIntermediateDirectories: true)
    }

    func loadSettings() -> AppSettings {
        guard let data = try? Data(contentsOf: settingsURL),
              let decoded = try? decoder.decode(AppSettings.self, from: data) else {
            let defaults = AppSettings()
            saveSettings(defaults)
            return defaults
        }
        return decoded
    }

    func saveSettings(_ settings: AppSettings) {
        guard let data = try? encoder.encode(settings) else { return }
        try? data.write(to: settingsURL, options: .atomic)
    }

    func loadStats() -> StatsStoreData {
        guard let data = try? Data(contentsOf: statsURL),
              let decoded = try? decoder.decode(StatsStoreData.self, from: data) else {
            return StatsStoreData()
        }
        return decoded
    }

    func saveStats(_ stats: StatsStoreData) {
        guard let data = try? encoder.encode(stats) else { return }
        try? data.write(to: statsURL, options: .atomic)
    }

    func importWallpaper(from sourceURL: URL) -> String? {
        let ext = sourceURL.pathExtension.isEmpty ? "jpg" : sourceURL.pathExtension.lowercased()
        let filename = "wallpaper_\(UUID().uuidString.prefix(8)).\(ext)"
        let dest = wallpapersDirectory.appendingPathComponent(filename)
        do {
            try FileManager.default.copyItem(at: sourceURL, to: dest)
            return filename
        } catch {
            return nil
        }
    }

    func wallpaperURL(for filename: String?) -> URL? {
        guard let filename, !filename.isEmpty else { return nil }
        let url = wallpapersDirectory.appendingPathComponent(filename)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func generateCSV(from stats: StatsStoreData) -> String {
        var lines: [String] = [
            "日期,记录类型,时间,结果,计划休息(秒),实际休息(秒),峰值疲劳(秒),触发来源"
        ]
        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "HH:mm:ss"

        let sortedKeys = stats.days.keys.sorted(by: >)
        for key in sortedKeys {
            guard let day = stats.days[key] else { continue }
            lines.append("\(key),每日汇总,,用机\(day.activeSeconds)秒 / 休息\(day.restSeconds)秒,完成\(day.breaksCompleted)次,跳过\(day.breaksSkipped)次,\(day.peakFatigueSeconds),system")
            for event in day.events.sorted(by: { $0.timestamp < $1.timestamp }) {
                let timeStr = timeFormatter.string(from: event.timestamp)
                lines.append("\(key),休息记录,\(timeStr),\(event.outcome.label),\(event.plannedSeconds),\(event.actualSeconds),\(event.peakFatigueSeconds),\(event.source)")
            }
        }
        // Add UTF-8 BOM so Excel opens Chinese characters cleanly
        return "\u{FEFF}" + lines.joined(separator: "\n") + "\n"
    }
}
