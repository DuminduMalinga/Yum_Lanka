import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yum_lanka/core/theme/app_colors.dart';
import 'package:yum_lanka/core/widgets/common.dart';

void main() {
  Future<void> show(WidgetTester tester, String asset) => tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(extensions: const [YLColors.dark]),
      home: Center(child: FoodImage(asset, size: 100)),
    ),
  );

  testWidgets('does not show the old cartoon drawings: an SVG gets a plain placeholder', (tester) async {
    await show(tester, 'assets/images/kottu.svg');
    expect(find.byIcon(Icons.restaurant_rounded), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  for (final extension in ['png', 'webp', 'PNG']) {
    testWidgets('loads .$extension files as bitmaps, decoded near the shown size', (tester) async {
      await show(tester, 'assets/images/dishes/example.$extension');
      expect(find.byIcon(Icons.restaurant_rounded), findsNothing);
      final provider = tester.widget<Image>(find.byType(Image)).image as ResizeImage;
      expect(provider.width, (100 * tester.view.devicePixelRatio).ceil());
    });
  }

  testWidgets('shows a stand-in icon when a bitmap is missing', (tester) async {
    await show(tester, 'assets/images/dishes/missing.webp');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    expect(find.byIcon(Icons.restaurant_rounded), findsOneWidget);
  });
}
