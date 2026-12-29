import AppKit
import Charts
import SwiftUI
import UniformTypeIdentifiers

enum DashboardTab: String, CaseIterable, Identifiable {
    case stats
    case rules
    case appearance
    case sync

    var id: String { rawValue }

    var title: String {
        switch self {
        case .stats: return "概览与统计"
        case .rules: return "休息规则"
        case .appearance: return "提示与外观"
        case .sync: return "手机同步与推送"
        }
    }

    var icon: String {
        switch self {
        case .stats: return "chart.bar.xaxis"
        case .rules: return "timer"
        case .appearance: return "sparkles.rectangle.stack"
        case .sync: return "iphone.radiowaves.left.and.right"
        }
    }
}

final class DashboardState: ObservableObject {
    @Published var selectedTab: DashboardTab = .stats
    @Published var connectedClients: [ConnectedClientInfo] = []
    @Published var syncServerError: String? = nil
}

struct DashboardView: View {
    @ObservedObject var engine: FatigueEngine
    @ObservedObject var dashboardState: DashboardState

    var body: some View {
        NavigationSplitView {
            List(DashboardTab.allCases, selection: $dashboardState.selectedTab) { tab in
                Label(tab.title, systemImage: tab.icon)
                    .tag(tab)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 195, max: 230)
            .listStyle(.sidebar)
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch dashboardState.selectedTab {
                    case .stats:
                        StatsTabView(engine: engine)
                    case .rules:
                        RulesTabView(engine: engine)
                    case .appearance:
                        AppearanceTabView(engine: engine)
                    case .sync:
                        SyncTabView(engine: engine, dashboardState: dashboardState)
                    }
                }
                .padding(24)
                .frame(maxWidth: 760, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(minWidth: 820, minHeight: 560)
    }
}

// MARK: - 1. Stats Tab

private struct StatsTabView: View {
    @ObservedObject var engine: FatigueEngine
    @State private var rangeDays: Int = 7

    private var trendData: [DailyStats] {
        rangeDays == 7 ? engine.recentDays : engine.last30Days
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("概览与统计")
                    .font(.title2.bold())
                Text("记录实际用机时长、疲劳峰值与休息完成率")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                exportCSV()
            } label: {
                Label("导出 CSV", systemImage: "square.and.arrow.up")
            }
        }

        // KPI Row
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            kpiCard("今日用机", DateKeyHelper.formatDuration(engine.todayStats.activeSeconds), "desktopcomputer", .teal)
            kpiCard("今日休息", DateKeyHelper.formatDuration(engine.todayStats.restSeconds), "eye", .cyan)
            kpiCard(
                "休息完成率",
                engine.todayStats.breaksCompleted + engine.todayStats.breaksSkipped > 0
                    ? "\(Int(engine.todayStats.completionRate * 100))%" : "--",
                "checkmark.circle",
                .green
            )
            kpiCard("峰值疲劳", DateKeyHelper.formatDuration(engine.todayStats.peakFatigueSeconds), "flame", .orange)
        }

        // Hourly chart
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Text("今日 24 小时用机分布（分钟）")
                    .font(.headline)
                Chart(0..<24, id: \.self) { hour in
                    let secs = hour < engine.todayStats.hourlyActiveSeconds.count ? engine.todayStats.hourlyActiveSeconds[hour] : 0
                    BarMark(
                        x: .value("小时", "\(hour)h"),
                        y: .value("分钟", Double(secs) / 60.0)
                    )
                    .foregroundStyle(Color.teal.gradient)
                    .cornerRadius(4)
                }
                .frame(height: 170)
            }
            .padding(8)
        }

        // Trend chart
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("历史用机趋势（分钟）")
                        .font(.headline)
                    Spacer()
                    Picker("", selection: $rangeDays) {
                        Text("近 7 天").tag(7)
                        Text("近 30 天").tag(30)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                }

                Chart(trendData) { day in
                    BarMark(
                        x: .value("日期", DateKeyHelper.shortLabel(for: day.dateKey)),
                        y: .value("分钟", Double(day.activeSeconds) / 60.0)
                    )
                    .foregroundStyle(Color.accentColor.gradient)
                    .cornerRadius(4)
                }
                .frame(height: 170)
            }
            .padding(8)
        }

        // Recent Events
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Text("今日休息明细")
                    .font(.headline)
                let events = engine.todayStats.events.sorted { $0.timestamp > $1.timestamp }
                if events.isEmpty {
                    Text("今天还没有休息记录，持续用机达到阈值后会自动提醒。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 12)
                } else {
                    ForEach(events.prefix(20)) { ev in
                        HStack {
                            Text(ev.timestamp, style: .time)
                                .font(.body.monospacedDigit())
                                .frame(width: 66, alignment: .leading)
                            Text("休息 \(DateKeyHelper.formatDuration(ev.actualSeconds))")
                                .foregroundStyle(.secondary)
                            Text("· 来源 \(ev.source)")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                            Spacer()
                            Text(ev.outcome.label)
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(badgeColor(ev.outcome).opacity(0.15), in: Capsule())
                                .foregroundStyle(badgeColor(ev.outcome))
                        }
                        if ev.id != events.prefix(20).last?.id {
                            Divider()
                        }
                    }
                }
            }
            .padding(8)
        }
    }

    private func kpiCard(_ title: String, _ value: String, _ icon: String, _ color: Color) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon)
                        .foregroundStyle(color)
                    Spacer()
                }
                Text(value)
                    .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(6)
        }
    }

    private func badgeColor(_ outcome: BreakOutcome) -> Color {
        switch outcome {
        case .completed: return .green
        case .skipped: return .red
        case .naturalRecovery: return .cyan
        }
    }

    private func exportCSV() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "EyeBreak-统计-\(DateKeyHelper.key()).csv"
        if panel.runModal() == .OK, let url = panel.url {
            let csv = PersistenceStore.shared.generateCSV(from: engine.statsData)
            try? csv.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}

// MARK: - 2. Rules Tab

private struct RulesTabView: View {
    @ObservedObject var engine: FatigueEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("休息规则")
                .font(.title2.bold())
            Text("无需手动计时，根据键鼠活跃状态自动累加和消减疲劳值")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }

        GroupBox {
            VStack(spacing: 16) {
                sliderRow(
                    title: "连续工作触发阈值",
                    valueLabel: "\(engine.settings.fatigueThresholdMinutes) 分钟",
                    value: Binding(
                        get: { Double(engine.settings.fatigueThresholdMinutes) },
                        set: { engine.settings.fatigueThresholdMinutes = Int($0) }
                    ),
                    range: 5...120,
                    step: 5
                )

                Divider()

                sliderRow(
                    title: "每次休息时长",
                    valueLabel: DateKeyHelper.formatDuration(engine.settings.breakDurationSeconds),
                    value: Binding(
                        get: { Double(engine.settings.breakDurationSeconds) },
                        set: { engine.settings.breakDurationSeconds = Int($0) }
                    ),
                    range: 20...900,
                    step: 10
                )

                Divider()

                HStack {
                    Text("跳过行为")
                    Spacer()
                    Picker("", selection: $engine.settings.skipBehavior) {
                        ForEach(SkipBehavior.allCases) { behavior in
                            Text(behavior.label).tag(behavior)
                        }
                    }
                    .frame(width: 220)
                }

                if engine.settings.skipBehavior == .repeatRemind {
                    sliderRow(
                        title: "跳过后的重复提醒间隔",
                        valueLabel: DateKeyHelper.formatDuration(engine.settings.repeatRemindSeconds),
                        value: Binding(
                            get: { Double(engine.settings.repeatRemindSeconds) },
                            set: { engine.settings.repeatRemindSeconds = Int($0) }
                        ),
                        range: 15...600,
                        step: 15
                    )
                }

                Divider()

                sliderRow(
                    title: "无操作判定为离开",
                    valueLabel: "\(engine.settings.idleThresholdSeconds) 秒",
                    value: Binding(
                        get: { Double(engine.settings.idleThresholdSeconds) },
                        set: { engine.settings.idleThresholdSeconds = Int($0) }
                    ),
                    range: 10...300,
                    step: 5
                )

                Divider()

                sliderRow(
                    title: "离开时疲劳恢复倍率",
                    valueLabel: String(format: "%.1fx", engine.settings.recoveryMultiplier),
                    value: $engine.settings.recoveryMultiplier,
                    range: 0.5...5.0,
                    step: 0.5
                )

                Divider()

                sliderRow(
                    title: "延后休息时长",
                    valueLabel: "\(max(1, engine.settings.snoozeSeconds / 60)) 分钟",
                    value: Binding(
                        get: { Double(engine.settings.snoozeSeconds) },
                        set: { engine.settings.snoozeSeconds = Int($0) }
                    ),
                    range: 60...600,
                    step: 60
                )
            }
            .padding(10)
        }

        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("提醒方式")
                    Spacer()
                    Picker("", selection: $engine.settings.reminderMode) {
                        ForEach(ReminderMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .frame(width: 180)
                }
                Toggle("允许跳过休息（含 Esc 快捷键）", isOn: $engine.settings.allowSkip)
                Toggle("休息开始/结束时播放提示音", isOn: $engine.settings.playSound)
                Toggle("锁屏或休眠时自动恢复疲劳", isOn: $engine.settings.autoPauseOnScreenLock)
                Toggle("在菜单栏图标旁显示倒计时", isOn: $engine.settings.showCountdownInMenuBar)
                Toggle("开机自动启动 EyeBreak", isOn: $engine.settings.launchAtLogin)
            }
            .padding(10)
        }
    }

    private func sliderRow(
        title: String,
        valueLabel: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(valueLabel)
                    .font(.body.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Color.teal)
            }
            Slider(value: value, in: range, step: step)
                .tint(.teal)
        }
    }
}

// MARK: - 3. Appearance Tab

private struct AppearanceTabView: View {
    @ObservedObject var engine: FatigueEngine

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("提示与外观")
                    .font(.title2.bold())
                Text("自定义全屏休息提醒文案与背景壁纸")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                engine.previewBreak()
            } label: {
                Label("预览休息画面", systemImage: "play.rectangle.fill")
            }
            .buttonStyle(.borderedProminent)
            .tint(.teal)
        }

        GroupBox {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("主提示语").font(.subheadline.weight(.medium))
                    TextField("例如：休息一下 / 快起来走走", text: $engine.settings.customMessage)
                        .textFieldStyle(.roundedBorder)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("副提示语").font(.subheadline.weight(.medium))
                    TextField("例如：起身活动一下，眺望远处让眼睛放松片刻", text: $engine.settings.customSubMessage)
                        .textFieldStyle(.roundedBorder)
                }
            }
            .padding(10)
        }

        GroupBox {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("背景模式")
                    Spacer()
                    Picker("", selection: $engine.settings.backgroundMode) {
                        ForEach(BackgroundMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 260)
                }

                if engine.settings.backgroundMode == .image {
                    HStack(spacing: 12) {
                        if let url = PersistenceStore.shared.wallpaperURL(for: engine.settings.customImageFilename),
                           let img = NSImage(contentsOf: url) {
                            Image(nsImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 140, height: 84)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        } else {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.secondary.opacity(0.15))
                                .frame(width: 140, height: 84)
                                .overlay(Text("未选择图片").font(.caption).foregroundStyle(.secondary))
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Button("选择背景图片…") { pickWallpaper() }
                            if engine.settings.customImageFilename != nil {
                                Button("清除图片", role: .destructive) {
                                    engine.settings.customImageFilename = nil
                                }
                            }
                            Text("支持 PNG / JPG / HEIC / WebP")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("遮罩不透明度")
                        Spacer()
                        Text("\(Int(engine.settings.backgroundOpacity * 100))%")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $engine.settings.backgroundOpacity, in: 0.25...0.95)
                        .tint(.teal)
                }
            }
            .padding(10)
        }
    }

    private func pickWallpaper() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url,
           let filename = PersistenceStore.shared.importWallpaper(from: url) {
            engine.settings.customImageFilename = filename
        }
    }
}

// MARK: - 4. Sync & Bark Tab

private struct SyncTabView: View {
    @ObservedObject var engine: FatigueEngine
    @ObservedObject var dashboardState: DashboardState
    @State private var copiedHint: Bool = false
    @State private var barkTestResult: String? = nil
    @State private var barkTesting: Bool = false

    private var primaryURL: String { NetworkInfo.primaryURL(settings: engine.settings) }
    private var bonjourURL: String { NetworkInfo.bonjourURL(settings: engine.settings) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("手机同步与推送")
                .font(.title2.bold())
            Text("免付费开发者账号、永不过期：局域网 PWA 实时同步 + Bark 锁屏强提醒")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }

        // LAN PWA Sync Card
        GroupBox {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("局域网 PWA 实时同步（iPhone 添加到主屏幕）", systemImage: "wifi")
                        .font(.headline)
                    Spacer()
                    Toggle("", isOn: $engine.settings.syncEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                if let err = dashboardState.syncServerError {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }

                if engine.settings.syncEnabled {
                    HStack(alignment: .top, spacing: 20) {
                        QRCodeView(text: primaryURL, size: 164)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("用 iPhone 相机扫码打开 → Safari 分享 →「添加到主屏幕」")
                                .font(.callout.weight(.medium))

                            urlRow(label: "局域网地址", url: primaryURL)
                            urlRow(label: "Bonjour 地址", url: bonjourURL)

                            HStack(spacing: 12) {
                                HStack(spacing: 6) {
                                    Text("端口:")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    TextField("8765", value: $engine.settings.syncPort, format: .number)
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 72)
                                }

                                Toggle("配对口令", isOn: $engine.settings.syncRequireToken)
                                    .font(.caption)

                                if engine.settings.syncRequireToken {
                                    Text(engine.settings.syncToken)
                                        .font(.system(.caption, design: .monospaced).bold())
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 3)
                                        .background(Color.teal.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
                                    Button("换一个") {
                                        engine.settings.syncToken = AppSettings.generateToken()
                                    }
                                    .font(.caption)
                                }
                            }

                            HStack(spacing: 8) {
                                Circle()
                                    .fill(dashboardState.connectedClients.isEmpty ? Color.secondary.opacity(0.4) : Color.green)
                                    .frame(width: 8, height: 8)
                                Text(dashboardState.connectedClients.isEmpty
                                     ? "当前暂无已连接的 iPhone"
                                     : "已连接 \(dashboardState.connectedClients.count) 台设备：\(dashboardState.connectedClients.map(\.remoteAddress).joined(separator: ", "))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .padding(10)
        }

        // Bark Push Card
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Bark 锁屏推送（离座 / 跨网络也能秒收提醒）", systemImage: "bell.badge.fill")
                        .font(.headline)
                    Spacer()
                    Toggle("", isOn: $engine.settings.barkEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                Text("在 iPhone App Store 免费下载开源应用 Bark，复制里面的 Device Key 填入下方即可。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                    GridRow {
                        Text("服务器地址")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        TextField("https://api.day.app", text: $engine.settings.barkServerURL)
                            .textFieldStyle(.roundedBorder)
                    }
                    GridRow {
                        Text("Device Key")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        TextField("从 Bark App 复制的 Key", text: $engine.settings.barkKey)
                            .textFieldStyle(.roundedBorder)
                    }
                    GridRow {
                        Text("提醒级别")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Picker("", selection: $engine.settings.barkLevel) {
                            ForEach(BarkLevel.allCases) { lvl in
                                Text(lvl.label).tag(lvl)
                            }
                        }
                        .labelsHidden()
                    }
                    GridRow {
                        Text("提示音")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        TextField("例如 minuet / glass / bell（留空默认）", text: $engine.settings.barkSound)
                            .textFieldStyle(.roundedBorder)
                    }
                }

                HStack(spacing: 16) {
                    Toggle("休息开始时推送", isOn: $engine.settings.barkNotifyOnBreakStart)
                    Toggle("休息结束时推送", isOn: $engine.settings.barkNotifyOnBreakEnd)
                    Spacer()
                    Button {
                        testBark()
                    } label: {
                        Text(barkTesting ? "发送中…" : "发送测试推送")
                    }
                    .disabled(barkTesting)
                }

                if let msg = barkTestResult {
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(msg.hasPrefix("✅") ? .green : .red)
                }
            }
            .padding(10)
        }
    }

    private func urlRow(label: String, url: String) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .leading)
            Text(url)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url, forType: .string)
                copiedHint = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copiedHint = false }
            } label: {
                Image(systemName: copiedHint ? "checkmark" : "doc.on.doc")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .help("复制链接")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
    }

    private func testBark() {
        barkTesting = true
        barkTestResult = nil
        BarkClient.shared.sendPush(
            settings: engine.settings,
            title: "EyeBreak 测试通知",
            body: "配置成功！之后休息时间到时，iPhone 会同步收到提醒。",
            clickURL: engine.settings.syncEnabled ? primaryURL : nil
        ) { result in
            barkTesting = false
            switch result {
            case .success:
                barkTestResult = "✅ 已发送，请查看 iPhone 通知栏"
            case .failure(let err):
                barkTestResult = "❌ \(err.localizedDescription)"
            }
        }
    }
}
