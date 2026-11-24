import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

class _Slide {
  const _Slide(this.image, this.alt, this.kicker, this.title, this.body);
  final String image;
  final String alt;
  final String kicker;
  final String title;
  final String body;
}

const _slides = [
  _Slide(
    FoodImages.riceCurry,
    'Rice and curry on a banana leaf',
    'Choose',
    'Choose your favourite food',
    'Kottu, hoppers, rice & curry and more from the best kitchens near you.',
  ),
  _Slide(
    FoodImages.kottu,
    'Chicken kottu on a plate',
    'Deliver',
    'Fast delivery to your door',
    'Riders across the city bring your order hot and fresh, right when you want it.',
  ),
  _Slide(
    FoodImages.biryani,
    'A bowl of chicken biryani',
    'Track',
    'Track your order live',
    'Follow every step, from the kitchen to your doorstep, in real time.',
  ),
];

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pages = PageController();
  int _index = 0;

  bool get _isLast => _index == _slides.length - 1;

  void _finish() {
    ref.read(settingsProvider.notifier).finishOnboarding();
    context.go(Routes.login);
  }

  void _goTo(int i) => _pages.animateToPage(i, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      body: Stack(
        children: [
          const Positioned(left: -65, top: 40, child: Glow(size: Size(520, 520), opacity: .34)),
          SafeArea(
            child: Column(
              children: [
                // Top bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 16, 0),
                  child: Row(
                    children: [
                      const AppLogoMark(size: 32, radius: 10),
                      const SizedBox(width: 8),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: 'Yum'),
                            TextSpan(
                              text: 'Lanka',
                              style: TextStyle(color: context.c.accent),
                            ),
                          ],
                        ),
                        style: AppText.heading(18),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: _finish,
                        style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
                        child: Text(
                          'Skip',
                          style: AppText.body(15, weight: FontWeight.w600, color: c.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: _slides.length,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemBuilder: (context, i) => _SlideView(slide: _slides[i], controller: _pages, index: i),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
                  child: Column(
                    children: [
                      SmoothPageIndicator(
                        controller: _pages,
                        count: _slides.length,
                        onDotClicked: _goTo,
                        effect: ExpandingDotsEffect(
                          dotWidth: 8,
                          dotHeight: 8,
                          expansionFactor: 3.25,
                          spacing: 8,
                          activeDotColor: Brand.orange,
                          dotColor: c.dotInactive,
                        ),
                      ),
                      const SizedBox(height: 28),
                      SizedBox(
                        height: 58,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          transitionBuilder: (child, a) => FadeTransition(
                            opacity: a,
                            child: ScaleTransition(scale: Tween(begin: .94, end: 1.0).animate(a), child: child),
                          ),
                          child: _isLast
                              ? PrimaryButton(
                                  key: const ValueKey('start'),
                                  label: 'Get Started',
                                  trailing: const Icon(Icons.arrow_forward_rounded),
                                  onPressed: _finish,
                                )
                              : Row(
                                  key: const ValueKey('next'),
                                  children: [
                                    AnimatedOpacity(
                                      duration: const Duration(milliseconds: 200),
                                      opacity: _index == 0 ? .4 : 1,
                                      child: CircleIconButton(
                                        icon: Icons.chevron_left_rounded,
                                        tooltip: 'Previous slide',
                                        size: 58,
                                        onPressed: _index == 0 ? null : () => _goTo(_index - 1),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: PrimaryButton(label: 'Next', onPressed: () => _goTo(_index + 1)),
                                    ),
                                  ],
                                ),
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

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide, required this.controller, required this.index});
  final _Slide slide;
  final PageController controller;
  final int index;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        // Parallax: the dish moves and fades slightly as the page is swiped.
        final page = controller.hasClients && controller.position.haveDimensions ? controller.page ?? 0 : 0.0;
        final delta = (index - page).clamp(-1.0, 1.0);
        return Opacity(
          opacity: (1 - delta.abs() * .6).clamp(0, 1),
          child: Transform.translate(offset: Offset(delta * 60, 0), child: child),
        );
      },
      child: LayoutBuilder(
        builder: (context, box) {
          final circle = (box.maxHeight * .5).clamp(200.0, 300.0);
          return SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: circle,
                    height: circle,
                    decoration: BoxDecoration(
                      color: c.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.border),
                      boxShadow: [
                        BoxShadow(color: Brand.orange.withValues(alpha: .18), blurRadius: 80, offset: const Offset(0, 30)),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: FoodImage(slide.image, size: circle * .87, semanticLabel: slide.alt)
                        .animate(onPlay: (ctl) => ctl.repeat(reverse: true))
                        .moveY(begin: -4, end: 4, duration: 2400.ms, curve: Curves.easeInOut),
                  ),
                  const SizedBox(height: 26),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Brand.orange.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      slide.kicker,
                      style: AppText.body(13, weight: FontWeight.w600, color: context.c.accent),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(slide.title, textAlign: TextAlign.center, style: AppText.heading(30, letterSpacing: -.6, height: 1.15)),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      slide.body,
                      textAlign: TextAlign.center,
                      style: AppText.body(15, color: c.textSecondary, height: 1.55),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
