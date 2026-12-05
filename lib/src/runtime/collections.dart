import 'module_namespace.dart';

class FlexxCollections {
  static int integer(Object? value) {
    if (value is! num || !value.isFinite || value != value.truncate()) {
      throw StateError('Expected an integer index.');
    }

    return value.toInt();
  }

  static int index(Object? value, int length) {
    final result = integer(value);

    if (result < 0 || result >= length) {
      throw RangeError.range(result, 0, length - 1, 'index');
    }

    return result;
  }

  static Object? key(Object? value) {
    if (value == null || value is String || value is num || value is bool) {
      return value;
    }

    throw StateError('Invalid dictionary key type.');
  }

  static Object? get(Object? target, Object? position) {
    if (target is List) {
      return target[index(position, target.length)];
    }

    if (target is String) {
      final requested = integer(position);

      if (requested < 0) {
        throw RangeError.value(requested, 'index');
      }

      var offset = 0;

      for (final character in target.runes) {
        if (offset == requested) {
          return String.fromCharCode(character);
        }

        offset++;
      }

      throw RangeError.range(requested, 0, offset - 1, 'index');
    }

    if (target is Map) {
      final normalized = key(position);

      if (!target.containsKey(normalized)) {
        throw StateError('Dictionary key not found: $position');
      }

      return target[normalized];
    }

    throw StateError('Value does not support indexing.');
  }

  static Object? set(Object? target, Object? position, Object? value) {
    if (target is ModuleNamespace) {
      throw StateError(
        'Module namespaces are read-only. '
        'Cannot assign export: $position.',
      );
    }

    if (target is List) {
      target[index(position, target.length)] = value;
      return value;
    }

    if (target is Map) {
      target[key(position)] = value;
      return value;
    }

    throw StateError('Value does not support indexed assignment.');
  }
}
