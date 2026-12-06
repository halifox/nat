import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:nat_tester/app/app_router.dart';
import 'package:nat_tester/app/preferences.dart';
import 'package:nat_tester/protocol/dtls_socket.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) {
    Future<List<Uint8List>>? roots;
    VerifiedDtlsSocket.platformSystemRoots = () =>
        roots ??= _androidSystemRoots();
  }
  try {
    await AppPreferences.instance.load();
  } catch (error) {
    debugPrint('Unable to load settings: $error');
  }
  runApp(const ProviderScope(child: NatTesterApp()));
}

Future<List<Uint8List>> _androidSystemRoots() async =>
    await const MethodChannel(
      'nat_tester/trust',
    ).invokeListMethod<Uint8List>('systemRoots') ??
    const [];

class NatTesterApp extends StatefulWidget {
  const NatTesterApp({super.key});

  @override
  State<NatTesterApp> createState() => _NatTesterAppState();
}

class _NatTesterAppState extends State<NatTesterApp> {
  final _router = createAppRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xff007c70),
      brightness: brightness,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppPreferences.instance,
    builder: (context, _) => MaterialApp.router(
      themeMode: AppPreferences.instance.theme,
      debugShowCheckedModeBanner: false,
      title: 'PureNATCheck',
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('zh'), Locale('en')],
      routerConfig: _router,
    ),
  );
}
