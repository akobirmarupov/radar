import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/l10n.dart';
import 'core/state.dart';
import 'core/storage.dart';
import 'core/theme.dart';
import 'features/auth/phone_screen.dart';
import 'features/auth/profile_screen.dart';
import 'features/home_shell.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/onboarding/permissions_screen.dart';

class RadarApp extends ConsumerWidget {
  const RadarApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appSettingsProvider);
    return MaterialApp(
      title: 'Radar',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: s.themeMode,
      locale: Locale(s.lang == 'uz' ? 'en' : s.lang),
      supportedLocales: const [Locale('en'), Locale('ru')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const _Gate(),
    );
  }
}

/// Splash → onboarding → login → profil → ruxsatlar → asosiy ekran.
class _Gate extends ConsumerStatefulWidget {
  const _Gate();

  @override
  ConsumerState<_Gate> createState() => _GateState();
}

class _GateState extends ConsumerState<_Gate> {
  bool? _onboarded;
  bool? _permsDone;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await ref.read(appSettingsProvider.notifier).load();
    final onb = await Prefs.getBool(Prefs.kOnboardingDone);
    final perms = await Prefs.getBool(Prefs.kPermissionsDone);
    await ref.read(authProvider.notifier).bootstrap();
    if (mounted) {
      setState(() {
        _onboarded = onb;
        _permsDone = perms;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    ref.watch(appSettingsProvider);

    if (_onboarded == null || auth.status == AuthStatus.unknown) {
      return Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.radar, size: 96, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text('Radar', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(tr('tagline')),
          ]),
        ),
      );
    }
    if (_onboarded == false) {
      return OnboardingScreen(onDone: () async {
        await Prefs.setBool(Prefs.kOnboardingDone, true);
        setState(() => _onboarded = true);
      });
    }
    if (auth.status == AuthStatus.loggedOut) return const PhoneScreen();
    final me = auth.me;
    if (me != null && !me.profileComplete) return const ProfileScreen(isSetup: true);
    if (_permsDone != true) {
      return PermissionsScreen(onDone: () async {
        await Prefs.setBool(Prefs.kPermissionsDone, true);
        setState(() => _permsDone = true);
      });
    }
    return const HomeShell();
  }
}
