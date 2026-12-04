import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flexx_studio/features/shell/widgets/responsive_toolbar.dart';

void main() {
  for (final width in [640.0, 800.0, 1024.0, 1440.0]) {
    testWidgets('trailing theme control remains accessible at $width px', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      var switched = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: 56,
                child: ResponsiveToolbar(
                  actions: [
                    for (var i = 0; i < 20; i++)
                      SizedBox(
                        width: 110,
                        child: TextButton(
                          onPressed: () {},
                          child: Text('Action $i'),
                        ),
                      ),
                  ],
                  trailing: [
                    IconButton(
                      tooltip: 'Switch theme',
                      onPressed: () {
                        switched = true;
                      },
                      icon: const Icon(Icons.dark_mode),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      final finder = find.byTooltip('Switch theme');

      expect(finder, findsOneWidget);

      final bounds = tester.getRect(finder);

      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.right, lessThanOrEqualTo(width));

      await tester.tap(finder);

      expect(switched, isTrue);
      expect(tester.takeException(), isNull);
    });
  }
}
