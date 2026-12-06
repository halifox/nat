<div align="center">

  <img src="screenshot/nat-toolbox-mark.png" alt="NAT Toolbox 标志" width="128" />

# NAT Toolbox

用于 STUN／TURN、NAT 诊断和双端联测的 Flutter 工具箱。

[![Built with Flutter](https://img.shields.io/badge/built%20with-Flutter-02569B)](#从源码运行与构建)
[![Android APK](https://img.shields.io/badge/Android-APK-3DDC84)](#安装)
[![iOS unsigned app](https://img.shields.io/badge/iOS-unsigned%20app-555555)](#安装)
[![Desktop platforms](https://img.shields.io/badge/Desktop-macOS%20%7C%20Windows%20%7C%20Linux-5572AD)](#安装)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-lightgrey)](LICENSE)

[功能](#功能概览) · [预览](#界面预览) · [安装](#安装) · [使用](#使用说明与限制) · [构建](#从源码运行与构建) · [数据与隐私](#数据与隐私)

</div>

---

## 功能概览

- **诊断** · 一键检查 IPv4／IPv6 的 UDP 可达性、公网映射、NAT 映射与过滤行为。可查看进度、停止检测或展开证据。
- **STUN 与 UDP** · 通过 UDP、TCP、TLS 或 DTLS 查询 STUN Binding，检查备用端点响应、多节点 RTT、超时、重传、映射变化与不同 UDP 负载的往返成功率。
- **NAT 与本机网络** · 查看接口、双栈与 DNS64／NAT64。测试同一套接字访问不同目标时的映射、端口分配、映射寿命和回环。支持 PCP／NAT-PMP／UPnP IGD 临时映射及撤销。
- **TURN 与报文** · 测试 UDP／TCP／TLS／DTLS 控制连接，以及 UDP／TCP 中继的分配、续租、数据往返及释放。支持报文构造、解析、本地协议自测及 STUN PCAP 导出。
- **联测** · 用短码、链接或二维码配对 ICE／UDP 会话，支持手工 UDP 直连、TCP／UDP 入站与受控回包。
- **报告** · 查阅和对比诊断记录，导入 JSON，导出 JSON／CSV 或复制去地址摘要。
- **设置** · 管理、收藏、标记和导入服务器，保存预设，查看权限说明及切换外观。

## 界面预览

### iPhone 17

<p align="center">
  <a href="screenshot/iphone-17/diagnosis-home.webp"><img src="screenshot/iphone-17/diagnosis-home.webp" width="24%" alt="诊断首页" /></a>
  <a href="screenshot/iphone-17/diagnosis-options.webp"><img src="screenshot/iphone-17/diagnosis-options.webp" width="24%" alt="节点和诊断配置" /></a>
  <a href="screenshot/iphone-17/diagnosis-running.webp"><img src="screenshot/iphone-17/diagnosis-running.webp" width="24%" alt="检测运行中" /></a>
  <a href="screenshot/iphone-17/diagnosis-result.webp"><img src="screenshot/iphone-17/diagnosis-result.webp" width="24%" alt="检测结果 · 部分完成" /></a>
</p>
<p align="center"><sub>诊断首页 · 节点和诊断配置 · 检测运行中 · 检测结果 · 部分完成</sub></p>

<details>
<summary>更多截图</summary>

#### 工具与协议

<p align="center">
  <a href="screenshot/iphone-17/tools.webp"><img src="screenshot/iphone-17/tools.webp" width="24%" alt="工具目录" /></a>
  <a href="screenshot/iphone-17/stun-binding.webp"><img src="screenshot/iphone-17/stun-binding.webp" width="24%" alt="STUN Binding 查询" /></a>
  <a href="screenshot/iphone-17/stun-capabilities.webp"><img src="screenshot/iphone-17/stun-capabilities.webp" width="24%" alt="STUN 节点能力" /></a>
  <a href="screenshot/iphone-17/sampling.webp"><img src="screenshot/iphone-17/sampling.webp" width="24%" alt="节点与稳定性" /></a>
</p>
<p align="center"><sub>工具目录 · STUN Binding 查询 · STUN 节点能力 · 节点与稳定性</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/udp-size.webp"><img src="screenshot/iphone-17/udp-size.webp" width="24%" alt="UDP 大包测试" /></a>
  <a href="screenshot/iphone-17/nat.webp"><img src="screenshot/iphone-17/nat.webp" width="24%" alt="NAT 诊断" /></a>
  <a href="screenshot/iphone-17/nat-topology.webp"><img src="screenshot/iphone-17/nat-topology.webp" width="24%" alt="NAT 拓扑线索" /></a>
  <a href="screenshot/iphone-17/nat-port-allocation.webp"><img src="screenshot/iphone-17/nat-port-allocation.webp" width="24%" alt="端口分配与映射" /></a>
</p>
<p align="center"><sub>UDP 大包测试 · NAT 诊断 · NAT 拓扑线索 · 端口分配与映射</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/nat-lifetime.webp"><img src="screenshot/iphone-17/nat-lifetime.webp" width="24%" alt="UDP 映射寿命" /></a>
  <a href="screenshot/iphone-17/nat-hairpin.webp"><img src="screenshot/iphone-17/nat-hairpin.webp" width="24%" alt="NAT 回环" /></a>
  <a href="screenshot/iphone-17/gateway.webp"><img src="screenshot/iphone-17/gateway.webp" width="24%" alt="网关临时端口映射" /></a>
  <a href="screenshot/iphone-17/network-interfaces.webp"><img src="screenshot/iphone-17/network-interfaces.webp" width="24%" alt="网络接口" /></a>
</p>
<p align="center"><sub>UDP 映射寿命 · NAT 回环 · 网关临时端口映射 · 网络接口</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/dual-stack.webp"><img src="screenshot/iphone-17/dual-stack.webp" width="24%" alt="IPv4／IPv6 与 DNS64／NAT64" /></a>
  <a href="screenshot/iphone-17/turn.webp"><img src="screenshot/iphone-17/turn.webp" width="24%" alt="TURN 诊断" /></a>
  <a href="screenshot/iphone-17/turn-transports.webp"><img src="screenshot/iphone-17/turn-transports.webp" width="24%" alt="TURN 传输矩阵" /></a>
  <a href="screenshot/iphone-17/turn-lifecycle.webp"><img src="screenshot/iphone-17/turn-lifecycle.webp" width="24%" alt="TURN 生命周期" /></a>
</p>
<p align="center"><sub>IPv4／IPv6 与 DNS64／NAT64 · TURN 诊断 · TURN 传输矩阵 · TURN 生命周期</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/turn-loopback.webp"><img src="screenshot/iphone-17/turn-loopback.webp" width="24%" alt="UDP TURN 回环" /></a>
  <a href="screenshot/iphone-17/packet-inspect.webp"><img src="screenshot/iphone-17/packet-inspect.webp" width="24%" alt="STUN／TURN 报文解析" /></a>
  <a href="screenshot/iphone-17/packet-request.webp"><img src="screenshot/iphone-17/packet-request.webp" width="24%" alt="构造 STUN 请求" /></a>
  <a href="screenshot/iphone-17/protocol-self-test.webp"><img src="screenshot/iphone-17/protocol-self-test.webp" width="24%" alt="本机协议自检" /></a>
</p>
<p align="center"><sub>UDP TURN 回环 · STUN／TURN 报文解析 · 构造 STUN 请求 · 本机协议自检</sub></p>

#### 双端联测

<p align="center">
  <a href="screenshot/iphone-17/sessions.webp"><img src="screenshot/iphone-17/sessions.webp" width="24%" alt="双端联测入口" /></a>
  <a href="screenshot/iphone-17/session-create.webp"><img src="screenshot/iphone-17/session-create.webp" width="24%" alt="创建双端联测" /></a>
  <a href="screenshot/iphone-17/session-join.webp"><img src="screenshot/iphone-17/session-join.webp" width="24%" alt="加入双端联测" /></a>
  <a href="screenshot/iphone-17/session-waiting.webp"><img src="screenshot/iphone-17/session-waiting.webp" width="24%" alt="等待对端加入" /></a>
</p>
<p align="center"><sub>双端联测入口 · 创建双端联测 · 加入双端联测 · 等待对端加入</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/session-direct.webp"><img src="screenshot/iphone-17/session-direct.webp" width="24%" alt="手工 UDP 直连" /></a>
  <a href="screenshot/iphone-17/session-inbound.webp"><img src="screenshot/iphone-17/session-inbound.webp" width="24%" alt="双端入站" /></a>
  <a href="screenshot/iphone-17/session-echo.webp"><img src="screenshot/iphone-17/session-echo.webp" width="24%" alt="受控回包探测" /></a>
</p>
<p align="center"><sub>手工 UDP 直连 · 双端入站 · 受控回包探测</sub></p>

#### 历史与报告

<p align="center">
  <a href="screenshot/iphone-17/reports.webp"><img src="screenshot/iphone-17/reports.webp" width="24%" alt="诊断记录" /></a>
  <a href="screenshot/iphone-17/report-detail.webp"><img src="screenshot/iphone-17/report-detail.webp" width="24%" alt="报告详情与工单摘要" /></a>
  <a href="screenshot/iphone-17/report-compare.webp"><img src="screenshot/iphone-17/report-compare.webp" width="24%" alt="两个时点的报告对比" /></a>
  <a href="screenshot/iphone-17/report-evidence.webp"><img src="screenshot/iphone-17/report-evidence.webp" width="24%" alt="完整诊断证据" /></a>
</p>
<p align="center"><sub>诊断记录 · 报告详情与工单摘要 · 两个时点的报告对比 · 完整诊断证据</sub></p>

<p align="center">
  <a href="screenshot/iphone-17/report-export.webp"><img src="screenshot/iphone-17/report-export.webp" width="24%" alt="报告导出操作" /></a>
  <a href="screenshot/iphone-17/report-import.webp"><img src="screenshot/iphone-17/report-import.webp" width="24%" alt="导入已有诊断" /></a>
</p>
<p align="center"><sub>报告导出操作 · 导入已有诊断</sub></p>

#### 设置

<p align="center">
  <a href="screenshot/iphone-17/settings.webp"><img src="screenshot/iphone-17/settings.webp" width="24%" alt="设置与外观" /></a>
  <a href="screenshot/iphone-17/server-catalog.webp"><img src="screenshot/iphone-17/server-catalog.webp" width="24%" alt="服务器目录" /></a>
  <a href="screenshot/iphone-17/presets.webp"><img src="screenshot/iphone-17/presets.webp" width="24%" alt="一键检测预设" /></a>
  <a href="screenshot/iphone-17/permissions.webp"><img src="screenshot/iphone-17/permissions.webp" width="24%" alt="网络与相机权限" /></a>
</p>
<p align="center"><sub>设置与外观 · 服务器目录 · 一键检测预设 · 网络与相机权限</sub></p>

</details>

### iPhone Duo

<p align="center">
  <a href="screenshot/iphone-duo/cover.webp"><img src="screenshot/iphone-duo/cover.webp" width="24%" alt="合屏外屏" /></a>
</p>
<p align="center"><sub>合屏外屏</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/half-open.webp"><img src="screenshot/iphone-duo/half-open.webp" width="32%" alt="半折内屏" /></a>
  <a href="screenshot/iphone-duo/open.webp"><img src="screenshot/iphone-duo/open.webp" width="32%" alt="全开内屏" /></a>
  <a href="screenshot/iphone-duo/diagnosis-running.webp"><img src="screenshot/iphone-duo/diagnosis-running.webp" width="32%" alt="检测运行中" /></a>
</p>
<p align="center"><sub>半折内屏 · 全开内屏 · 检测运行中</sub></p>

<details>
<summary>更多截图</summary>

#### 诊断流程

<p align="center">
  <a href="screenshot/iphone-duo/diagnosis-options.webp"><img src="screenshot/iphone-duo/diagnosis-options.webp" width="32%" alt="节点和诊断配置" /></a>
  <a href="screenshot/iphone-duo/diagnosis-result.webp"><img src="screenshot/iphone-duo/diagnosis-result.webp" width="32%" alt="检测结果 · 部分完成" /></a>
</p>
<p align="center"><sub>节点和诊断配置 · 检测结果 · 部分完成</sub></p>

#### 工具与协议

<p align="center">
  <a href="screenshot/iphone-duo/tools.webp"><img src="screenshot/iphone-duo/tools.webp" width="32%" alt="工具目录" /></a>
  <a href="screenshot/iphone-duo/stun-binding.webp"><img src="screenshot/iphone-duo/stun-binding.webp" width="32%" alt="STUN Binding 查询" /></a>
  <a href="screenshot/iphone-duo/stun-capabilities.webp"><img src="screenshot/iphone-duo/stun-capabilities.webp" width="32%" alt="STUN 节点能力" /></a>
</p>
<p align="center"><sub>工具目录 · STUN Binding 查询 · STUN 节点能力</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/sampling.webp"><img src="screenshot/iphone-duo/sampling.webp" width="32%" alt="节点与稳定性" /></a>
  <a href="screenshot/iphone-duo/udp-size.webp"><img src="screenshot/iphone-duo/udp-size.webp" width="32%" alt="UDP 大包测试" /></a>
  <a href="screenshot/iphone-duo/nat.webp"><img src="screenshot/iphone-duo/nat.webp" width="32%" alt="NAT 诊断" /></a>
</p>
<p align="center"><sub>节点与稳定性 · UDP 大包测试 · NAT 诊断</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/nat-topology.webp"><img src="screenshot/iphone-duo/nat-topology.webp" width="32%" alt="NAT 拓扑线索" /></a>
  <a href="screenshot/iphone-duo/nat-port-allocation.webp"><img src="screenshot/iphone-duo/nat-port-allocation.webp" width="32%" alt="端口分配与映射" /></a>
  <a href="screenshot/iphone-duo/nat-lifetime.webp"><img src="screenshot/iphone-duo/nat-lifetime.webp" width="32%" alt="UDP 映射寿命" /></a>
</p>
<p align="center"><sub>NAT 拓扑线索 · 端口分配与映射 · UDP 映射寿命</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/nat-hairpin.webp"><img src="screenshot/iphone-duo/nat-hairpin.webp" width="32%" alt="NAT 回环" /></a>
  <a href="screenshot/iphone-duo/gateway.webp"><img src="screenshot/iphone-duo/gateway.webp" width="32%" alt="网关临时端口映射" /></a>
  <a href="screenshot/iphone-duo/network-interfaces.webp"><img src="screenshot/iphone-duo/network-interfaces.webp" width="32%" alt="网络接口" /></a>
</p>
<p align="center"><sub>NAT 回环 · 网关临时端口映射 · 网络接口</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/dual-stack.webp"><img src="screenshot/iphone-duo/dual-stack.webp" width="32%" alt="IPv4／IPv6 与 DNS64／NAT64" /></a>
  <a href="screenshot/iphone-duo/turn.webp"><img src="screenshot/iphone-duo/turn.webp" width="32%" alt="TURN 诊断" /></a>
  <a href="screenshot/iphone-duo/turn-transports.webp"><img src="screenshot/iphone-duo/turn-transports.webp" width="32%" alt="TURN 传输矩阵" /></a>
</p>
<p align="center"><sub>IPv4／IPv6 与 DNS64／NAT64 · TURN 诊断 · TURN 传输矩阵</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/turn-lifecycle.webp"><img src="screenshot/iphone-duo/turn-lifecycle.webp" width="32%" alt="TURN 生命周期" /></a>
  <a href="screenshot/iphone-duo/turn-loopback.webp"><img src="screenshot/iphone-duo/turn-loopback.webp" width="32%" alt="UDP TURN 回环" /></a>
  <a href="screenshot/iphone-duo/packet-inspect.webp"><img src="screenshot/iphone-duo/packet-inspect.webp" width="32%" alt="STUN／TURN 报文解析" /></a>
</p>
<p align="center"><sub>TURN 生命周期 · UDP TURN 回环 · STUN／TURN 报文解析</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/packet-request.webp"><img src="screenshot/iphone-duo/packet-request.webp" width="32%" alt="构造 STUN 请求" /></a>
  <a href="screenshot/iphone-duo/protocol-self-test.webp"><img src="screenshot/iphone-duo/protocol-self-test.webp" width="32%" alt="本机协议自检" /></a>
</p>
<p align="center"><sub>构造 STUN 请求 · 本机协议自检</sub></p>

#### 双端联测

<p align="center">
  <a href="screenshot/iphone-duo/sessions.webp"><img src="screenshot/iphone-duo/sessions.webp" width="32%" alt="双端联测入口" /></a>
  <a href="screenshot/iphone-duo/session-create.webp"><img src="screenshot/iphone-duo/session-create.webp" width="32%" alt="创建双端联测" /></a>
  <a href="screenshot/iphone-duo/session-join.webp"><img src="screenshot/iphone-duo/session-join.webp" width="32%" alt="加入双端联测" /></a>
</p>
<p align="center"><sub>双端联测入口 · 创建双端联测 · 加入双端联测</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/session-waiting.webp"><img src="screenshot/iphone-duo/session-waiting.webp" width="32%" alt="等待对端加入" /></a>
  <a href="screenshot/iphone-duo/session-direct.webp"><img src="screenshot/iphone-duo/session-direct.webp" width="32%" alt="手工 UDP 直连" /></a>
  <a href="screenshot/iphone-duo/session-inbound.webp"><img src="screenshot/iphone-duo/session-inbound.webp" width="32%" alt="双端入站" /></a>
</p>
<p align="center"><sub>等待对端加入 · 手工 UDP 直连 · 双端入站</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/session-echo.webp"><img src="screenshot/iphone-duo/session-echo.webp" width="32%" alt="受控回包探测" /></a>
</p>
<p align="center"><sub>受控回包探测</sub></p>

#### 历史与报告

<p align="center">
  <a href="screenshot/iphone-duo/reports.webp"><img src="screenshot/iphone-duo/reports.webp" width="32%" alt="诊断记录" /></a>
  <a href="screenshot/iphone-duo/report-detail.webp"><img src="screenshot/iphone-duo/report-detail.webp" width="32%" alt="报告详情与导出" /></a>
  <a href="screenshot/iphone-duo/report-compare.webp"><img src="screenshot/iphone-duo/report-compare.webp" width="32%" alt="两个时点的报告对比" /></a>
</p>
<p align="center"><sub>诊断记录 · 报告详情与导出 · 两个时点的报告对比</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/report-evidence.webp"><img src="screenshot/iphone-duo/report-evidence.webp" width="32%" alt="完整诊断证据" /></a>
  <a href="screenshot/iphone-duo/report-import.webp"><img src="screenshot/iphone-duo/report-import.webp" width="32%" alt="导入已有诊断" /></a>
</p>
<p align="center"><sub>完整诊断证据 · 导入已有诊断</sub></p>

#### 设置

<p align="center">
  <a href="screenshot/iphone-duo/settings.webp"><img src="screenshot/iphone-duo/settings.webp" width="32%" alt="设置与外观" /></a>
  <a href="screenshot/iphone-duo/server-catalog.webp"><img src="screenshot/iphone-duo/server-catalog.webp" width="32%" alt="服务器目录" /></a>
  <a href="screenshot/iphone-duo/presets.webp"><img src="screenshot/iphone-duo/presets.webp" width="32%" alt="一键检测预设" /></a>
</p>
<p align="center"><sub>设置与外观 · 服务器目录 · 一键检测预设</sub></p>

<p align="center">
  <a href="screenshot/iphone-duo/permissions.webp"><img src="screenshot/iphone-duo/permissions.webp" width="32%" alt="网络与相机权限" /></a>
</p>
<p align="center"><sub>网络与相机权限</sub></p>

</details>

### macOS

<p align="center">
  <a href="screenshot/macos/diagnosis-home.webp"><img src="screenshot/macos/diagnosis-home.webp" width="32%" alt="诊断首页" /></a>
  <a href="screenshot/macos/tools.webp"><img src="screenshot/macos/tools.webp" width="32%" alt="工具目录" /></a>
  <a href="screenshot/macos/report-compare.webp"><img src="screenshot/macos/report-compare.webp" width="32%" alt="两个时点的报告对比" /></a>
</p>
<p align="center"><sub>诊断首页 · 工具目录 · 两个时点的报告对比</sub></p>

<details>
<summary>更多截图</summary>

#### 诊断流程

<p align="center">
  <a href="screenshot/macos/diagnosis-options.webp"><img src="screenshot/macos/diagnosis-options.webp" width="32%" alt="节点和诊断配置" /></a>
  <a href="screenshot/macos/diagnosis-running.webp"><img src="screenshot/macos/diagnosis-running.webp" width="32%" alt="检测运行中" /></a>
  <a href="screenshot/macos/diagnosis-result.webp"><img src="screenshot/macos/diagnosis-result.webp" width="32%" alt="检测结果 · 部分完成" /></a>
</p>
<p align="center"><sub>节点和诊断配置 · 检测运行中 · 检测结果 · 部分完成</sub></p>

#### 工具与协议

<p align="center">
  <a href="screenshot/macos/stun-binding.webp"><img src="screenshot/macos/stun-binding.webp" width="32%" alt="STUN Binding 查询" /></a>
  <a href="screenshot/macos/stun-capabilities.webp"><img src="screenshot/macos/stun-capabilities.webp" width="32%" alt="STUN 节点能力" /></a>
  <a href="screenshot/macos/sampling.webp"><img src="screenshot/macos/sampling.webp" width="32%" alt="节点与稳定性" /></a>
</p>
<p align="center"><sub>STUN Binding 查询 · STUN 节点能力 · 节点与稳定性</sub></p>

<p align="center">
  <a href="screenshot/macos/udp-size.webp"><img src="screenshot/macos/udp-size.webp" width="32%" alt="UDP 大包测试" /></a>
  <a href="screenshot/macos/nat.webp"><img src="screenshot/macos/nat.webp" width="32%" alt="NAT 诊断" /></a>
  <a href="screenshot/macos/nat-topology.webp"><img src="screenshot/macos/nat-topology.webp" width="32%" alt="NAT 拓扑线索" /></a>
</p>
<p align="center"><sub>UDP 大包测试 · NAT 诊断 · NAT 拓扑线索</sub></p>

<p align="center">
  <a href="screenshot/macos/nat-port-allocation.webp"><img src="screenshot/macos/nat-port-allocation.webp" width="32%" alt="端口分配与映射" /></a>
  <a href="screenshot/macos/nat-lifetime.webp"><img src="screenshot/macos/nat-lifetime.webp" width="32%" alt="UDP 映射寿命" /></a>
  <a href="screenshot/macos/nat-hairpin.webp"><img src="screenshot/macos/nat-hairpin.webp" width="32%" alt="NAT 回环" /></a>
</p>
<p align="center"><sub>端口分配与映射 · UDP 映射寿命 · NAT 回环</sub></p>

<p align="center">
  <a href="screenshot/macos/gateway.webp"><img src="screenshot/macos/gateway.webp" width="32%" alt="网关临时端口映射" /></a>
  <a href="screenshot/macos/network-interfaces.webp"><img src="screenshot/macos/network-interfaces.webp" width="32%" alt="网络接口" /></a>
  <a href="screenshot/macos/dual-stack.webp"><img src="screenshot/macos/dual-stack.webp" width="32%" alt="IPv4／IPv6 与 DNS64／NAT64" /></a>
</p>
<p align="center"><sub>网关临时端口映射 · 网络接口 · IPv4／IPv6 与 DNS64／NAT64</sub></p>

<p align="center">
  <a href="screenshot/macos/turn.webp"><img src="screenshot/macos/turn.webp" width="32%" alt="TURN 诊断" /></a>
  <a href="screenshot/macos/turn-transports.webp"><img src="screenshot/macos/turn-transports.webp" width="32%" alt="TURN 传输矩阵" /></a>
  <a href="screenshot/macos/turn-lifecycle.webp"><img src="screenshot/macos/turn-lifecycle.webp" width="32%" alt="TURN 生命周期" /></a>
</p>
<p align="center"><sub>TURN 诊断 · TURN 传输矩阵 · TURN 生命周期</sub></p>

<p align="center">
  <a href="screenshot/macos/turn-loopback.webp"><img src="screenshot/macos/turn-loopback.webp" width="32%" alt="UDP TURN 回环" /></a>
  <a href="screenshot/macos/packet-inspect.webp"><img src="screenshot/macos/packet-inspect.webp" width="32%" alt="STUN／TURN 报文解析" /></a>
  <a href="screenshot/macos/packet-request.webp"><img src="screenshot/macos/packet-request.webp" width="32%" alt="构造 STUN 请求" /></a>
</p>
<p align="center"><sub>UDP TURN 回环 · STUN／TURN 报文解析 · 构造 STUN 请求</sub></p>

<p align="center">
  <a href="screenshot/macos/protocol-self-test.webp"><img src="screenshot/macos/protocol-self-test.webp" width="32%" alt="本机协议自检" /></a>
</p>
<p align="center"><sub>本机协议自检</sub></p>

#### 双端联测

<p align="center">
  <a href="screenshot/macos/sessions.webp"><img src="screenshot/macos/sessions.webp" width="32%" alt="双端联测入口" /></a>
  <a href="screenshot/macos/session-create.webp"><img src="screenshot/macos/session-create.webp" width="32%" alt="创建双端联测" /></a>
  <a href="screenshot/macos/session-join.webp"><img src="screenshot/macos/session-join.webp" width="32%" alt="加入双端联测" /></a>
</p>
<p align="center"><sub>双端联测入口 · 创建双端联测 · 加入双端联测</sub></p>

<p align="center">
  <a href="screenshot/macos/session-waiting.webp"><img src="screenshot/macos/session-waiting.webp" width="32%" alt="等待对端加入" /></a>
  <a href="screenshot/macos/session-direct.webp"><img src="screenshot/macos/session-direct.webp" width="32%" alt="手工 UDP 直连" /></a>
  <a href="screenshot/macos/session-inbound.webp"><img src="screenshot/macos/session-inbound.webp" width="32%" alt="双端入站" /></a>
</p>
<p align="center"><sub>等待对端加入 · 手工 UDP 直连 · 双端入站</sub></p>

<p align="center">
  <a href="screenshot/macos/session-echo.webp"><img src="screenshot/macos/session-echo.webp" width="32%" alt="受控回包探测" /></a>
</p>
<p align="center"><sub>受控回包探测</sub></p>

#### 历史与报告

<p align="center">
  <a href="screenshot/macos/reports.webp"><img src="screenshot/macos/reports.webp" width="32%" alt="诊断记录" /></a>
  <a href="screenshot/macos/report-detail.webp"><img src="screenshot/macos/report-detail.webp" width="32%" alt="报告详情与导出" /></a>
  <a href="screenshot/macos/report-evidence.webp"><img src="screenshot/macos/report-evidence.webp" width="32%" alt="完整诊断证据" /></a>
</p>
<p align="center"><sub>诊断记录 · 报告详情与导出 · 完整诊断证据</sub></p>

<p align="center">
  <a href="screenshot/macos/report-import.webp"><img src="screenshot/macos/report-import.webp" width="32%" alt="导入已有诊断" /></a>
</p>
<p align="center"><sub>导入已有诊断</sub></p>

#### 设置

<p align="center">
  <a href="screenshot/macos/settings.webp"><img src="screenshot/macos/settings.webp" width="32%" alt="设置与外观" /></a>
  <a href="screenshot/macos/server-catalog.webp"><img src="screenshot/macos/server-catalog.webp" width="32%" alt="服务器目录" /></a>
  <a href="screenshot/macos/presets.webp"><img src="screenshot/macos/presets.webp" width="32%" alt="一键检测预设" /></a>
</p>
<p align="center"><sub>设置与外观 · 服务器目录 · 一键检测预设</sub></p>

<p align="center">
  <a href="screenshot/macos/permissions.webp"><img src="screenshot/macos/permissions.webp" width="32%" alt="网络与相机权限" /></a>
</p>
<p align="center"><sub>网络与相机权限</sub></p>

</details>

## 安装

发行包见 [GitHub Releases](https://github.com/halifox/nat/releases)。

### Android

下载 `android-release.apk`，按系统提示安装。

### iOS

`ios.tar.gz` 内含未签名的 `Runner.app`。真机可从源码配置 Apple 开发团队后运行，模拟器可用 Flutter 直接启动。

### macOS、Windows 与 Linux

| 平台 | 发行文件 | 使用方式 |
| --- | --- | --- |
| macOS | `macos.tar.gz` | 解压并打开其中的 `.app`。 |
| Windows x64 | `windows-x64.zip` | 解压后在原目录运行。 |
| Linux x64 | `linux-x64.tar.gz` | 解压后在原目录运行，需 GTK 3。 |

## 使用说明与限制

1. 打开 **诊断 → 开始检测**。展开「节点、地址族与预设」可分别配置基础 STUN 节点和 NAT 行为节点。查询超时可到 **工具 → 节点与稳定性** 对照其他节点。
2. 两台设备分别在 **联测** 中创建和加入会话。以实际数据往返确认直连或中继路径。
3. 在 **报告** 中勾选两份记录进行对比，或在详情里复制去地址摘要用于工单。

### 如何解读结果

- **UDP 超时**表示本轮探测未收到当前目标的回应。
- **公网映射**是节点观察到的地址和端口。映射行为描述更换目标后端点如何变化，过滤行为描述哪些来源的回包可以通过。完整行为检测需要支持 RFC 5780 备用地址和端口的节点。
- **映射寿命**是在当前测试条件下对空闲映射存活时间的估计。

### 网络和平台依赖

- 联测邀请、临时 TURN 凭据和受控回包可由自托管服务提供。[部署说明](deploy/README.md)
- TURN TCP 中继采用 RFC 6062，控制连接需使用 TCP 或 TLS。
- DTLS 需要 OpenSSL 3 和可信证书。Android 默认构建和未配置 OpenSSL 的 iOS 构建不支持 DTLS。[配置说明](lib/protocol/README.md)
- 局域网探测需要网络权限，扫码需要相机权限。

## 从源码运行与构建

### 环境要求

- Flutter 3.47+，Dart `>=3.13.0 <4.0.0`。[锁文件](pubspec.lock)
- Android 需要 Android SDK 与 JDK 17。iOS、macOS 需要 macOS 与 Xcode。iPhone Duo 的折痕与侧栏适配需要 iOS 27.1+ SDK。[duo_kit 配置说明](https://pub.dev/packages/duo_kit#iphone-duo-setup)
- Windows 需要 Visual Studio 的 C++ 桌面工具链。Linux 需要 CMake、Ninja、GTK 3 开发包等对应的 Flutter 桌面依赖。[Flutter 平台配置](https://docs.flutter.dev/platform-integration)

### 获取并运行

```bash
git clone https://github.com/halifox/nat.git
cd nat
flutter pub get --enforce-lockfile
flutter devices
flutter run -d DEVICE_ID
```

`DEVICE_ID` 见 `flutter devices`，桌面可用 `macos`、`windows` 或 `linux`。

### 构建安装包

| 目标 | 命令 | 本地产物 |
| --- | --- | --- |
| Android | `flutter build apk --release` | `build/app/outputs/flutter-apk/app-release.apk` |
| macOS | `flutter build macos --release` | `build/macos/Build/Products/Release/` 下的 `.app` |
| Windows | `flutter build windows --release` | `build/windows/x64/runner/Release/` |
| Linux | `flutter build linux --release` | `build/linux/x64/release/bundle/` |
| iOS 未签名应用 | `flutter build ios --release --no-codesign` | `build/ios/iphoneos/Runner.app` |
| iOS 签名 IPA | `flutter build ipa --release` | `build/ios/ipa/`，需先配置签名 |

Android release 构建默认使用调试密钥，正式分发需配置签名。[发布工作流](.github/workflows/flutter_build.yml)

### 技术栈与检查

- 界面使用 Flutter Material 3 Expressive、`go_router` 和 `duo_kit`。[界面与路由设计](docs/material-expressive.md)
- STUN／TURN 使用 Dart 套接字，ICE 使用 `flutter_webrtc`，DTLS 使用 OpenSSL。信令与回包服务使用 Go。
- 应用检查用 `flutter analyze` 和 `flutter test`，服务端在 `server/` 中运行 `go test ./...`。[检查工作流](.github/workflows/checks.yml) · [验收记录](docs/acceptance.md)

## 数据与隐私

- 诊断历史、服务器目录、检测预设和外观设置保存在本机。
- 去地址摘要保留测试时间和结论，省略地址、端口及备注。完整 JSON、CSV、日志和 PCAP 可能包含这些数据或报文内容，公开分享前请脱敏。
- 所选节点、信令服务和联测对端可以观察连接地址。自托管信令服务在内存中保存会话和探测票据。[服务端数据说明](deploy/README.md)

## 许可证

本项目采用 [GPL-3.0](LICENSE)。第三方依赖遵循各自的许可证。

## 参与贡献

提交 [Issue](https://github.com/halifox/nat/issues) 时请附上应用版本、平台、复现步骤和脱敏结果。
