import AppKit
import ServiceManagement
import SwiftUI

@main
struct NetPulseApp: App {

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // 菜单栏项由 AppDelegate 里的 MenuBarItemController 用 NSStatusItem 接管，
        // 这里只需要一个空 Scene 让 App 生命周期跑起来。
        Settings {
            EmptyView()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSUIElement 已经写在 Info.plist 里；直接从命令行跑二进制时也兜一下。
        NSApp.setActivationPolicy(.accessory)

        // 调试用：强制深色外观检查配色。
        if CommandLine.arguments.contains("--dark") {
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }

        // 调试用：确认「登录时启动」在这台机器上能不能注册成功。
        if CommandLine.arguments.contains("--check-login") {
            setvbuf(stdout, nil, _IONBF, 0)
            let service = SMAppService.mainApp
            print("注册前: \(service.status == .enabled ? "enabled" : service.status == .requiresApproval ? "requiresApproval" : "notRegistered")")
            do {
                try service.register()
                print("注册后: \(service.status == .enabled ? "enabled" : service.status == .requiresApproval ? "requiresApproval" : "notRegistered")")
                try service.unregister()
                print("已撤销, 状态: \(service.status.rawValue)")
            } catch {
                print("失败: \(error.localizedDescription)")
            }
            exit(0)
        }

        // 调试用：每秒把采样结果打到 stdout，用来核对数值是否和系统一致。
        if CommandLine.arguments.contains("--dump") {
            setvbuf(stdout, nil, _IONBF, 0)
            let monitor = StatsMonitor.shared
            monitor.sampleHandler = { down, up, cpu, memory, sessionDown, sessionUp in
                print(String(
                    format: "↓ %9.1f KB/s   ↑ %9.1f KB/s   CPU %5.1f%%   内存 %.2f/%.0f GB   本次 ↓%.2f MB ↑%.2f MB",
                    down / 1024,
                    up / 1024,
                    cpu * 100,
                    Double(memory.used) / 1_073_741_824,
                    Double(memory.total) / 1_073_741_824,
                    Double(sessionDown) / 1_048_576,
                    Double(sessionUp) / 1_048_576
                ))
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) {
                exit(0)
            }
        }

        // 菜单栏项（网速 / CPU / 内存，两行固定宽度）。
        MenuBarItemController.shared.install()

        // 开发用：把面板放进普通窗口，方便截图检查版式。
        if CommandLine.arguments.contains("--preview") {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            StatsMonitor.shared.seedPreviewData()
            PreviewWindow.show()
        }
    }
}

/// 只在 `--preview` 下出现的窗口，承载和菜单栏弹层完全同一个 PanelView。
enum PreviewWindow {

    @MainActor private static var window: NSWindow?

    @MainActor static func show() {
        let view = PanelView(monitor: StatsMonitor.shared)
            .padding(.bottom, 8)

        let hosting = NSHostingView(rootView: view)
        let fitting = hosting.fittingSize

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: max(fitting.width, 344), height: fitting.height),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "NetPulse 预览"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.backgroundColor = .windowBackgroundColor
        window.contentView = hosting
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
    }
}