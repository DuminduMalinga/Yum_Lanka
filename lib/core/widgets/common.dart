import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Soft orange radial glow used behind headers.
class Glow extends StatelessWidget {
  const Glow({super.key, this.size = const Size(520, 420), this.opacity = .26, this.color = Brand.orange});
  final Size size;
  final double opacity;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size.width,
        height: size.height,
        decoration: BoxDecoration(
          gradient: RadialGradient(
            radius: .62,
            colors: [
              color.withValues(alpha: opacity),
              color.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}

/// A photo of a dish or restaurant (PNG or WebP). The old cartoon drawings (SVG) are not shown any
/// more: until a real photo is added, a plain placeholder icon stands in.
class FoodImage extends StatelessWidget {
  const FoodImage(this.asset, {super.key, this.size = 100, this.semanticLabel, this.fill = false, this.fillFit = BoxFit.fitWidth});
  final String asset;
  final double size;
  final String? semanticLabel;

  /// Run edge to edge across the space it is given, instead of a square.
  final bool fill;

  /// How a [fill] image is fitted: the whole width by default, or `cover` to crop the bottom.
  final BoxFit fillFit;

  @override
  Widget build(BuildContext context) {
    if (asset.toLowerCase().endsWith('.svg')) return _placeholder(context);
    if (fill) {
      return Image.asset(
        asset,
        width: double.infinity,
        height: double.infinity,
        // Full width, whole picture; the extra height below shows the page backdrop.
        fit: fillFit,
        alignment: Alignment.topCenter, // the restaurant name sits at the top of each picture
        filterQuality: FilterQuality.medium,
        semanticLabel: semanticLabel,
        excludeFromSemantics: semanticLabel == null,
        errorBuilder: (context, _, _) => _placeholder(context),
      );
    }
    // Photos may include their background, so soften the corners.
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .14),
      child: _photo(context),
    );
  }

  Widget _placeholder(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Icon(Icons.restaurant_rounded, size: size * .36, color: context.c.textMuted.withValues(alpha: .55)),
  );

  Widget _photo(BuildContext context) {
    return Image.asset(
      asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      // Decode near the size shown, so a list of large photos doesn't fill memory.
      cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
      filterQuality: FilterQuality.medium,
      semanticLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
      // For example, a catalog from the API that names a picture this build doesn't include.
      errorBuilder: (context, _, _) => SizedBox.square(
        dimension: size,
        child: Icon(Icons.restaurant_rounded, size: size * .4, color: context.c.textMuted),
      ),
    );
  }
}

/// Square tile with the warm radial backdrop and a dish image that bleeds past it.
class DishThumb extends StatelessWidget {
  const DishThumb(this.asset, {super.key, this.size = 76, this.radius = 16});
  final String asset;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(gradient: context.c.dishBackdrop, borderRadius: BorderRadius.circular(radius)),
      child: OverflowBox(
        maxWidth: size * 1.14,
        maxHeight: size * 1.14,
        child: FoodImage(asset, size: size * 1.14),
      ),
    );
  }
}

/// Scales down slightly while pressed.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.scale = .96, this.haptic = false});
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final bool haptic;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap == null) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.lightImpact();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Orange gradient pill button.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.trailing,
    this.icon,
    this.height = 58,
    this.spaceBetween = false,
    this.fontSize = 17,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget? trailing;
  final IconData? icon;
  final double height;
  final bool spaceBetween;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final c = context.c;
    final fg = enabled ? Brand.onOrange : c.textMuted;
    final style = AppText.heading(fontSize, color: fg);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: onPressed,
        haptic: true,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          decoration: BoxDecoration(
            gradient: enabled ? Brand.buttonGradient : null,
            color: enabled ? null : c.surfaceRaised,
            borderRadius: BorderRadius.circular(999),
            boxShadow: enabled
                ? [BoxShadow(color: Brand.orange.withValues(alpha: .35), blurRadius: 30, offset: const Offset(0, 12))]
                : null,
          ),
          child: Row(
            mainAxisAlignment: spaceBetween ? MainAxisAlignment.spaceBetween : MainAxisAlignment.center,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[Icon(icon, color: fg, size: 20), const SizedBox(width: 10)],
                    Flexible(
                      child: Text(label, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 10),
                DefaultTextStyle(
                  style: style,
                  child: IconTheme(
                    data: IconThemeData(color: fg, size: 20),
                    child: trailing!,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Outlined pill button.
class OutlinePill extends StatelessWidget {
  const OutlinePill({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.height = 56,
    this.color,
    this.borderColor,
    this.fontSize = 16,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;
  final Color? color;
  final Color? borderColor;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? context.c.text;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: onPressed,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: borderColor ?? context.c.borderStrong),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: 8)],
              Text(
                label,
                style: AppText.body(fontSize, weight: FontWeight.w600, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 44px round icon button with a tooltip.
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.filled = false,
    this.translucent = false,
    this.iconColor,
    this.badge,
    this.size = 44,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool filled;
  final bool translucent;
  final Color? iconColor;
  final Widget? badge;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final bg = filled
        ? Brand.orange
        : translucent
        ? c.background.withValues(alpha: .8)
        : c.surface;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: Pressable(
          onTap: onPressed,
          scale: .9,
          child: SizedBox(
            width: size,
            height: size,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: bg,
                    shape: BoxShape.circle,
                    border: filled ? null : Border.all(color: c.border),
                    boxShadow: filled
                        ? [BoxShadow(color: Brand.orange.withValues(alpha: .35), blurRadius: 20, offset: const Offset(0, 8))]
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 20, color: iconColor ?? (filled ? Brand.onOrange : c.text)),
                ),
                if (badge != null) Positioned(top: -4, right: -4, child: badge!),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small count badge for icon buttons.
class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
      child: Container(
        key: ValueKey(count),
        constraints: const BoxConstraints(minWidth: 20),
        height: 20,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          color: context.c.text,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: context.c.background, width: 2),
        ),
        alignment: Alignment.center,
        child: Text(
          '$count',
          style: AppText.body(10, weight: FontWeight.w700, color: context.c.background),
        ),
      ),
    );
  }
}

/// Animated toggle matching the design (50×30, orange when on).
class YLSwitch extends StatelessWidget {
  const YLSwitch({super.key, required this.value, required this.onChanged, required this.label});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      toggled: value,
      label: label,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onChanged(!value);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 50,
          height: 30,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: value ? Brand.orange : c.trackOff, borderRadius: BorderRadius.circular(15)),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutBack,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: value ? Colors.white : c.knobOff,
                shape: BoxShape.circle,
                boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 1))],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Two-or-more segment control with a sliding orange indicator.
class SegmentedTabs extends StatelessWidget {
  const SegmentedTabs({super.key, required this.labels, required this.index, required this.onChanged});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      height: 54,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth / labels.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                left: w * index,
                top: 0,
                bottom: 0,
                width: w,
                child: Container(
                  decoration: BoxDecoration(color: Brand.orange, borderRadius: BorderRadius.circular(12)),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(
                      child: Semantics(
                        selected: i == index,
                        button: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onChanged(i);
                          },
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 200),
                              style: AppText.body(
                                15,
                                weight: i == index ? FontWeight.w700 : FontWeight.w600,
                                color: i == index ? Brand.onOrange : c.textSecondary,
                              ),
                              child: Text(labels[i]),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// − qty + control.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 20,
    this.compact = false,
    this.itemName,
  });
  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final bool compact;
  final String? itemName;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final btn = compact ? 32.0 : 44.0;
    final suffix = itemName == null ? '' : ' of $itemName';
    Widget b(IconData icon, String tip, VoidCallback? onTap) => Tooltip(
      message: tip,
      child: Semantics(
        button: true,
        label: tip,
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          scale: .85,
          haptic: true,
          child: Container(
            width: btn,
            height: btn,
            decoration: BoxDecoration(color: compact ? Colors.transparent : c.control, shape: BoxShape.circle),
            child: Icon(icon, size: compact ? 18 : 20, color: onTap == null ? c.textMuted : c.text),
          ),
        ),
      ),
    );
    return Container(
      height: compact ? 38 : 58,
      padding: EdgeInsets.symmetric(horizontal: compact ? 3 : 6),
      decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          b(Icons.remove_rounded, 'Decrease quantity$suffix', value > min ? () => onChanged(value - 1) : null),
          SizedBox(
            width: compact ? 24 : 30,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (child, a) => ScaleTransition(
                scale: a,
                child: FadeTransition(opacity: a, child: child),
              ),
              child: Text(
                '$value',
                key: ValueKey(value),
                textAlign: TextAlign.center,
                style: compact ? AppText.body(14, weight: FontWeight.w700) : AppText.heading(18),
              ),
            ),
          ),
          b(Icons.add_rounded, 'Increase quantity$suffix', value < max ? () => onChanged(value + 1) : null),
        ],
      ),
    );
  }
}

/// Heart toggle with a pop animation.
class HeartButton extends StatefulWidget {
  const HeartButton({super.key, required this.active, required this.onToggle, required this.name, this.backdrop = false});
  final bool active;
  final VoidCallback onToggle;
  final String name;
  final bool backdrop;

  @override
  State<HeartButton> createState() => _HeartButtonState();
}

class _HeartButtonState extends State<HeartButton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  late final _scale = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.35).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
    TweenSequenceItem(tween: Tween(begin: 1.35, end: 1.0).chain(CurveTween(curve: Curves.elasticOut)), weight: 60),
  ]).animate(_c);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.active ? 'Remove ${widget.name} from favorites' : 'Save ${widget.name}';
    final icon = Icon(
      widget.active ? Icons.favorite_rounded : Icons.favorite_border_rounded,
      size: 22,
      color: widget.active ? Brand.heart : context.c.textMuted,
    );
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        toggled: widget.active,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.lightImpact();
            _c.forward(from: 0);
            widget.onToggle();
          },
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: ScaleTransition(
                scale: _scale,
                child: widget.backdrop
                    ? Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(color: context.c.background.withValues(alpha: .75), shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: Icon(
                          widget.active ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          size: 18,
                          color: widget.active ? Brand.heart : context.c.textMuted,
                        ),
                      )
                    : icon,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RatingLabel extends StatelessWidget {
  const RatingLabel(this.rating, {super.key, this.size = 12});
  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, size: size + 2, color: Brand.star),
        const SizedBox(width: 3),
        Text(
          rating.toStringAsFixed(1),
          style: AppText.body(size, weight: FontWeight.w600, color: context.c.text),
        ),
      ],
    );
  }
}

/// Small rounded tag such as "SPICY" or "Bestseller".
class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.color, this.small = false});
  final String label;
  final Color? color;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 6 : 10, vertical: small ? 2 : 4),
      decoration: BoxDecoration(
        color: (color ?? context.c.accent).withValues(alpha: .16),
        borderRadius: BorderRadius.circular(small ? 6 : 999),
      ),
      child: Text(
        label,
        style: AppText.body(small ? 10 : 12, weight: FontWeight.w700, color: color ?? context.c.accent),
      ),
    );
  }
}

class AppLogoMark extends StatelessWidget {
  const AppLogoMark({super.key, this.size = 48, this.background = Brand.orange, this.foreground = Brand.onOrange, this.radius});
  final double size;
  final Color background;
  final Color foreground;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(radius ?? size * .31)),
      alignment: Alignment.center,
      child: CustomPaint(size: Size.square(size * .66), painter: _BowlPainter(foreground)),
    );
  }
}

/// Steaming bowl logo.
class _BowlPainter extends CustomPainter {
  _BowlPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 40);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    for (final x in [14.0, 20.0, 26.0]) {
      final y0 = x == 20 ? 7.0 : 9.0;
      final p = Path()
        ..moveTo(x, y0)
        ..cubicTo(x - 2, y0 + 2, x + 2, y0 + 4, x, y0 + 6);
      canvas.drawPath(p, stroke);
    }
    final bowl = Path()
      ..moveTo(6, 19)
      ..lineTo(34, 19)
      ..cubicTo(34, 27, 27.7, 33, 20, 33)
      ..cubicTo(12.3, 33, 6, 27, 6, 19)
      ..close();
    canvas.drawPath(bowl, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BowlPainter old) => old.color != color;
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.tint = Brand.orange,
  });
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 190,
            height: 190,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [tint.withValues(alpha: .22), tint.withValues(alpha: 0)]),
            ),
            alignment: Alignment.center,
            child: Transform.rotate(
              angle: -.14,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(36),
                  border: Border.all(color: c.border),
                ),
                child: Icon(icon, size: 52, color: tint == Brand.orange ? context.c.accent : tint),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text(title, style: AppText.heading(22), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(
            message,
            style: AppText.body(15, color: c.textSecondary, height: 1.5),
            textAlign: TextAlign.center,
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: 24),
            PrimaryButton(label: actionLabel!, onPressed: onAction, height: 54, fontSize: 16),
          ],
        ],
      ),
    );
  }
}

/// Standard header row: back button, title, optional trailing.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.title, this.subtitle, this.onBack, this.trailing, this.backTooltip = 'Back'});
  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? trailing;
  final String backTooltip;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Row(
        children: [
          if (onBack != null) ...[
            CircleIconButton(icon: Icons.arrow_back_rounded, tooltip: backTooltip, onPressed: onBack),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: AppText.heading(22, letterSpacing: -.3)),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle!, style: AppText.body(13, color: context.c.textMuted)),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Rounded card surface.
class CardBox extends StatelessWidget {
  const CardBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = 20,
    this.color,
    this.border,
  });
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color? color;
  final BoxBorder? border;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? context.c.surface,
        borderRadius: BorderRadius.circular(radius),
        border: border ?? Border.all(color: context.c.border),
      ),
      child: child,
    );
  }
}

void showYLSnack(BuildContext context, String message, {IconData icon = Icons.check_circle_rounded, Color? iconColor}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(milliseconds: 1800),
      content: Row(
        children: [
          Icon(icon, color: iconColor ?? Brand.success, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    ),
  );
}
