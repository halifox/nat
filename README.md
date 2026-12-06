# NAT Toolbox

面向网络排障和实时通信开发的 Flutter 工具箱。检查 UDP 可达性和公网映射，分析 NAT 行为，验证两台设备之间的直连或 TURN 中继，并生成可发给支持团队的诊断摘要。

[功能](#功能概览) · [预览](#界面预览) · [安装](#安装) · [使用](#使用说明) · [构建](#从源码运行与构建) · [数据与隐私](#数据与隐私)

## 功能概览

| 入口 | 可以完成的任务 |
| --- | --- |
| **诊断** | 一键检查 IPv4、IPv6 或双栈的 UDP 可达性、公网映射、NAT 映射与过滤行为。运行中可查看当前步骤并停止，结束后可展开证据、查看报告或转到专项工具。 |
| **工具** | 通过 UDP、TCP、TLS 或 DTLS 查询 STUN Binding，验证节点的备用响应能力，对多个节点采样并比较 RTT、超时、重传与映射变化，按 UDP 负载大小测试成功率。 |
| **工具 · NAT 与本机网络** | 查看网络接口、双栈与 DNS64／NAT64，观察同一套接字访问不同目标时的映射、源端口分配、映射存活时间和 NAT 回环，测试 PCP、NAT-PMP、UPnP IGD 临时映射与撤销。 |
| **工具 · TURN 与报文** | 分别测试 UDP、TCP、TLS、DTLS 控制传输与 UDP、TCP 中继，检查分配、续租、双向数据交换和释放。支持构造 STUN 请求、解析报文、本地协议自测及导出 STUN PCAP。 |
| **联测** | 通过信令服务创建或加入 ICE／UDP 会话，使用短码、邀请链接或二维码配对。可单独运行手工 UDP 直连、双端 TCP／UDP 入站和受控回包，查看候选路径及实际验证结果。 |
| **报告** | 浏览历史记录，比较两次测试的变化和条件差异，从 JSON 导入报告，导出 JSON、CSV 或复制去地址工单摘要。 |
| **设置** | 管理 STUN、NAT 行为、TURN 和信令服务器，收藏、打标签及导入节点。保存诊断预设，查看网络与相机权限说明，切换浅色、深色或跟随系统。 |

## 界面预览

采用 Material 3 Expressive。手机使用单列流程，桌面宽窗口由侧栏和工作区组成。iPhone Duo 外屏将导航放进系统侧栏所在的安全区域，半折时把主操作和辅助内容放在折痕两侧。

| iPhone 17 · 诊断首页 | iPhone Duo · 合屏外屏 |
| :---: | :---: |
| <img src="screenshot/iphone-17.png" width="230" alt="iPhone 17 上的 NAT Toolbox 诊断首页和底部导航"> | <img src="screenshot/iphone-duo-cover.png" width="330" alt="iPhone Duo 合屏外屏上的诊断首页和右侧导航"> |

### iPhone Duo · 半折内屏

![iPhone Duo 半折时，检测操作在左侧，最近报告和专项排查在右侧](screenshot/iphone-duo-half-open.png)

### macOS · 工具目录

![macOS 上的 NAT Toolbox 工具目录和桌面侧边导航](screenshot/macos.png)

iPhone 截图来自 iOS 27.2 模拟器，macOS 截图来自桌面发布版。

## 安装

按平台从 [GitHub Releases](https://github.com/halifox/nat/releases) 选择对应的构建产物。此页截图和功能描述基于当前源码，发行版内容以对应标签为准。

| 平台 | 发行文件 | 使用方式 |
| --- | --- | --- |
| Android | `android-release.apk` | 下载后按系统提示安装 APK。 |
| macOS | `macos.tar.gz` | 解压并打开其中的 `.app`。 |
| Windows x64 | `windows-x64.zip` | 解压整个目录，从解压目录运行程序。 |
| Linux x64 | `linux-x64.tar.gz` | 解压后从完整目录运行程序，系统需提供 GTK 3 运行库。 |
| iOS | `ios.tar.gz` | 压缩包内是未签名的 `Runner.app`。真机可从源码配置 Apple 开发团队后运行，模拟器可用 Flutter 直接启动。 |

## 使用说明

1. 打开 **诊断**，选择「开始检测」。基础 STUN 节点用于检查 UDP 和公网映射，行为节点用于检查 NAT 映射和过滤。展开「节点、地址族与预设」可更换节点或锁定 IPv4、IPv6。
2. 基础查询超时时，可以换节点或到 **工具 → 节点与稳定性** 对照。需要定位大包丢失、映射变化或中继问题时，再运行对应的专项测试。
3. 需要验证两端连接时，在两台设备上打开 **联测**，分别创建和加入会话，查看通过实际数据交换验证的直连或中继路径。
4. 提交工单时，在 **报告** 中复制去地址摘要。需要对比不同网络或时段时，选中两份报告并查看时间方向、变化项与测试条件。

### 如何解读结果

- **UDP 可达性**基于当前地址族、目标和测试窗口内的实际响应。超时只说明这一轮探测未收到回应。
- **公网映射**是节点观察到的地址与端口。**映射行为**描述换目标后公网端点是否变化，**过滤行为**描述哪些来源的回包可以通过。行为检测依赖支持 RFC 5780 备用地址和端口的节点。节点能力不足、用户取消或证据不足时，对应结论可能缺失。
- **映射存活时间**是特定网络、节点和空闲条件下的估计。UDP 大包测试测量指定负载大小的收发结果，可用于比较不同路径。
- **TURN 与 ICE**分别显示协商、候选和数据交换结果。确认中继或直连时，以对应路径的实际测试数据为准。

### 网络和平台依赖

- 常规 STUN 查询可使用自定义节点。即时回包、延时 UDP 回包、联测邀请码和临时 TURN 凭据可由自托管服务提供。[服务部署说明](deploy/README.md)
- TURN 的 TCP 中继使用 RFC 6062，控制连接需使用 TCP 或 TLS。端口映射、回环和 NAT64 的实际结果依赖测试网络及网关支持。
- DTLS 依赖目标平台的 OpenSSL 3 和可信证书。Android 默认构建和未配置 OpenSSL 的 iOS 构建会报告 DTLS 不可用。[DTLS 与协议工具说明](lib/protocol/README.md)
- 局域网测试和网关发现需要相应的网络权限，扫码需要相机权限。客户端面向 Android、iOS、macOS、Windows 和 Linux，原始 UDP 诊断依赖平台套接字。

## 从源码运行与构建

### 环境要求

- 当前锁文件要求 Flutter 3.47 或更高版本及 Dart 3.13 或更高的 3.x 版本。[依赖声明](pubspec.yaml) · [锁文件](pubspec.lock)
- Android 需要 Android SDK 和 JDK 17。iOS、macOS 需要 macOS 和 Xcode；iPhone Duo 的原生折痕与侧栏信息需要使用 iOS 27.1 SDK 或以上版本构建。[duo_kit 配置说明](https://pub.dev/packages/duo_kit#iphone-duo-setup)
- Windows 需要 Visual Studio 的 C++ 桌面工具链。Linux 需要 CMake、Ninja、GTK 3 开发包等对应的 Flutter 桌面依赖。[Flutter 平台配置](https://docs.flutter.dev/platform-integration)

### 获取并运行

```bash
git clone https://github.com/halifox/nat.git
cd nat
flutter pub get --enforce-lockfile
flutter devices
flutter run -d DEVICE_ID
```

将 `DEVICE_ID` 替换为 `flutter devices` 输出的设备 ID。桌面可使用 `macos`、`windows` 或 `linux`。

### 构建安装包

| 目标 | 命令 | 本地产物 |
| --- | --- | --- |
| Android | `flutter build apk --release` | `build/app/outputs/flutter-apk/app-release.apk` |
| macOS | `flutter build macos --release` | `build/macos/Build/Products/Release/` 下的 `.app` |
| Windows | `flutter build windows --release` | `build/windows/x64/runner/Release/` |
| Linux | `flutter build linux --release` | `build/linux/x64/release/bundle/` |
| iOS 未签名应用 | `flutter build ios --release --no-codesign` | `build/ios/iphoneos/Runner.app` |
| iOS 签名 IPA | `flutter build ipa --release` | `build/ios/ipa/`，需先配置签名 |

[发布工作流](.github/workflows/flutter_build.yml) 会在推送标签后构建并打包对应产物。Android 当前使用调试密钥签名 release 构建，正式分发时需配置自己的签名密钥。

### 技术栈与检查

- Flutter Material 3 Expressive、`go_router` 和 `duo_kit` 负责界面、导航和折叠屏布局。
- STUN／TURN 探测使用 Dart 套接字及项目内的协议实现。ICE 联测使用 `flutter_webrtc`，DTLS 使用 OpenSSL 绑定，可选信令与回包服务使用 Go。
- 本地运行 `flutter analyze` 和 `flutter test`。服务端可在 `server/` 中运行 `go test ./...`。[开发检查工作流](.github/workflows/checks.yml) · [验收记录](docs/acceptance.md) · [界面与路由设计](docs/material-expressive.md)

## 数据与隐私

- 诊断历史、服务器目录、检测预设和外观设置保存在本机。探测会与所选节点、信令服务或联测对端通信，对方可观察参与探测的连接地址。
- 去地址摘要保留测试时间和可识别的诊断结论，省略 IP、端口、节点地址及用户备注。完整 JSON、CSV、日志和 PCAP 可能包含地址、端口、备注或报文内容，公开分享前请先脱敏。
- 自托管信令服务将会话和探测票据保存在内存中。邀请信息只应发给参加本次联测的人。[服务端数据说明](deploy/README.md)

## 许可证与贡献

本项目采用 [GPL-3.0](LICENSE)。第三方依赖遵循各自的许可证。

欢迎通过 [Issues](https://github.com/halifox/nat/issues) 或 Pull Request 提交反馈。报告问题时请附上应用版本、平台、测试入口、复现步骤和脱敏后的结果。
