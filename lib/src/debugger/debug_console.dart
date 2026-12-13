import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import '../engine/flexx_engine.dart';
import '../compiler/bytecode.dart';
import '../compiler/function_prototype.dart';
import '../vm/virtual_machine.dart';
import 'debug_controller.dart';
import 'debug_models.dart';
import 'debug_protocol.dart';

class DebugConsole {
  Future<int> run(String filename) async {
    void emit(Map<String, Object?> event) {
      stdout.writeln(jsonEncode(event));
    }

    final controller = DebugController();
    final protocol = DebugProtocol(controller);
    final inputs = Queue<String>();

    StreamSubscription<String>? commands;
    Completer<void>? waiting;

    void wake() {
      final pending = waiting;

      if (pending != null && !pending.isCompleted) {
        pending.complete();
      }
    }

    try {
      final file = File(filename);
      final path = await file.resolveSymbolicLinks();
      final source = await file.readAsString();

      const engine = FlexxEngine();

      final bytecode = path.toLowerCase().endsWith('.fxb')
          ? engine.load(source)
          : engine.compile(source, filename: path, strict: true);

      if (bytecode.sourceLocations.isEmpty) {
        throw StateError('No source mapping available. Rebuild the program.');
      }

      commands = stdin
          .transform(const Utf8Decoder())
          .transform(const LineSplitter())
          .listen(
            (line) {
              try {
                final decoded = jsonDecode(line);

                if (decoded is Map && decoded['command'] == 'input') {
                  final value = decoded['text'];

                  if (value is! String) {
                    throw const FormatException('Input text must be a string.');
                  }

                  if (inputs.length >= 256 || value.length > 65536) {
                    throw const FormatException(
                      'Debugger input limit exceeded.',
                    );
                  }

                  inputs.add(value);

                  emit({
                    'event': 'response',
                    'success': true,
                    'command': 'input',
                    'requestId': decoded['requestId'],
                  });
                } else {
                  emit(protocol.handle(line));
                }
              } catch (error) {
                emit({
                  'event': 'response',
                  'success': false,
                  'message': error.toString(),
                });
              }

              wake();
            },
            onDone: () {
              controller.requestStop();
              wake();
            },
            onError: (Object error) {
              controller.requestStop();
              wake();

              emit({'event': 'error', 'message': error.toString()});
            },
          );

      final vm = VirtualMachine(
        onPrint: (value) {
          emit({'event': 'output', 'text': value.toString()});
        },
      );

      emit({
        'event': 'ready',
        'protocolVersion': 1,
        'file': path,
        'sources': {path, ..._sourceFiles(bytecode)}.toList(),
      });

      await vm.debugRun(
        bytecode,
        controller: controller,
        onInput: (prompt) async {
          emit({
            'event': 'inputPrompt',
            'text': prompt,
            'waiting': inputs.isEmpty,
          });

          while (inputs.isEmpty && !controller.stopRequested) {
            waiting = Completer<void>();
            await waiting!.future;
            waiting = null;
          }

          return controller.stopRequested ? null : inputs.removeFirst();
        },
        onPause: (snapshot) async {
          emit({'event': 'paused', ...snapshot.toJson()});

          while (controller.isPaused) {
            waiting = Completer<void>();
            await waiting!.future;
            waiting = null;
          }
        },
        onFailure: (snapshot, error) {
          emit({
            'event': 'runtimeError',
            ...snapshot.toJson(),
            'message': error.toString(),
          });
        },
      );

      emit({'event': 'terminated', 'state': controller.state.name});

      return controller.state == DebugState.stopped ? 130 : 0;
    } catch (error) {
      emit({'event': 'error', 'message': error.toString()});

      emit({'event': 'terminated', 'state': 'failed'});

      return 1;
    } finally {
      await commands?.cancel();
      await stdout.flush();
    }
  }

  Iterable<String> _sourceFiles(Bytecode bytecode) sync* {
    yield* bytecode.sourceLocations.values
        .map((location) => location.file)
        .toSet();
    for (final function in bytecode.constants.whereType<FunctionPrototype>()) {
      yield* _sourceFiles(function.bytecode);
    }
  }
}
