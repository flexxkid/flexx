import 'standard_library.dart';

import 'dart:io';

import 'environment.dart';

typedef InputReader = String? Function(String prompt);

abstract interface class FlexxCallable {}

class NativeFunction implements FlexxCallable {
  final String name;
  final int arity;
  final Object? Function(List<Object?>) implementation;

  const NativeFunction(this.name, this.arity, this.implementation);

  Object? invoke(List<Object?> arguments) {
    if (arguments.length != arity) {
      throw StateError(
        '$name expects $arity arguments, '
        'but received ${arguments.length}.',
      );
    }

    return implementation(arguments);
  }

  @override
  String toString() => '<native function $name>';
}

class Builtins {
  static String? readInput(String prompt) {
    stdout.write(prompt);
    return stdin.readLineSync();
  }

  static void install(Environment environment, {InputReader? onInput}) {
    final reader = onInput ?? readInput;

    final functions = <NativeFunction>[
      NativeFunction('input', 1, (arguments) {
        return reader(arguments.single.toString());
      }),

      NativeFunction('number', 1, (arguments) {
        final value = arguments.single;

        if (value is num) {
          return value.toDouble();
        }

        if (value is bool) {
          return value ? 1.0 : 0.0;
        }

        if (value is String) {
          final result = double.tryParse(value.trim());

          if (result != null && result.isFinite) {
            return result;
          }
        }

        throw StateError('Cannot convert "$value" to a number.');
      }),

      NativeFunction('string', 1, (arguments) {
        return arguments.single.toString();
      }),

      NativeFunction('boolean', 1, (arguments) {
        final value = arguments.single;

        if (value == null) return false;
        if (value is bool) return value;
        if (value is num) return value != 0;

        if (value is String) {
          final normalized = value.trim().toLowerCase();

          if (normalized == 'true') return true;
          if (normalized == 'false') return false;

          return normalized.isNotEmpty;
        }

        return true;
      }),

      NativeFunction('type', 1, (arguments) {
        final value = arguments.single;

        if (value == null) return 'null';
        if (value is num) return 'number';
        if (value is String) return 'string';
        if (value is bool) return 'boolean';
        if (value is FlexxCallable) return 'function';
        if (value is List) return 'list';
        if (value is Map) return 'map';

        return 'object';
      }),
    ];

    functions.addAll(StandardLibrary.functions());

    for (final function in functions) {
      if (!environment.contains(function.name)) {
        environment.define(function.name, function);
      }
    }
  }
}
