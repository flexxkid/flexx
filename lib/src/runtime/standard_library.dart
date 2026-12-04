import 'dart:math' as math;

import 'builtins.dart';
import 'collections.dart';

class StandardLibrary {
  static double numeric(Object? value) {
    if (value is num) {
      return value.toDouble();
    }

    throw StateError('Expected a numeric value.');
  }

  static String text(Object? value) {
    if (value is String) {
      return value;
    }

    throw StateError('Expected a string.');
  }

  static List list(Object? value) {
    if (value is List) {
      return value;
    }

    throw StateError('Expected a list.');
  }

  static Map dictionary(Object? value) {
    if (value is Map) {
      return value;
    }

    throw StateError('Expected a dictionary.');
  }

  static List<double> numbers(Object? value) {
    return list(value).map(numeric).toList();
  }

  static List<double> nonEmptyNumbers(Object? value) {
    final result = numbers(value);

    if (result.isEmpty) {
      throw StateError('Expected a non-empty numeric list.');
    }

    return result;
  }

  static double total(List<double> values) {
    return values.fold<double>(0, (a, b) => a + b);
  }

  static List<NativeFunction> functions() {
    return [
      // Collection operations

      NativeFunction('length', 1, (a) {
        final value = a.single;

        if (value is String) {
          return value.runes.length.toDouble();
        }

        if (value is List) {
          return value.length.toDouble();
        }

        if (value is Map) {
          return value.length.toDouble();
        }

        throw StateError('Value has no length.');
      }),

      NativeFunction('append', 2, (a) {
        final target = list(a[0]);

        target.add(a[1]);

        return target;
      }),

      NativeFunction('remove', 2, (a) {
        final target = a[0];

        if (target is List) {
          return target.removeAt(FlexxCollections.index(a[1], target.length));
        }

        if (target is Map) {
          return target.remove(FlexxCollections.key(a[1]));
        }

        throw StateError('Expected a list or dictionary.');
      }),

      NativeFunction('contains', 2, (a) {
        final target = a[0];

        if (target is List) {
          return target.contains(a[1]);
        }

        if (target is Map) {
          return target.containsKey(a[1]);
        }

        if (target is String) {
          return target.contains(text(a[1]));
        }

        throw StateError('Unsupported collection type.');
      }),

      NativeFunction('keys', 1, (a) {
        return dictionary(a.single).keys.toList();
      }),

      NativeFunction('values', 1, (a) {
        return dictionary(a.single).values.toList();
      }),

      NativeFunction('reverse', 1, (a) {
        return list(a.single).reversed.toList();
      }),

      NativeFunction('sort', 1, (a) {
        final result = numbers(a.single);

        result.sort();

        return result;
      }),

      // Mathematical operations
      NativeFunction('sqrt', 1, (a) {
        final value = numeric(a.single);

        if (value < 0) {
          throw StateError('Square root requires a non-negative value.');
        }

        return math.sqrt(value);
      }),

      NativeFunction('pow', 2, (a) {
        return math.pow(numeric(a[0]), numeric(a[1])).toDouble();
      }),

      NativeFunction('abs', 1, (a) {
        return numeric(a.single).abs();
      }),

      NativeFunction('round', 1, (a) {
        return numeric(a.single).roundToDouble();
      }),

      NativeFunction('floor', 1, (a) {
        return numeric(a.single).floorToDouble();
      }),

      NativeFunction('ceil', 1, (a) {
        return numeric(a.single).ceilToDouble();
      }),

      NativeFunction('sin', 1, (a) {
        return math.sin(numeric(a.single));
      }),

      NativeFunction('cos', 1, (a) {
        return math.cos(numeric(a.single));
      }),

      NativeFunction('tan', 1, (a) {
        return math.tan(numeric(a.single));
      }),

      NativeFunction('log', 1, (a) {
        final value = numeric(a.single);

        if (value <= 0) {
          throw StateError('Logarithm requires a positive value.');
        }

        return math.log(value);
      }),

      NativeFunction('log10', 1, (a) {
        final value = numeric(a.single);

        if (value <= 0) {
          throw StateError('Logarithm requires a positive value.');
        }

        return math.log(value) / math.ln10;
      }),

      NativeFunction('exp', 1, (a) {
        return math.exp(numeric(a.single));
      }),

      // Statistical operations
      NativeFunction('sum', 1, (a) {
        return total(numbers(a.single));
      }),

      NativeFunction('mean', 1, (a) {
        final values = nonEmptyNumbers(a.single);

        return total(values) / values.length;
      }),

      NativeFunction('min', 1, (a) {
        return nonEmptyNumbers(a.single).reduce((a, b) => math.min(a, b));
      }),

      NativeFunction('max', 1, (a) {
        return nonEmptyNumbers(a.single).reduce((a, b) => math.max(a, b));
      }),

      NativeFunction('median', 1, (a) {
        final values = nonEmptyNumbers(a.single)..sort();

        final middle = values.length ~/ 2;

        if (values.length.isOdd) {
          return values[middle];
        }

        return (values[middle - 1] + values[middle]) / 2;
      }),

      NativeFunction('variance', 1, (a) {
        final values = nonEmptyNumbers(a.single);
        final mean = total(values) / values.length;

        final deviations = values.map(
          (value) => math.pow(value - mean, 2).toDouble(),
        );

        return total(deviations.toList()) / values.length;
      }),

      NativeFunction('stddev', 1, (a) {
        final values = nonEmptyNumbers(a.single);
        final mean = total(values) / values.length;

        final deviations = values.map(
          (value) => math.pow(value - mean, 2).toDouble(),
        );

        return math.sqrt(total(deviations.toList()) / values.length);
      }),

      // String operations
      NativeFunction('upper', 1, (a) {
        return text(a.single).toUpperCase();
      }),

      NativeFunction('lower', 1, (a) {
        return text(a.single).toLowerCase();
      }),

      NativeFunction('trim', 1, (a) {
        return text(a.single).trim();
      }),

      NativeFunction('split', 2, (a) {
        return text(a[0]).split(text(a[1]));
      }),

      NativeFunction('join', 2, (a) {
        return list(a[0]).join(text(a[1]));
      }),

      NativeFunction('replace', 3, (a) {
        return text(a[0]).replaceAll(text(a[1]), text(a[2]));
      }),

      NativeFunction('substring', 3, (a) {
        final characters = text(a[0]).runes.toList();

        return String.fromCharCodes(
          characters.sublist(
            FlexxCollections.integer(a[1]),
            FlexxCollections.integer(a[2]),
          ),
        );
      }),

      NativeFunction('startsWith', 2, (a) {
        return text(a[0]).startsWith(text(a[1]));
      }),

      NativeFunction('endsWith', 2, (a) {
        return text(a[0]).endsWith(text(a[1]));
      }),

      NativeFunction('repeat', 2, (a) {
        final count = FlexxCollections.integer(a[1]);

        if (count < 0) {
          throw StateError('Repeat count cannot be negative.');
        }

        return text(a[0]) * count;
      }),
    ];
  }
}
