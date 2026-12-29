import AppKit
import SwiftUI

@MainActor
final class BreakOverlayController {
    private let engine: FatigueEngine
    private var windows: [BreakOverlayWindow] = []
    private var screenObserver: NSObjectProtocol?
    private var isShowing = false

    init(engine: FatigueEngine) {
        self.engine = engine
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isShowing else { return }
                self.rebuildWindows()
            }
        }
    }

    deinit {
        if let obs = screenObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    func show() {
        isShowing = true
        rebuildWindows()
    }

    func hide() {
        guard isShowing || !windows.isEmpty else { return }
        isShowing = false
        let closing = windows
        windows.removeAll()

        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.28
            for win in closing {
                win.animator().alphaValue = 0
            }
        }, completionHandler: {
            for win in closing {
                win.orderOut(nil)
                win.contentView = nil
                win.close()
            }
        })
    }

    private func rebuildWindows() {
        for win in windows {
            win.orderOut(nil)
            win.contentView = nil
            win.close()
        }
        windows.removeAll()

        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }

        for screen in screens {
            let win = BreakOverlayWindow(
                contentRect: screen.frame,
                styleMask: [.borderless, .fullSizeContentView],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            win.setFrame(screen.frame, display: true)
            win.isReleasedWhenClosed = false
            win.level = .screenSaver
            win.isOpaque = false
            win.backgroundColor = .clear
            win.hasShadow = false
            win.ignoresMouseEvents = false
            win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            win.onEscape = { [weak self] in
                guard let self, self.engine.settings.allowSkip else { return }
                self.engine.skipBreak(source: "mac")
            }

            let rootView = BreakOverlayView(engine: engine)
            let hosting = NSHostingView(rootView: rootView)
            hosting.frame = NSRect(origin: .zero, size: screen.frame.size)
            hosting.autoresizingMask = [.width, .height]
            win.contentView = hosting

            win.alphaValue = 0
            win.makeKeyAndOrderFront(nil)
            windows.append(win)
        }

        NSApp.activate(ignoringOtherApps: true)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.35
            for win in windows {
                win.animator().alphaValue = 1
            }
        }
    }
}

private final class BreakOverlayWindow: NSWindow {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            onEscape?()
        } else {
            super.keyDown(with: event)
        }
    }
}

private struct BlurBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

private struct BreakOverlayView: View {
    @ObservedObject var engine: FatigueEngine

    private var progress: Double {
        guard engine.breakTotalSeconds > 0 else { return 0 }
        return min(1.0, max(0.0, Double(engine.breakRemainingSeconds) / Double(engine.breakTotalSeconds)))
    }

    private var wallpaperImage: NSImage? {
        guard engine.settings.backgroundMode == .image,
              let url = PersistenceStore.shared.wallpaperURL(for: engine.settings.customImageFilename) else {
            return nil
        }
        return NSImage(contentsOf: url)
    }

    var body: some View {
        ZStack {
            // Background layer
            switch engine.settings.backgroundMode {
            case .blur:
                BlurBackground(material: .fullScreenUI)
                    .ignoresSafeArea()
                Color.black.opacity(engine.settings.backgroundOpacity * 0.68)
                    .ignoresSafeArea()

            case .gradient:
                LinearGradient(
                    colors: [
                        Color(red: 0.05, green: 0.14, blue: 0.22),
                        Color(red: 0.04, green: 0.22, blue: 0.26),
                        Color(red: 0.07, green: 0.11, blue: 0.18)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .opacity(max(0.75, engine.settings.backgroundOpacity))
                .ignoresSafeArea()

            case .image:
                if let img = wallpaperImage {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFill()
                        .ignoresSafeArea()
                    Color.black.opacity(max(0.28, engine.settings.backgroundOpacity * 0.62))
                        .ignoresSafeArea()
                } else {
                    BlurBackground(material: .fullScreenUI).ignoresSafeArea()
                    Color.black.opacity(0.62).ignoresSafeArea()
                }
            }

            // Foreground content
            VStack(spacing: 28) {
                Spacer()

                Text(engine.settings.customMessage)
                    .font(.system(size: 52, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 14, y: 4)
                    .multilineTextAlignment(.center)

                Text(DateKeyHelper.formatClock(engine.breakRemainingSeconds))
                    .font(.system(size: 86, weight: .light, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.95))
                    .shadow(color: .black.opacity(0.3), radius: 12, y: 3)

                // Slim progress bar
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.22))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.28, green: 0.88, blue: 0.82), Color(red: 0.45, green: 0.78, blue: 1.0)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: geo.size.width * progress)
                            .animation(.linear(duration: 0.9), value: progress)
                    }
                }
                .frame(width: 280, height: 6)

                if !engine.settings.customSubMessage.isEmpty {
                    Text(engine.settings.customSubMessage)
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(.white.opacity(0.78))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 520)
                }

                Spacer()

                // Action controls
                HStack(spacing: 14) {
                    if engine.settings.allowSkip {
                        Button {
                            engine.skipBreak(source: "mac")
                        } label: {
                            Text(engine.settings.skipBehavior == .resetCycle ? "跳过本轮" : "\(DateKeyHelper.formatDuration(engine.settings.repeatRemindSeconds))后再提醒")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(.white.opacity(0.92))
                                .padding(.horizontal, 26)
                                .padding(.vertical, 10)
                                .background(.white.opacity(0.16), in: Capsule())
                                .overlay(Capsule().stroke(.white.opacity(0.24), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        engine.snoozeBreak(source: "mac")
                    } label: {
                        Text("延后 \(max(1, engine.settings.snoozeSeconds / 60)) 分钟")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 22)
                            .padding(.vertical, 10)
                            .background(.white.opacity(0.12), in: Capsule())
                            .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                if engine.settings.allowSkip {
                    Text("按 Esc \(engine.settings.skipBehavior == .resetCycle ? "跳过本轮" : "稍后再提醒") · 已同步至 \(engine.connectedClientsCount) 台手机端")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.45))
                        .padding(.bottom, 28)
                } else {
                    Text("已同步至 \(engine.connectedClientsCount) 台手机端")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.45))
                        .padding(.bottom, 28)
                }
            }
            .padding(.horizontal, 40)
        }
    }
}
