import 'dart:io';

import 'package:flexx_studio/core/services/bounded_process_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const service = BoundedProcessService();

  test('captures successful process output', () async {
    final process = await Process.start('/usr/bin/printf', ['hello']);

    final result = await service.collect(process);

    expect(result.exitCode, 0);
    expect(result.stdout, 'hello');
    expect(result.stderr, isEmpty);
  }, skip: !Platform.isLinux);

  test('preserves nonzero exit codes', () async {
    final process = await Process.start('/bin/false', []);

    final result = await service.collect(process);

    expect(result.exitCode, isNot(0));
  }, skip: !Platform.isLinux);

  test('captures stderr independently', () async {
    final process = await Process.start('/bin/bash', [
      '-c',
      'printf error >&2; exit 3',
    ]);

    final result = await service.collect(process);

    expect(result.exitCode, 3);
    expect(result.stdout, isEmpty);
    expect(result.stderr, 'error');
  }, skip: !Platform.isLinux);

  test('terminates processes exceeding their timeout', () async {
    final process = await Process.start('/usr/bin/sleep', ['30']);

    await expectLater(
      service.collect(process, timeout: const Duration(milliseconds: 200)),
      throwsA(isA<StateError>()),
    );

    expect(
      await process.exitCode.timeout(const Duration(seconds: 3)),
      isNot(0),
    );
  }, skip: !Platform.isLinux);

  test('terminates processes exceeding output limits', () async {
    final process = await Process.start('/usr/bin/yes', ['Flexx']);

    await expectLater(
      service.collect(
        process,
        outputLimit: 4096,
        timeout: const Duration(seconds: 3),
      ),
      throwsA(isA<StateError>()),
    );

    expect(
      await process.exitCode.timeout(const Duration(seconds: 3)),
      isNot(0),
    );
  }, skip: !Platform.isLinux);

  test('accepts output exactly at its limit', () async {
    final process = await Process.start('/usr/bin/printf', ['1234567890']);

    final result = await service.collect(process, outputLimit: 10);

    expect(result.stdout, '1234567890');
    expect(result.exitCode, 0);
  }, skip: !Platform.isLinux);

  test('rejects invalid output limits', () async {
    final process = await Process.start('/usr/bin/sleep', ['30']);

    await expectLater(
      service.collect(process, outputLimit: 0),
      throwsArgumentError,
    );
  }, skip: !Platform.isLinux);
}
