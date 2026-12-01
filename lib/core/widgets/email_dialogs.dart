import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_repository.dart';
import '../../state/auth_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

String _messageOf(Object e, String fallback) => e is AuthException ? e.message : fallback;

/// Choose a new password with a code sent by email. Returns true once the password was changed.
Future<bool> resetPassword(BuildContext context, {String email = ''}) async =>
    await showDialog<bool>(context: context, builder: (_) => _ResetDialog(email: email)) ?? false;

/// Confirm the signed-in user's email with a code. Pass [send] to email a code first.
Future<bool> confirmEmail(BuildContext context, {bool send = true}) async =>
    await showDialog<bool>(context: context, builder: (_) => _ConfirmDialog(send: send)) ?? false;

final _codeFormat = [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)];

class _ResetDialog extends ConsumerStatefulWidget {
  const _ResetDialog({required this.email});
  final String email;

  @override
  ConsumerState<_ResetDialog> createState() => _ResetDialogState();
}

class _ResetDialogState extends ConsumerState<_ResetDialog> {
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _sent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String fallback) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = _messageOf(e, fallback));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = 'Enter the email you signed up with.');
      return;
    }
    await _run(() async {
      await ref.read(authProvider.notifier).forgotPassword(email);
      if (mounted) setState(() => _sent = true);
    }, 'Couldn’t send the code. Try again.');
  }

  Future<void> _reset() async {
    if (_code.text.length != 6) {
      setState(() => _error = 'Enter the 6-digit code from the email.');
      return;
    }
    if (_password.text.length < 8) {
      setState(() => _error = 'Choose a password of at least 8 characters.');
      return;
    }
    await _run(() async {
      await ref.read(authProvider.notifier).resetPassword(email: _email.text.trim(), code: _code.text, password: _password.text);
      if (mounted) Navigator.pop(context, true);
    }, 'Couldn’t reset the password. Try again.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AlertDialog(
      title: Text('Reset your password', style: AppText.heading(20)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _sent
                  ? 'If ${_email.text.trim()} has an account, we’ve emailed it a 6-digit code. It expires in 15 minutes.'
                  : 'We’ll email you a 6-digit code.',
              style: AppText.body(14, color: c.textSecondary),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _email,
              enabled: !_sent,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              onSubmitted: (_) => _sent ? null : _send(),
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            if (_sent) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                inputFormatters: _codeFormat,
                decoration: const InputDecoration(labelText: '6-digit code'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.newPassword],
                onSubmitted: (_) => _reset(),
                decoration: const InputDecoration(labelText: 'New password'),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(onPressed: _busy ? null : _send, child: const Text('Send the code again')),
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
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(
          onPressed: _busy ? null : (_sent ? _reset : _send),
          child: Text(_busy ? 'Please wait…' : (_sent ? 'Reset password' : 'Send code')),
        ),
      ],
    );
  }
}

class _ConfirmDialog extends ConsumerStatefulWidget {
  const _ConfirmDialog({required this.send});
  final bool send;

  @override
  ConsumerState<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends ConsumerState<_ConfirmDialog> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    if (widget.send) _send();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).sendVerification();
      if (mounted) setState(() => _info = 'We’ve emailed a 6-digit code to ${ref.read(authProvider)?.email}.');
    } catch (e) {
      if (mounted) setState(() => _error = _messageOf(e, 'Couldn’t send the code. Try again.'));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _confirm() async {
    if (_busy) return;
    if (_code.text.length != 6) {
      setState(() => _error = 'Enter the 6-digit code from the email.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).verifyEmail(_code.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _messageOf(e, 'Couldn’t confirm the email. Try again.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AlertDialog(
      title: Text('Confirm your email', style: AppText.heading(20)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _info ?? 'Enter the 6-digit code we emailed you.',
              style: AppText.body(14, color: c.textSecondary),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _code,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: _codeFormat,
              onSubmitted: (_) => _confirm(),
              decoration: const InputDecoration(labelText: '6-digit code'),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: _busy ? null : _send, child: const Text('Send the code again')),
            ),
            if (_error != null)
              Semantics(
                liveRegion: true,
                child: Text(_error!, style: AppText.body(13, weight: FontWeight.w600, color: Brand.dangerText)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Later')),
        TextButton(onPressed: _busy ? null : _confirm, child: Text(_busy ? 'Please wait…' : 'Confirm')),
      ],
    );
  }
}
