import SwiftUI

struct MenuBarPopoverView: View {
    @ObservedObject var engine: FatigueEngine
    var onOpenDashboard: (DashboardTab) -> Void
    var onQuit: () -> Void

    private var accentColor: Color {
        switch engine.phase {
        case .breaking: return .red
        case .paused, .snoozed: return .orange
        case .idleRecovering: return .cyan
        case .working:
            if engine.fatigueRatio >= 0.85 { return .red }
            if engine.fatigueRatio >= 0.6 { return .orange }
            return .teal
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("EyeBreak")
                        .font(.headline)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(accentColor)
                            .frame(width: 7, height: 7)
                        Text(engine.phase.label)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button {
                    onOpenDashboard(.sync)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: engine.connectedClientsCount > 0 ? "iphone.radiowaves.left.and.right" : "iphone")
                            .font(.caption)
                        Text(engine.connectedClientsCount > 0 ? "\(engine.connectedClientsCount) 已连接" : "扫码同步")
                            .font(.caption2.weight(.medium))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(engine.connectedClientsCount > 0 ? Color.green.opacity(0.15) : Color.secondary.opacity(0.12), in: Capsule())
                    .foregroundStyle(engine.connectedClientsCount > 0 ? .green : .secondary)
                }
                .buttonStyle(.plain)
            }

            // Fatigue Progress Card
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    if engine.phase == .breaking {
                        Text(DateKeyHelper.formatClock(engine.breakRemainingSeconds))
                            .font(.system(size: 32, weight: .semibold, design: .rounded).monospacedDigit())
                        Spacer()
                        Text("休息倒计时")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if engine.phase == .snoozed {
                        Text(DateKeyHelper.formatClock(engine.snoozeRemainingSeconds))
                            .font(.system(size: 32, weight: .semibold, design: .rounded).monospacedDigit())
                        Spacer()
                        Text("稍后提醒")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if engine.phase == .paused {
                        Text(engine.pauseRemainingSeconds.map(DateKeyHelper.formatClock) ?? "暂停中")
                            .font(.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit())
                        Spacer()
                        Text("疲劳 \(Int(engine.fatigueRatio * 100))%")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(DateKeyHelper.formatClock(engine.remainingWorkSeconds))
                            .font(.system(size: 32, weight: .semibold, design: .rounded).monospacedDigit())
                        Spacer()
                        Text("疲劳 \(Int(engine.fatigueRatio * 100))%")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(accentColor)
                    }
                }

                ProgressView(value: engine.phase == .breaking ? (Double(engine.breakRemainingSeconds) / Double(max(1, engine.breakTotalSeconds))) : engine.fatigueRatio)
                    .tint(accentColor)

                HStack {
                    Text("累计 \(DateKeyHelper.formatClock(Int(engine.fatigueSeconds))) / \(DateKeyHelper.formatClock(engine.settings.thresholdSeconds))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if engine.idleSeconds >= 5 {
                        Text("已空闲 \(engine.idleSeconds)s")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(12)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            // Quick Stats
            HStack(spacing: 8) {
                miniStat("今日用机", DateKeyHelper.formatDuration(engine.todayStats.activeSeconds))
                miniStat("完成率", engine.todayStats.breaksCompleted + engine.todayStats.breaksSkipped > 0 ? "\(Int(engine.todayStats.completionRate * 100))%" : "--")
                miniStat("峰值", DateKeyHelper.formatDuration(engine.todayStats.peakFatigueSeconds))
            }

            // Quick Actions
            HStack(spacing: 8) {
                if engine.phase == .breaking {
                    if engine.settings.allowSkip {
                        Button(engine.settings.skipBehavior == .resetCycle ? "跳过本轮" : "稍后提醒") { engine.skipBreak(source: "mac") }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                    }
                    Button("延后") { engine.snoozeBreak(source: "mac") }
                        .buttonStyle(.bordered)
                } else if engine.phase == .paused || engine.phase == .snoozed {
                    Button {
                        engine.resume()
                    } label: {
                        Label("继续监测", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)
                } else {
                    Button {
                        engine.startBreak(source: "mac")
                    } label: {
                        Label("立即休息", systemImage: "eye.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)

                    Menu {
                        Button("暂停 15 分钟") { engine.pause(minutes: 15) }
                        Button("暂停 30 分钟") { engine.pause(minutes: 30) }
                        Button("暂停 1 小时") { engine.pause(minutes: 60) }
                        Divider()
                        Button("一直暂停") { engine.pause(minutes: nil) }
                    } label: {
                        Image(systemName: "pause.fill")
                    }
                    .menuStyle(.borderlessButton)
                    .frame(width: 32, height: 28)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                }

                Button {
                    engine.resetFatigue()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .buttonStyle(.bordered)
                .help("重置疲劳值")
            }

            Divider()

            // Footer links
            HStack {
                Button {
                    onOpenDashboard(.stats)
                } label: {
                    Label("统计与设置", systemImage: "slider.horizontal.3")
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.medium))

                Spacer()

                Button {
                    onQuit()
                } label: {
                    Text("退出")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(width: 296)
    }

    private func miniStat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9))
    }
}
