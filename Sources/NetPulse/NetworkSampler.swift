import Darwin
import Foundation

/// 网卡累计收发字节数。
struct NetTotals {
    var received: UInt64 = 0
    var sent: UInt64 = 0
}

/// 读系统路由表拿到每块网卡的 64 位收发计数器。
///
/// 用 `NET_RT_IFLIST2` 而不是 `getifaddrs`：后者在 Darwin 上挂的是 32 位
/// `if_data`，计数器过 4 GB 会回绕；`if_msghdr2` 里是 `if_data64`，不会回绕。
enum NetworkSampler {

    /// 这些是虚拟/隧道网卡。统计物理链路流量时要把它们排除掉，
    /// 否则开着 VPN 或虚拟机时，同一份流量会在 utun / vmenet 上再算一遍。
    private static let virtualPrefixes = [
        "utun", "awdl", "llw", "gif", "stf", "bridge",
        "anpi", "vmenet", "ap1", "p2p", "tap", "tun",
    ]

    static func totals() -> NetTotals {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        guard sysctl(&mib, u_int(mib.count), nil, &length, nil, 0) == 0, length > 0 else {
            return NetTotals()
        }

        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, u_int(mib.count), &buffer, &length, nil, 0) == 0 else {
            return NetTotals()
        }

        var received: UInt64 = 0
        var sent: UInt64 = 0

        buffer.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var offset = 0
            let headerSize = MemoryLayout<if_msghdr>.size
            let header2Size = MemoryLayout<if_msghdr2>.stride

            while offset + headerSize <= length {
                let header = base.advanced(by: offset).assumingMemoryBound(to: if_msghdr.self)
                let messageLength = Int(header.pointee.ifm_msglen)
                guard messageLength > 0 else { break }

                if Int32(header.pointee.ifm_type) == RTM_IFINFO2,
                   offset + header2Size <= length {
                    let info = base.advanced(by: offset).assumingMemoryBound(to: if_msghdr2.self)
                    let flags = Int32(info.pointee.ifm_flags)
                    if flags & IFF_UP != 0,
                       flags & IFF_LOOPBACK == 0,
                       isPhysical(interfaceIndex: info.pointee.ifm_index) {
                        received &+= info.pointee.ifm_data.ifi_ibytes
                        sent &+= info.pointee.ifm_data.ifi_obytes
                    }
                }
                offset += messageLength
            }
        }

        return NetTotals(received: received, sent: sent)
    }

    private static func isPhysical(interfaceIndex: UInt16) -> Bool {
        var nameBuffer = [CChar](repeating: 0, count: 16) // IFNAMSIZ
        guard if_indextoname(UInt32(interfaceIndex), &nameBuffer) != nil else { return false }
        let name = String(cString: nameBuffer)
        return !virtualPrefixes.contains { name.hasPrefix($0) }
    }
}