class Environment {
  final Environment? enclosing;

  final Map<String, Object?> _values = {};
  final Set<String> _constants = {};

  Environment({this.enclosing}) {
    if (enclosing == null) {
      defineConstant('PI', 3.141592653589793);
    }
  }

  void define(String name, Object? value) {
    if (_constants.contains(name)) {
      throw StateError('Cannot redefine constant "$name".');
    }

    _values[name] = value;
  }

  void defineConstant(String name, Object? value) {
    if (_values.containsKey(name)) {
      throw StateError('Variable "$name" is already defined in this scope.');
    }

    _values[name] = value;
    _constants.add(name);
  }

  Object? get(String name) {
    if (_values.containsKey(name)) {
      return _values[name];
    }

    if (enclosing != null) {
      return enclosing!.get(name);
    }

    throw Exception('Undefined variable "$name".');
  }

  void assign(String name, Object? value) {
    if (_values.containsKey(name)) {
      if (_constants.contains(name)) {
        throw StateError('Cannot assign to constant "$name".');
      }

      _values[name] = value;
      return;
    }

    if (enclosing != null) {
      enclosing!.assign(name, value);
      return;
    }

    throw Exception('Undefined variable "$name".');
  }

  // Nearest bindings come first, so the debugger can stop at its preview
  // limit without flattening the lexical environment of every frame.
  Iterable<MapEntry<String, Object?>> debugBindings() sync* {
    final seen = <String>{};
    for (Environment? scope = this; scope != null; scope = scope.enclosing) {
      for (final binding in scope._values.entries) {
        if (seen.add(binding.key)) yield binding;
      }
    }
  }

  Map<String, Object?> visibleBindings() {
    return Map.unmodifiable({...?enclosing?.visibleBindings(), ..._values});
  }

  bool containsLocal(String name) {
    return _values.containsKey(name);
  }

  bool contains(String name) {
    return _values.containsKey(name) || (enclosing?.contains(name) ?? false);
  }
}
