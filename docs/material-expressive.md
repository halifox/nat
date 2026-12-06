# NAT Toolbox 界面设计

## 设计依据

| Material 与 Flutter 指南 | NAT Toolbox 的选择 |
| --- | --- |
| 用颜色、形状、大小、动效和容器引导注意力。强调字体用于区分重要信息。 | 首次打开突显诊断入口，结束后以地址族和 UDP 回应为阅读起点。日志和包内容采用普通或等宽字体，按需展开。沿用浅色、深色与系统外观。 |
| 使用语义化颜色角色，将内容颜色与对应背景配对。交互状态须有焦点、悬停、按下及禁用反馈。 | 主强调色用在当前导航、开始操作和已经观察到回复的状态。不可判定、停止、超时和节点限制均以不同文案和图标表达。标准 Material 控件提供键盘、触控和状态反馈。 |
| 按当前窗口空间选择导航栏或导航轨，可以用辅助区承载次要信息。改变构图时保留正在查看的数据和表单。 | 窗口宽度 780 逻辑像素以下用五项底部导航。桌面使用导航轨，1080 起展开标签。内容达到相应宽度时，诊断和工具的证据进入辅助区。手机按诊断、证据和后续动作的阅读顺序排列，开始、停止或复制可在底部触达。 |
| 强调动效用于有意义的反馈。阅读密集的操作采用克制的变化，并尊重系统动效偏好。 | 运行时只在状态变化和进度处用动效。减少动态效果时将 Expressive 波形换为静态状态。步骤、等待阶段和结果始终有文字。 |
| 自适应输入涉及焦点顺序、键盘、鼠标、触控、文本缩放和语义。 | 桌面支持 Tab 与 Command 或 Control 加 1–5。采用标准触控目标。动态状态使用语义实时区域。日志、端点和摘要使用可选文本。 |
| Flutter 架构建议将界面与数据职责分开，保持单一数据来源。 | 保留 GoRouter 的分支栈、现有节点目录、预设、报告存储和探测实现。报告结论由记录中的已知字段导出。新增地址族和超时字段可以缺省，历史记录无需迁移。 |

- [Google Design 的 Material 3 Expressive 研究](https://design.google/library/expressive-material-design-google-research)
- [Material 颜色角色、字体强调、形状和交互状态](https://developer.android.com/develop/ui/compose/designsystems/material3)
- [Material 3 MotionScheme](https://developer.android.com/reference/kotlin/androidx/compose/material3/MotionScheme)
- [Google 自适应布局](https://developer.android.com/develop/adaptive-apps/guides/canonical-layouts)
- [Flutter 自适应设计](https://docs.flutter.dev/ui/adaptive-responsive)
- [Flutter 输入与可访问性](https://docs.flutter.dev/ui/adaptive-responsive/input)
- [Flutter 应用架构](https://docs.flutter.dev/app-architecture/guide)
- [material_3_expressive 的 Dart API](https://pub.dev/documentation/material_3_expressive/1.2.4/material_3_expressive/)
- [社区参考索引](https://github.com/abhixv/google-m3-expressive-design-skill/tree/main/skills/m3-expressive)

## 原型决策

交互原型比较主工作区配辅助区和单列引导式两种构图。桌面使用前者，使最近报告、当前结果或技术证据靠近主任务。手机保留引导式阅读顺序并增加底部主操作。原型使用模拟结果，在浏览器宽度 360、390、630、844、1000、1320 的抽查中检查无横向溢出，并走查五个目的地、目录工具入口、联测邀请、五种诊断结局、复制与报告对比。原型在生产路由之外运行。

应用使用 Flutter 3.50.1、Dart 3.14.0 和仓库锁定的 `material_3_expressive 1.2.4`。主题桥接使用 `M3EThemeData.fromMaterial`，主要诊断操作使用 `M3EButton.filled`，等待反馈使用 `M3EProgressIndicator.linearWavy`。导航、表单、文本选择与对话框使用 Flutter Material。动态颜色保留插件提供的调色板与应用种子色回退。路径字符串中的 IPv6、节点、日志和 SSID 仍可在技术报告中核对。

## 页面和入口去向

| 旧入口或功能 | 实际去向 | 数据和状态 |
| --- | --- | --- |
| `/` 概览、`/tools/quick?preset=…` 一键检测 | 诊断首页、同一套预设工作区 | 首次可直接开始。节点、地址族、备注及预设按需展开。运行任务继续出现在首页。 |
| `/diagnostics/run/:id` | 运行与诊断结论 | 计划步骤和当前步骤、停止、分地址族结论、技术证据、针对结果的后续入口。停止后不发起后续步骤，已在途的步骤按原有超时返回。 |
| `/network`、`/tools/network`、`/tools/paths` | 网络接口、旧目录、`/tools/paths/dual-stack` | IPv4、IPv6、DNS64 和 NAT64 观测保留在双栈工具。 |
| `/tools`、`/tools/stun`、`/tools/stun/capabilities` | 按问题组织的工具目录、STUN 查询和节点能力工作区 | 保留本地绑定、传输、DNS SRV、RFC 3489 兼容和应用报文记录。 |
| `/nodes`、`/padding`、`/tools/udp` | `/tools/sampling`、`/tools/udp-size`、旧 UDP 子目录 | 支持比较多个节点、运行和停止采样、大小阶梯、保存统计和样本。 |
| `/nat`、`/tools/nat/{alg,mapping,filtering}` | `/tools/nat` | 原参数与运行、可达性、映射、过滤、扩展能力和日志。窄屏高级参数保留独立编辑页。 |
| `/tools/nat/{topology,port-allocation,lifetime,hairpin,port-mapping}` | 分别保留原路由 | 拓扑、端口分配、存活时间、回环、PCP／NAT-PMP／UPnP IGD。 |
| `/turn`、`/tools/turn/{transports,lifecycle,loopback}` | `/tools/turn` 与原专项路由 | 查询、传输矩阵、生命周期、UDP 回环、凭据和实际数据结果。 |
| `/tools/protocol`、`/tools/protocol/{inspect,request,self-test}` | 兼容入口及协议工作区 | Hex／Base64 解析、生成和发送 Binding、本机 UDP 自检，报文、解析和事件分区显示。 |
| `/sessions`、`/sessions/{new,join,:sessionId}`、`purenat://join?…` | 双端联测入口及创建／加入会话 | 邀请链接、短码和 QR 保留。连接、等待对端、验证数据和关闭状态独立展示。候选对用于显示选路，收到匹配探测回执用于验证往返。 |
| `/direct`、`/tools/nat/inbound`、`/tools/nat/controlled-echo` | `/sessions/direct`、`/sessions/inbound`、`/sessions/echo` | 手工测试码、监听／验证角色、一次性邀请、受控发送和实际接收证据。 |
| `/history` 及子路由、`/reports` | `/reports` 及 `/reports/{import,compare,:reportId}` | 点记录看详情，勾选两份比较，按时间正向显示变化和测试条件。复制去地址摘要，导入和导出 JSON，支持 CSV 和原始证据。已有 PCAP 显示文件位置，生成和导出仍在 STUN 工具。 |
| `/settings`、`/servers`、`/settings/{servers,presets,permissions}` | 设置及原子页，`/servers` 重定向到 `/settings/servers` | 外观单选、目录新增编辑收藏、节点导入和复制、在工具中打开、预设应用及移除、权限说明。支持直接从实际工具选择节点。 |

旧路由重定向沿用原有查询参数和邀请解析。报告中的用户自填内容、端点和原始事件仍跟随完整证据。可复制的工单摘要只读已知状态和已观测标志。

## 2026-12-06 验收记录

- 静态分析无问题。Flutter 回归通过 55 项，包含本机协议夹具、路由兼容、邀请进入加入表单、历史记录、去地址摘要与窗口切换时保留草稿。
- 布局专项覆盖 41 条路由和六组窗口条件，包括 360 × 780 手机竖屏、844 × 390 手机横屏、690 × 720 窄窗口、1080 × 780 普通窗口、1536 × 900 深色宽窗口、390 × 800 深色与两倍文字。另检查长 IPv6 地址、45 行可选择日志、键盘切换和减少动态效果时的语义状态。
- macOS 原生调试应用与 iPhone Duo 模拟器（iOS 27.2）分别运行了同一条诊断到分享链路。真实 UDP 数据报发往本机夹具，夹具返回可验证的 Binding 回复和保留地址段中的映射。应用生成部分完成的历史报告，复制出的摘要保留结论且省略端点及网络备注。分享提示显示期间，底部复制按钮仍可操作。
- 桌面和手机分别记录首页、当前步骤、结论、复制成功、深色报告和工具目录。macOS 使用系统强调色，iOS 模拟器使用应用回退色。
- macOS 生成 universal Release 包，包含 arm64 与 x86_64。重新封装后经深度签名校验，并从解压后的应用包启动。发布包使用本地 ad-hoc 签名。
- 移动真机、Android、Windows、Linux 和 Intel Mac 的运行仍待验收。VoiceOver／TalkBack 全程操作仍待走查。外部网关、真实 NAT64 和跨网传输环境沿用本轮约定范围。

端到端用例由 [diagnostic_journey_test.dart](../integration_test/diagnostic_journey_test.dart) 提供。可运行 `flutter test integration_test/diagnostic_journey_test.dart -d <设备 ID>`。桌面截图驱动可通过 `flutter drive --debug --driver integration_test/diagnostic_journey_driver.dart --target integration_test/diagnostic_journey_test.dart -d macos` 调用。iOS 模拟器可追加 `--dart-define=NAT_UI_FRAME_FILES=true`，在测试结束前从输出路径取走图片。
