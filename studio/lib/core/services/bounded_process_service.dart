import 'dart:async';
import 'dart:convert';
import 'dart:io';

class BoundedProcessResult {
  final int exitCode;
  final String stdout;
  final String stderr;

  const BoundedProcessResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });
}

class BoundedProcessService {
  const BoundedProcessService();

  Future<BoundedProcessResult> collect(
    Process process, {
    Duration timeout = const Duration(seconds: 60),
    int outputLimit = 1000000,
  }) async {
    if (outputLimit < 1 || timeout <= Duration.zero) {
      process.kill(ProcessSignal.sigkill);

      throw ArgumentError('Invalid process resource limits.');
    }

    final output = StringBuffer();
    final errors = StringBuffer();

    final outputDone = Completer<void>();
    final errorsDone = Completer<void>();

    var exceeded = false;

    void append(StringBuffer buffer, String text) {
      if (exceeded) return;

      final remaining = outputLimit - output.length - errors.length;

      if (text.length > remaining) {
        if (remaining > 0) {
          buffer.write(text.substring(0, remaining));
        }

        exceeded = true;

        process.kill(ProcessSignal.sigkill);

        return;
      }

      buffer.write(text);
    }

    final stdoutSubscription = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(
          (text) => append(output, text),
          onError: (Object error, StackTrace stack) {
            if (!outputDone.isCompleted) {
              outputDone.completeError(error, stack);
            }
          },
          onDone: () {
            if (!outputDone.isCompleted) {
              outputDone.complete();
            }
          },
        );

    final stderrSubscription = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(
          (text) => append(errors, text),
          onError: (Object error, StackTrace stack) {
            if (!errorsDone.isCompleted) {
              errorsDone.completeError(error, stack);
            }
          },
          onDone: () {
            if (!errorsDone.isCompleted) {
              errorsDone.complete();
            }
          },
        );

    int? exitCode;

    try {
      await Future.wait<void>([
        process.exitCode.then<void>((code) {
          exitCode = code;
        }),
        outputDone.future,
        errorsDone.future,
      ], eagerError: true).timeout(timeout);

      if (exceeded) {
        throw StateError('Process exceeded its output limit.');
      }

      return BoundedProcessResult(
        exitCode: exitCode!,
        stdout: output.toString(),
        stderr: errors.toString(),
      );
    } on TimeoutException {
      throw StateError('Process exceeded its execution time limit.');
    } finally {
      if (exitCode == null) {
        process.kill(ProcessSignal.sigkill);

        try {
          await process.exitCode.timeout(const Duration(seconds: 2));
        } on TimeoutException {
          // Process termination could not be confirmed.
        }
      }

      await stdoutSubscription.cancel();
      await stderrSubscription.cancel();
    }
  }
}
