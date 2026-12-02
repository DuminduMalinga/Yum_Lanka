import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yum_lanka/core/theme/app_theme.dart';
import 'package:yum_lanka/features/auth/login_screen.dart';
import 'package:yum_lanka/state/app_state.dart';

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('Terms and Privacy Policy on the login screen can be tapped', (tester) async {
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('google_fonts') || d.exceptionAsString().contains('GoogleFonts')) return;
      original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [prefsProvider.overrideWithValue(prefs)],
        child: MaterialApp(theme: AppTheme.dark, home: const LoginScreen()),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    // Without a server there is no page to open, so the app says so instead of doing nothing.
    for (final link in ['Terms', 'Privacy Policy']) {
      await tester.ensureVisible(find.textContaining('By continuing', findRichText: true));
      await tester.tapOnText(find.textRange.ofSubstring(link));
      await tester.pump();
      expect(find.text('These pages are available when the app is connected to the server'), findsOneWidget, reason: link);
      await tester.pump(const Duration(seconds: 6));
    }

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
