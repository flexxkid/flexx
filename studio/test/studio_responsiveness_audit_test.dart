import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flexx_studio/main.dart';

void main() {
  const sizes = <Size>[
    Size(640, 480),
    Size(800, 600),
    Size(1024, 768),
    Size(1280, 720),
    Size(1440, 900),
    Size(1920, 1080),
  ];

  for (final size in sizes) {
    testWidgets('Studio remains responsive at ${size.width}x${size.height}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;

      addTearDown(tester.view.resetPhysicalSize);

      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(FlexxStudio(detectCompiler: false));

      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      final themeButton = find.byTooltip('Switch theme');

      expect(themeButton, findsOneWidget);

      final rect = tester.getRect(themeButton);

      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(size.width));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(size.height));

      await tester.tap(themeButton);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Studio supports repeated viewport resizing', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);

    addTearDown(tester.view.resetPhysicalSize);

    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(FlexxStudio(detectCompiler: false));

    await tester.pumpAndSettle();

    for (final size in sizes) {
      tester.view.physicalSize = size;

      await tester.pumpAndSettle();

      expect(
        tester.takeException(),
        isNull,
        reason: 'Failed at viewport $size',
      );
    }
  });
}
