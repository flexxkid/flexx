import 'bytecode.dart';

class FunctionPrototype {
  final String name;
  final List<String> parameters;
  final Bytecode bytecode;

  const FunctionPrototype({
    required this.name,
    required this.parameters,
    required this.bytecode,
  });

  @override
  String toString() {
    return '<function $name(${parameters.join(', ')})>';
  }
}
