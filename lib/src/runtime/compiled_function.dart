import 'builtins.dart';
import '../compiler/function_prototype.dart';
import 'environment.dart';

class CompiledFunction implements FlexxCallable {
  final FunctionPrototype prototype;
  final Environment closure;

  const CompiledFunction(this.prototype, this.closure);

  @override
  String toString() => prototype.toString();
}
