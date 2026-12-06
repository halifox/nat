import 'package:nat_tester/diagnostics/diagnostic_token.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:nat_tester/app/preferences.dart';
import 'package:nat_tester/protocol/stun_message.dart';
import 'package:nat_tester/protocol/stun_transport.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/stun.dart';

const defaultBindingNode = 'stun:stun.l.google.com:19302';
const defaultBehaviorNode = 'stun:stun.miwifi.com:3478';

class QuickScan extends ChangeNotifier {
  QuickScan._();

  static final instance = QuickScan._();
  final _values = <String, String>{};
  final _steps = <String>[];
  Map<String, String> get values => Map.unmodifiable(_values);
  List<String> get steps => List.unmodifiable(_steps);
  var plannedSteps = const <({String family, bool behavior})>[];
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
        (family: name, behavior: false),
        if (behaviorServer.isNotEmpty) (family: name, behavior: true),
      ],
    ]);
    final time = DateTime.now();
    final network = label;
    DiagnosticRecord makeRecord() =>
        DiagnosticRecord('quickScan', network, time, {
          ..._values,
          'addressFamily': familyChoice.name,
          'server': server,
          'behaviorServer': behaviorServer,
          'steps': steps,
        });
    record = makeRecord();
    notifyListeners();

    try {
      final before = await _interfaces();
      _values['localAddresses'] = before.join('、');
      var incomplete = false;
      for (final (name, family, stunFamily) in families) {
        if (cancelled) {
          _values['$name.classificationStatus'] = 'notRun';
          continue;
        }
        _log(diagnosticToken('quickBindingStep', [name]));
        StunBindingResult? binding;
        try {
          final target = StunTarget.parse(server, null);
          if (target.transport != StunTransport.udp) {
            throw const FormatException('diagnostic.quickScanNeedsUdp');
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
              '$name.reachability': NatReachability.reachable.name,
              '$name.responseSource': endpointText(response.source),
              '$name.mappedAddress': endpointText(response.response.mapped!),
              '$name.localEndpoint': endpointText(response.local),
            });
          }
        } catch (failure) {
          if (failure is TimeoutException) {
            _values['$name.bindingStatus'] = 'timeout';
          }
          _steps.add(
            diagnosticToken('quickBindingError', [name, failure.toString()]),
          );
        }
        if (binding == null) {
          incomplete = true;
          _values['$name.reachability'] = NatReachability.undetermined.name;
        }

        if (cancelled || behaviorServer.isEmpty) {
          _values['$name.classificationStatus'] = 'notRun';
          incomplete = true;
          continue;
        }
        _log(diagnosticToken('quickBehaviorStep', [name]));
        try {
          final report = await NatDetector.fromUri(
            behaviorServer,
            addressType: family,
          ).detect();
          _values.addAll({
            '$name.behaviorServer': report.serverEndpoint,
            '$name.mappingBehavior': report.mappingBehavior.name,
            '$name.filteringBehavior': report.filteringBehavior.name,
            '$name.legacyNatType': report.legacyNatType.name,
          });
          if (binding == null &&
              report.reachability == NatReachability.reachable) {
            _values.addAll({
              '$name.udpControl': 'behaviorServerReplied',
              '$name.mappedAddress': report.mappedAddress ?? 'notObserved',
            });
          }
          final classification = switch (report.legacyNatType) {
            NatLegacyType.unknown
                when report.mappingBehavior == NatMappingBehavior.unsupported ||
                    report.filteringBehavior ==
                        NatFilteringBehavior.unsupported =>
              'nodeUnsupported',
            NatLegacyType.unknown => 'insufficientEvidence',
            _ => 'classified',
          };
          _values['$name.classificationStatus'] = classification;
          incomplete |= classification != 'classified';
          _steps.addAll(report.warnings);
        } catch (failure) {
          incomplete = true;
          _values['$name.classificationStatus'] = 'insufficientEvidence';
          _steps.add(
            diagnosticToken('quickBehaviorError', [name, failure.toString()]),
          );
        }
        notifyListeners();
      }
      final after = await _interfaces();
      if (!listEquals(before, after)) {
        _steps.add('diagnostic.quickInterfaceChanged');
        _values['finalLocalAddresses'] = after.join('、');
      }
      _values['runStatus'] = cancelled
          ? 'cancelled'
          : incomplete
          ? 'partial'
          : 'completed';
      final completed = makeRecord();
      record = completed;
      await DiagnosticHistory.instance.add(completed);
      saved = true;
    } catch (failure) {
      error = diagnosticToken('quickScanFailed', [failure.toString()]);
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
