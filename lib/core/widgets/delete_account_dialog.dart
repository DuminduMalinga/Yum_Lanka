import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_repository.dart';
import '../../state/auth_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Asks before deleting the signed-in account for good. Returns true once it is deleted.
Future<bool> confirmDeleteAccount(BuildContext context) async =>
    await showDialog<bool>(context: context, builder: (_) => const _DeleteDialog()) ?? false;

class _DeleteDialog extends ConsumerStatefulWidget {
  const _DeleteDialog();

  @override
  ConsumerState<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends ConsumerState<_DeleteDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  bool get _needsPassword => ref.read(authProvider)?.hasPassword ?? false;

  Future<void> _delete() async {
    if (_busy) return;
    if (_needsPassword && _password.text.isEmpty) {
      setState(() => _error = 'Enter your password to confirm.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).deleteAccount(password: _needsPassword ? _password.text : null);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is AuthException ? e.message : 'Couldn’t delete the account. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AlertDialog(
      title: Text('Delete your account?', style: AppText.heading(20)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This can’t be undone. Your account, saved addresses and favorites are removed, and your name, phone number '
              'and address are erased from your past orders.',
              style: AppText.body(14, color: c.textSecondary),
            ),
            if (_needsPassword) ...[
              const SizedBox(height: 14),
              TextField(
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                onSubmitted: (_) => _delete(),
                decoration: const InputDecoration(labelText: 'Your password'),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(_error!, style: AppText.body(13, weight: FontWeight.w600, color: Brand.dangerText)),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Keep my account')),
        TextButton(
          onPressed: _busy ? null : _delete,
          child: Text(_busy ? 'Deleting…' : 'Delete', style: AppText.body(14, weight: FontWeight.w600, color: Brand.dangerText)),
        ),
      ],
    );
  }
}
