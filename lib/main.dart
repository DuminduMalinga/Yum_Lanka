import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'data/auth_repository.dart';
import 'state/app_state.dart';
import 'state/auth_state.dart';
import 'state/saved_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  String? token;
  try {
    token = await const SecureTokenStore().read();
  } catch (_) {
    // For example, storage restored from another device's backup. Ask the user to log in again.
  }
  runApp(
    ProviderScope(
      overrides: [prefsProvider.overrideWithValue(prefs), initialTokenProvider.overrideWithValue(token)],
      child: const YumLankaApp(),
    ),
  );
}

final _messengerKey = GlobalKey<ScaffoldMessengerState>();

class YumLankaApp extends ConsumerWidget {
  const YumLankaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Logging out, or a session that has expired, returns to the login screen.
    ref.listen(authProvider, (previous, next) {
      if (previous != null && next == null) appRouter.go(Routes.login);
    });
    ref.listen(syncProblemProvider, (_, problem) {
      if (problem == null) return;
      _messengerKey.currentState?.showSnackBar(SnackBar(content: Text(problem.message)));
    });
    final dark = ref.watch(settingsProvider.select((s) => s.darkMode));
    SystemChrome.setSystemUIOverlayStyle(dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark);
    return MaterialApp.router(
      scaffoldMessengerKey: _messengerKey,
      title: 'YumLanka',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      themeAnimationDuration: const Duration(milliseconds: 350),
      routerConfig: appRouter,
    );
  }
}
