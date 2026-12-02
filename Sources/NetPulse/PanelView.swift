import AppKit
import SwiftUI

// MARK: - 配色

enum Palette {
    static let down = Color(hex: 0x3B82F6)   // 下载 / 蓝
    static let up = Color(hex: 0x10B981)     // 上传 / 青绿
    static let cpu = Color(hex: 0xF59E0B)    // CPU / 琥珀
    static let memory = Color(hex: 0x8B5CF6) // 内存 / 紫
    static let brandStart = Color(hex: 0x2F6BFF)
    static let brandEnd = Color(hex: 0x12C2A0)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

// MARK: - 弹层主体

struct PanelView: View {

    @ObservedObject var monitor: StatsMonitor
    @StateObject private var launchAtLogin = LaunchAtLoginController()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            speedCards
            systemRows
            footer
        }
        .padding(16)
        .frame(width: 344)
    }

    // MARK: 顶部

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Palette.brandStart, Palette.brandEnd],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 1) {
                Text("NetPulse")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Text("网速与系统监控")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            statusPill
            settingsMenu
        }
    }

    private var statusPill: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(monitor.isPaused ? Color.secondary : Color(hex: 0x22C55E))
                .frame(width: 5, height: 5)
            Text(monitor.isPaused ? "已暂停" : "运行中")
                .font(.system(size: 10, weight: .medium))
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
    }

    private var settingsMenu: some View {
        Menu {
            Picker("刷新频率", selection: $monitor.refreshInterval) {
                Text("0.5 秒").tag(0.5)
                Text("1 秒").tag(1.0)
                Text("2 秒").tag(2.0)
            }
            Toggle("菜单栏显示上传速度", isOn: $monitor.showsUpload)
            Toggle("菜单栏显示 CPU / 内存", isOn: $monitor.showsSystemInMenuBar)
            Toggle("登录时启动", isOn: $launchAtLogin.isOn)
            Divider()
            Button("退出 NetPulse") { NSApp.terminate(nil) }
        } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("设置")
    }

    // MARK: 网速卡片

    private var speedCards: some View {
        HStack(spacing: 10) {
            SpeedCard(title: "下载", symbol: "arrow.down", tint: Palette.down, rate: monitor.downRate)
            SpeedCard(title: "上传", symbol: "arrow.up", tint: Palette.up, rate: monitor.upRate)
        }
    }

    // MARK: CPU / 内存

    private var systemRows: some View {
        VStack(spacing: 9) {
            MetricRow(
                icon: "cpu",
                title: "CPU",
                value: Fmt.percent(monitor.cpu),
                progress: monitor.cpu,
                tint: Palette.cpu
            )
            MetricRow(
                icon: "memorychip",
                title: "内存",
                value: "\(Fmt.percent(monitor.memoryFraction)) · \(Fmt.memory(monitor.memUsed))",
                progress: monitor.memoryFraction,
                tint: Palette.memory,
                help: "已用 \(Fmt.memory(monitor.memUsed)) / 共 \(Fmt.memory(monitor.memTotal))"
            )
        }
    }

    // MARK: 底部

    private var footer: some View {
        VStack(spacing: 10) {
            Divider().opacity(0.5)

            HStack(spacing: 10) {
                Text("本次 ↓ \(Fmt.size(Double(monitor.sessionDown)))   ↑ \(Fmt.size(Double(monitor.sessionUp)))")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Spacer(minLength: 8)

                Button {
                    monitor.togglePause()
                } label: {
                    Image(systemName: monitor.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.primary.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .help(monitor.isPaused ? "继续监控" : "暂停监控")
            }
        }
    }
}

// MARK: - 速度卡片

struct SpeedCard: View {

    let title: String
    let symbol: String
    let tint: Color
    let rate: Double

    var body: some View {
        let parts = Fmt.splitRate(rate)

        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 9, weight: .bold))
                Text(title)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(tint)

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(parts.value)
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(parts.unit)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(tint.opacity(0.16))
        )
    }
}

// MARK: - 指标行

struct MetricRow: View {

    let icon: String
    let title: String
    let value: String
    let progress: Double
    let tint: Color
    var help: String? = nil

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 16)

            Text(title)
                .font(.system(size: 11, weight: .medium))
                .frame(width: 28, alignment: .leading)

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule()
                        .fill(tint.opacity(0.85))
                        .frame(width: max(3, proxy.size.width * min(max(progress, 0), 1)))
                }
            }
            .frame(height: 5)

            Text(value)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 96, alignment: .trailing)
        }
        .help(help ?? "")
    }
}
