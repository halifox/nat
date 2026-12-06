import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:nat_tester/app/app_router.dart';

void main() {
  runApp(const ProviderScope(child: NatTesterApp()));
}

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
  Widget build(BuildContext context) => MaterialApp.router(
    debugShowCheckedModeBanner: false,
    title: 'PureNATCheck',
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('zh'), Locale('en')],
    routerConfig: _router,
  );
}
