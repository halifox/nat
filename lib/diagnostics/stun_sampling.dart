import 'dart:async';
import 'dart:io';

import 'package:nat_tester/stun.dart';

Future<void> runStunSampling({
  required List<String> nodes,
  required List<int?> steps,
  required int count,
  required int delay,
  required bool padding,
  required InternetAddressType family,
  required Completer<void> stop,
  required void Function(String, List<BindingSample>) onSamples,
  required void Function(String, Object) onError,
}) async {
  await Future.wait(
    nodes.map((node) async {
      StunSamplingSession? session;
      try {
        session = await StunSamplingSession.open(node, type: family);
        for (final step in steps) {
          final label = step == null ? node : '$step 字节 PADDING';
          final samples = <BindingSample>[];
          for (var i = 0; i < count && !stop.isCompleted; i++) {
            final sample = await session.probe(
              padding: step,
              attempts: padding ? 1 : 2,
            );
            samples.add(sample);
            onSamples(label, List.unmodifiable(samples));
            if (!stop.isCompleted && (i < count - 1 || step != steps.last)) {
              final tick = Completer<void>();
              final timer = Timer(Duration(milliseconds: delay), tick.complete);
              try {
                await Future.any([tick.future, stop.future]);
              } finally {
                timer.cancel();
              }
            }
          }
        }
      } catch (error) {
        onError(node, error);
      } finally {
        await session?.close();
      }
    }),
  );
}
