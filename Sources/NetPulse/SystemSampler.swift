import Darwin
import Foundation

struct CPUTicks {
    var user: UInt64 = 0
    var system: UInt64 = 0
    var nice: UInt64 = 0
    var idle: UInt64 = 0
}

struct MemoryInfo {
    var used: UInt64 = 0
    var total: UInt64 = 0
}

/// 直接问 Mach 层要 CPU tick 和内存统计，不需要 shell 起 `top`。
enum SystemSampler {

    /// 所有核心累计的 CPU tick（用户态 / 内核态 / 低优先级 / 空闲）。
    static func cpuTicks() -> CPUTicks? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &cpuCount,
            &info,
            &infoCount
        )
        guard result == KERN_SUCCESS, let info else { return nil }
        defer {
            vm_deallocate(
                mach_task_self_,
                vm_address_t(bitPattern: info),
                vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            )
        }

        var ticks = CPUTicks()
        let stride = Int(CPU_STATE_MAX)
        for core in 0..<Int(cpuCount) {
            let base = core * stride
            ticks.user &+= UInt64(info[base + Int(CPU_STATE_USER)])
            ticks.system &+= UInt64(info[base + Int(CPU_STATE_SYSTEM)])
            ticks.idle &+= UInt64(info[base + Int(CPU_STATE_IDLE)])
            ticks.nice &+= UInt64(info[base + Int(CPU_STATE_NICE)])
        }
        return ticks
    }

    static func memory() -> MemoryInfo {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size
        )

        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }

        let total = ProcessInfo.processInfo.physicalMemory
        guard result == KERN_SUCCESS else {
            return MemoryInfo(used: 0, total: total)
        }

        let page = UInt64(vm_page_size)
        let active = UInt64(stats.active_count) * page
        let wired = UInt64(stats.wire_count) * page
        let compressed = UInt64(stats.compressor_page_count) * page
        let used = min(active + wired + compressed, total)
        return MemoryInfo(used: used, total: total)
    }
}