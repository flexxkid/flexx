import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flexx_studio/core/services/compiler_service.dart';
import 'package:flexx_studio/core/services/debugger_service.dart';
import 'package:flexx_studio/features/compiler/output_panel.dart';
import 'package:flexx_studio/features/shell/studio_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory toolchain;
  late File compiler;

  setUpAll(() async {
    toolchain = await Directory.systemTemp.createTemp('studio-test-compiler-');
    compiler = File('${toolchain.path}/flexx');
    final cache = File(Platform.resolvedExecutable).parent.parent.parent.parent;
    final dart = File('${cache.path}/dart-sdk/bin/dart');
    final result = await Process.run(
      dart.path,
      ['compile', 'exe', 'bin/flexx.dart', '-o', compiler.path],
      workingDirectory: Directory.current.parent.path,
      environment: {'CI': 'true'},
    );
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  });

  tearDownAll(() => toolchain.delete(recursive: true));

  testWidgets(
    'toolbar and shortcuts drive the compiler and protect current source',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final workspace = await tester.runAsync(
        () => Directory.systemTemp.createTemp('Studio Café '),
      );
      addTearDown(() => workspace!.delete(recursive: true));
      final source = File('${workspace!.path}/First program.flexx');
      final loop = File('${workspace.path}/loop.flexx');
      final artifact = File('${workspace.path}/compiled Café.fxb');
      final inputSource = File('${workspace.path}/input.flexx');
      var paths = [source.path];

      await tester.runAsync(() async {
        await source.writeAsString('Flexx { print "old"; }\n');
        await loop.writeAsString('Flexx { while (true) {} }\n');
        await inputSource.writeAsString(
          'Flexx { print input("First?"); print input("Second?"); }\n',
        );
      });

      const dialogs = MethodChannel('plugins.flutter.io/file_selector');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        dialogs,
        (call) async => switch (call.method) {
          'openFile' => paths,
          'getSavePath' => artifact.path,
          _ => null,
        },
      );
      addTearDown(() => messenger.setMockMethodCallHandler(dialogs, null));

      final debugger = StudioDebugger(
        resolveCompiler: () async => compiler.path,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: StudioShell(
            detectCompiler: false,
            debugger: debugger,
            onToggleTheme: () {},
            compilerSession: CompilerSession(
              resolveCompiler: () async => compiler.path,
            ),
          ),
        ),
      );

      Future<void> until(bool Function() ready) async {
        for (var attempt = 0; attempt < 200; attempt++) {
          await tester.pump(const Duration(milliseconds: 35));
          if (ready()) return;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
        }
        fail('Timed out waiting for Studio UI. ${tester.takeException()}');
      }

      bool text(String label) => find.text(label).evaluate().isNotEmpty;
      final run = find.widgetWithText(TextButton, 'Run');
      final stop = find.widgetWithText(TextButton, 'Stop');
      bool enabled(Finder finder) =>
          tester.widget<TextButton>(finder).onPressed != null;
      final editor = find.byKey(ValueKey('editor:${source.path}'));
      final output = find.byType(OutputPanel, skipOffstage: false);

      Future<void> shortcut(
        LogicalKeyboardKey key, {
        LogicalKeyboardKey? modifier,
      }) async {
        if (modifier != null) await tester.sendKeyDownEvent(modifier);
        await tester.sendKeyEvent(key);
        if (modifier != null) await tester.sendKeyUpEvent(modifier);
        await tester.pump();
      }

      Future<void> open(String path) async {
        paths = [path];
        await shortcut(
          LogicalKeyboardKey.keyO,
          modifier: LogicalKeyboardKey.controlLeft,
        );
        await until(
          () => find.byKey(ValueKey('editor:$path')).evaluate().isNotEmpty,
        );
      }

      expect(enabled(run), isFalse);
      await open(source.path);
      expect(enabled(run), isTrue);

      await tester.enterText(
        editor,
        'Flexx {\n    print "latest" // keep comment\n}\n',
      );
      await tester.tap(find.widgetWithText(TextButton, 'Check'));
      await until(() => text('Validation failed'));
      expect(text('Expected ";" after value.'), isTrue);
      await tester.tap(find.byTooltip('Preview Quick Fix'));
      await until(() => text('Insert missing semicolon?'));
      await tester.tap(find.text('Apply and check'));
      await until(() => text('Validation successful'));
      expect(
        await tester.runAsync(source.readAsString),
        contains('print "latest"; // keep comment'),
      );

      await tester.enterText(editor, 'Flexx { print "latest run"; }\n');
      expect(
        await tester.runAsync(source.readAsString),
        isNot(contains('latest run')),
      );
      await tester.tap(run);
      await until(
        () =>
            tester.widget<OutputPanel>(output).output.contains('latest run\n'),
      );
      expect(
        await tester.runAsync(source.readAsString),
        contains('latest run'),
      );
      await until(() => enabled(run));
      expect(
        tester.widget<OutputPanel>(output).output,
        isNot(contains('old\n')),
      );

      await tester.tap(find.widgetWithText(TextButton, 'Build'));
      final defaultArtifact = File('${workspace.path}/build/First program.fxb');
      await until(() => defaultArtifact.existsSync() && enabled(run));
      await shortcut(
        LogicalKeyboardKey.f7,
        modifier: LogicalKeyboardKey.shiftLeft,
      );
      await until(() => artifact.existsSync() && enabled(run));
      await open(artifact.path);
      expect(enabled(find.widgetWithText(TextButton, 'Build')), isFalse);
      await tester.tap(find.widgetWithText(TextButton, 'Inspect'));
      await until(() => text('Inspection of ${artifact.path}'));
      expect(find.textContaining('INSTRUCTIONS'), findsOneWidget);
      await shortcut(LogicalKeyboardKey.f5);
      await until(
        () =>
            tester.widget<OutputPanel>(output).output.contains('latest run\n'),
      );

      await until(() => enabled(run));
      await open(loop.path);
      await tester.tap(run);
      await until(
        () => enabled(stop) && tester.widget<OutputPanel>(output).running,
      );
      expect(enabled(run), isFalse);
      await tester.tap(stop);
      await until(() => text('Stopped') && enabled(run));

      await open(source.path);
      await tester.tap(run);
      await until(
        () =>
            tester.widget<OutputPanel>(output).output.contains('latest run\n'),
      );

      await until(() => enabled(run));
      await tester.enterText(editor, 'Flexx { print "protected at close"; }');
      AppExitResponse? exitResponse;
      tester.binding.handleRequestAppExit().then((response) {
        exitResponse = response;
      });
      await until(() => text('Close Flexx Studio?'));
      await tester.tap(find.text('Cancel'));
      await until(() => exitResponse != null);
      expect(exitResponse, AppExitResponse.cancel);
      expect(
        await tester.runAsync(source.readAsString),
        contains('latest run'),
      );

      await tester.pumpAndSettle();
      exitResponse = null;
      tester.binding.handleRequestAppExit().then((response) {
        exitResponse = response;
      });
      await until(() => text('Close Flexx Studio?'));
      await tester.tap(find.text('Save all and close'));
      await until(() => exitResponse != null);
      expect(exitResponse, AppExitResponse.exit);
      expect(
        await tester.runAsync(source.readAsString),
        contains('protected at close'),
      );
      await tester.pumpAndSettle();

      await open(inputSource.path);
      await shortcut(
        LogicalKeyboardKey.f5,
        modifier: LogicalKeyboardKey.controlLeft,
      );
      await until(() => debugger.paused);
      final inputEditor = find.byKey(ValueKey('editor:${inputSource.path}'));
      expect(tester.widget<TextField>(inputEditor).readOnly, isTrue);
      await tester.tap(find.byTooltip('Continue'));
      await until(() => debugger.waitingForInput);
      expect(debugger.sendInput('Zoë'), isTrue);
      expect(debugger.sendInput('duplicate'), isFalse);
      await until(
        () => debugger.waitingForInput && debugger.output.contains('Second?'),
      );
      await tester.tap(find.byTooltip('Hide debugger'));
      await tester.pump();
      expect(debugger.waitingForInput, isTrue);
      await tester.tap(find.byTooltip('Show debugger'));
      await tester.pump();
      final firstSession = debugger.sessionId;
      await tester.tap(find.byTooltip('Restart'));
      await until(() => debugger.sessionId > firstSession && debugger.paused);
      expect(debugger.output, isNot(contains('Zoë')));
      await tester.tap(find.byTooltip('Continue'));
      await until(() => debugger.waitingForInput);
      await tester.tap(find.byTooltip('Close debugger'));
      await until(() => !debugger.active);
      expect(tester.widget<TextField>(inputEditor).readOnly, isFalse);

      await open(source.path);
      await tester.enterText(editor, 'Flexx { print "editor"; }');
      await tester.runAsync(
        () => source.writeAsString('Flexx { print "external"; }'),
      );
      await tester.tap(find.byTooltip('Save file'));
      await until(
        () => find
            .textContaining('changed outside Flexx Studio')
            .evaluate()
            .isNotEmpty,
      );
      expect(await tester.runAsync(source.readAsString), contains('external'));
      expect(tester.takeException(), isNull);
    },
  );
}
