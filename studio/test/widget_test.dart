import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flexx_studio/main.dart';

void main() {
  testWidgets('Studio launches successfully', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));

    addTearDown(() {
      return tester.binding.setSurfaceSize(null);
    });

    await tester.pumpWidget(const FlexxStudio(detectCompiler: false));

    await tester.pumpAndSettle();

    expect(find.text('Flexx Studio'), findsWidgets);

    expect(find.text('EXPLORER'), findsOneWidget);

    expect(find.text('No workspace opened'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });

  testWidgets('Studio supports theme switching', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));

    addTearDown(() {
      return tester.binding.setSurfaceSize(null);
    });

    await tester.pumpWidget(const FlexxStudio(detectCompiler: false));

    await tester.pumpAndSettle();

    var app = tester.widget<MaterialApp>(find.byType(MaterialApp));

    expect(app.themeMode, ThemeMode.dark);

    await tester.tap(find.byTooltip('Switch theme').first);

    await tester.pumpAndSettle();

    app = tester.widget<MaterialApp>(find.byType(MaterialApp));

    expect(app.themeMode, ThemeMode.light);

    expect(tester.takeException(), isNull);
  });

  testWidgets('Studio supports explorer visibility', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));

    addTearDown(() {
      return tester.binding.setSurfaceSize(null);
    });

    await tester.pumpWidget(const FlexxStudio(detectCompiler: false));

    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Explorer'));
    await tester.pumpAndSettle();

    expect(find.text('EXPLORER'), findsNothing);

    await tester.tap(find.byTooltip('Explorer'));
    await tester.pumpAndSettle();

    expect(find.text('EXPLORER'), findsOneWidget);
  });

  testWidgets('Studio supports smaller desktop windows', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 600));

    addTearDown(() {
      return tester.binding.setSurfaceSize(null);
    });

    await tester.pumpWidget(const FlexxStudio(detectCompiler: false));

    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
