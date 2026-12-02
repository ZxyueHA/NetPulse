import Combine
import Foundation
import ServiceManagement

/// 「登录时启动」开关。系统状态是唯一真相，注册失败时把开关拨回去。
@MainActor
final class LaunchAtLoginController: ObservableObject {

    @Published var isOn: Bool {
        didSet {
            guard !isApplying, isOn != oldValue else { return }
            apply()
        }
    }

    private var isApplying = false

    init() {
        isOn = SMAppService.mainApp.status == .enabled
    }

    private func apply() {
        isApplying = true
        defer { isApplying = false }

        do {
            if isOn {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // 应用不在 /Applications、或签名不被系统接受时会失败。
            // 以系统实际状态为准，不弹窗打扰用户。
            let actual = SMAppService.mainApp.status == .enabled
            if actual != isOn {
                isOn = actual
            }
        }
    }
}