import Foundation

/// 所有展示用的数字格式化都收在这里，避免视图里散落 `String(format:)`。
enum Fmt {

    // MARK: - 体积

    /// 1.2 MB / 860 KB / 0 B
    static func size(_ bytes: Double) -> String {
        let (value, unit) = scaled(bytes)
        return "\(value) \(unit)"
    }

    /// 12.4 MB/s
    static func rate(_ bytesPerSecond: Double) -> String {
        let (value, unit) = scaled(bytesPerSecond)
        return "\(value) \(unit)/s"
    }

    /// 拆成数字和单位，给大号数字 + 小号单位的排版用。
    /// 速率统一用 KB/s：返回 ("19.0", "KB/s")、("1229", "KB/s") 这类。
    static func splitRate(_ bytesPerSecond: Double) -> (value: String, unit: String) {
        let kb = max(0, bytesPerSecond) / 1024
        // 小于 1000 KB/s 保留一位小数，再大就取整，避免数字太长。
        let value = kb < 1000 ? String(format: "%.1f", kb) : String(format: "%.0f", kb)
        return (value, "KB/s")
    }

    /// 菜单栏用的速率：整数 KB/s，例如 "19K" / "1229K" / "0K"。
    static func menuRate(_ bytesPerSecond: Double) -> String {
        String(format: "%.0fK", max(0, bytesPerSecond) / 1024)
    }

    /// 菜单栏用的整数百分比："0%" ... "100%"。
    static func percentCompact(_ fraction: Double) -> String {
        String(format: "%.0f%%", min(max(fraction, 0), 1) * 100)
    }

    private static func scaled(_ bytes: Double) -> (String, String) {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = max(0, bytes)
        var index = 0
        // 1023.6 B 会四舍五入成 1024 B，所以阈值取 1023.5，避免出现 "1024 B"。
        while value >= 1023.5, index < units.count - 1 {
            value /= 1024
            index += 1
        }
        // 字节级别不显示小数；大单位在 100 以内保留一位，超过就取整，保持宽度稳定。
        if index == 0 {
            return (String(format: "%.0f", value), units[index])
        }
        if value >= 100 {
            return (String(format: "%.0f", value), units[index])
        }
        return (String(format: "%.1f", value), units[index])
    }

    // MARK: - 百分比 / 内存

    static func percent(_ fraction: Double) -> String {
        String(format: "%.0f%%", min(max(fraction, 0), 1) * 100)
    }

    static func memory(_ bytes: UInt64) -> String {
        let gb = Double(bytes) / 1024 / 1024 / 1024
        return gb >= 100 ? String(format: "%.0f GB", gb) : String(format: "%.1f GB", gb)
    }

    /// "9.8 / 16 GB"
    static func memoryPair(used: UInt64, total: UInt64) -> String {
        let usedGB = Double(used) / 1024 / 1024 / 1024
        let totalGB = Double(total) / 1024 / 1024 / 1024
        return String(format: "%.1f / %.0f GB", usedGB, totalGB)
    }
}