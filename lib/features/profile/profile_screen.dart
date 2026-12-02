import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/address_sheet.dart';
import '../../core/widgets/common.dart';
import '../../core/utils/legal.dart';
import '../../core/widgets/delete_account_dialog.dart';
import '../../core/widgets/email_dialogs.dart';
import '../../core/widgets/phone_dialog.dart';
import '../../state/app_state.dart';
import '../../state/auth_state.dart';
import '../../state/saved_state.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Log out?', style: AppText.heading(20)),
        content: Text('You can log back in any time.', style: AppText.body(14, color: context.c.textSecondary)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Log out',
              style: AppText.body(14, weight: FontWeight.w700, color: Brand.dangerText),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    ref.read(settingsProvider.notifier).logOut();
    await ref.read(authProvider.notifier).logOut();
    if (!context.mounted) return;
    context.go(Routes.login);
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    if (!await confirmDeleteAccount(context) || !context.mounted) return;
    ref.read(settingsProvider.notifier).logOut();
    showYLSnack(context, 'Your account was deleted', icon: Icons.check_circle_outline_rounded);
    context.go(Routes.login);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final account = ref.watch(accountProvider);
    final dark = ref.watch(settingsProvider.select((s) => s.darkMode));
    final orderCount = ref.watch(ordersProvider).length;
    final favCount = ref.watch(favoritesProvider).length;
    void soon(String what) => showYLSnack(context, '$what is coming soon', icon: Icons.info_outline_rounded);

    return Scaffold(
      body: Stack(
        children: [
          const Positioned(left: -85, top: -220, child: Glow(size: Size(560, 460), opacity: .3)),
          SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 120),
              children: [
                Text('Profile', style: AppText.heading(28, letterSpacing: -.5)),
                const SizedBox(height: 16),
                // User card
                CardBox(
                  padding: const EdgeInsets.all(16),
                  radius: 24,
                  child: Row(
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(colors: [Brand.peach, Brand.gradientBottom]),
                        ),
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: c.surfaceRaised,
                            shape: BoxShape.circle,
                            border: Border.all(color: c.surface, width: 3),
                          ),
                          child: Text(account.name.characters.first.toUpperCase(), style: AppText.heading(24, color: context.c.accent)),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(account.name, style: AppText.heading(18, weight: FontWeight.w600)),
                            const SizedBox(height: 3),
                            Text(account.email, style: AppText.body(13, color: c.textSecondary)),
                            const SizedBox(height: 3),
                            Text(account.phone.isEmpty ? 'Add a phone number' : account.phone, style: AppText.body(13, color: c.textSecondary)),
                          ],
                        ),
                      ),
                      Tooltip(
                        message: 'Edit profile',
                        child: Semantics(
                          button: true,
                          label: 'Edit profile',
                          excludeSemantics: true,
                          child: Pressable(
                            // Only the phone number can be changed so far.
                            onTap: () => ref.read(authProvider) == null ? soon('Editing your profile') : askForPhone(context),
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(color: Brand.orange.withValues(alpha: .14), shape: BoxShape.circle),
                              child: Icon(Icons.edit_outlined, size: 20, color: context.c.accent),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (ref.watch(authProvider) case final user? when !user.emailVerified) ...[
                  const SizedBox(height: 10),
                  CardBox(
                    padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                    radius: 20,
                    child: Row(
                      children: [
                        Icon(Icons.mark_email_unread_outlined, size: 22, color: context.c.accent),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text('Your email isn’t confirmed yet', style: AppText.body(14, weight: FontWeight.w600)),
                        ),
                        TextButton(onPressed: () => confirmEmail(context), child: const Text('Confirm')),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                // Quick stats
                Row(
                  children: [
                    Expanded(
                      child: _QuickTile(
                        icon: Icons.receipt_long_outlined,
                        value: '$orderCount',
                        label: 'Orders',
                        onTap: () => context.go(Routes.orders),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickTile(
                        icon: Icons.favorite_border_rounded,
                        value: '$favCount',
                        label: 'Favorites',
                        onTap: () => context.go(Routes.favorites),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickTile(
                        icon: Icons.local_offer_outlined,
                        value: '1',
                        label: 'Offers',
                        onTap: () =>
                            showYLSnack(context, 'Use YUM20 for 20% off (up to Rs 500)', icon: Icons.local_offer_outlined),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Settings
                Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: c.border),
                  ),
                  child: Column(
                    children: [
                      _Row(
                        icon: Icons.location_on_outlined,
                        label: 'Saved addresses',
                        trailing: '${ref.watch(addressesProvider).length}',
                        onTap: () => showAddressSheet(context),
                      ),
                      _Row(icon: Icons.credit_card_rounded, label: 'Payment methods', onTap: () => soon('Saved cards')),
                      _Row(icon: Icons.history_rounded, label: 'Order history', onTap: () => context.go(Routes.orders)),
                      _Row(
                        icon: dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                        label: 'Dark mode',
                        onTap: () => ref.read(settingsProvider.notifier).setDarkMode(!dark),
                        trailingWidget: YLSwitch(
                          value: dark,
                          label: 'Dark mode',
                          onChanged: (v) => ref.read(settingsProvider.notifier).setDarkMode(v),
                        ),
                      ),
                      _Row(icon: Icons.help_outline_rounded, label: 'Help & support', onTap: () => soon('Support chat')),
                      _Row(
                        icon: Icons.info_outline_rounded,
                        label: 'About YumLanka',
                        trailing: 'v1.0',
                        last: true,
                        onTap: () => showAboutDialog(
                          context: context,
                          applicationName: 'YumLanka',
                          applicationVersion: '1.0.0',
                          applicationIcon: const AppLogoMark(size: 44),
                          applicationLegalese:
                              'Sri Lankan flavours, delivered hot.\n\n'
                              'Restaurant names come from public listings. Menus, prices, ratings '
                              'and delivery times are sample data for demonstration.',
                          children: [
                            const SizedBox(height: 8),
                            TextButton(onPressed: () => openLegal(context, 'terms'), child: const Text('Terms of use')),
                            TextButton(onPressed: () => openLegal(context, 'privacy'), child: const Text('Privacy policy')),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                OutlinePill(
                  label: 'Log out',
                  icon: Icons.logout_rounded,
                  height: 54,
                  fontSize: 15,
                  color: Brand.dangerText,
                  borderColor: Brand.danger.withValues(alpha: .5),
                  onPressed: () => _logout(context, ref),
                ),
                if (ref.watch(authProvider) != null)
                  TextButton(
                    onPressed: () => _deleteAccount(context, ref),
                    child: Text('Delete account', style: AppText.body(13, color: c.textMuted)),
                  ),
              ].animate(interval: 50.ms).fadeIn(duration: 350.ms).slideY(begin: .08, end: 0),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({required this.icon, required this.value, required this.label, required this.onTap});
  final IconData icon;
  final String value;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: '$label, $value',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: CardBox(
          padding: const EdgeInsets.all(12),
          radius: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: context.c.accent),
              const SizedBox(height: 6),
              Text(value, style: AppText.heading(18)),
              Text(
                label,
                style: AppText.body(13, weight: FontWeight.w600, color: c.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
    this.trailingWidget,
    this.last = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? trailing;
  final Widget? trailingWidget;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: c.border)),
        ),
        child: Row(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (child, a) => RotationTransition(turns: Tween(begin: .5, end: 1.0).animate(a), child: child),
              child: Icon(icon, key: ValueKey(icon), size: 20, color: context.c.accent),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(label, style: AppText.body(15, weight: FontWeight.w500)),
            ),
            if (trailing != null) ...[Text(trailing!, style: AppText.body(13, color: c.textMuted)), const SizedBox(width: 6)],
            trailingWidget ?? Icon(Icons.chevron_right_rounded, color: c.textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}
