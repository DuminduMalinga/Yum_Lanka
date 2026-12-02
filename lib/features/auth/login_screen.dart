import 'package:flutter/gestures.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/legal.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/email_dialogs.dart';
import '../../core/widgets/phone_dialog.dart';
import '../../data/auth_repository.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../state/auth_state.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _phone = TextEditingController();
  String? _error;
  bool _isLogin = true;
  bool _obscure = true;
  bool _submitted = false;
  bool _busy = false;
  late final _termsTap = TapGestureRecognizer()..onTap = () => openLegal(context, 'terms');
  late final _privacyTap = TapGestureRecognizer()..onTap = () => openLegal(context, 'privacy');

  @override
  void dispose() {
    _termsTap.dispose();
    _privacyTap.dispose();
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    final auth = ref.read(authProvider.notifier);
    try {
      if (_isLogin) {
        await auth.logIn(email: _email.text.trim(), password: _password.text);
      } else {
        await auth.signUp(
          name: _name.text.trim(),
          email: _email.text.trim(),
          phone: _phone.text.trim(),
          password: _password.text,
        );
      }
      if (mounted) context.go(Routes.home);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is AuthException ? e.message : 'Something went wrong. Try again.';
      });
    }
  }

  Future<void> _google() async {
    if (_busy) return;
    if (ref.read(googleIdentityProvider) == null) {
      showYLSnack(context, 'Google sign-in isn’t set up in this build', icon: Icons.info_outline_rounded);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final signedIn = await ref.read(authProvider.notifier).signInWithGoogle();
      if (!mounted) return;
      if (!signedIn) {
        setState(() => _busy = false);
        showYLSnack(context, 'Google sign-in was cancelled', icon: Icons.info_outline_rounded);
        return;
      }
      // Google doesn't share a phone number; checkout asks again if this is skipped.
      if (ref.read(authProvider)?.phone.isEmpty ?? false) await askForPhone(context);
      if (mounted) context.go(Routes.home);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is AuthException ? e.message : 'Google sign-in failed. Try again.';
      });
    }
  }

  Future<void> _forgot() async {
    if (ref.read(authRepositoryProvider) == null) {
      showYLSnack(context, 'Accounts need the server, which this build doesn’t use', icon: Icons.info_outline_rounded);
      return;
    }
    final changed = await resetPassword(context, email: _email.text.trim());
    if (changed && mounted) {
      _password.clear();
      showYLSnack(context, 'Password changed. Log in with the new one.', icon: Icons.check_circle_outline_rounded);
    }
  }

  /// Without a server there are no accounts, so nothing is asked for.
  void _continueAsDemo() {
    ref.read(settingsProvider.notifier).logIn();
    context.go(Routes.home);
  }

  void _comingSoon(String what) =>
      showYLSnack(context, '$what sign-in is coming soon', icon: Icons.info_outline_rounded, iconColor: context.c.accent);

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final demo = ref.watch(authRepositoryProvider) == null;
    return Scaffold(
      body: Stack(
        children: [
          const Positioned(right: -180, top: -120, child: Glow(size: Size(460, 360), opacity: .32)),
          const Positioned(right: -54, top: 34, child: FoodImage(FoodImages.hoppers, size: 190)),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
              child: Form(
                key: _form,
                autovalidateMode: _submitted ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: AppLogoMark(size: 48),
                    ).animate().fadeIn().scale(begin: const Offset(.8, .8), curve: Curves.easeOutBack),
                    const SizedBox(height: 26),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topLeft, children: [...prev, ?cur]),
                      child: Column(
                        key: ValueKey(_isLogin),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isLogin ? 'Welcome back,\nhungry friend' : 'Create your\nYumLanka account',
                            style: AppText.heading(30, letterSpacing: -.5, height: 1.15),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _isLogin ? 'Log in to order from kitchens near you.' : 'It takes less than a minute.',
                            style: AppText.body(15, color: c.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (demo) ...[
                      Text(
                        'Demo mode: the app isn’t connected to a server, so no account is created '
                        'and nothing is checked.',
                        style: AppText.body(14, color: c.textSecondary, height: 1.5),
                      ),
                      const SizedBox(height: 20),
                      PrimaryButton(label: 'Continue in demo mode', onPressed: _continueAsDemo),
                    ] else ...[
                      SegmentedTabs(
                        labels: const ['Log in', 'Sign up'],
                        index: _isLogin ? 0 : 1,
                        onChanged: (i) => setState(() {
                          _isLogin = i == 0;
                          _submitted = false;
                          _error = null;
                          _form.currentState?.reset();
                        }),
                      ),
                      const SizedBox(height: 20),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        child: _isLogin
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: _Field(
                                  label: 'Full name',
                                  hint: 'Your name',
                                  icon: Icons.person_outline_rounded,
                                  controller: _name,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.name],
                                  validator: (v) => (v ?? '').trim().length < 2 ? 'Enter your name.' : null,
                                ),
                              ),
                      ),
                      if (!_isLogin) ...[
                        _Field(
                          label: 'Phone',
                          hint: '+94 7X XXX XXXX',
                          icon: Icons.phone_outlined,
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.telephoneNumber],
                          validator: (v) =>
                              RegExp(r'^\+?[0-9 ]{9,19}$').hasMatch((v ?? '').trim()) ? null : 'Enter a valid phone number.',
                        ),
                        const SizedBox(height: 14),
                      ],
                      _Field(
                        label: 'Email',
                        hint: 'you@email.com',
                        icon: Icons.mail_outline_rounded,
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        validator: (v) {
                          final s = (v ?? '').trim();
                          if (s.isEmpty) return 'Enter your email.';
                          if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s)) return 'That email doesn’t look right.';
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      _Field(
                        label: 'Password',
                        hint: 'At least 8 characters',
                        icon: Icons.lock_outline_rounded,
                        controller: _password,
                        obscure: _obscure,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        autofillHints: [_isLogin ? AutofillHints.password : AutofillHints.newPassword],
                        validator: (v) => (v ?? '').length < 8 ? 'Password must be at least 8 characters.' : null,
                        suffix: IconButton(
                          tooltip: _obscure ? 'Show password' : 'Hide password',
                          onPressed: () => setState(() => _obscure = !_obscure),
                          icon: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            transitionBuilder: (child, a) => RotationTransition(
                              turns: Tween(begin: .75, end: 1.0).animate(a),
                              child: FadeTransition(opacity: a, child: child),
                            ),
                            child: Icon(
                              _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                              key: ValueKey(_obscure),
                              color: c.textSecondary,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                      if (_isLogin)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _forgot,
                            child: Text(
                              'Forgot password?',
                              style: AppText.body(14, weight: FontWeight.w600, color: context.c.accent),
                            ),
                          ),
                        )
                      else
                        const SizedBox(height: 8),
                      const SizedBox(height: 12),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              _error!,
                              style: AppText.body(13, weight: FontWeight.w600, color: Brand.dangerText),
                            ),
                          ),
                        ),
                      PrimaryButton(
                        label: _busy ? 'Please wait' : (_isLogin ? 'Log in' : 'Create account'),
                        onPressed: _busy ? () {} : _submit,
                        trailing: _busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2.6, color: Brand.onOrange),
                              )
                            : null,
                      ),
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(child: Divider(color: c.border)),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text('or continue with', style: AppText.body(13, color: c.textMuted)),
                          ),
                          Expanded(child: Divider(color: c.border)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _SocialButton(icon: Icons.phone_outlined, label: 'Phone', onTap: () => _comingSoon('Phone')),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _SocialButton(
                              icon: Icons.language_rounded,
                              label: 'Google',
                              onTap: _google,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 32),
                    Text.rich(
                      TextSpan(
                        text: 'By continuing you agree to the ',
                        children: [
                          TextSpan(
                            text: 'Terms',
                            recognizer: _termsTap,
                            style: AppText.body(12, weight: FontWeight.w600, color: context.c.accent)
                                .copyWith(decoration: TextDecoration.underline),
                          ),
                          const TextSpan(text: ' and '),
                          TextSpan(
                            text: 'Privacy Policy',
                            recognizer: _privacyTap,
                            style: AppText.body(12, weight: FontWeight.w600, color: context.c.accent)
                                .copyWith(decoration: TextDecoration.underline),
                          ),
                          const TextSpan(text: '.'),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      style: AppText.body(12, color: c.textMuted, height: 1.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Labelled text field with the design's focus glow and error border.
class _Field extends StatefulWidget {
  const _Field({
    required this.label,
    required this.hint,
    required this.icon,
    required this.controller,
    this.validator,
    this.obscure = false,
    this.suffix,
    this.keyboardType,
    this.textInputAction,
    this.onSubmitted,
    this.autofillHints,
  });

  final String label;
  final String hint;
  final IconData icon;
  final TextEditingController controller;
  final FormFieldValidator<String>? validator;
  final bool obscure;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofillHints;

  @override
  State<_Field> createState() => _FieldState();
}

class _FieldState extends State<_Field> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return FormField<String>(
      validator: (_) => widget.validator?.call(widget.controller.text),
      builder: (field) {
        final hasError = field.hasError;
        final focused = _focus.hasFocus;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.label,
              style: AppText.body(13, weight: FontWeight.w600, color: c.textSecondary),
            ),
            const SizedBox(height: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 54,
              padding: EdgeInsets.only(left: 16, right: widget.suffix == null ? 16 : 4),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: hasError ? Brand.danger : (focused ? Brand.orange : c.border)),
                boxShadow: focused ? [BoxShadow(color: Brand.orange.withValues(alpha: .15), spreadRadius: 4)] : null,
              ),
              child: Row(
                children: [
                  Icon(widget.icon, size: 20, color: focused ? context.c.accent : c.textMuted),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Semantics(
                      label: widget.label,
                      child: TextField(
                        controller: widget.controller,
                        focusNode: _focus,
                        obscureText: widget.obscure,
                        keyboardType: widget.keyboardType,
                        textInputAction: widget.textInputAction,
                        autofillHints: widget.autofillHints,
                        onChanged: field.didChange,
                        onSubmitted: widget.onSubmitted,
                        style: AppText.body(15, color: c.text, letterSpacing: widget.obscure ? 2 : null),
                        decoration: InputDecoration.collapsed(
                          hintText: widget.hint,
                          hintStyle: AppText.body(15, color: c.textMuted),
                        ),
                      ),
                    ),
                  ),
                  ?widget.suffix,
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              child: hasError
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        field.errorText!,
                        style: AppText.body(12, weight: FontWeight.w500, color: Brand.dangerText),
                      ),
                    ).animate().fadeIn().shakeX(hz: 5, amount: 3, duration: 300.ms)
                  : const SizedBox(width: double.infinity),
            ),
          ],
        );
      },
    );
  }
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: 'Continue with $label',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.borderStrong),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: c.text),
              const SizedBox(width: 10),
              Text(label, style: AppText.body(15, weight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}
