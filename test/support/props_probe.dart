import 'package:async_redux/async_redux.dart';

/// Exercises the protected prop API through a dispatched no-op action.
class PropsProbe<St> extends ReduxAction<St> {
  PropsProbe(Store<St> store) {
    store.dispatchSync(this);
  }

  @override
  St? reduce() => null;

  V read<V>(Object? key) => prop<V>(key);
  void write(Object? key, Object? value) => setProp(key, value);
  Future<void> disposeOne(Object? key) => disposeProp(key);
  Future<void> disposeAll([bool Function({Object? key, Object? value})? predicate]) =>
      disposeProps(predicate);

  Map<Object?, Object?> get snapshot {
    final result = <Object?, Object?>{};
    disposeProps(({key, value}) {
      result[key] = value;
      return false;
    });
    return result;
  }
}
