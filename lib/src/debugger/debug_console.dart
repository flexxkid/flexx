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
    final output = stdout.nonBlocking;
    var outputPending = false;
    Future<void>? flushing;
    final queued = <String>[];
    void emit(Map<String, Object?> event) {
      final line = jsonEncode(event);
      if (flushing == null) {
        output.writeln(line);
      } else {
        queued.add(line);
      }
      outputPending = true;
    }

    Future<void> flushOutput() async {
      if (!outputPending) return;
      outputPending = false;
      await (flushing = output.flush());
      flushing = null;
      for (final line in queued) {
        output.writeln(line);
      }
      queued.clear();
    }

    final controller = DebugController();
    final protocol = DebugProtocol(controller);
    final inputs = Queue<String>();

    StreamSubscription<String>? commands;
    Completer<void>? waiting;
    int? inputPrompt;
    var nextInputPrompt = 0;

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

      final locations = <String, Set<int>>{};
      _collectLocations(bytecode, locations);
      if (locations.isEmpty) {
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
                  final prompt = decoded['promptId'];
                  if (prompt != null &&
                      (prompt != inputPrompt || inputs.isNotEmpty)) {
                    emit({
                      'event': 'response',
                      'success': false,
                      'command': 'input',
                      'requestId': decoded['requestId'],
                      'message': 'This input prompt is no longer waiting.',
                    });
                    return;
                  }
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
                    'promptId': ?prompt,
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
          final text = value.toString();
          const lineLimit = 32768;
          emit({
            'event': 'output',
            'text': text.length <= lineLimit
                ? text
                : '${text.substring(0, lineLimit)}… [debug output line truncated]',
          });
        },
      );

      emit({
        'event': 'ready',
        'protocolVersion': 1,
        'file': path,
        'sources': {path, ...locations.keys}.toList(),
        'breakpointLines': {
          for (final entry in locations.entries)
            entry.key: entry.value.toList()..sort(),
        },
      });

      await vm.debugRun(
        bytecode,
        controller: controller,
        onYield: flushOutput,
        onInput: (prompt) async {
          inputPrompt = ++nextInputPrompt;
          emit({
            'event': 'inputPrompt',
            'text': prompt,
            'waiting': inputs.isEmpty,
            'promptId': inputPrompt,
          });

          while (inputs.isEmpty && !controller.stopRequested) {
            waiting = Completer<void>();
            await waiting!.future;
            waiting = null;
          }

          inputPrompt = null;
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
      await flushOutput();
    }
  }

  void _collectLocations(Bytecode bytecode, Map<String, Set<int>> locations) {
    for (final location in bytecode.sourceLocations.values) {
      locations.putIfAbsent(location.file, () => {}).add(location.line);
    }
    for (final function in bytecode.constants.whereType<FunctionPrototype>()) {
      _collectLocations(function.bytecode, locations);
    }
  }
}
