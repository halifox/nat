import 'dart:io';

import 'package:duo_kit/duo_kit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EDynamicColorHost, M3ETheme, M3EThemeData;
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/app_router.dart';
import 'package:nat_tester/app/preferences.dart';
import 'package:nat_tester/protocol/dtls_socket.dart';
import 'package:nat_tester/l10n/app_localizations.dart';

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

  static const _seed = Color(0xff006757);

  ThemeData _theme(Brightness brightness, Color seed) {
    final colors = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
    );
    final base = ThemeData(colorScheme: colors);
    return base.copyWith(
      scaffoldBackgroundColor: colors.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        centerTitle: false,
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: colors.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surfaceContainer,
        indicatorColor: colors.primaryContainer,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colors.surfaceContainerLow,
        indicatorColor: colors.primaryContainer,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.primary, width: 2),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FoldBridge(
    child: ListenableBuilder(
      listenable: AppPreferences.instance,
      builder: (context, _) => M3EDynamicColorHost(
        builder: (light, dark) => MaterialApp.router(
          themeMode: AppPreferences.instance.theme,
          debugShowCheckedModeBanner: false,
          title: 'NAT Toolbox',
          theme: _theme(Brightness.light, light?.primary ?? _seed),
          darkTheme: _theme(Brightness.dark, light?.primary ?? _seed),
          locale: AppPreferences.instance.language.locale,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: _router,
          builder: (context, child) => M3ETheme(
            data: M3EThemeData.fromMaterial(Theme.of(context)),
            child: child!,
          ),
        ),
      ),
    ),
  );
}
