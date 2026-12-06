<div align="center">

  <img src="screenshot/nat-toolbox-mark.png" alt="NAT Toolbox 标志" width="128" />

# NAT Toolbox

面向网络排障和实时通信开发的 Flutter 工具箱。检查 UDP 可达性和公网映射，分析 NAT 行为，验证直连或 TURN 中继，并生成可发给支持团队的诊断摘要。

[![Built with Flutter](https://img.shields.io/badge/built%20with-Flutter-02569B)](#从源码运行与构建)
[![Android APK](https://img.shields.io/badge/Android-APK-3DDC84)](#安装)
[![iOS unsigned app](https://img.shields.io/badge/iOS-unsigned%20app-555555)](#安装)
[![Desktop platforms](https://img.shields.io/badge/Desktop-macOS%20%7C%20Windows%20%7C%20Linux-5572AD)](#安装)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-lightgrey)](LICENSE)

[功能](#功能概览) · [预览](#界面预览) · [安装](#安装) · [使用](#使用说明与限制) · [构建](#从源码运行与构建) · [数据与隐私](#数据与隐私)

</div>

---

> [!NOTE]
> UDP 可达性和 NAT 行为与当前网络、地址族及节点能力有关。跨网联测以对应路径的实际数据往返为准。

## 功能概览

- **诊断** · 一键检查 IPv4、IPv6 或双栈的 UDP 可达性、公网映射、NAT 映射与过滤行为。运行中可查看当前步骤并停止，结束后可展开证据、查看报告或转到专项工具。
- **工具** · 通过 UDP、TCP、TLS 或 DTLS 查询 STUN Binding，验证节点的备用响应能力，对多个节点采样并比较 RTT、超时、重传与映射变化，按 UDP 负载大小测试成功率。
- **工具 · NAT 与本机网络** · 查看网络接口、双栈与 DNS64／NAT64，观察同一套接字访问不同目标时的映射、源端口分配、映射存活时间和 NAT 回环，测试 PCP、NAT-PMP、UPnP IGD 临时映射与撤销。
- **工具 · TURN 与报文** · 分别测试 UDP、TCP、TLS、DTLS 控制传输与 UDP、TCP 中继，检查分配、续租、双向数据交换和释放。支持构造 STUN 请求、解析报文、本地协议自测及导出 STUN PCAP。
- **联测** · 通过信令服务创建或加入 ICE／UDP 会话，使用短码、邀请链接或二维码配对。可单独运行手工 UDP 直连、双端 TCP／UDP 入站和受控回包，查看候选路径及实际验证结果。
- **报告** · 浏览历史记录，比较两次测试的变化和条件差异，从 JSON 导入报告，导出 JSON、CSV 或复制去地址工单摘要。
- **设置** · 管理 STUN、NAT 行为、TURN 和信令服务器，收藏、打标签及导入节点。保存诊断预设，查看网络与相机权限说明，切换浅色、深色或跟随系统。

## 界面预览

iPhone 17 和 iPhone Duo 截自 iOS 27.2 模拟器，macOS 截自本机运行的应用。诊断、联测等待和报告画面使用本机测试与示例数据。点击任一截图可查看原图。

### iPhone 17

手机竖屏使用底部导航和单列流程，检测与分享操作靠近屏幕底部。

<p align="center">
  <a href="screenshot/iphone-17/diagnosis-home.webp"><img src="screenshot/iphone-17/diagnosis-home.webp" width="32%" alt="诊断首页" /></a>
  <a href="screenshot/iphone-17/diagnosis-running.webp"><img src="screenshot/iphone-17/diagnosis-running.webp" width="32%" alt="检测运行中" /></a>
  <a href="screenshot/iphone-17/diagnosis-result.webp"><img src="screenshot/iphone-17/diagnosis-result.webp" width="32%" alt="检测结果 · 部分完成" /></a>
</p>
<p align="center"><sub>诊断首页 · 检测运行中 · 检测结果 · 部分完成</sub></p>

<details>
<summary>展开查看更多截图</summary>

#### 诊断流程

<p align="center">
  <a href="screenshot/iphone-17/diagnosis-options.webp"><img src="screenshot/iphone-17/diagnosis-options.webp" width="32%" alt="节点和诊断配置" /></a>
</p>
<p align="center"><sub>节点和诊断配置</sub></p>

#### 工具与协议

<p align="center">
  <a href="screenshot/iphone-17/tools.webp"><img src="screenshot/iphone-17/tools.webp" width="32%" alt="工具目录" /></a>
  <a href="screenshot/iphone-17/stun-binding.webp"><img src="screenshot/iphone-17/stun-binding.webp" width="32%" alt="STUN Binding 查询" /></a>
  <a href="screenshot/iphone-17/stun-capabilities.webp"><img src="screenshot/iphone-17/stun-capabilities.webp" width="32%" alt="STUN 节点能力" /></a>
</p>
<p align="center"><sub>工具目录 · STUN Binding 查询 · STUN 节点能力</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/sampling.webp"><img src="screenshot/iphone-17/sampling.webp" width="32%" alt="节点与稳定性" /></a>
  <a href="screenshot/iphone-17/udp-size.webp"><img src="screenshot/iphone-17/udp-size.webp" width="32%" alt="UDP 大包测试" /></a>
  <a href="screenshot/iphone-17/nat.webp"><img src="screenshot/iphone-17/nat.webp" width="32%" alt="NAT 诊断" /></a>
</p>
<p align="center"><sub>节点与稳定性 · UDP 大包测试 · NAT 诊断</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/nat-topology.webp"><img src="screenshot/iphone-17/nat-topology.webp" width="32%" alt="NAT 拓扑线索" /></a>
  <a href="screenshot/iphone-17/nat-port-allocation.webp"><img src="screenshot/iphone-17/nat-port-allocation.webp" width="32%" alt="端口分配与映射" /></a>
  <a href="screenshot/iphone-17/nat-lifetime.webp"><img src="screenshot/iphone-17/nat-lifetime.webp" width="32%" alt="UDP 映射寿命" /></a>
</p>
<p align="center"><sub>NAT 拓扑线索 · 端口分配与映射 · UDP 映射寿命</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/nat-hairpin.webp"><img src="screenshot/iphone-17/nat-hairpin.webp" width="32%" alt="NAT 回环" /></a>
  <a href="screenshot/iphone-17/gateway.webp"><img src="screenshot/iphone-17/gateway.webp" width="32%" alt="网关临时端口映射" /></a>
  <a href="screenshot/iphone-17/network-interfaces.webp"><img src="screenshot/iphone-17/network-interfaces.webp" width="32%" alt="网络接口" /></a>
</p>
<p align="center"><sub>NAT 回环 · 网关临时端口映射 · 网络接口</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/dual-stack.webp"><img src="screenshot/iphone-17/dual-stack.webp" width="32%" alt="IPv4／IPv6 与 DNS64／NAT64" /></a>
  <a href="screenshot/iphone-17/turn.webp"><img src="screenshot/iphone-17/turn.webp" width="32%" alt="TURN 诊断" /></a>
  <a href="screenshot/iphone-17/turn-transports.webp"><img src="screenshot/iphone-17/turn-transports.webp" width="32%" alt="TURN 传输矩阵" /></a>
</p>
<p align="center"><sub>IPv4／IPv6 与 DNS64／NAT64 · TURN 诊断 · TURN 传输矩阵</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/turn-lifecycle.webp"><img src="screenshot/iphone-17/turn-lifecycle.webp" width="32%" alt="TURN 生命周期" /></a>
  <a href="screenshot/iphone-17/turn-loopback.webp"><img src="screenshot/iphone-17/turn-loopback.webp" width="32%" alt="UDP TURN 回环" /></a>
  <a href="screenshot/iphone-17/packet-inspect.webp"><img src="screenshot/iphone-17/packet-inspect.webp" width="32%" alt="STUN／TURN 报文解析" /></a>
</p>
<p align="center"><sub>TURN 生命周期 · UDP TURN 回环 · STUN／TURN 报文解析</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/packet-request.webp"><img src="screenshot/iphone-17/packet-request.webp" width="32%" alt="构造 STUN 请求" /></a>
  <a href="screenshot/iphone-17/protocol-self-test.webp"><img src="screenshot/iphone-17/protocol-self-test.webp" width="32%" alt="本机协议自检" /></a>
</p>
<p align="center"><sub>构造 STUN 请求 · 本机协议自检</sub></p>

#### 双端联测

<p align="center">
  <a href="screenshot/iphone-17/sessions.webp"><img src="screenshot/iphone-17/sessions.webp" width="32%" alt="双端联测入口" /></a>
  <a href="screenshot/iphone-17/session-create.webp"><img src="screenshot/iphone-17/session-create.webp" width="32%" alt="创建双端联测" /></a>
  <a href="screenshot/iphone-17/session-join.webp"><img src="screenshot/iphone-17/session-join.webp" width="32%" alt="加入双端联测" /></a>
</p>
<p align="center"><sub>双端联测入口 · 创建双端联测 · 加入双端联测</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/session-waiting.webp"><img src="screenshot/iphone-17/session-waiting.webp" width="32%" alt="等待对端加入" /></a>
  <a href="screenshot/iphone-17/session-direct.webp"><img src="screenshot/iphone-17/session-direct.webp" width="32%" alt="手工 UDP 直连" /></a>
  <a href="screenshot/iphone-17/session-inbound.webp"><img src="screenshot/iphone-17/session-inbound.webp" width="32%" alt="双端入站" /></a>
</p>
<p align="center"><sub>等待对端加入 · 手工 UDP 直连 · 双端入站</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/session-echo.webp"><img src="screenshot/iphone-17/session-echo.webp" width="32%" alt="受控回包探测" /></a>
</p>
<p align="center"><sub>受控回包探测</sub></p>

#### 历史与报告

<p align="center">
  <a href="screenshot/iphone-17/reports.webp"><img src="screenshot/iphone-17/reports.webp" width="32%" alt="诊断记录" /></a>
  <a href="screenshot/iphone-17/report-detail.webp"><img src="screenshot/iphone-17/report-detail.webp" width="32%" alt="报告详情与工单摘要" /></a>
  <a href="screenshot/iphone-17/report-compare.webp"><img src="screenshot/iphone-17/report-compare.webp" width="32%" alt="两个时点的报告对比" /></a>
</p>
<p align="center"><sub>诊断记录 · 报告详情与工单摘要 · 两个时点的报告对比</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/report-evidence.webp"><img src="screenshot/iphone-17/report-evidence.webp" width="32%" alt="完整诊断证据" /></a>
  <a href="screenshot/iphone-17/report-export.webp"><img src="screenshot/iphone-17/report-export.webp" width="32%" alt="报告导出操作" /></a>
  <a href="screenshot/iphone-17/report-import.webp"><img src="screenshot/iphone-17/report-import.webp" width="32%" alt="导入已有诊断" /></a>
</p>
<p align="center"><sub>完整诊断证据 · 报告导出操作 · 导入已有诊断</sub></p>

#### 设置

<p align="center">
  <a href="screenshot/iphone-17/settings.webp"><img src="screenshot/iphone-17/settings.webp" width="32%" alt="设置与外观" /></a>
  <a href="screenshot/iphone-17/server-catalog.webp"><img src="screenshot/iphone-17/server-catalog.webp" width="32%" alt="服务器目录" /></a>
  <a href="screenshot/iphone-17/presets.webp"><img src="screenshot/iphone-17/presets.webp" width="32%" alt="一键检测预设" /></a>
</p>
<p align="center"><sub>设置与外观 · 服务器目录 · 一键检测预设</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/permissions.webp"><img src="screenshot/iphone-17/permissions.webp" width="32%" alt="网络与相机权限" /></a>
</p>
<p align="center"><sub>网络与相机权限</sub></p>

</details>

### iPhone Duo

外屏在系统侧栏放置导航。半折时，主操作与辅助内容分居折痕两侧。全开后使用宽屏工作区。

<p align="center">
  <a href="screenshot/iphone-duo/cover.webp"><img src="screenshot/iphone-duo/cover.webp" width="31%" alt="合屏外屏" /></a>
  <a href="screenshot/iphone-duo/half-open.webp"><img src="screenshot/iphone-duo/half-open.webp" width="66%" alt="半折内屏" /></a>
</p>
<p align="center"><sub>合屏外屏 · 半折内屏</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/open.webp"><img src="screenshot/iphone-duo/open.webp" width="84%" alt="全开内屏" /></a>
</p>
<p align="center"><sub>全开内屏</sub></p>

<details>
<summary>展开查看更多截图</summary>

#### 诊断流程

<p align="center">
  <a href="screenshot/iphone-duo/diagnosis-options.webp"><img src="screenshot/iphone-duo/diagnosis-options.webp" width="49%" alt="节点和诊断配置" /></a>
  <a href="screenshot/iphone-duo/diagnosis-running.webp"><img src="screenshot/iphone-duo/diagnosis-running.webp" width="49%" alt="检测运行中" /></a>
</p>
<p align="center"><sub>节点和诊断配置 · 检测运行中</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/diagnosis-result.webp"><img src="screenshot/iphone-duo/diagnosis-result.webp" width="49%" alt="检测结果 · 部分完成" /></a>
</p>
<p align="center"><sub>检测结果 · 部分完成</sub></p>

#### 工具与协议

<p align="center">
  <a href="screenshot/iphone-duo/tools.webp"><img src="screenshot/iphone-duo/tools.webp" width="49%" alt="工具目录" /></a>
  <a href="screenshot/iphone-duo/stun-binding.webp"><img src="screenshot/iphone-duo/stun-binding.webp" width="49%" alt="STUN Binding 查询" /></a>
</p>
<p align="center"><sub>工具目录 · STUN Binding 查询</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/stun-capabilities.webp"><img src="screenshot/iphone-duo/stun-capabilities.webp" width="49%" alt="STUN 节点能力" /></a>
  <a href="screenshot/iphone-duo/sampling.webp"><img src="screenshot/iphone-duo/sampling.webp" width="49%" alt="节点与稳定性" /></a>
</p>
<p align="center"><sub>STUN 节点能力 · 节点与稳定性</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/udp-size.webp"><img src="screenshot/iphone-duo/udp-size.webp" width="49%" alt="UDP 大包测试" /></a>
  <a href="screenshot/iphone-duo/nat.webp"><img src="screenshot/iphone-duo/nat.webp" width="49%" alt="NAT 诊断" /></a>
</p>
<p align="center"><sub>UDP 大包测试 · NAT 诊断</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/nat-topology.webp"><img src="screenshot/iphone-duo/nat-topology.webp" width="49%" alt="NAT 拓扑线索" /></a>
  <a href="screenshot/iphone-duo/nat-port-allocation.webp"><img src="screenshot/iphone-duo/nat-port-allocation.webp" width="49%" alt="端口分配与映射" /></a>
</p>
<p align="center"><sub>NAT 拓扑线索 · 端口分配与映射</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/nat-lifetime.webp"><img src="screenshot/iphone-duo/nat-lifetime.webp" width="49%" alt="UDP 映射寿命" /></a>
  <a href="screenshot/iphone-duo/nat-hairpin.webp"><img src="screenshot/iphone-duo/nat-hairpin.webp" width="49%" alt="NAT 回环" /></a>
</p>
<p align="center"><sub>UDP 映射寿命 · NAT 回环</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/gateway.webp"><img src="screenshot/iphone-duo/gateway.webp" width="49%" alt="网关临时端口映射" /></a>
  <a href="screenshot/iphone-duo/network-interfaces.webp"><img src="screenshot/iphone-duo/network-interfaces.webp" width="49%" alt="网络接口" /></a>
</p>
<p align="center"><sub>网关临时端口映射 · 网络接口</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/dual-stack.webp"><img src="screenshot/iphone-duo/dual-stack.webp" width="49%" alt="IPv4／IPv6 与 DNS64／NAT64" /></a>
  <a href="screenshot/iphone-duo/turn.webp"><img src="screenshot/iphone-duo/turn.webp" width="49%" alt="TURN 诊断" /></a>
</p>
<p align="center"><sub>IPv4／IPv6 与 DNS64／NAT64 · TURN 诊断</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/turn-transports.webp"><img src="screenshot/iphone-duo/turn-transports.webp" width="49%" alt="TURN 传输矩阵" /></a>
  <a href="screenshot/iphone-duo/turn-lifecycle.webp"><img src="screenshot/iphone-duo/turn-lifecycle.webp" width="49%" alt="TURN 生命周期" /></a>
</p>
<p align="center"><sub>TURN 传输矩阵 · TURN 生命周期</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/turn-loopback.webp"><img src="screenshot/iphone-duo/turn-loopback.webp" width="49%" alt="UDP TURN 回环" /></a>
  <a href="screenshot/iphone-duo/packet-inspect.webp"><img src="screenshot/iphone-duo/packet-inspect.webp" width="49%" alt="STUN／TURN 报文解析" /></a>
</p>
<p align="center"><sub>UDP TURN 回环 · STUN／TURN 报文解析</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/packet-request.webp"><img src="screenshot/iphone-duo/packet-request.webp" width="49%" alt="构造 STUN 请求" /></a>
  <a href="screenshot/iphone-duo/protocol-self-test.webp"><img src="screenshot/iphone-duo/protocol-self-test.webp" width="49%" alt="本机协议自检" /></a>
</p>
<p align="center"><sub>构造 STUN 请求 · 本机协议自检</sub></p>

#### 双端联测

<p align="center">
  <a href="screenshot/iphone-duo/sessions.webp"><img src="screenshot/iphone-duo/sessions.webp" width="49%" alt="双端联测入口" /></a>
  <a href="screenshot/iphone-duo/session-create.webp"><img src="screenshot/iphone-duo/session-create.webp" width="49%" alt="创建双端联测" /></a>
</p>
<p align="center"><sub>双端联测入口 · 创建双端联测</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/session-join.webp"><img src="screenshot/iphone-duo/session-join.webp" width="49%" alt="加入双端联测" /></a>
  <a href="screenshot/iphone-duo/session-waiting.webp"><img src="screenshot/iphone-duo/session-waiting.webp" width="49%" alt="等待对端加入" /></a>
</p>
<p align="center"><sub>加入双端联测 · 等待对端加入</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/session-direct.webp"><img src="screenshot/iphone-duo/session-direct.webp" width="49%" alt="手工 UDP 直连" /></a>
  <a href="screenshot/iphone-duo/session-inbound.webp"><img src="screenshot/iphone-duo/session-inbound.webp" width="49%" alt="双端入站" /></a>
</p>
<p align="center"><sub>手工 UDP 直连 · 双端入站</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/session-echo.webp"><img src="screenshot/iphone-duo/session-echo.webp" width="49%" alt="受控回包探测" /></a>
</p>
<p align="center"><sub>受控回包探测</sub></p>

#### 历史与报告

<p align="center">
  <a href="screenshot/iphone-duo/reports.webp"><img src="screenshot/iphone-duo/reports.webp" width="49%" alt="诊断记录" /></a>
  <a href="screenshot/iphone-duo/report-detail.webp"><img src="screenshot/iphone-duo/report-detail.webp" width="49%" alt="报告详情与导出" /></a>
</p>
<p align="center"><sub>诊断记录 · 报告详情与导出</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/report-compare.webp"><img src="screenshot/iphone-duo/report-compare.webp" width="49%" alt="两个时点的报告对比" /></a>
  <a href="screenshot/iphone-duo/report-evidence.webp"><img src="screenshot/iphone-duo/report-evidence.webp" width="49%" alt="完整诊断证据" /></a>
</p>
<p align="center"><sub>两个时点的报告对比 · 完整诊断证据</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/report-import.webp"><img src="screenshot/iphone-duo/report-import.webp" width="49%" alt="导入已有诊断" /></a>
</p>
<p align="center"><sub>导入已有诊断</sub></p>

#### 设置

<p align="center">
  <a href="screenshot/iphone-duo/settings.webp"><img src="screenshot/iphone-duo/settings.webp" width="49%" alt="设置与外观" /></a>
  <a href="screenshot/iphone-duo/server-catalog.webp"><img src="screenshot/iphone-duo/server-catalog.webp" width="49%" alt="服务器目录" /></a>
</p>
<p align="center"><sub>设置与外观 · 服务器目录</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/presets.webp"><img src="screenshot/iphone-duo/presets.webp" width="49%" alt="一键检测预设" /></a>
  <a href="screenshot/iphone-duo/permissions.webp"><img src="screenshot/iphone-duo/permissions.webp" width="49%" alt="网络与相机权限" /></a>
</p>
<p align="center"><sub>一键检测预设 · 网络与相机权限</sub></p>

</details>

### macOS

桌面使用侧边导航，宽窗口可以同时浏览配置、结果和证据。

<p align="center">
  <a href="screenshot/macos/diagnosis-home.webp"><img src="screenshot/macos/diagnosis-home.webp" width="49%" alt="诊断首页" /></a>
  <a href="screenshot/macos/tools.webp"><img src="screenshot/macos/tools.webp" width="49%" alt="工具目录" /></a>
</p>
<p align="center"><sub>诊断首页 · 工具目录</sub></p>

<p align="center">
  <a href="screenshot/macos/report-compare.webp"><img src="screenshot/macos/report-compare.webp" width="84%" alt="两个时点的报告对比" /></a>
</p>
<p align="center"><sub>两个时点的报告对比</sub></p>

<details>
<summary>展开查看更多截图</summary>

#### 诊断流程

<p align="center">
  <a href="screenshot/macos/diagnosis-options.webp"><img src="screenshot/macos/diagnosis-options.webp" width="49%" alt="节点和诊断配置" /></a>
  <a href="screenshot/macos/diagnosis-running.webp"><img src="screenshot/macos/diagnosis-running.webp" width="49%" alt="检测运行中" /></a>
</p>
<p align="center"><sub>节点和诊断配置 · 检测运行中</sub></p>

<p align="center">
  <a href="screenshot/macos/diagnosis-result.webp"><img src="screenshot/macos/diagnosis-result.webp" width="49%" alt="检测结果 · 部分完成" /></a>
</p>
<p align="center"><sub>检测结果 · 部分完成</sub></p>

#### 工具与协议

<p align="center">
  <a href="screenshot/macos/stun-binding.webp"><img src="screenshot/macos/stun-binding.webp" width="49%" alt="STUN Binding 查询" /></a>
  <a href="screenshot/macos/stun-capabilities.webp"><img src="screenshot/macos/stun-capabilities.webp" width="49%" alt="STUN 节点能力" /></a>
</p>
<p align="center"><sub>STUN Binding 查询 · STUN 节点能力</sub></p>

<p align="center">
  <a href="screenshot/macos/sampling.webp"><img src="screenshot/macos/sampling.webp" width="49%" alt="节点与稳定性" /></a>
  <a href="screenshot/macos/udp-size.webp"><img src="screenshot/macos/udp-size.webp" width="49%" alt="UDP 大包测试" /></a>
</p>
<p align="center"><sub>节点与稳定性 · UDP 大包测试</sub></p>

<p align="center">
  <a href="screenshot/macos/nat.webp"><img src="screenshot/macos/nat.webp" width="49%" alt="NAT 诊断" /></a>
  <a href="screenshot/macos/nat-topology.webp"><img src="screenshot/macos/nat-topology.webp" width="49%" alt="NAT 拓扑线索" /></a>
</p>
<p align="center"><sub>NAT 诊断 · NAT 拓扑线索</sub></p>

<p align="center">
  <a href="screenshot/macos/nat-port-allocation.webp"><img src="screenshot/macos/nat-port-allocation.webp" width="49%" alt="端口分配与映射" /></a>
  <a href="screenshot/macos/nat-lifetime.webp"><img src="screenshot/macos/nat-lifetime.webp" width="49%" alt="UDP 映射寿命" /></a>
</p>
<p align="center"><sub>端口分配与映射 · UDP 映射寿命</sub></p>

<p align="center">
  <a href="screenshot/macos/nat-hairpin.webp"><img src="screenshot/macos/nat-hairpin.webp" width="49%" alt="NAT 回环" /></a>
  <a href="screenshot/macos/gateway.webp"><img src="screenshot/macos/gateway.webp" width="49%" alt="网关临时端口映射" /></a>
</p>
<p align="center"><sub>NAT 回环 · 网关临时端口映射</sub></p>

<p align="center">
  <a href="screenshot/macos/network-interfaces.webp"><img src="screenshot/macos/network-interfaces.webp" width="49%" alt="网络接口" /></a>
  <a href="screenshot/macos/dual-stack.webp"><img src="screenshot/macos/dual-stack.webp" width="49%" alt="IPv4／IPv6 与 DNS64／NAT64" /></a>
</p>
<p align="center"><sub>网络接口 · IPv4／IPv6 与 DNS64／NAT64</sub></p>

<p align="center">
  <a href="screenshot/macos/turn.webp"><img src="screenshot/macos/turn.webp" width="49%" alt="TURN 诊断" /></a>
  <a href="screenshot/macos/turn-transports.webp"><img src="screenshot/macos/turn-transports.webp" width="49%" alt="TURN 传输矩阵" /></a>
</p>
<p align="center"><sub>TURN 诊断 · TURN 传输矩阵</sub></p>

<p align="center">
  <a href="screenshot/macos/turn-lifecycle.webp"><img src="screenshot/macos/turn-lifecycle.webp" width="49%" alt="TURN 生命周期" /></a>
  <a href="screenshot/macos/turn-loopback.webp"><img src="screenshot/macos/turn-loopback.webp" width="49%" alt="UDP TURN 回环" /></a>
</p>
<p align="center"><sub>TURN 生命周期 · UDP TURN 回环</sub></p>

<p align="center">
  <a href="screenshot/macos/packet-inspect.webp"><img src="screenshot/macos/packet-inspect.webp" width="49%" alt="STUN／TURN 报文解析" /></a>
  <a href="screenshot/macos/packet-request.webp"><img src="screenshot/macos/packet-request.webp" width="49%" alt="构造 STUN 请求" /></a>
</p>
<p align="center"><sub>STUN／TURN 报文解析 · 构造 STUN 请求</sub></p>

<p align="center">
  <a href="screenshot/macos/protocol-self-test.webp"><img src="screenshot/macos/protocol-self-test.webp" width="49%" alt="本机协议自检" /></a>
</p>
<p align="center"><sub>本机协议自检</sub></p>

#### 双端联测

<p align="center">
  <a href="screenshot/macos/sessions.webp"><img src="screenshot/macos/sessions.webp" width="49%" alt="双端联测入口" /></a>
  <a href="screenshot/macos/session-create.webp"><img src="screenshot/macos/session-create.webp" width="49%" alt="创建双端联测" /></a>
</p>
<p align="center"><sub>双端联测入口 · 创建双端联测</sub></p>

<p align="center">
  <a href="screenshot/macos/session-join.webp"><img src="screenshot/macos/session-join.webp" width="49%" alt="加入双端联测" /></a>
  <a href="screenshot/macos/session-waiting.webp"><img src="screenshot/macos/session-waiting.webp" width="49%" alt="等待对端加入" /></a>
</p>
<p align="center"><sub>加入双端联测 · 等待对端加入</sub></p>

<p align="center">
  <a href="screenshot/macos/session-direct.webp"><img src="screenshot/macos/session-direct.webp" width="49%" alt="手工 UDP 直连" /></a>
  <a href="screenshot/macos/session-inbound.webp"><img src="screenshot/macos/session-inbound.webp" width="49%" alt="双端入站" /></a>
</p>
<p align="center"><sub>手工 UDP 直连 · 双端入站</sub></p>

<p align="center">
  <a href="screenshot/macos/session-echo.webp"><img src="screenshot/macos/session-echo.webp" width="49%" alt="受控回包探测" /></a>
</p>
<p align="center"><sub>受控回包探测</sub></p>

#### 历史与报告

<p align="center">
  <a href="screenshot/macos/reports.webp"><img src="screenshot/macos/reports.webp" width="49%" alt="诊断记录" /></a>
  <a href="screenshot/macos/report-detail.webp"><img src="screenshot/macos/report-detail.webp" width="49%" alt="报告详情与导出" /></a>
</p>
<p align="center"><sub>诊断记录 · 报告详情与导出</sub></p>

<p align="center">
  <a href="screenshot/macos/report-evidence.webp"><img src="screenshot/macos/report-evidence.webp" width="49%" alt="完整诊断证据" /></a>
  <a href="screenshot/macos/report-import.webp"><img src="screenshot/macos/report-import.webp" width="49%" alt="导入已有诊断" /></a>
</p>
<p align="center"><sub>完整诊断证据 · 导入已有诊断</sub></p>

#### 设置

<p align="center">
  <a href="screenshot/macos/settings.webp"><img src="screenshot/macos/settings.webp" width="49%" alt="设置与外观" /></a>
  <a href="screenshot/macos/server-catalog.webp"><img src="screenshot/macos/server-catalog.webp" width="49%" alt="服务器目录" /></a>
</p>
<p align="center"><sub>设置与外观 · 服务器目录</sub></p>

<p align="center">
  <a href="screenshot/macos/presets.webp"><img src="screenshot/macos/presets.webp" width="49%" alt="一键检测预设" /></a>
  <a href="screenshot/macos/permissions.webp"><img src="screenshot/macos/permissions.webp" width="49%" alt="网络与相机权限" /></a>
</p>
<p align="center"><sub>一键检测预设 · 网络与相机权限</sub></p>

</details>

## 安装

按平台从 [GitHub Releases](https://github.com/halifox/nat/releases) 选择对应的构建产物。此页截图和功能描述基于当前源码，发行版内容以对应标签为准。

### Android

下载 `android-release.apk`，按系统提示安装。

### iOS

`ios.tar.gz` 内含未签名的 `Runner.app`。真机可从源码配置 Apple 开发团队后运行，模拟器可用 Flutter 直接启动。

### macOS、Windows 与 Linux

| 平台 | 发行文件 | 使用方式 |
| --- | --- | --- |
| macOS | `macos.tar.gz` | 解压并打开其中的 `.app`。 |
| Windows x64 | `windows-x64.zip` | 解压整个目录，从解压目录运行程序。 |
| Linux x64 | `linux-x64.tar.gz` | 解压后从完整目录运行程序，系统需提供 GTK 3 运行库。 |

## 使用说明与限制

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

### 本地数据

- 诊断历史、服务器目录、检测预设和外观设置保存在本机。
- 去地址摘要保留测试时间和可识别的诊断结论，省略 IP、端口、节点地址及用户备注。完整 JSON、CSV、日志和 PCAP 可能包含地址、端口、备注或报文内容，公开分享前请先脱敏。

### 网络请求与诊断

- 探测会与所选节点、信令服务或联测对端通信，对方可观察参与探测的连接地址。
- 自托管信令服务将会话和探测票据保存在内存中。邀请信息只应发给参加本次联测的人。[服务端数据说明](deploy/README.md)

## 许可证

本项目采用 [GPL-3.0](LICENSE)。第三方依赖遵循各自的许可证。

## 参与贡献

欢迎通过 [Issues](https://github.com/halifox/nat/issues) 或 Pull Request 提交反馈。报告问题时请附上应用版本、平台、测试入口、复现步骤和脱敏后的结果。
