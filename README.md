# NetPulse · macOS 菜单栏网速监控

[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-blue)](https://www.apple.com/macos/)
[![Swift 5.9](https://img.shields.io/badge/Swift-5.9-orange)](https://swift.org)
[![License MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

常驻菜单栏的原生小工具：菜单栏两行显示 ↓/↑ 网速和 CPU / 内存百分比，点开看更细的占用数值和本次累计流量。
纯 SwiftUI 实现，不联网、不上报数据、不需要任何系统权限。

![菜单栏](docs/menubar.png)

| 浅色 | 深色 |
| --- | --- |
| ![浅色面板](docs/panel-light.png) | ![深色面板](docs/panel-dark.png) |

## 功能

- **菜单栏两行固定宽度**：第一行 `↓ 23K ↑ 5K`，第二行 `C 18% M 52%`，左右不抖动、数字位数变化也不挪位置；80pt 定宽，上传 / CPU 内存两行都可在齿轮菜单里分别隐藏
- **速率单位统一 KB/s**：面板里一律 `20.0 KB/s` 这种写法，低于 1000 KB/s 保留一位小数，超过后取整
- **CPU / 内存**：CPU 占用百分比、内存百分比 + 已用/总内存，带进度条
- **本次累计流量**：本次运行期间 ↓ 接收 / ↑ 发送总量
- **刷新频率**：0.5 秒 / 1 秒 / 2 秒可调
- **登录时启动**：把 app 放进 `/Applications` 后可在齿轮菜单里开启
- **暂停监控**：底栏暂停按钮，暂停时不再采样
- 深浅色自适应、隐藏 Dock 图标（纯菜单栏应用）

## 快速开始

要求：macOS 13 或更高；命令行工具 `xcode-select --install`（有 Xcode 也行）。

```bash
./build.sh                  # 编译 + 组装 dist/NetPulse.app（ad-hoc 签名）
open dist/NetPulse.app      # 直接运行，菜单栏右侧会出现两行文字
```

> 从源码编译的完整说明（环境要求、调试参数、常见问题、改代码指引）见 **[BUILD.md](BUILD.md)**。

想让它出现在启动台、并支持「登录时启动」，装进「应用程序」：

```bash
cp -R dist/NetPulse.app /Applications/
open /Applications/NetPulse.app
```

> 首次打开若被 Gatekeeper 拦下：在「访达」里右键 →「打开」，或执行
> `xattr -dr com.apple.quarantine /Applications/NetPulse.app`。
> 本项目没有开发者证书，ad-hoc 签名只适合自己用；要分发给别人需要自行签名 + 公证。

## 分发给其他 Mac 用户

GitHub Releases 里附了 `NetPulse-1.0.0.zip`（可直接发给别人）和 `NetPulse-1.0.0-source.zip`（源码包）。

这版是 **ad-hoc 签名**（没有开发者证书、没有公证），别人拿到后能跑，但首次会被 Gatekeeper 拦一下：

- 解压后**右键 →「打开」**，或在终端执行一次
  `xattr -dr com.apple.quarantine /Applications/NetPulse.app`，之后正常双击。
- 如果对方是**下载源码自己编译**（见下），产物没有 quarantine 标记，双击直接就能开，不需要上面的右键 / xattr 步骤。
- 系统要求 **macOS 13+**；默认构建是 Apple Silicon，`UNIVERSAL=1 ./build.sh` 会产出 arm64 + x86_64 通用二进制（Intel 也能跑，但 Intel 上没实测过）。
- 不需要任何权限、不联网、不上报数据，只读系统网卡计数和 CPU/内存统计；只有「登录时启动」会用到 `SMAppService`。

想让别人**双击就能打开、没有任何提示**，需要 Apple Developer Program（$99/年）的 Developer ID 证书，然后：

```bash
codesign --force --options runtime --timestamp \
  --sign "Developer ID Application: 你的名字 (TEAMID)" dist/NetPulse.app
ditto -c -k --keepParent dist/NetPulse.app dist/NetPulse.zip
xcrun notarytool submit dist/NetPulse.zip --apple-id <你的邮箱> --team-id <TEAMID> --password <专用密码> --wait
xcrun stapler staple dist/NetPulse.app
```

## 使用

- **点菜单栏文字**：打开面板；点面板外面关闭（面板宽度和菜单栏那块同样固定，不会跳）。
- **齿轮菜单**：
  - 刷新频率：0.5 / 1 / 2 秒
  - 菜单栏显示上传速度：关掉后第一行只显示 ↓
  - 菜单栏显示 CPU / 内存：关掉后第二行隐藏，菜单栏只剩网速
  - 登录时启动：开启后开机自动运行（app 必须在 `/Applications`，否则注册会失败，开关会自动弹回）
  - 退出 NetPulse
- **底栏暂停按钮**：暂停 / 继续采样。

## 调试参数

| 参数 | 作用 |
| --- | --- |
| `--preview` | 面板放进普通窗口（带红绿灯），方便截图检查版式 |
| `--dump` | 每秒把采样结果打印到 stdout，12 秒后退出，用于核对数值 |
| `--dark` | 强制深色外观 |
| `--check-login` | 打印「登录时启动」的注册状态，注册成功后立即撤销 |

例如核对网速是否准确：

```bash
dist/NetPulse.app/Contents/MacOS/NetPulse --dump
# 同时下载一个大文件，对比打印值和 netstat -ib 的字节增量
```

## 实现原理

| 指标 | 数据来源 |
| --- | --- |
| 网速 | `sysctl([CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0])` 读各网卡 64 位收发字节数，按真实物理网卡（排除 `lo0`、`utun`、`awdl`、`bridge` 等虚拟网卡）做差分；用 64 位计数避免 `getifaddrs` 的 32 位回绕 |
| CPU | `host_processor_info(PROCESSOR_CPU_LOAD_INFO)` 汇总所有核心的 user + system + nice / total tick |
| 内存 | `host_statistics64(HOST_VM_INFO64)` 的 active + wired + compressed 页数 × 页大小 |
| 登录启动 | `SMAppService.mainApp`（macOS 13+）注册为登录项 |

采样中枢是 `@MainActor` 单例 `StatsMonitor`，用 `Timer`（`.common` RunLoop 模式，菜单打开时也照常刷新）在后台每秒采样一次；界面通过 `@Published` 订阅。面板没打开时采样也不会停，菜单栏数字始终是新的。

> 网速口径是**整机所有进程合计**的流量，不是单个 App；已用内存口径 = active + wired + compressed，和「活动监视器」里的「App 内存」不是同一个算法。

## 目录结构

```
NetPulse/
├── Package.swift                 # Swift Package（macOS 13+，可执行产物）
├── build.sh                      # 编译 + 组装 .app + ad-hoc 签名
├── BUILD.md                      # 从源码编译 / 调试 / 常见问题详解
├── Sources/NetPulse/
│   ├── NetPulseApp.swift         # @main、应用代理、调试入口
│   ├── StatsMonitor.swift        # 采样中枢：定时器、速率计算、设置持久化
│   ├── NetworkSampler.swift      # 网卡流量（sysctl / NET_RT_IFLIST2）
│   ├── SystemSampler.swift       # CPU / 内存（Mach host calls）
│   ├── LaunchAtLogin.swift       # 登录时启动（SMAppService）
│   ├── MenuBarItem.swift         # 菜单栏自绘两行视图（NSStatusItem + NSPopover）
│   ├── PanelView.swift           # 弹出面板 UI：速率卡片、CPU/内存行、底栏
│   └── Format.swift              # 数字格式化（速率、体积、百分比、内存）
├── Resources/
│   ├── Info.plist                # LSUIElement=YES（纯菜单栏应用）、图标、版本
│   └── AppIcon.icns              # 由 tools/make_icon.py 生成
├── tools/make_icon.py            # 用 Pillow 画图标 → icns
├── LICENSE                       # MIT
└── docs/                         # README 截图 + Release Notes
```

## 已知限制

- 未做开发者签名与公证，首次打开需要右键「打开」（或 `xattr -dr com.apple.quarantine`），详见「分发给其他 Mac 用户」。
- 「登录时启动」依赖 `SMAppService`，app 必须放在 `/Applications`（或者被系统认可的安装位置）。
- 网速是整机合计，不区分进程；也不统计 `lo0` 本机回环流量。
- 菜单栏为了紧凑没有放图标（图标在面板左上角），固定 80pt 内容宽度；5 位数以上（如 `102400K`）会自动缩字号，保证不撑宽。

## 开发

```bash
./build.sh                    # 默认 release，产物在 dist/NetPulse.app
./build.sh debug              # debug 构建
UNIVERSAL=1 ./build.sh        # 通用版（Intel + Apple Silicon）
python3 tools/make_icon.py     # 重新生成图标（需要 pip install pillow）
```

## 许可

[MIT](LICENSE) © 2026 NetPulse contributors。可自由使用、修改、再分发（保留版权声明）。
