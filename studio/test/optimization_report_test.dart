import 'dart:convert';

import 'package:flexx_studio/core/models/optimization_report.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, Object> metrics() => {
    'originalInstructions': 72,
    'optimizedInstructions': 54,
    'originalConstants': 20,
    'optimizedConstants': 10,
    'foldedExpressions': 9,
    'removedInstructions': 18,
    'passes': 4,
  };

  OptimizationReport parse() {
    return OptimizationReport.fromJson(jsonEncode(metrics()));
  }

  test('parses compiler optimization report', () {
    final report = parse();

    expect(report.originalInstructions, 72);
    expect(report.optimizedInstructions, 54);
    expect(report.passes, 4);
  });

  test('calculates saved instructions', () {
    expect(parse().instructionsSaved, 18);
  });

  test('calculates saved constants', () {
    expect(parse().constantsSaved, 10);
  });

  test('calculates instruction reduction', () {
    expect(parse().instructionReduction, closeTo(25, 0.001));
  });

  test('calculates constant pool reduction', () {
    expect(parse().constantReduction, closeTo(50, 0.001));
  });

  test('handles zero original metrics', () {
    final data = metrics();

    data['originalInstructions'] = 0;
    data['optimizedInstructions'] = 0;
    data['originalConstants'] = 0;
    data['optimizedConstants'] = 0;

    final report = OptimizationReport.fromJson(jsonEncode(data));

    expect(report.instructionReduction, 0);
    expect(report.constantReduction, 0);
  });

  test('rejects malformed JSON', () {
    expect(
      () => OptimizationReport.fromJson('invalid JSON'),
      throwsFormatException,
    );
  });

  test('rejects invalid report structure', () {
    expect(() => OptimizationReport.fromJson('[]'), throwsFormatException);
  });

  test('rejects missing metrics', () {
    final data = metrics()..remove('originalInstructions');

    expect(
      () => OptimizationReport.fromJson(jsonEncode(data)),
      throwsFormatException,
    );
  });

  test('rejects negative metrics', () {
    final data = metrics();

    data['passes'] = -1;

    expect(
      () => OptimizationReport.fromJson(jsonEncode(data)),
      throwsFormatException,
    );
  });

  test('rejects incorrectly typed metrics', () {
    final data = metrics();

    data['passes'] = 'four';

    expect(
      () => OptimizationReport.fromJson(jsonEncode(data)),
      throwsFormatException,
    );
  });
}
