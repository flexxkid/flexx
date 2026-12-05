import 'dart:collection';

import 'environment.dart';

class ModuleNamespace extends MapBase<Object?, Object?> {
  final Environment _environment;
  final Set<String> _exports;

  ModuleNamespace(this._environment, Iterable<String> exports)
    : _exports = Set<String>.unmodifiable(exports);

  @override
  Iterable<Object?> get keys => _exports;

  @override
  bool containsKey(Object? key) {
    return key is String && _exports.contains(key);
  }

  @override
  Object? operator [](Object? key) {
    if (key is! String || !_exports.contains(key)) {
      return null;
    }

    return _environment.get(key);
  }

  Never _rejectMutation() {
    throw StateError(
      'Module namespaces are read-only. '
      'Use exported functions to modify module state.',
    );
  }

  @override
  void operator []=(Object? key, Object? value) {
    _rejectMutation();
  }

  @override
  Object? remove(Object? key) {
    _rejectMutation();
  }

  @override
  void clear() {
    _rejectMutation();
  }
}
