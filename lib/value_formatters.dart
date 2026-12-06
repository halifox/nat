import 'package:nat_tester/diagnostics/diagnostic_token.dart';
import 'package:nat_tester/stun.dart';

final class ValueFormatters {
  const ValueFormatters._();

  static const String unavailable = '-';

  static const Map<Type, Map<String, String>> _enumLabels =
      <Type, Map<String, String>>{
        NatReachability: <String, String>{
          'reachable': '可达',
          'udpBlocked': 'UDP 被阻断',
          'undetermined': '待判定',
        },
        NatMappingBehavior: <String, String>{
          'endpointIndependent': '端点无关型',
          'addressDependent': '地址相关型',
          'addressAndPortDependent': '地址与端口相关型',
          'unsupported': '服务端不支持',
          'undetermined': '待判定',
        },
        NatFilteringBehavior: <String, String>{
          'endpointIndependent': '端点无关型',
          'addressDependent': '地址相关型',
          'addressAndPortDependent': '地址与端口相关型',
          'unsupported': '服务端不支持',
          'undetermined': '待判定',
        },
        NatProbeStatus: <String, String>{
          'yes': '支持',
          'no': '不支持',
          'unsupported': '无法探测',
          'undetermined': '待判定',
        },
        NatCapabilitySupport: <String, String>{
          'supported': '支持',
          'unsupported': '不支持',
          'unknown': '未知',
        },
        NatLegacyType: <String, String>{
          'openInternet': '开放互联网',
          'fullCone': '完全圆锥型',
          'restrictedCone': '受限圆锥型',
          'portRestrictedCone': '端口受限圆锥型',
          'symmetric': '对称型',
          'symmetricUdpFirewall': '对称型 UDP 防火墙',
          'udpBlocked': 'UDP 被阻断',
          'unknown': '未知',
        },
      };

  static String formatEnum(Enum? value) {
    if (value == null) {
      return unavailable;
    }

    final labels = _enumLabels[value.runtimeType];
    return labels?[value.name] ?? _humanizeEnumName(value.name);
  }

  static String formatBool(bool? value) {
    if (value == null) {
      return unavailable;
    }

    return value ? '是' : '否';
  }

  static String formatValue(Object? value) => value?.toString() ?? unavailable;

  static String formatDuration(Duration? value) {
    if (value == null) {
      return unavailable;
    }

    if (value.inMilliseconds < 1000) {
      return '${value.inMilliseconds} 毫秒';
    }
    if (value.inSeconds < 60) {
      return '${value.inSeconds} 秒';
    }
    if (value.inMinutes < 60) {
      return '${value.inMinutes} 分钟';
    }

    final hours = value.inHours;
    final minutes = value.inMinutes.remainder(60);
    if (minutes == 0) {
      return '$hours 小时';
    }
    return '$hours 小时 $minutes 分钟';
  }

  static int parseInt(String raw, {required String fieldName, int min = 0}) {
    final value = int.tryParse(raw.trim());
    if (value == null) {
      throw FormatException(diagnosticToken('formatIntegerRequired', [fieldName]));
    }
    if (value < min) {
      throw FormatException(diagnosticToken('formatIntegerMinimum', [fieldName, min.toString()]));
    }
    return value;
  }

  static String requiredServerUri(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('diagnostic.stunUriRequired');
    }
    return trimmed;
  }

  static String? optionalText(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }

  static String _humanizeEnumName(String raw) {
    final words = raw
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (Match match) => '${match.group(1)} ${match.group(2)}',
        )
        .split(' ')
        .where((String segment) => segment.isNotEmpty)
        .map(
          (String segment) =>
              '${segment[0].toUpperCase()}${segment.substring(1)}',
        )
        .join(' ');

    return '$words ($raw)';
  }
}
