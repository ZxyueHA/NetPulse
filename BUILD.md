# NetPulse 源码编译与使用说明

本文给「下载源码、自己编译」的人看。跟着做大约 3 分钟，编译 1 分钟左右。

> **只是想用、不想编译？** 直接到 [Releases](https://github.com/ZxyueHA/NetPulse/releases/latest) 下载 `NetPulse-1.0.0.zip` 解压运行即可，不需要看本文。
>
> 已在**只装了 Command Line Tools（没有完整 Xcode、没有 Apple 开发者账号）**的 Apple Silicon Mac 上从零验证通过：clone / 解压 → `./build.sh` → 双击运行。
> 自己编译出来的 app **没有 quarantine 标记，双击不会触发 Gatekeeper 拦截**，也不需要签名或公证。

---

## 1. 环境要求

| 项目 | 要求 |
| --- | --- |
| 系统 | macOS 13 Ventura 或更高（`Package.swift` 里写死了 `.macOS(.v13)`） |
| 芯片 | Apple Silicon 或 Intel 都行（Intel 需要显式构建通用版，见 4.3） |
| 工具链 | Swift 5.9+。装 **Command Line Tools** 就够，不需要完整 Xcode |
| 磁盘 | 源码约 1 MB，编译中间产物约 100 MB（`.build/`，可随时删） |
| 网络 | 编译时不需要联网（无第三方依赖）；运行时也不联网 |

装 Command Line Tools：

```bash
xcode-select --install
# 已经装过会提示 "already installed"；确认路径：
xcode-select -p     # 应输出 /Library/Developer/CommandLineTools 或 Xcode 路径
swift --version     # 能打印 Apple Swift version 即可
```

> 如果之前装过完整 Xcode、但命令行工具指向了残留路径，`swift build` 可能报 `xcbuild ... does not exist`。
> 解决：`sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`（有 Xcode 时），
> 或 `sudo xcode-select --reset`（只有 Command Line Tools 时）。

---

## 2. 获取源码并编译（三步）

```bash
# 1) 拿源码，任选一种：
git clone https://github.com/ZxyueHA/NetPulse.git && cd NetPulse
# 或者：下载 Release 里的 NetPulse-1.0.0-source.zip，解压后 cd NetPulse

# 2) 编译 + 组装 .app（release，约 40–60 秒）
./build.sh

# 3) 运行
open dist/NetPulse.app
```

跑起来后看屏幕右上角菜单栏：应该出现两行文字，例如

```
↓ 21K ↑ 4K
C 15% M 50%
```

点它弹出面板；点面板外面关闭。

`build.sh` 实际做了四件事：

1. `swift build -c release` 编译可执行文件；
2. 把可执行文件 + `Resources/Info.plist`（`LSUIElement=YES`，所以不显示 Dock 图标）+ 图标组装成 `dist/NetPulse.app`；
3. 用 ad-hoc 签名（`codesign --sign -`），让系统能识别这个 app（登录项需要）；
4. 打印产物路径。

---

## 3. 安装到「应用程序」

想让它在启动台出现、并且能开「登录时启动」，把 app 放进 `/Applications`：

```bash
cp -R dist/NetPulse.app /Applications/
open /Applications/NetPulse.app
```

第一次运行后，点菜单栏 → 齿轮 →「登录时启动」开启即可（前提是 app 在 `/Applications`，
放在别处系统会拒绝注册，开关会自动弹回；`--check-login` 可以查注册状态）。

---

## 4. 常用命令

### 4.1 debug 构建（改代码时用）

```bash
./build.sh debug
open dist/NetPulse.app
```

### 4.2 清理后重新编译

```bash
rm -rf .build dist
./build.sh
```

### 4.3 构建通用二进制（Intel + Apple Silicon）

默认产物只含本机架构。要在 Intel Mac 上也跑：

```bash
UNIVERSAL=1 ./build.sh
lipo -info dist/NetPulse.app/Contents/MacOS/NetPulse
# 期望：Architectures in the fat file: ... are: x86_64 arm64
```

交叉编译 x86_64 切片用的是同一个 SDK，不需要 Xcode，但**在 Intel 实机上没有实测过**；
如果你有 Intel Mac，跑一下 `arch -x86_64 dist/NetPulse.app/Contents/MacOS/NetPulse --dump` 就能确认。

### 4.4 调试参数

| 参数 | 作用 |
| --- | --- |
| `--dump` | 每秒把采样值打印到终端，12 秒后退出，用于核对数字 |
| `--preview` | 面板放进普通窗口（带红绿灯）打开，方便截图 / 调版式 |
| `--dark` | 强制深色外观（配合 `--preview` 检查深色配色） |
| `--check-login` | 打印「登录时启动」注册状态，注册成功后立刻撤销 |

```bash
dist/NetPulse.app/Contents/MacOS/NetPulse --dump
dist/NetPulse.app/Contents/MacOS/NetPulse --preview --dark
```

### 4.5 核对网速是否准确

`--dump` 打印的是采样值（字节/秒），可以跟系统计数对比：

```bash
# 终端 A
dist/NetPulse.app/Contents/MacOS/NetPulse --dump

# 终端 B：同时下载一个文件，看 en0 的字节增量
curl -o /dev/null https://speed.cloudflare.com/__down?bytes=20000000
```

两次 `netstat -ib | grep en0` 的收发字节差 ÷ 间隔，应该和 `--dump` 打印的速率在 1% 内吻合
（整机合计，包含所有进程；`lo0` 等虚拟网卡不计入）。

---

## 5. 常见问题

**双击提示「无法打开，因为 Apple 无法验证」/「已损坏」**
- 自己编译的产物不会这样；只有**下载别人编译好的 app** 才可能遇到。处理：右键 →「打开」，或
  `xattr -dr com.apple.quarantine /Applications/NetPulse.app`。

**编译报错 `xcodebuild requires Xcode` / `xcbuild ... does not exist`**
- 命令行工具指向错了，见第 1 节最后两条命令。

**`swift build` 失败，提示找不到 SDK / 模块**
- 确认 `xcode-select -p` 路径存在、`xcrun --show-sdk-path` 能打印路径；
- 再不行就 `sudo xcode-select --reset` 后重试；`rm -rf .build` 清理缓存也是个办法。

**菜单栏没有出现文字**
- app 可能没启动成功：看 `open` 之后 `pgrep -fl NetPulse` 有没有进程；
- 菜单栏图标太多被挤掉时，系统会隐藏超出屏幕的项，先收一收输入法 / 其他图标；
- 确认没有另一个 NetPulse 在跑（重复启动会出现两个状态项，只能停一个）。

**「登录时启动」开关自己弹回去**
- app 不在 `/Applications`，或不是 ad-hoc/正式签名。先 `cp -R` 到 `/Applications`、`open` 一次再开开关。

**想改版本号**
- 改 `Resources/Info.plist` 里的 `CFBundleShortVersionString` / `CFBundleVersion`，然后重新 `./build.sh`。

**图标不好看，想重画**
- `tools/make_icon.py` 用 Pillow 画 1024 图标并生成 `Resources/AppIcon.icns`：

```bash
python3 -m pip install pillow      # 只装这一次
python3 tools/make_icon.py         # 生成 Resources/AppIcon.icns 和 AppIcon-1024.png
```

**卸载**
- 退出 app（齿轮 → 退出 NetPulse），删掉 `/Applications/NetPulse.app`；
- 它只写了一个 `~/Library/Preferences/com.dsh.netpulse.plist`（保存刷新频率和菜单栏开关），可一并删掉。

---

## 6. 源码结构与改动指引

```
NetPulse/
├── Package.swift                 # Swift Package（macOS 13+）
├── build.sh                      # 编译 + 组装 .app + ad-hoc 签名（UNIVERSAL=1 出通用版）
├── Sources/NetPulse/
│   ├── NetPulseApp.swift         # @main、AppDelegate、调试入口（--dump/--preview/--dark/--check-login）
│   ├── MenuBarItem.swift         # 菜单栏：自绘两行 NSStatusItem + NSPopover
│   ├── StatsMonitor.swift        # 采样中枢：Timer、速率差、设置持久化
│   ├── NetworkSampler.swift      # 网卡收发字节（sysctl NET_RT_IFLIST2）
│   ├── SystemSampler.swift       # CPU tick / 内存页（Mach host calls）
│   ├── LaunchAtLogin.swift       # 登录时启动（SMAppService）
│   ├── PanelView.swift           # 弹出面板 UI
│   └── Format.swift              # 数字格式化（KB/s、百分比、体积）
├── Resources/
│   ├── Info.plist                # LSUIElement、bundle id、版本
│   ├── AppIcon.icns              # 打包用图标
│   └── AppIcon-1024.png          # 图标源图
├── tools/make_icon.py            # 重新生成图标
├── docs/                         # README 截图
└── BUILD.md                      # 本文档
```

几个常改的地方：

- **菜单栏放哪些指标 / 宽度**：`MenuBarItem.swift` 里 `MenuBarStatusView` 的布局常量
  （`width`、`firstColumnRight`、`secondColumnRight`、`columnWidth`）和 `draw` 里画哪些行。
- **面板内容 / 控件**：`PanelView.swift`（卡片、CPU / 内存行、底栏）。
- **采样间隔上下限**：`StatsMonitor.swift`；菜单里的 0.5 / 1 / 2 秒选项在 `PanelView.settingsMenu`。
- **单位换算**：`Format.swift`，比如想改回 MB/s 只改这一处。
- 加一个新指标（例如磁盘读写）大致是：在 `SystemSampler` 加采样函数 → `StatsMonitor` 里加 `@Published`
  属性和定时读取 → `PanelView` 加一行 → 想上菜单栏就在 `MenuBarItem` 里加一列（注意宽度是写死的，要重算常量）。

---

## 7. 许可

本项目采用 [MIT](LICENSE) 协议，可自由使用、修改、分发（保留版权声明）。版权声明写的是
「NetPulse contributors」，如果这是你个人的项目，把 `LICENSE` 第一行改成自己的名字 / 昵称即可。
如果更希望带专利授权，可以换成 Apache-2.0，同样只需替换 `LICENSE` 文件并更新 README 的许可一节。

---

## 反馈

编译或使用中遇到问题，欢迎开 [Issue](https://github.com/ZxyueHA/NetPulse/issues)（附上 macOS 版本、芯片型号和报错原文）。
