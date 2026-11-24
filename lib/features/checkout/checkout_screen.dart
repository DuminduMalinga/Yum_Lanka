import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  PaymentMethod _pay = PaymentMethod.cash;
  bool _asap = true;
  TimeOfDay? _scheduled;
  bool _summaryOpen = false;
  bool _placing = false;
  final _num = TextEditingController();
  final _exp = TextEditingController();
  final _cvv = TextEditingController();

  @override
  void initState() {
    super.initState();
    for (final c in [_num, _exp, _cvv]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _num.dispose();
    _exp.dispose();
    _cvv.dispose();
    super.dispose();
  }

  bool get _cardOk {
    final digits = _num.text.replaceAll(RegExp(r'\D'), '');
    final exp = RegExp(r'^(0[1-9]|1[0-2])/\d{2}$').hasMatch(_exp.text);
    return digits.length >= 15 && exp && RegExp(r'^\d{3,4}$').hasMatch(_cvv.text);
  }

  bool get _valid => _pay == PaymentMethod.cash || _cardOk;

  Future<void> _pickTime() async {
    final now = TimeOfDay.now();
    final t = await showTimePicker(
      context: context,
      initialTime: _scheduled ?? TimeOfDay(hour: (now.hour + 1) % 24, minute: 0),
      helpText: 'Schedule delivery',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(primary: Brand.orange, onPrimary: Brand.onOrange),
        ),
        child: child!,
      ),
    );
    if (t != null) {
      setState(() {
        _scheduled = t;
        _asap = false;
      });
    }
  }

  Future<void> _place() async {
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;
    setState(() => _placing = true);
    HapticFeedback.mediumImpact();
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    final order = ref.read(ordersProvider.notifier).place(cart: cart, payment: _pay);
    ref.read(cartProvider.notifier).clear();
    context.go(Routes.confirmed(order.id));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final cart = ref.watch(cartProvider);
    if (cart.isEmpty && !_placing) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              ScreenHeader(title: 'Checkout', onBack: () => context.canPop() ? context.pop() : context.go(Routes.home)),
              const Spacer(),
              EmptyState(
                icon: Icons.shopping_bag_outlined,
                title: 'Nothing to check out',
                message: 'Add a few dishes to your cart first.',
                actionLabel: 'Browse restaurants',
                onAction: () => context.go(Routes.home),
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
      );
    }

    final r = cart.restaurant;
    return Scaffold(
      body: Stack(
        children: [
          const Positioned(right: -220, top: -190, child: Glow(size: Size(480, 380), opacity: .2)),
          SafeArea(
            child: Column(
              children: [
                ScreenHeader(
                  title: 'Checkout',
                  backTooltip: 'Back to cart',
                  onBack: () => context.canPop() ? context.pop() : context.go(Routes.cart),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                    children: [
                      // Address
                      _SectionHeader(
                        'Delivery address',
                        action: '+ Add new',
                        onAction: () => showYLSnack(context, 'Adding addresses is coming soon', icon: Icons.info_outline_rounded),
                      ),
                      CardBox(
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: Brand.orange.withValues(alpha: .14),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(Icons.home_outlined, color: context.c.accent),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Home', style: AppText.body(15, weight: FontWeight.w600)),
                                  const SizedBox(height: 2),
                                  Text(MockData.homeAddress, style: AppText.body(13, color: c.textSecondary, height: 1.4)),
                                ],
                              ),
                            ),
                            OutlinePill(
                              label: 'Change',
                              height: 36,
                              fontSize: 13,
                              onPressed: () =>
                                  showYLSnack(context, 'Only one saved address for now', icon: Icons.info_outline_rounded),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      // Time
                      const _SectionHeader('Delivery time'),
                      Row(
                        children: [
                          Expanded(
                            child: _ChoiceCard(
                              title: 'ASAP',
                              subtitle: r?.etaLabel ?? '25–35 min',
                              selected: _asap,
                              onTap: () => setState(() => _asap = true),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _ChoiceCard(
                              title: 'Schedule',
                              subtitle: _scheduled == null ? 'Pick a time' : _scheduled!.format(context),
                              selected: !_asap,
                              onTap: _pickTime,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      // Payment
                      const _SectionHeader('Payment method'),
                      for (final m in PaymentMethod.values)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _PaymentCard(method: m, selected: _pay == m, onTap: () => setState(() => _pay = m)),
                        ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        child: _pay == PaymentMethod.card
                            ? Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Column(
                                  children: [
                                    _CardField(
                                      controller: _num,
                                      label: 'Card number',
                                      hint: '1234 5678 9012 3456',
                                      keyboard: TextInputType.number,
                                      formatters: [FilteringTextInputFormatter.digitsOnly, _CardNumberFormatter()],
                                      autofill: const [AutofillHints.creditCardNumber],
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: _CardField(
                                            controller: _exp,
                                            label: 'Expiry',
                                            hint: 'MM/YY',
                                            keyboard: TextInputType.number,
                                            formatters: [FilteringTextInputFormatter.digitsOnly, _ExpiryFormatter()],
                                            autofill: const [AutofillHints.creditCardExpirationDate],
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: _CardField(
                                            controller: _cvv,
                                            label: 'CVV',
                                            hint: 'CVV',
                                            obscure: true,
                                            keyboard: TextInputType.number,
                                            formatters: [
                                              FilteringTextInputFormatter.digitsOnly,
                                              LengthLimitingTextInputFormatter(4),
                                            ],
                                            autofill: const [AutofillHints.creditCardSecurityCode],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ).animate().fadeIn(duration: 250.ms).slideY(begin: -.1, end: 0),
                              )
                            : const SizedBox(width: double.infinity),
                      ),
                      const SizedBox(height: 10),
                      // Summary
                      Semantics(
                        button: true,
                        expanded: _summaryOpen,
                        child: Pressable(
                          scale: .99,
                          onTap: () => setState(() => _summaryOpen = !_summaryOpen),
                          child: CardBox(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Order summary', style: AppText.body(15, weight: FontWeight.w600)),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${cart.count} items · ${r?.name ?? ''}',
                                            style: AppText.body(12, color: c.textMuted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(rs(cart.total), style: AppText.heading(17)),
                                    const SizedBox(width: 6),
                                    AnimatedRotation(
                                      turns: _summaryOpen ? .5 : 0,
                                      duration: const Duration(milliseconds: 220),
                                      child: Icon(Icons.keyboard_arrow_down_rounded, color: c.textSecondary),
                                    ),
                                  ],
                                ),
                                AnimatedSize(
                                  duration: const Duration(milliseconds: 260),
                                  curve: Curves.easeOutCubic,
                                  child: !_summaryOpen
                                      ? const SizedBox(width: double.infinity)
                                      : Padding(
                                          padding: const EdgeInsets.only(top: 12),
                                          child: DefaultTextStyle(
                                            style: AppText.body(13, color: c.textSecondary),
                                            child: Column(
                                              children: [
                                                for (final i in cart.items) _Line('${i.qty} × ${i.dish.name}', rs(i.lineTotal)),
                                                Divider(color: c.border, height: 16),
                                                _Line('Delivery fee', cart.deliveryFee == 0 ? 'Free' : rs(cart.deliveryFee)),
                                                _Line('Taxes & fees', rs(cart.serviceFee)),
                                                if (cart.discount > 0) _Line('Discount (YUM20)', '− ${rs(cart.discount)}'),
                                              ],
                                            ),
                                          ),
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PrimaryButton(
                        label: _placing ? 'Placing order…' : 'Place order',
                        height: 60,
                        spaceBetween: true,
                        onPressed: _valid && !_placing ? _place : null,
                        trailing: _placing
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2.6, color: Brand.onOrange),
                              )
                            : Text(rs(cart.total)),
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        child: _valid
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text('Enter your card details to continue', style: AppText.body(12, color: c.textMuted)),
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title, {this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: AppText.heading(16, weight: FontWeight.w600)),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              child: Text(
                action!,
                style: AppText.body(13, weight: FontWeight.w600, color: context.c.accent),
              ),
            ),
        ],
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({required this.title, required this.subtitle, required this.selected, required this.onTap});
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      label: '$title, $subtitle',
      excludeSemantics: true,
      child: Pressable(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: 62,
          decoration: BoxDecoration(
            color: selected ? Brand.orange.withValues(alpha: .14) : c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? Brand.orange : c.border, width: selected ? 1.5 : 1),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                title,
                style: AppText.body(14, weight: FontWeight.w600, color: selected ? c.text : c.textSecondary),
              ),
              const SizedBox(height: 2),
              Text(subtitle, style: AppText.body(12, color: selected ? c.text : c.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}

class _PaymentCard extends StatelessWidget {
  const _PaymentCard({required this.method, required this.selected, required this.onTap});
  final PaymentMethod method;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final sub = method == PaymentMethod.cash ? 'Pay the rider when food arrives' : 'Visa, Mastercard, Amex';
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      label: '${method.label}. $sub',
      excludeSemantics: true,
      child: Pressable(
        scale: .98,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? Brand.orange.withValues(alpha: .1) : c.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? Brand.orange : c.border, width: selected ? 1.5 : 1),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(12)),
                child: Icon(
                  method == PaymentMethod.cash ? Icons.payments_outlined : Icons.credit_card_rounded,
                  color: context.c.accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(method.label, style: AppText.body(15, weight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(sub, style: AppText.body(12, color: c.textMuted)),
                  ],
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? Brand.onOrange : Colors.transparent,
                  border: Border.all(color: selected ? Brand.orange : c.dotInactive, width: selected ? 7 : 2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardField extends StatefulWidget {
  const _CardField({
    required this.controller,
    required this.label,
    required this.hint,
    this.keyboard,
    this.formatters,
    this.obscure = false,
    this.autofill,
  });
  final TextEditingController controller;
  final String label;
  final String hint;
  final TextInputType? keyboard;
  final List<TextInputFormatter>? formatters;
  final bool obscure;
  final Iterable<String>? autofill;

  @override
  State<_CardField> createState() => _CardFieldState();
}

class _CardFieldState extends State<_CardField> {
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
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _focus.hasFocus ? Brand.orange : c.borderStrong),
      ),
      child: Semantics(
        label: widget.label,
        child: TextField(
          controller: widget.controller,
          focusNode: _focus,
          keyboardType: widget.keyboard,
          inputFormatters: widget.formatters,
          obscureText: widget.obscure,
          autofillHints: widget.autofill,
          style: AppText.body(15, letterSpacing: 1),
          decoration: InputDecoration.collapsed(
            hintText: widget.hint,
            hintStyle: AppText.body(15, color: c.textMuted),
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(value),
        ],
      ),
    );
  }
}

/// Groups card digits in fours.
class _CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue next) {
    final digits = next.text.length > 19 ? next.text.substring(0, 19) : next.text;
    final b = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && i % 4 == 0) b.write(' ');
      b.write(digits[i]);
    }
    final s = b.toString();
    return TextEditingValue(
      text: s,
      selection: TextSelection.collapsed(offset: s.length),
    );
  }
}

/// Inserts the slash in MM/YY.
class _ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue next) {
    final d = next.text.length > 4 ? next.text.substring(0, 4) : next.text;
    final s = d.length > 2 ? '${d.substring(0, 2)}/${d.substring(2)}' : d;
    return TextEditingValue(
      text: s,
      selection: TextSelection.collapsed(offset: s.length),
    );
  }
}
