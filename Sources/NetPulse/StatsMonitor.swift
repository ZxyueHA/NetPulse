import Combine
import Foundation

/// 采样中枢：每秒读一次网卡计数、CPU tick 和内存，算成速率并发布给界面。
///
/// 做成 MainActor 单例，菜单栏标签和弹出面板共用同一份数据；
/// 面板没打开时采样也不会停（标签本身一直在刷新）。
@MainActor
final class StatsMonitor: ObservableObject {

    static let shared = StatsMonitor()

    // MARK: - 对外发布的实时值

    @Published private(set) var downRate: Double = 0        // 字节/秒
    @Published private(set) var upRate: Double = 0
    @Published private(set) var cpu: Double = 0             // 0...1
    @Published private(set) var memUsed: UInt64 = 0
    @Published private(set) var memTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    @Published private(set) var sessionDown: UInt64 = 0     // 本次运行累计
    @Published private(set) var sessionUp: UInt64 = 0

    @Published private(set) var isPaused = false

    /// 内存占用比例 0...1
    var memoryFraction: Double {
        guard memTotal > 0 else { return 0 }
        return min(max(Double(memUsed) / Double(memTotal), 0), 1)
    }

    /// 每次采样后的回调，只在 `--dump` 调试模式下挂载。
    var sampleHandler: ((_ down: Double, _ up: Double, _ cpu: Double, _ memory: MemoryInfo, _ sessionDown: UInt64, _ sessionUp: UInt64) -> Void)?

    // MARK: - 设置（持久化）

    @Published var refreshInterval: Double = 1.0 {
        didSet {
            guard oldValue != refreshInterval else { return }
            defaults.set(refreshInterval, forKey: Keys.refreshInterval)
            guard !isPaused else { return }   // 暂停中改频率只存设置，恢复时按新频率重建定时器
            resetRateBaseline()
            startTimer()
        }
    }

    @Published var showsUpload: Bool = true {
        didSet {
            guard oldValue != showsUpload else { return }
            defaults.set(showsUpload, forKey: Keys.showsUpload)
        }
    }

    /// 菜单栏第二行是否显示 CPU / 内存百分比。
    @Published var showsSystemInMenuBar: Bool = true {
        didSet {
            guard oldValue != showsSystemInMenuBar else { return }
            defaults.set(showsSystemInMenuBar, forKey: Keys.showsSystemInMenuBar)
        }
    }

    // MARK: - 内部状态

    private enum Keys {
        static let refreshInterval = "refreshInterval"
        static let showsUpload = "menuBarShowsUpload"
        static let showsSystemInMenuBar = "menuBarShowsSystem"
    }

    private let defaults = UserDefaults.standard
    private var timer: Timer?
    private var lastTotals: NetTotals?
    private var lastTotalsTime: TimeInterval = 0
    private var lastTicks: CPUTicks?
    private var sessionStart: NetTotals?

    private init() {
        let stored = defaults.object(forKey: Keys.refreshInterval) as? Double ?? 1.0
        refreshInterval = [0.5, 1.0, 2.0].contains(stored) ? stored : 1.0
        showsUpload = defaults.object(forKey: Keys.showsUpload) as? Bool ?? true
        showsSystemInMenuBar = defaults.object(forKey: Keys.showsSystemInMenuBar) as? Bool ?? true

        // 先采一次，把计数器基线立住，界面立刻有 CPU / 内存数字。
        tick()
        startTimer()
    }

    // MARK: - 采样

    func togglePause() {
        isPaused.toggle()
        if isPaused {
            timer?.invalidate()
            timer = nil
        } else {
            resetRateBaseline()
            tick()
            startTimer()
        }
    }

    private func startTimer() {
        timer?.invalidate()
        let timer = Timer(timeInterval: refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tick()
            }
        }
        // .common：菜单打开、拖动窗口时也照常刷新
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func resetRateBaseline() {
        lastTotals = nil
        lastTotalsTime = 0
        lastTicks = nil
    }

    private func tick() {
        guard !isPaused else { return }

        let now = ProcessInfo.processInfo.systemUptime
        let totals = NetworkSampler.totals()
        let memory = SystemSampler.memory()

        if sessionStart == nil { sessionStart = totals }
        if let start = sessionStart {
            sessionDown = totals.received &- start.received
            sessionUp = totals.sent &- start.sent
        }

        if let lastTotals {
            let delta = now - lastTotalsTime
            if delta > 0.05 {
                downRate = Double(totals.received &- lastTotals.received) / delta
                upRate = Double(totals.sent &- lastTotals.sent) / delta
            }
        }
        lastTotals = totals
        lastTotalsTime = now

        if let ticks = SystemSampler.cpuTicks() {
            if let lastTicks {
                let user = Double(ticks.user &- lastTicks.user)
                let system = Double(ticks.system &- lastTicks.system)
                let nice = Double(ticks.nice &- lastTicks.nice)
                let idle = Double(ticks.idle &- lastTicks.idle)
                let total = user + system + nice + idle
                if total > 0 {
                    cpu = min(max((user + system + nice) / total, 0), 1)
                }
            }
            lastTicks = ticks
        }

        memUsed = memory.used
        memTotal = memory.total

        sampleHandler?(downRate, upRate, cpu, memory, sessionDown, sessionUp)
    }

    // MARK: - 预览用假数据

    /// 只在 `--preview`（开发时截图看版式）里调用，正常运行时不会走到。
    func seedPreviewData() {
        downRate = 4.4 * 1_048_576
        upRate = 0.62 * 1_048_576
        cpu = 0.27
        memUsed = UInt64(9.6 * 1_073_741_824)
        sessionDown = 2_415_919_104
        sessionUp = 186_646_528
    }
}