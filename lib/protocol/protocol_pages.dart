import 'package:nat_tester/diagnostics/diagnostic_token.dart';
import 'package:nat_tester/l10n/diagnostic_evidence_labels.dart';
import 'package:nat_tester/l10n/app_localizations.dart';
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
import 'stun_loopback.dart';

enum ProtocolTool { inspect, request, selfTest }

enum _PacketEncoding { hex, base64 }

const _client = StunBindingClient();

String _errorText(Object error) => switch (error) {
  HandshakeException() => diagnosticToken('tlsHandshakeFailed', [
    error.message,
  ]),
  SocketException() => diagnosticToken('networkError', [error.message]),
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
    final l10n = AppLocalizations.of(context)!;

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
            captureResult.value = l10n.exportedFile(filename);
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
        if (matches.isEmpty) {
          results.value = ['diagnostic.srvRecordsUnavailable'];
        }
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
          throw const FormatException('diagnostic.invalidBindingSettings');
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
                'OTHER-ADDRESS ${other == null ? 'diagnostic.notProvided' : endpointText(other)}',
                'RESPONSE-ORIGIN ${origin == null ? 'diagnostic.notProvided' : endpointText(origin)}',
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
                        ? 'diagnostic.alternateEndpointVerified'
                        : diagnosticToken('alternateStunError', [
                            alternate.response.errorCode?.toString() ?? '?',
                          ]),
                  );
                } catch (error) {
                  lines.add(
                    diagnosticToken('alternateReplyInconclusive', [
                      _errorText(error),
                    ]),
                  );
                }
              } else {
                lines.add('diagnostic.alternateEndpointUnavailable');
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
      emptySupporting: l10n.runForEvidence,
      primary: [
        WorkspaceHeader(
          capabilities ? l10n.checkStunCapabilities : l10n.observeStunResponse,
          description: capabilities
              ? l10n.stunCapabilitiesHelp
              : l10n.stunResponseHelp,
        ),
        DiagnosticPanel(
          title: capabilities ? l10n.stunCapabilities : l10n.stunBindingQuery,
          children: [
            TextField(
              controller: uri,
              enabled: !busy.value,
              decoration: InputDecoration(
                labelText: l10n.stunHostIpOrUri,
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
              decoration: InputDecoration(labelText: l10n.addressFamily),
              items: [
                for (final entry in {
                  StunFamily.automatic: l10n.automatic,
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
                title: Text(l10n.compareAllTransports),
                value: testMatrix.value,
                onChanged: busy.value
                    ? null
                    : (value) => testMatrix.value = value,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.legacyRfc3489Binding),
                value: legacy.value,
                onChanged: busy.value ? null : (value) => legacy.value = value,
              ),
            ] else
              Text(l10n.alternateEndpointHelp),
            DiagnosticColumns(
              children: [
                TextField(
                  controller: bind,
                  enabled: !busy.value,
                  decoration: InputDecoration(
                    labelText: l10n.optionalLocalBindIp,
                  ),
                ),
                _NumberField(bindPort, l10n.localPortAuto, !busy.value),
                _NumberField(timeout, l10n.timeoutMs, !busy.value),
                _NumberField(retries, l10n.udpRetries, !busy.value),
              ],
            ),
            if (!capabilities)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.captureApplicationPackets),
                subtitle: Text(l10n.captureStunPlaintextHelp),
                value: captureEnabled.value,
                onChanged: busy.value || exporting.value
                    ? null
                    : (value) => captureEnabled.value = value,
              ),
            M3EButton.filled(
              onPressed: busy.value || exporting.value ? null : run,
              icon: const Icon(Icons.play_arrow),
              label: Text(busy.value ? l10n.querying : l10n.startQuery),
            ),
          ],
        ),
        if (!capabilities)
          DiagnosticPanel(
            title: l10n.dnsSrvQuery,
            children: [
              TextField(
                controller: resolver,
                enabled: !busy.value,
                decoration: InputDecoration(
                  labelText: l10n.dnsOverHttpsEndpoint,
                  hintText: 'https://resolver.example/dns-query',
                ),
              ),
              OutlinedButton(
                onPressed: busy.value ? null : discover,
                child: Text(l10n.querySrvRecords),
              ),
              for (final match in records.value)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(localizeDiagnosticText(l10n, match.label)),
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
        if (busy.value) WorkspaceProgress(label: l10n.working),
        if (results.value.isNotEmpty)
          DiagnosticPanel(
            title: l10n.result,
            children: [
              for (final result in results.value)
                SelectableOutput(localizeDiagnosticText(l10n, result)),
              OutlinedButton.icon(
                onPressed: busy.value
                    ? null
                    : () => saveDiagnostic(
                        context,
                        capabilities ? 'stunCapabilities' : 'stunBinding',
                        {
                          'server': executedTarget.value,
                          'results': results.value,
                          'events': events.value,
                          if (captures.value.isNotEmpty)
                            'capturedPacketCount': captures.value.length,
                          'pcapFile': ?captureFile.value,
                        },
                      ),
                icon: const Icon(Icons.save_outlined),
                label: Text(l10n.saveToHistory),
              ),
            ],
          ),
        if (events.value.isNotEmpty)
          _Evidence(
            title: l10n.transactionTimeline,
            contents: events.value.join('\n'),
          ),
        if (captures.value.isNotEmpty)
          DiagnosticPanel(
            title: l10n.applicationPackets,
            children: [
              Text(l10n.capturedStunPackets(captures.value.length)),
              OutlinedButton.icon(
                onPressed: busy.value || exporting.value ? null : exportCapture,
                icon: const Icon(Icons.file_download_outlined),
                label: Text(l10n.exportPcap),
              ),
              if (captureResult.value case final saved?)
                SelectableOutput(localizeDiagnosticText(l10n, saved)),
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
    final l10n = AppLocalizations.of(context)!;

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
          throw const FormatException('diagnostic.packetInputTooLong');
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
        final evidence = await runStunLoopback(_client);
        if (context.mounted) result.value = evidence;
      } catch (error) {
        if (context.mounted) result.value = _errorText(error);
      } finally {
        if (context.mounted) busy.value = false;
      }
    }

    return WorkspacePanes(
      emptySupporting: l10n.runForEvidence,
      primary: [
        WorkspaceHeader(switch (tool) {
          ProtocolTool.inspect => l10n.decodeStunTurn,
          ProtocolTool.request => l10n.buildStunRequest,
          ProtocolTool.selfTest => l10n.localProtocolSelfTest,
        }),
        if (tool == ProtocolTool.inspect)
          DiagnosticPanel(
            title: l10n.offlinePacketInspection,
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
                decoration: InputDecoration(
                  labelText: l10n.pasteCompletePacket,
                  alignLabelWithHint: true,
                ),
              ),
              M3EButton.filled(
                onPressed: inspect,
                child: Text(l10n.decodePacket),
              ),
            ],
          ),
        if (tool == ProtocolTool.request)
          DiagnosticPanel(
            title: l10n.buildOrSendBinding,
            children: [
              TextField(
                controller: uri,
                enabled: !busy.value,
                decoration: InputDecoration(
                  labelText: l10n.stunServer,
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
                decoration: InputDecoration(labelText: l10n.optionalSoftware),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.legacyRfc3489Request),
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
                hint: Text(l10n.none),
                decoration: InputDecoration(
                  labelText: l10n.shortTermAuthentication,
                ),
                items: [
                  DropdownMenuItem(child: Text(l10n.none)),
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
                  decoration: InputDecoration(labelText: l10n.username),
                ),
                TextField(
                  controller: password,
                  enabled: !busy.value,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: InputDecoration(labelText: l10n.password),
                ),
                Text(l10n.requestCredentialHelp),
              ],
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  M3EButton.outlined(
                    onPressed: busy.value ? null : generate,
                    child: Text(l10n.generateOffline),
                  ),
                  M3EButton.filled(
                    onPressed: busy.value ? null : send,
                    child: Text(l10n.sendRequest),
                  ),
                ],
              ),
            ],
          ),
        if (tool == ProtocolTool.selfTest)
          DiagnosticPanel(
            title: l10n.localUdpLoopbackSelfTest,
            children: [
              Text(l10n.localUdpLoopbackHelp),
              M3EButton.filled(
                onPressed: busy.value ? null : selfTest,
                child: Text(l10n.startSelfTest),
              ),
            ],
          ),
      ],
      supporting: [
        if (busy.value) WorkspaceProgress(label: l10n.working),
        if (request.value case final packet?)
          _Evidence(title: l10n.requestHex, contents: hexBytes(packet)),
        if (result.value case final evidence?)
          _Evidence(title: l10n.decodedResult, contents: evidence),
        if (trace.value.isNotEmpty)
          _Evidence(
            title: l10n.transactionTimeline,
            contents: trace.value.join('\n'),
          ),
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
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return DropdownButtonFormField<StunTransport>(
      isExpanded: true,
      initialValue: value,
      hint: Text(l10n.autoFromUri),
      decoration: InputDecoration(labelText: l10n.transport),
      items: [
        DropdownMenuItem(child: Text(l10n.autoFromUri)),
        for (final transport in StunTransport.values)
          DropdownMenuItem(value: transport, child: Text(transport.label)),
      ],
      onChanged: enabled ? onChanged : null,
    );
  }
}

class _Evidence extends StatelessWidget {
  const _Evidence({required this.title, required this.contents});
  final String title;
  final String contents;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return DiagnosticPanel(
      title: title,
      children: [
        SelectableOutput(localizeDiagnosticText(l10n, contents)),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton.icon(
            onPressed: () => Clipboard.setData(
              ClipboardData(text: localizeDiagnosticText(l10n, contents)),
            ),
            icon: const Icon(Icons.copy),
            label: Text(l10n.copy),
          ),
        ),
      ],
    );
  }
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
