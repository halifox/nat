import 'dart:io';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/app/preferences.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/value_formatters.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

class QuickScanPage extends StatefulWidget {
  const QuickScanPage({super.key, this.preset});

  final String? preset;

  @override
  State<QuickScanPage> createState() => _QuickScanPageState();
}

class _QuickScanPageState extends State<QuickScanPage> {
  final _server = TextEditingController(text: 'stun:stun.hot-chilli.net:3478');
  final _label = TextEditingController();
  final _scan = QuickScan.instance;
  QuickFamily _family = QuickFamily.both;

  @override
  void initState() {
    super.initState();
    final name = widget.preset;
    if (name == null) return;
    final preset = AppPreferences.instance.presets
        .where((item) => item.name == name)
        .firstOrNull;
    if (preset != null) {
      _server.text = preset.server;
      _family = preset.family;
    }
  }

  Future<void> _savePreset() async {
    final source = _server.text.trim();
    final name = _label.text.trim();
    try {
      if (name.isEmpty || source.isEmpty || source.contains('@')) {
        throw const FormatException('请填写服务器和网络备注，服务器地址不能包含凭据。');
      }
      await AppPreferences.instance.savePreset(
        QuickPreset(name, source, _family),
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('预设已保存。')));
      }
    } catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('保存失败：$failure')));
      }
    }
  }

  @override
  void dispose() {
    _server.dispose();
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _scan,
    builder: (context, child) => DiagnosticLayout(
      children: [
        DiagnosticPanel(
          title: '检测配置',
          children: [
            TextField(
              controller: _server,
              enabled: !_scan.active,
              decoration: const InputDecoration(labelText: 'STUN 服务器'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _label,
              enabled: !_scan.active,
              decoration: const InputDecoration(labelText: '网络备注（选填）'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<QuickFamily>(
              initialValue: _family,
              decoration: const InputDecoration(labelText: '地址族'),
              items: [
                for (final family in QuickFamily.values)
                  DropdownMenuItem(value: family, child: Text(family.label)),
              ],
              onChanged: _scan.active
                  ? null
                  : (family) {
                      if (family != null) setState(() => _family = family);
                    },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('开始检测'),
                  onPressed: _scan.active
                      ? null
                      : () => _scan.start(
                          _server.text.trim(),
                          _label.text.trim(),
                          _family,
                        ),
                ),
                OutlinedButton(
                  onPressed: _scan.active ? null : _savePreset,
                  child: const Text('保存预设'),
                ),
                if (_scan.active)
                  OutlinedButton(
                    onPressed: _scan.cancelled ? null : _scan.cancel,
                    child: const Text('停止后续步骤'),
                  ),
                if (_scan.saved)
                  TextButton(
                    onPressed: () => context.go('/history'),
                    child: const Text('查看历史报告'),
                  ),
              ],
            ),
          ],
        ),
        if (_scan.active) const LinearProgressIndicator(),
        if (_scan.error != null) DiagnosticError(_scan.error!),
        if (_scan.values.isNotEmpty)
          DiagnosticPanel(
            title: '检测结果',
            children: [DiagnosticValues(_scan.values)],
          ),
        if (_scan.steps.isNotEmpty)
          DiagnosticPanel(
            title: '执行记录',
            children: [for (final step in _scan.steps) SelectableOutput(step)],
          ),
      ],
    ),
  );
}

class QuickScan extends ChangeNotifier {
  QuickScan._();

  static final instance = QuickScan._();

  bool active = false;
  bool cancelled = false;
  bool saved = false;
  String? error;
  final values = <String, String>{};
  final steps = <String>[];

  Future<void> start(
    String server,
    String label,
    QuickFamily familyChoice,
  ) async {
    if (active) return;
    active = true;
    cancelled = false;
    saved = false;
    error = null;
    values.clear();
    steps.clear();
    notifyListeners();

    try {
      final before = await _interfaces();
      values['本地地址'] = before.isEmpty ? '未枚举到接口地址' : before.join('、');
      for (final (name, family) in [
        if (familyChoice != QuickFamily.ipv6)
          ('IPv4', InternetAddressType.IPv4),
        if (familyChoice != QuickFamily.ipv4)
          ('IPv6', InternetAddressType.IPv6),
      ]) {
        if (cancelled) break;
        steps.add('正在检测 $name');
        notifyListeners();
        try {
          final report = await NatDetector.fromUri(
            server,
            addressType: family,
          ).detect();
          values.addAll({
            '$name 可达性': ValueFormatters.formatEnum(report.reachability),
            '$name 服务端': report.serverEndpoint,
            '$name 本地套接字': report.localAddress,
            '$name 公网映射': report.mappedAddress ?? '未观测到映射',
            '$name 映射行为': ValueFormatters.formatEnum(report.mappingBehavior),
            '$name 过滤行为': ValueFormatters.formatEnum(report.filteringBehavior),
            '$name NAT 类型': ValueFormatters.formatEnum(report.legacyNatType),
          });
          steps.addAll(report.warnings.map((warning) => '$name：$warning'));
        } catch (failure) {
          values['$name 状态'] = '无法完成检测';
          steps.add('$name：$failure');
        }
        notifyListeners();
      }
      final after = await _interfaces();
      if (before.join(',') != after.join(',')) {
        steps.add('接口地址在检测期间发生变化，各项结果可能来自不同出口。');
        values['结束时本地地址'] = after.join('、');
      }
      values['运行状态'] = cancelled ? '已中止' : '已结束';
      await DiagnosticHistory.instance.add(
        DiagnosticRecord(
          '一键检测',
          label.isEmpty ? '未命名网络' : label,
          DateTime.now(),
          {...values, '服务器': server, '执行记录': steps.toList()},
        ),
      );
      saved = true;
    } catch (failure) {
      error = '检测或保存失败：$failure';
    } finally {
      active = false;
      notifyListeners();
    }
  }

  void cancel() {
    cancelled = true;
    notifyListeners();
  }

  Future<List<String>> _interfaces() async =>
      (await NetworkInterface.list())
          .expand((interface) => interface.addresses)
          .map((address) => address.address)
          .toSet()
          .toList()
        ..sort();
}
