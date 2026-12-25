import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:isar_community/isar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auto_backup.dart';
import 'json_backup.dart';
import 'models.dart';
import 'voice_entry.dart';
import 'pages_accounts.dart';
import 'pages_home.dart';
import 'pages_transactions.dart';
import 'pages_settings.dart';
import 'state.dart';
import 'icons.dart';
import 'widgets.dart';

/// Headless entrypoint for the nightly 11:55 PM auto backup (v1.0.4).
/// Started by AutoBackupService (foreground service) from the alarm
/// receiver, app closed or open. Writes the same JSON as manual
/// Create JSON backup. Paths come from prefs saved by the UI, so no
/// path_provider is needed in the background engine. On any failure
/// it simply exits; the Dart catch-up on next app open retries and
/// names the file for the missed slot. Never deletes old backups.
@pragma('vm:entry-point')
Future<void> autoBackupMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.shawon.monei/auto_backup_bg');
  Isar? db;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    if (!(prefs.getBool('feat_auto_backup') ?? true)) return;
    final dbPath = prefs.getString('auto_backup_db_path');
    final destPath = prefs.getString('auto_backup_dir');
    if (dbPath == null || destPath == null) return;
    if (!await File(dbPath).exists()) return;
    final dbDir = File(dbPath).parent;
    db = Isar.getInstance('xpense-db') ??
        await Isar.open(kSchemas, directory: dbDir.path, name: 'xpense-db');
    final users = await db.users.where().findAll();
    final text = JsonBackup.encodeToString(
      accounts: await db.accounts.where().findAll(),
      categories: await db.categorys.where().findAll(),
      transactions: await db.transactions.where().findAll(),
      transfers: await db.transfers.where().findAll(),
      budgets: await db.budgets.where().findAll(),
      user: users.isEmpty ? null : users.first,
    );
    JsonBackup.decodeAndValidate(text);
    final now = DateTime.now();
    await performAutoBackup(
        jsonText: text, destDir: Directory(destPath), day: now);
    await prefs.setInt('last_auto_backup_ms', now.millisecondsSinceEpoch);
  } catch (_) {
    // Best effort; catch-up on next app open covers a missed slot.
  } finally {
    try { await channel.invokeMethod('done'); } catch (_) {}
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await XFonts.loadSaved();
  runApp(const MoneiApp());
}

ThemeData xTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final cs = dark
      ? ColorScheme.dark(
          primary: XColors.periwinkle, onPrimary: XColors.onPeriwinkle,
          secondary: XColors.deepBlue, onSecondary: Colors.white,
          surface: Colors.black, onSurface: Colors.white,
          surfaceContainer: XColors.cardGrey,
          surfaceContainerHigh: XColors.cardGrey,
          surfaceContainerHighest: XColors.cardGrey,
          outline: XColors.inputBorder, error: const Color(0xFFFF8A80))
      : ColorScheme.light(
          primary: XColors.lightCardBlue, onPrimary: Colors.white,
          secondary: XColors.lightFab, onSecondary: XColors.onPeriwinkle,
          surface: Colors.white, onSurface: const Color(0xFF0C1B38),
          surfaceContainer: const Color(0xFFF0F2F8),
          outline: const Color(0xFFB9C4DC));
  return ThemeData(useMaterial3: true, colorScheme: cs, fontFamily: XFonts.base,
    scaffoldBackgroundColor: dark ? Colors.black : Colors.white,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? Colors.black : Colors.white,
      foregroundColor: dark ? Colors.white : XColors.headerNavy,
      elevation: 0, scrolledUnderElevation: 0, centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: XFonts.heading, fontFamilyFallback: [XFonts.base], fontSize: 18, fontWeight: FontWeight.w500,
          color: dark ? XColors.labelBlue : XColors.headerNavy)),
    bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: dark ? const Color(0xFF0A0F1E) : Colors.white),
    dialogTheme: DialogThemeData(
        backgroundColor: dark ? const Color(0xFF0A0F1E) : Colors.white),
    snackBarTheme: const SnackBarThemeData(backgroundColor: XColors.headerNavy,
        contentTextStyle: TextStyle(color: Colors.white)),
    chipTheme: ChipThemeData(
      backgroundColor: dark ? XColors.iconCircle : const Color(0xFFDCE6FF),
      labelStyle: TextStyle(color: dark ? XColors.periwinkle : XColors.onPeriwinkle),
      side: BorderSide.none, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    dividerColor: dark ? const Color(0xFF2A2E3A) : const Color(0xFFD5DBEA),
  );
}


class MoneiApp extends StatefulWidget {
  const MoneiApp({super.key});
  @override State<MoneiApp> createState() => _MoneiAppState();
}
class _MoneiAppState extends State<MoneiApp> {
  final state = AppState();
  bool _precached = false;
  @override void initState() { super.initState(); state.init(); }
  @override Widget build(BuildContext context) {
    return AnimatedBuilder(animation: Listenable.merge([state, XFonts.rev]), builder: (context, _) {
      if (state.loaded && !_precached) {
        _precached = true;
        precacheSvgIcons([
          for (final c in state.categories) c.icon,
          for (final a in state.accounts) a.icon,
          'wallet', 'profile-circle',
        ]);
      }
      final themeName = state.user?.theme ?? 'system';
      return MaterialApp(title: 'Monei', debugShowCheckedModeBanner: false,
        theme: xTheme(Brightness.light), darkTheme: xTheme(Brightness.dark),
        themeMode: themeName == 'light' ? ThemeMode.light
            : themeName == 'dark' ? ThemeMode.dark : ThemeMode.system,
        home: !state.loaded
            ? const MoneiSplash()
            : state.needsSetup ? OnboardingPage(state) : HomeShell(state));
    });
  }
}

class HomeShell extends StatefulWidget {
  final AppState state; const HomeShell(this.state, {super.key});
  @override State<HomeShell> createState() => _HomeShellState();
}
class _HomeShellState extends State<HomeShell> {
  int index = 0;
  static const _widgetChannel = MethodChannel('com.shawon.monei/widget');
  @override void initState() {
    super.initState();
    _widgetChannel.setMethodCallHandler((call) async {
      if (call.method == 'openAction' && mounted) {
        _widgetAction(call.arguments as String?);
      }
    });
    _widgetChannel.invokeMethod<String>('initialAction').then((v) {
      if (v != null && mounted) _widgetAction(v);
    }).catchError((_) => null);
  }
  void _widgetAction(String? action) {
    final s = widget.state;
    switch (action) {
      case 'voice':
        startVoiceEntry(context, s);
      case 'expense':
        Navigator.push(context, MaterialPageRoute(
            builder: (_) => AddTransactionPage(s, presetType: 'expense')));
      case 'income':
        Navigator.push(context, MaterialPageRoute(
            builder: (_) => AddTransactionPage(s, presetType: 'income')));
      case 'food':
        Navigator.push(context, MaterialPageRoute(
            builder: (_) => AddTransactionPage(s, presetType: 'expense',
                presetDescription: 'Food', presetCategory: 'Food')));
      case 'rickshaw':
        Navigator.push(context, MaterialPageRoute(
            builder: (_) => AddTransactionPage(s, presetType: 'expense',
                presetDescription: 'Rickshaw',
                presetCategory: 'Transportation')));
    }
  }
  @override Widget build(BuildContext context) {
    final s = widget.state;
    // Bottom nav (Shawon Dec 14: budget tab removed):
    // home, statistics, accounts, settings
    final pages = [DashboardPage(s), ReportsPage(s), AccountsPage(s), SettingsPage(s)];
    // Nav icons (Shawon Dec 14 v1.0.3): Home/Statistics restored to the
    // original simple outline house / bar-chart look (the SVG home/chart
    // glyphs changed them); Accounts uses wallet.svg instead of bank.
    final icons = <Widget Function(Color)>[
      (c) => Icon(Icons.home_outlined, size: 24, color: c),
      (c) => Icon(Icons.bar_chart, size: 24, color: c),
      (c) => XIcon('wallet', size: 24, color: c),
      (c) => XIcon('profile-circle', size: 24, color: c),
    ];
    final dark = xDark(context);
    return Scaffold(
      body: AnimatedBuilder(animation: s, builder: (_, __) => pages[index]),
      bottomNavigationBar: Container(
        color: dark ? Colors.black : Colors.white,
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
        child: SizedBox(height: 50, child: Row(children: [
          for (int i = 0; i < icons.length; i++)
            Expanded(child: InkWell(onTap: () => setState(() => index = i),
              child: Center(child: icons[i](index == i
                  ? (dark ? XColors.periwinkle : XColors.deepBlue)
                  : XColors.navInactive)))),
        ]))),
    );
  }
}


/// Opening intro page (Monei v1.0.2): Shawon's icon in the middle,
/// "MONEI" under it in Audiowide.
class MoneiSplash extends StatefulWidget {
  const MoneiSplash({super.key});
  @override State<MoneiSplash> createState() => _MoneiSplashState();
}
class _MoneiSplashState extends State<MoneiSplash> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);
  @override void dispose() { _c.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0F29),
      body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ScaleTransition(
          scale: Tween(begin: .96, end: 1.03).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(56),
            child: Image.asset('assets/monei_icon.png', width: 230, height: 230, fit: BoxFit.cover),
          ),
        ),
        const SizedBox(height: 28),
        const Text('MONEI', style: TextStyle(
          fontFamily: 'Audiowide', fontSize: 42, letterSpacing: 6, color: Colors.white)),
        const SizedBox(height: 32),
        const SizedBox(width: 160, child: LinearProgressIndicator(
          color: Color(0xFF7B6CF6), backgroundColor: Color(0xFF23264A))),
      ])),
    );
  }
}
