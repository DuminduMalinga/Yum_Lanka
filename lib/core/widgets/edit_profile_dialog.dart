import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_repository.dart';
import '../../state/auth_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/phone.dart';

/// Lets the signed-in user change their name and phone number. Returns true if saved.
Future<bool> editProfile(BuildContext context) async =>
    await showDialog<bool>(context: context, builder: (_) => const _EditProfileDialog()) ?? false;

class _EditProfileDialog extends ConsumerStatefulWidget {
  const _EditProfileDialog();

  @override
  ConsumerState<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends ConsumerState<_EditProfileDialog> {
  late final _name = TextEditingController(text: ref.read(authProvider)?.name);
  late final _phone = TextEditingController(text: ref.read(authProvider)?.phone);
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final user = ref.read(authProvider);
    final name = _name.text.trim(), phone = _phone.text.trim();
    if (name.length < 2 || name.length > 100) {
      setState(() => _error = 'Enter your name.');
      return;
    }
    if (!isSriLankanPhone(phone)) {
      setState(() => _error = phoneHint);
      return;
    }
    if (name == user?.name && phone == user?.phone) {
      Navigator.pop(context, false);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).updateProfile(name: name, phone: phone);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is AuthException ? e.message : 'Couldn’t save your details. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AlertDialog(
      title: Text('Edit your details', style: AppText.heading(20)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumber],
              onSubmitted: (_) => _save(),
              decoration: const InputDecoration(labelText: 'Phone', hintText: '077 123 4567'),
            ),
            const SizedBox(height: 8),
            Text('Your email can’t be changed here: ${ref.read(authProvider)?.email ?? ''}', style: AppText.body(12, color: c.textMuted)),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Semantics(
                liveRegion: true,
                child: Text(_error!, style: AppText.body(13, weight: FontWeight.w600, color: Brand.dangerText)),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save')),
      ],
    );
  }
}
