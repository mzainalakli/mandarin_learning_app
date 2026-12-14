import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'controllers/menu_app_controller.dart';
import 'providers/quiz_provider.dart';
import 'providers/reading_provider.dart';
import 'providers/stats_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/vocab_provider.dart';
import 'screens/main/main_screen.dart';
import 'services/database_helper.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  // Show something right away: opening the database can take a while when it
  // is created or updated, and nothing is drawn until runApp is called.
  runApp(const _Bootstrap());
}

class _Bootstrap extends StatefulWidget {
  const _Bootstrap();

  @override
  State<_Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<_Bootstrap> {
  SettingsProvider? _settings;
  VocabProvider? _vocab;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final settings = SettingsProvider();
      await settings.load();
      final vocab = VocabProvider();
      await vocab.initialize();
      if (!mounted) return;
      setState(() {
        _settings = settings;
        _vocab = vocab;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _retry() {
    setState(() => _error = null);
    _start();
  }

  @override
  Widget build(BuildContext context) {
    final vocab = _vocab;
    final settings = _settings;
    if (vocab == null || settings == null) {
      return _StartupScreen(error: _error, onRetry: _retry);
    }
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: vocab),
        ChangeNotifierProvider(create: (_) => QuizProvider()),
        ChangeNotifierProvider(create: (_) => StatsProvider()),
        ChangeNotifierProvider(create: (_) => ReadingProvider()),
        ChangeNotifierProvider(create: (_) => MenuAppController()),
        ChangeNotifierProvider.value(value: settings),
      ],
      child: const MandarinApp(),
    );
  }
}

class _StartupScreen extends StatelessWidget {
  const _StartupScreen({required this.error, required this.onRetry});

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    const crimson = Color(0xFF9D1F3C);
    ThemeData theme(Brightness b) => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: crimson, brightness: b),
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: error != null
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline, size: 48),
                      const SizedBox(height: 16),
                      const Text(
                        'Aplikasi gagal dimuat. Coba lagi.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: onRetry,
                        child: const Text('Coba lagi'),
                      ),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      ValueListenableBuilder<bool>(
                        valueListenable: DatabaseHelper.instance.isUpdating,
                        builder: (context, updating, _) => updating
                            ? const Padding(
                                padding: EdgeInsets.only(top: 24),
                                child: Text(
                                  'Sedang memperbarui database.\n'
                                  'Tunggu sebentar, ini memerlukan waktu '
                                  'beberapa saat.',
                                  textAlign: TextAlign.center,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class MandarinApp extends StatelessWidget {
  const MandarinApp({super.key});

  @override
  Widget build(BuildContext context) {
    const crimson = Color(0xFF9D1F3C);
    const jade = Color(0xFF087B68);
    final light =
        ColorScheme.fromSeed(
          seedColor: crimson,
          tertiary: jade,
          brightness: Brightness.light,
        ).copyWith(
          primary: crimson,
          secondary: jade,
          surface: const Color(0xFFFAF7F4),
          surfaceContainerHighest: const Color(0xFFF0E8E2),
          surfaceTint: crimson,
        );
    final dark =
        ColorScheme.fromSeed(
          seedColor: crimson,
          tertiary: jade,
          brightness: Brightness.dark,
        ).copyWith(
          primary: const Color(0xFFFF7C8D),
          secondary: const Color(0xFF58C2AE),
          surface: const Color(0xFF1B1817),
          surfaceContainerHighest: const Color(0xFF2A2423),
          surfaceTint: const Color(0xFFFF7C8D),
        );
    return MaterialApp(
      title: 'TOCFL Mandarin',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: _theme(light),
      darkTheme: _theme(dark),
      home: const MainScreen(),
    );
  }

  ThemeData _theme(ColorScheme colors) => ThemeData(
    colorScheme: colors,
    useMaterial3: true,
    scaffoldBackgroundColor: colors.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface.withValues(alpha: 0.92),
      surfaceTintColor: colors.surfaceTint,
      foregroundColor: colors.onSurface,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: colors.onSurface,
        fontSize: 22,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 1,
      color: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      clipBehavior: Clip.antiAlias,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: colors.primaryContainer,
      labelStyle: TextStyle(
        color: colors.onPrimaryContainer,
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.7)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.55),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: colors.primary, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    textTheme: Typography.material2021().black
        .copyWith(
          displayLarge: TextStyle(
            color: colors.onSurface,
            fontSize: 56,
            fontWeight: FontWeight.w800,
            height: 1.05,
          ),
          displayMedium: TextStyle(
            color: colors.onSurface,
            fontSize: 44,
            fontWeight: FontWeight.w800,
            height: 1.06,
          ),
          displaySmall: TextStyle(
            color: colors.onSurface,
            fontSize: 34,
            fontWeight: FontWeight.w700,
            height: 1.08,
          ),
          headlineLarge: TextStyle(
            color: colors.onSurface,
            fontSize: 30,
            fontWeight: FontWeight.w700,
          ),
          headlineMedium: TextStyle(
            color: colors.onSurface,
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
          headlineSmall: TextStyle(
            color: colors.onSurface,
            fontSize: 21,
            fontWeight: FontWeight.w700,
          ),
          titleLarge: TextStyle(
            color: colors.onSurface,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
          titleMedium: TextStyle(
            color: colors.onSurface,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          bodyLarge: TextStyle(
            color: colors.onSurface,
            fontSize: 16,
            height: 1.4,
          ),
          bodyMedium: TextStyle(
            color: colors.onSurface,
            fontSize: 14,
            height: 1.4,
          ),
          labelLarge: TextStyle(
            color: colors.onSurface,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        )
        .apply(bodyColor: colors.onSurface, displayColor: colors.onSurface),
    tabBarTheme: TabBarThemeData(
      labelColor: colors.primary,
      unselectedLabelColor: colors.onSurfaceVariant,
      indicatorColor: colors.primary,
      labelStyle: const TextStyle(fontWeight: FontWeight.w700),
      unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      tileColor: colors.surfaceContainerLowest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    ),
    dividerTheme: DividerThemeData(
      color: colors.outlineVariant.withValues(alpha: 0.4),
    ),
  );
}
