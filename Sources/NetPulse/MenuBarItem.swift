import AppKit
import Combine
import SwiftUI

// MARK: - 菜单栏自绘视图

/// 菜单栏图标内容：两行、固定宽度、固定位置，数字位数变化不会左右跳动。
///
///     ⌁  ↓ 19K   ↑ 2K
///        C 20%  M 48%
///
/// 宽度由 `MenuBarStatusView.width` 定死；每个数字都在固定宽度的列里右对齐，
/// 所以从 "0K" 变成 "102400K" 也好，菜单栏这一块的占位都不会变。
final class MenuBarStatusView: NSView {

    static let width: CGFloat = 80

    var downRate: Double = 0
    var upRate: Double = 0
    var cpu: Double = 0
    var memory: Double = 0
    var showUpload = true
    var showSystem = true

    private let lineHeight: CGFloat = 10.5
    /// 数字列的右边界；列宽固定，数字在列内右对齐，位数变化不会挪动周围的元素。
    private let lineLeft: CGFloat = 2
    private let firstColumnRight: CGFloat = 38
    private let secondSymbolLeft: CGFloat = 42
    private let secondColumnRight: CGFloat = 78
    private let symbolWidth: CGFloat = 7
    private let columnWidth: CGFloat = 29

    private var numberFont: NSFont {
        .monospacedDigitSystemFont(ofSize: 8.5, weight: .medium)
    }

    private var symbolFont: NSFont {
        .systemFont(ofSize: 8, weight: .semibold)
    }

    override var isFlipped: Bool { true }

    /// 点击交给下面的 NSStatusBarButton 处理。
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let contentHeight = lineHeight * 2
        let top = max(0, (bounds.height - contentHeight) / 2)
        let secondTop = top + lineHeight

        drawSymbol("↓", x: lineLeft, top: top)
        drawColumn(Fmt.menuRate(downRate), rightEdge: firstColumnRight, top: top)

        if showUpload {
            drawSymbol("↑", x: secondSymbolLeft, top: top)
            drawColumn(Fmt.menuRate(upRate), rightEdge: secondColumnRight, top: top)
        }

        if showSystem {
            drawSymbol("C", x: lineLeft, top: secondTop)
            drawColumn(Fmt.percentCompact(cpu), rightEdge: firstColumnRight, top: secondTop)
            drawSymbol("M", x: secondSymbolLeft, top: secondTop)
            drawColumn(Fmt.percentCompact(memory), rightEdge: secondColumnRight, top: secondTop)
        }
    }

    private func drawSymbol(_ text: String, x: CGFloat, top: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: symbolFont,
            .foregroundColor: NSColor.labelColor,
        ]
        let rect = NSRect(x: x, y: top, width: symbolWidth, height: lineHeight)
        (text as NSString).draw(in: rect, withAttributes: attrs)
    }

    /// 数字右对齐画在固定列里；实在放不下（比如 >9999K/90MB/s）就临时缩一点字号，列宽不变。
    private func drawColumn(_ text: String, rightEdge: CGFloat, top: CGFloat) {
        var font = numberFont
        var size = (text as NSString).size(withAttributes: [.font: font]).width
        if size > columnWidth - 1 {
            let ratio = (columnWidth - 1) / size
            font = .monospacedDigitSystemFont(ofSize: max(6.5, font.pointSize * ratio), weight: .medium)
            size = (text as NSString).size(withAttributes: [.font: font]).width
        }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.labelColor,
        ]
        let rect = NSRect(x: rightEdge - size, y: top, width: size, height: lineHeight)
        (text as NSString).draw(in: rect, withAttributes: attrs)
    }
}

// MARK: - 状态项 + 弹层

/// 用原生 NSStatusItem 承接点击、用 NSPopover 显示面板。
/// （MenuBarExtra 的 label 只能单行，做不了两行固定宽度排版，所以自己管。）
@MainActor
final class MenuBarItemController: NSObject, NSPopoverDelegate {

    static let shared = MenuBarItemController()

    private let monitor = StatsMonitor.shared
    private let contentView = MenuBarStatusView(frame: NSRect(x: 0, y: 0, width: MenuBarStatusView.width, height: 22))
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var cancellables = Set<AnyCancellable>()
    /// 点状态项时 .transient 弹层会先自己关掉，用时间戳避免同一次点击又立刻打开。
    private var lastClose = Date.distantPast

    func install() {
        guard statusItem == nil else { return }

        let item = NSStatusBar.system.statusItem(withLength: MenuBarStatusView.width)
        item.autosaveName = "NetPulse"
        if let button = item.button {
            button.title = ""
            button.image = nil
            button.toolTip = "NetPulse"
            contentView.autoresizingMask = [.width, .height]
            contentView.frame = button.bounds
            button.addSubview(contentView)
            button.target = self
            button.action = #selector(togglePopover)
            button.setAccessibilityLabel("NetPulse 网速与系统监控")
        }
        statusItem = item

        // 数值更新后重绘（objectWillChange 在赋值前触发，所以挪到下一轮 runloop 读新值）。
        monitor.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.refresh() }
            }
            .store(in: &cancellables)

        refresh()
    }

    private func refresh() {
        contentView.downRate = monitor.downRate
        contentView.upRate = monitor.upRate
        contentView.cpu = monitor.cpu
        contentView.memory = monitor.memoryFraction
        contentView.showUpload = monitor.showsUpload
        contentView.showSystem = monitor.showsSystemInMenuBar
        contentView.needsDisplay = true
    }

    @objc private func togglePopover() {
        // 刚因为点状态项而被 .transient 关掉：这次点击就只负责关，不再打开。
        guard Date().timeIntervalSince(lastClose) > 0.25 else { return }

        if let popover, popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = statusItem?.button else { return }
        let popover = popover ?? makePopover()
        self.popover = popover
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    private func makePopover() -> NSPopover {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        let hosting = NSHostingController(rootView: PanelView(monitor: monitor))
        hosting.view.layoutSubtreeIfNeeded()
        let fitting = hosting.view.fittingSize
        popover.contentSize = NSSize(width: max(fitting.width, 344), height: max(fitting.height, 320))
        popover.contentViewController = hosting
        return popover
    }

    func popoverDidClose(_ notification: Notification) {
        lastClose = Date()
    }
}