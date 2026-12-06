import 'dart:convert';
import 'dart:io';

import 'package:nat_tester/widgets/workspace_panes.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/server_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../stun.dart' show defaultStunServer;
import '../widgets/diagnostic_layout.dart';
import 'stun_capture.dart';
import 'stun_discovery.dart';
import 'stun_message.dart';
import 'stun_transport.dart';

enum ProtocolTool { inspect, request, selfTest }

enum _PacketEncoding { hex, base64 }

const _client = StunBindingClient();

String _errorText(Object error) => switch (error) {
  HandshakeException() => 'TLS 握手失败：${error.message}',
  SocketException() => '网络错误：${error.message}',
  FormatException() => error.message,
  _ => error.toString(),
};

class StunToolsPage extends HookWidget {
  const StunToolsPage({
    this.capabilities = false,
    this.initialServer,
    super.key,
  });

  final bool capabilities;
  final String? initialServer;

  @override
  Widget build(BuildContext context) {
    final uri = useTextEditingController(
      text: initialServer ?? defaultStunServer,
    );
    final bind = useTextEditingController();
    final resolver = useTextEditingController();
    final bindPort = useTextEditingController(text: '0');
    final timeout = useTextEditingController(text: '4000');
    final retries = useTextEditingController(text: '2');
    final family = useState(StunFamily.automatic);
    final transport = useState<StunTransport?>(null);
    final testMatrix = useState(false);
    final legacy = useState(false);
    final busy = useState(false);
    final results = useState<List<String>>([]);
    final records = useState<List<StunSrvRecord>>([]);
    final events = useState<List<String>>([]);
    final executedTarget = useState<String?>(null);
    final captures = useState<List<StunPacketObservation>>([]);
    final captureEnabled = useState(false);
    final captureResult = useState<String?>(null);
    final exporting = useState(false);
    final captureFile = useState<String?>(null);

    Future<void> exportCapture() async {
      exporting.value = true;
      captureResult.value = null;
      try {
        final bytes = encodeStunCapture(captures.value);
        final filename =
            'nat-stun-${DateTime.now().microsecondsSinceEpoch}.pcap';
        if (Platform.isAndroid) {
          final saved = await const MethodChannel('nat_tester/reports')
              .invokeMethod<bool>('exportPacketCapture', {
                'filename': filename,
                'bytes': bytes,
              });
          if (context.mounted && saved == true) {
            captureFile.value = filename;
            captureResult.value = '已导出 $filename';
          }
        } else {
          final base = await getApplicationDocumentsDirectory();
          final directory = Directory.fromUri(
            base.uri.resolve('PureNATCheck/'),
          );
          await directory.create(recursive: true);
          final file = File.fromUri(directory.uri.resolve(filename));
          await file.writeAsBytes(bytes, flush: true);
          if (context.mounted) {
            captureFile.value = file.path;
            captureResult.value = file.path;
          }
        }
      } catch (error) {
        if (context.mounted) captureResult.value = _errorText(error);
      } finally {
        if (context.mounted) exporting.value = false;
      }
    }

    void trace(String event) {
      if (context.mounted) {
        events.value = [
          ...events.value,
          '${DateTime.now().toIso8601String()}  $event',
        ];
      }
    }

    Future<void> discover() async {
      busy.value = true;
      results.value = [];
      records.value = [];
      events.value = [];
      executedTarget.value = uri.text;
      try {
        final target = StunTarget.parse(uri.text, transport.value);
        final endpoint = Uri.parse(resolver.text.trim());
        final matches = await lookupStunSrv(
          host: target.host,
          transport: target.transport,
          resolver: endpoint,
          timeout: const Duration(seconds: 6),
        );
        if (!context.mounted) return;
        records.value = matches;
        if (matches.isEmpty) results.value = ['未找到对应的 SRV 记录。'];
      } catch (error) {
        if (context.mounted) results.value = [_errorText(error)];
      } finally {
        if (context.mounted) busy.value = false;
      }
    }

    Future<void> run() async {
      busy.value = true;
      results.value = [];
      events.value = [];
      final input = uri.text;
      executedTarget.value = input;
      captures.value = [];
      captureFile.value = null;
      captureResult.value = null;
      final capture = captureEnabled.value;
      void observe(StunPacketObservation packet) {
        if (context.mounted && captures.value.length < 80) {
          captures.value = [...captures.value, packet];
        }
      }

      final selectedFamily = family.value;
      final selectedTransport = transport.value;
      final compare = testMatrix.value;
      final useLegacy = legacy.value;
      final bindAddress = bind.text.trim();
      final sourceAddress = InternetAddress.tryParse(bindAddress);
      final port = int.tryParse(bindPort.text);
      final timeoutMs = int.tryParse(timeout.text);
      final attempts = int.tryParse(retries.text);

      try {
        if ((bindAddress.isNotEmpty && sourceAddress == null) ||
            port == null ||
            port < 0 ||
            port > 65535 ||
            timeoutMs == null ||
            timeoutMs < 100 ||
            timeoutMs > 30000 ||
            attempts == null ||
            attempts < 0 ||
            attempts > 6) {
          throw const FormatException('请输入有效的绑定地址、端口、超时和重试次数。');
        }
        final duration = Duration(milliseconds: timeoutMs);
        final transports = compare && !capabilities
            ? StunTransport.values
            : [capabilities ? StunTransport.udp : selectedTransport];
        for (final selected in transports) {
          if (!context.mounted) break;
          final target = StunTarget.parse(input, selected);
          final lines = <String>[];
          try {
            final result = await _client.query(
              target,
              family: selectedFamily,
              sourceAddress: sourceAddress,
              sourcePort: port,
              retries: attempts,
              timeout: duration,
              requestBytes: bindingRequest(legacy: useLegacy),
              trace: trace,
              observe: capture ? observe : null,
            );
            lines.add(result.summary());
            if (capabilities && result.response.bindingSuccess) {
              final other = result.response.address(0x802c);
              final origin = result.response.address(0x802b);
              lines.addAll([
                'OTHER-ADDRESS ${other == null ? '未提供' : endpointText(other)}',
                'RESPONSE-ORIGIN ${origin == null ? '未提供' : endpointText(origin)}',
              ]);
              if (other != null &&
                  other.address != result.source.address &&
                  other.port != result.source.port) {
                final requestTarget = StunTarget(
                  result.source.address.address,
                  result.source.port,
                  StunTransport.udp,
                );
                try {
                  final alternate = await _client.query(
                    requestTarget,
                    family: selectedFamily,
                    sourceAddress: sourceAddress,
                    sourcePort: port,
                    retries: attempts,
                    timeout: duration,
                    requestBytes: bindingRequest(
                      changeIp: true,
                      changePort: true,
                    ),
                    responseFrom: other,
                    trace: trace,
                  );
                  lines.add(
                    alternate.response.bindingSuccess
                        ? '已收到备用 IP 和备用端口发出的匹配成功响应。'
                        : '备用来源返回 STUN 错误 ${alternate.response.errorCode ?? '未知'}。',
                  );
                } catch (error) {
                  lines.add('备用来源回包无法判定：${_errorText(error)}');
                }
              } else {
                lines.add('没有可验证的不同 IP 与不同端口组合。');
              }
            }
          } catch (error) {
            lines.add('${target.transport.label} · ${_errorText(error)}');
          }
          if (context.mounted) {
            results.value = [...results.value, lines.join('\n')];
          }
        }
      } catch (error) {
        if (context.mounted) results.value = [_errorText(error)];
      } finally {
        if (context.mounted) busy.value = false;
      }
    }

    return WorkspacePanes(
      emptySupporting: '运行后在此查看结果与证据。',
      primary: [
        WorkspaceHeader(
          capabilities ? '检查 STUN 节点能力' : '观察 STUN 响应',
          description: capabilities
              ? '核对节点能否提供 NAT 行为发现需要的属性与备用端点。'
              : '发送 Binding 请求，核对响应来源与映射。',
        ),
        DiagnosticPanel(
          title: capabilities ? 'STUN 节点能力' : 'STUN Binding 查询',
          children: [
            TextField(
              controller: uri,
              enabled: !busy.value,
              decoration: InputDecoration(
                labelText: '服务器主机、IP 或 STUN URI',
                suffixIcon: ServerPicker(
                  kinds: {NodeKind.stun, NodeKind.behavior},
                  controller: uri,
                  enabled: !busy.value,
                ),
              ),
            ),
            DropdownButtonFormField<StunFamily>(
              isExpanded: true,
              initialValue: family.value,
              decoration: const InputDecoration(labelText: '地址族'),
              items: [
                for (final entry in const {
                  StunFamily.automatic: '自动',
                  StunFamily.ipv4: 'IPv4',
                  StunFamily.ipv6: 'IPv6',
                }.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: busy.value ? null : (value) => family.value = value!,
            ),
            if (!capabilities) ...[
              _TransportField(
                value: transport.value,
                enabled: !busy.value && !testMatrix.value,
                onChanged: (value) => transport.value = value,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('比较所有传输'),
                value: testMatrix.value,
                onChanged: busy.value
                    ? null
                    : (value) => testMatrix.value = value,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('旧式 RFC 3489 Binding'),
                value: legacy.value,
                onChanged: busy.value ? null : (value) => legacy.value = value,
              ),
            ] else
              const Text('先观察服务器声明，再验证请求能否从不同 IP 和端口收到回包。超时属于无法判定。'),
            DiagnosticColumns(
              children: [
                TextField(
                  controller: bind,
                  enabled: !busy.value,
                  decoration: const InputDecoration(labelText: '本地绑定 IP（可选）'),
                ),
                _NumberField(bindPort, '本地端口（0 自动）', !busy.value),
                _NumberField(timeout, '超时（毫秒）', !busy.value),
                _NumberField(retries, 'UDP 重试次数', !busy.value),
              ],
            ),
            if (!capabilities)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('记录应用报文'),
                subtitle: const Text('仅记录此次 STUN 查询的明文报文。'),
                value: captureEnabled.value,
                onChanged: busy.value || exporting.value
                    ? null
                    : (value) => captureEnabled.value = value,
              ),
            M3EButton.filled(
              onPressed: busy.value || exporting.value ? null : run,
              icon: const Icon(Icons.play_arrow),
              label: Text(busy.value ? '正在查询' : '开始查询'),
            ),
          ],
        ),
        if (!capabilities)
          DiagnosticPanel(
            title: 'DNS SRV 查询',
            children: [
              TextField(
                controller: resolver,
                enabled: !busy.value,
                decoration: const InputDecoration(
                  labelText: 'DNS-over-HTTPS 端点',
                  hintText: 'https://resolver.example/dns-query',
                ),
              ),
              OutlinedButton(
                onPressed: busy.value ? null : discover,
                child: const Text('查询当前域名的 SRV 记录'),
              ),
              for (final match in records.value)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(match.label),
                  trailing: const Icon(Icons.arrow_upward),
                  onTap: busy.value
                      ? null
                      : () {
                          final selected = StunTarget.parse(
                            uri.text,
                            transport.value,
                          );
                          transport.value = selected.transport;
                          uri.text = match.authority;
                        },
                ),
            ],
          ),
      ],
      supporting: [
        if (busy.value) const WorkspaceProgress(label: '正在处理'),
        if (results.value.isNotEmpty)
          DiagnosticPanel(
            title: '结果',
            children: [
              for (final result in results.value) SelectableOutput(result),
              OutlinedButton.icon(
                onPressed: busy.value
                    ? null
                    : () => saveDiagnostic(
                        context,
                        capabilities ? 'STUN 节点能力' : 'STUN Binding 查询',
                        {
                          '服务器': executedTarget.value,
                          '结果': results.value,
                          '事件': events.value,
                          if (captures.value.isNotEmpty)
                            '已记录报文数': captures.value.length,
                          'PCAP 文件': ?captureFile.value,
                        },
                      ),
                icon: const Icon(Icons.save_outlined),
                label: const Text('保存到历史'),
              ),
            ],
          ),
        if (events.value.isNotEmpty)
          _Evidence(title: '事务时间线', contents: events.value.join('\n')),
        if (captures.value.isNotEmpty)
          DiagnosticPanel(
            title: '应用报文',
            children: [
              Text('已记录 ${captures.value.length} 个 STUN 应用报文。'),
              OutlinedButton.icon(
                onPressed: busy.value || exporting.value ? null : exportCapture,
                icon: const Icon(Icons.file_download_outlined),
                label: const Text('导出 PCAP'),
              ),
              if (captureResult.value case final saved?)
                SelectableOutput(saved),
            ],
          ),
      ],
    );
  }
}

class ProtocolToolsPage extends HookWidget {
  const ProtocolToolsPage({this.tool = ProtocolTool.inspect, super.key});

  final ProtocolTool tool;

  @override
  Widget build(BuildContext context) {
    final editor = useTextEditingController();
    final uri = useTextEditingController(text: defaultStunServer);
    final software = useTextEditingController();
    final username = useTextEditingController();
    final password = useTextEditingController();
    final integrity = useState<StunIntegrity?>(null);
    final encoding = useState(_PacketEncoding.hex);
    final transport = useState<StunTransport?>(null);
    final fingerprint = useState(true);
    final legacy = useState(false);
    final busy = useState(false);
    final result = useState<String?>(null);
    final request = useState<Uint8List?>(null);
    final trace = useState<List<String>>([]);

    void inspect() {
      try {
        if (editor.text.length > 262144) {
          throw const FormatException('输入过长，每次解析一个 STUN 或 TURN 报文。');
        }
        final data = encoding.value == _PacketEncoding.hex
            ? decodeHex(editor.text)
            : base64.decode(editor.text.replaceAll(RegExp(r'\s'), ''));
        result.value = inspectProtocolPacket(data);
      } catch (error) {
        result.value = _errorText(error);
      }
    }

    Uint8List buildRequest(StunShortTermCredentials? credentials) =>
        bindingRequest(
          software: software.text,
          legacy: legacy.value,
          fingerprint: fingerprint.value,
          credentials: credentials,
        );

    StunShortTermCredentials? activeCredentials() {
      final algorithm = integrity.value;
      return algorithm == null
          ? null
          : StunShortTermCredentials(username.text, password.text, algorithm);
    }

    void generate() {
      try {
        final credentials = activeCredentials();
        final packet = buildRequest(credentials);
        request.value = credentials == null ? packet : null;
        result.value = StunMessage.decode(packet).summary();
      } catch (error) {
        request.value = null;
        result.value = _errorText(error);
      }
    }

    Future<void> send() async {
      busy.value = true;
      result.value = null;
      trace.value = [];
      try {
        final target = StunTarget.parse(uri.text, transport.value);
        final credentials = activeCredentials();
        final packet = buildRequest(credentials);
        request.value = credentials == null ? packet : null;
        final response = await _client.query(
          target,
          requestBytes: packet,
          credentials: credentials,
          trace: (event) {
            if (context.mounted) trace.value = [...trace.value, event];
          },
        );
        if (context.mounted) result.value = response.summary();
      } catch (error) {
        if (context.mounted) result.value = _errorText(error);
      } finally {
        if (context.mounted) busy.value = false;
      }
    }

    Future<void> selfTest() async {
      busy.value = true;
      result.value = null;
      try {
        final evidence = await _runLoopback();
        if (context.mounted) result.value = evidence;
      } catch (error) {
        if (context.mounted) result.value = _errorText(error);
      } finally {
        if (context.mounted) busy.value = false;
      }
    }

    return WorkspacePanes(
      emptySupporting: '运行后在此查看结果与证据。',
      primary: [
        WorkspaceHeader(switch (tool) {
          ProtocolTool.inspect => '解码 STUN／TURN 报文',
          ProtocolTool.request => '构造 STUN 请求',
          ProtocolTool.selfTest => '本机协议自检',
        }),
        if (tool == ProtocolTool.inspect)
          DiagnosticPanel(
            title: '离线报文解析',
            children: [
              SegmentedButton<_PacketEncoding>(
                segments: const [
                  ButtonSegment(value: _PacketEncoding.hex, label: Text('Hex')),
                  ButtonSegment(
                    value: _PacketEncoding.base64,
                    label: Text('Base64'),
                  ),
                ],
                selected: {encoding.value},
                onSelectionChanged: (value) => encoding.value = value.first,
              ),
              TextField(
                controller: editor,
                minLines: 4,
                maxLines: 9,
                decoration: const InputDecoration(
                  labelText: '粘贴完整报文',
                  alignLabelWithHint: true,
                ),
              ),
              M3EButton.filled(onPressed: inspect, child: const Text('解析')),
            ],
          ),
        if (tool == ProtocolTool.request)
          DiagnosticPanel(
            title: '生成或发送 Binding',
            children: [
              TextField(
                controller: uri,
                enabled: !busy.value,
                decoration: InputDecoration(
                  labelText: 'STUN 服务器',
                  suffixIcon: ServerPicker(
                    controller: uri,
                    kinds: const {NodeKind.stun, NodeKind.behavior},
                    enabled: !busy.value,
                  ),
                ),
              ),
              _TransportField(
                value: transport.value,
                enabled: !busy.value,
                onChanged: (value) => transport.value = value,
              ),
              TextField(
                controller: software,
                enabled: !busy.value,
                decoration: const InputDecoration(labelText: 'SOFTWARE（可选）'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('旧式 RFC 3489 请求'),
                value: legacy.value,
                onChanged: busy.value || integrity.value != null
                    ? null
                    : (value) => legacy.value = value,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('FINGERPRINT'),
                value: fingerprint.value && !legacy.value,
                onChanged: busy.value || legacy.value
                    ? null
                    : (value) => fingerprint.value = value,
              ),
              DropdownButtonFormField<StunIntegrity>(
                isExpanded: true,
                initialValue: integrity.value,
                hint: const Text('无'),
                decoration: const InputDecoration(labelText: '短期凭据认证'),
                items: [
                  const DropdownMenuItem(child: Text('无')),
                  for (final algorithm in StunIntegrity.values)
                    DropdownMenuItem(
                      value: algorithm,
                      child: Text(algorithm.label),
                    ),
                ],
                onChanged: busy.value
                    ? null
                    : (value) {
                        integrity.value = value;
                        if (value != null) {
                          legacy.value = false;
                          request.value = null;
                        }
                      },
              ),
              if (integrity.value != null) ...[
                TextField(
                  controller: username,
                  enabled: !busy.value,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: '用户名'),
                ),
                TextField(
                  controller: password,
                  enabled: !busy.value,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: '密码'),
                ),
                const Text('凭据只用于当前请求。已认证报文的原始内容不会显示或导出。'),
              ],
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  M3EButton.outlined(
                    onPressed: busy.value ? null : generate,
                    child: const Text('离线生成'),
                  ),
                  M3EButton.filled(
                    onPressed: busy.value ? null : send,
                    child: const Text('发送请求'),
                  ),
                ],
              ),
            ],
          ),
        if (tool == ProtocolTool.selfTest)
          DiagnosticPanel(
            title: '本地 UDP 回环自检',
            children: [
              const Text('在本机回环地址启动临时 STUN 响应器，验证请求、事务匹配和映射地址解析。'),
              M3EButton.filled(
                onPressed: busy.value ? null : selfTest,
                child: const Text('开始自检'),
              ),
            ],
          ),
      ],
      supporting: [
        if (busy.value) const WorkspaceProgress(label: '正在处理'),
        if (request.value case final packet?)
          _Evidence(title: '请求报文 Hex', contents: hexBytes(packet)),
        if (result.value case final evidence?)
          _Evidence(title: '解析结果', contents: evidence),
        if (trace.value.isNotEmpty)
          _Evidence(title: '事务时间线', contents: trace.value.join('\n')),
      ],
    );
  }
}

class _TransportField extends StatelessWidget {
  const _TransportField({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final StunTransport? value;
  final bool enabled;
  final ValueChanged<StunTransport?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<StunTransport>(
    isExpanded: true,
    initialValue: value,
    hint: const Text('根据 URI 自动选择'),
    decoration: const InputDecoration(labelText: '传输'),
    items: [
      const DropdownMenuItem(child: Text('根据 URI 自动选择')),
      for (final transport in StunTransport.values)
        DropdownMenuItem(value: transport, child: Text(transport.label)),
    ],
    onChanged: enabled ? onChanged : null,
  );
}

class _Evidence extends StatelessWidget {
  const _Evidence({required this.title, required this.contents});
  final String title;
  final String contents;

  @override
  Widget build(BuildContext context) => DiagnosticPanel(
    title: title,
    children: [
      SelectableOutput(contents),
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: TextButton.icon(
          onPressed: () => Clipboard.setData(ClipboardData(text: contents)),
          icon: const Icon(Icons.copy),
          label: const Text('复制'),
        ),
      ),
    ],
  );
}

class _NumberField extends StatelessWidget {
  const _NumberField(this.controller, this.label, this.enabled);

  final TextEditingController controller;
  final String label;
  final bool enabled;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    enabled: enabled,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(labelText: label),
  );
}

Future<String> _runLoopback() async {
  final ip = InternetAddress.loopbackIPv4;
  final server = await RawDatagramSocket.bind(ip, 0);
  final subscription = server.listen((event) {
    if (event != RawSocketEvent.read) return;
    final packet = server.receive();
    if (packet == null) return;
    final request = StunMessage.decode(packet.data);
    if (!request.modern || request.type != 0x0001) return;
    final response = Uint8List(32);
    final data = ByteData.sublistView(response)
      ..setUint16(0, 0x0101)
      ..setUint16(2, 12)
      ..setUint32(4, stunCookie)
      ..setUint16(20, 0x0020)
      ..setUint16(22, 8)
      ..setUint8(25, 1)
      ..setUint16(26, packet.port ^ (stunCookie >> 16));
    response.setRange(8, 20, request.transaction);
    for (var i = 0; i < 4; i++) {
      data.setUint8(28 + i, packet.address.rawAddress[i] ^ response[4 + i]);
    }
    server.send(response, packet.address, packet.port);
  });
  try {
    final result = await _client.query(
      StunTarget(ip.address, server.port, StunTransport.udp),
      family: StunFamily.ipv4,
      sourceAddress: ip,
      timeout: const Duration(seconds: 2),
    );
    if (result.response.mapped != result.local) {
      throw StateError('自检未能验证映射地址与本地端点一致。');
    }
    return '回环自检通过\n${result.summary()}';
  } finally {
    await subscription.cancel();
    server.close();
  }
}
