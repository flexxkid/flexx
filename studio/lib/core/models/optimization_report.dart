import 'dart:convert';

class OptimizationReport {
  final int originalInstructions;
  final int optimizedInstructions;
  final int originalConstants;
  final int optimizedConstants;
  final int foldedExpressions;
  final int removedInstructions;
  final int passes;
  final String? inputVersion;

  const OptimizationReport({
    required this.originalInstructions,
    required this.optimizedInstructions,
    required this.originalConstants,
    required this.optimizedConstants,
    required this.foldedExpressions,
    required this.removedInstructions,
    required this.passes,
    this.inputVersion,
  });

  int get instructionsSaved => originalInstructions - optimizedInstructions;

  int get constantsSaved => originalConstants - optimizedConstants;

  double get instructionReduction => originalInstructions == 0
      ? 0
      : instructionsSaved / originalInstructions * 100;

  double get constantReduction =>
      originalConstants == 0 ? 0 : constantsSaved / originalConstants * 100;

  factory OptimizationReport.fromJson(String source) {
    final decoded = jsonDecode(source);

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid optimization report.');
    }

    int read(String key) {
      final value = decoded[key];

      if (value is! int || value < 0) {
        throw FormatException('Invalid optimization metric: $key.');
      }

      return value;
    }

    return OptimizationReport(
      originalInstructions: read('originalInstructions'),
      optimizedInstructions: read('optimizedInstructions'),
      originalConstants: read('originalConstants'),
      optimizedConstants: read('optimizedConstants'),
      foldedExpressions: read('foldedExpressions'),
      removedInstructions: read('removedInstructions'),
      passes: read('passes'),
      inputVersion: decoded['inputVersion'] as String?,
    );
  }
}
