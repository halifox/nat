import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:nat_tester/app/preferences.dart';
import 'package:nat_tester/protocol/stun_message.dart';
import 'package:nat_tester/protocol/stun_transport.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/value_formatters.dart';

const defaultBindingNode = 'stun:stun.l.google.com:19302';
const defaultBehaviorNode = 'stun:stun.miwifi.com:3478';

class QuickScan extends ChangeNotifier {
  QuickScan._();

  static final instance = QuickScan._();
  final _values = <String, String>{};
  final _steps = <String>[];
  Map<String, String> get values => Map.unmodifiable(_values);
  List<String> get steps => List.unmodifiable(_steps);
  var plannedSteps = const <String>[];
  int stepIndex = -1;
  bool active = false;
  bool cancelled = false;
  bool saved = false;
  String? error;
  DiagnosticRecord? record;

  Future<void> start({
    required String server,
    required String behaviorServer,
    required String label,
    required QuickFamily familyChoice,
  }) async {
    if (active) return;
    active = true;
    cancelled = false;
    saved = false;
    error = null;
    _values.clear();
    _steps.clear();
    stepIndex = -1;
    final families = [
      if (familyChoice != QuickFamily.ipv6)
        ('IPv4', InternetAddressType.IPv4, StunFamily.ipv4),
      if (familyChoice != QuickFamily.ipv4)
        ('IPv6', InternetAddressType.IPv6, StunFamily.ipv6),
    ];
    plannedSteps = List.unmodifiable([
      for (final (name, _, _) in families) ...[
        '$name · 查询基础映射',
        if (behaviorServer.isNotEmpty) '$name · 验证 NAT 映射和过滤',
      ],
    ]);
    final time = DateTime.now();
    final network = label.isEmpty ? '未命名网络' : label;
    DiagnosticRecord makeRecord() => DiagnosticRecord('一键检测', network, time, {
      ..._values,
      '地址族': familyChoice.label,
      '服务器': server,
      '行为节点': behaviorServer,
      '执行记录': steps,
    });
    record = makeRecord();
    notifyListeners();

    try {
      final before = await _interfaces();
      _values['本地地址'] = before.join('、');
      var incomplete = false;
      for (final (name, family, stunFamily) in families) {
        if (cancelled) {
          _values['$name 分类状态'] = '未执行';
          continue;
        }
        _log('$name · 查询基础映射');
        StunBindingResult? binding;
        try {
          final target = StunTarget.parse(server, null);
          if (target.transport != StunTransport.udp) {
            throw const FormatException('一键检测需要 UDP STUN 节点。');
          }
          final response = await const StunBindingClient().query(
            target,
            family: stunFamily,
            timeout: const Duration(seconds: 2),
          );
          if (response.response.bindingSuccess &&
              response.response.mapped != null) {
            binding = response;
            _values.addAll({
              '$name 可达性': ValueFormatters.formatEnum(
                NatReachability.reachable,
              ),
              '$name 响应来源': endpointText(response.source),
              '$name 公网映射': endpointText(response.response.mapped!),
              '$name 本地套接字': endpointText(response.local),
            });
          }
        } catch (failure) {
          if (failure is TimeoutException) {
            _values['$name 基础查询状态'] = '超时';
          }
          _steps.add('$name 基础查询：$failure');
        }
        if (binding == null) {
          incomplete = true;
          _values['$name 可达性'] = ValueFormatters.formatEnum(
            NatReachability.undetermined,
          );
        }

        if (cancelled || behaviorServer.isEmpty) {
          _values['$name 分类状态'] = '未执行';
          incomplete = true;
          continue;
        }
        _log('$name · 验证 NAT 映射和过滤');
        try {
          final report = await NatDetector.fromUri(
            behaviorServer,
            addressType: family,
          ).detect();
          _values.addAll({
            '$name 行为节点': report.serverEndpoint,
            '$name 映射行为': ValueFormatters.formatEnum(report.mappingBehavior),
            '$name 过滤行为': ValueFormatters.formatEnum(report.filteringBehavior),
            '$name NAT 类型': ValueFormatters.formatEnum(report.legacyNatType),
          });
          if (binding == null &&
              report.reachability == NatReachability.reachable) {
            _values.addAll({
              '$name UDP 对照': '行为节点已回复',
              '$name 公网映射': report.mappedAddress ?? '未观测到',
            });
          }
          final classification = switch (report.legacyNatType) {
            NatLegacyType.unknown
                when report.mappingBehavior == NatMappingBehavior.unsupported ||
                    report.filteringBehavior ==
                        NatFilteringBehavior.unsupported =>
              '节点不支持',
            NatLegacyType.unknown => '无充分证据',
            _ => '已分类',
          };
          _values['$name 分类状态'] = classification;
          incomplete |= classification != '已分类';
          _steps.addAll(report.warnings.map((warning) => '$name：$warning'));
        } catch (failure) {
          incomplete = true;
          _values['$name 分类状态'] = '无充分证据';
          _steps.add('$name 行为发现：$failure');
        }
        notifyListeners();
      }
      final after = await _interfaces();
      if (!listEquals(before, after)) {
        _steps.add('检测期间接口地址有变化，各项结果可能来自不同出口。');
        _values['结束时本地地址'] = after.join('、');
      }
      _values['运行状态'] = cancelled
          ? '已中止'
          : incomplete
          ? '部分完成'
          : '已结束';
      final completed = makeRecord();
      record = completed;
      await DiagnosticHistory.instance.add(completed);
      saved = true;
    } catch (failure) {
      error = '检测或保存失败：$failure';
    } finally {
      active = false;
      notifyListeners();
    }
  }

  void cancel() {
    if (!active) return;
    cancelled = true;
    notifyListeners();
  }

  void _log(String step) {
    stepIndex++;
    _steps.add(step);
    notifyListeners();
  }

  Future<List<String>> _interfaces() async {
    try {
      return (await NetworkInterface.list())
          .expand((interface) => interface.addresses)
          .map((address) => address.address)
          .toSet()
          .toList()
        ..sort();
    } on SocketException {
      return [];
    }
  }
}
