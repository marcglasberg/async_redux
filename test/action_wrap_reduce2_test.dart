import 'package:async_redux/async_redux.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an inherited wrapReduce leaves the action synchronous', () {
    final store = Store<int>(initialState: 5);
    addTearDown(store.teardown);
    final action = _Tracked();

    expect(action.isSync(), isTrue);
    expect(store.dispatchSync(action).isCompletedOk, isTrue);
    expect(action.reduceCalls, 1);
    expect(action.wrapCalls, 0);
    expect(store.state, 6);
  });

  for (final nullable in [false, true]) {
    test('an async wrapReduce runs once: nullable=$nullable', () async {
      final store = Store<int>(initialState: 5);
      addTearDown(store.teardown);
      final action = nullable ? _AsyncNullable() : _Async();

      expect(action.isSync(), isFalse);
      final status = await store.dispatchAndWait(action);
      expect(status.isCompletedOk, isTrue);
      expect(action.reduceCalls, 1);
      expect(action.wrapCalls, 1);
      expect(store.state, nullable ? 5 : 6);
    });

    test('a sync wrapReduce is rejected before execution: nullable=$nullable', () {
      final store = Store<int>(initialState: 5);
      addTearDown(store.teardown);
      final action = nullable ? _SyncNullable() : _Sync();

      expect(action.isSync(), isTrue);
      expect(
        () => store.dispatchSync(action),
        throwsA(isA<StoreException>().having(
          (error) => error.toString(),
          'message',
          contains('should return `Future<St?>`'),
        )),
      );
      expect(action.status.isCompletedFailed, isTrue);
      expect(action.reduceCalls, 0);
      expect(action.wrapCalls, 0);
      expect(store.state, 5);
    });
  }
}

class _Tracked extends ReduxAction<int> {
  int reduceCalls = 0;
  int wrapCalls = 0;

  @override
  int reduce() {
    reduceCalls++;
    return state + 1;
  }
}

class _AsyncNullable extends _Tracked {
  @override
  Future<int?> wrapReduce(Reducer<int> reduce) async {
    wrapCalls++;
    await reduce();
    return null;
  }
}

class _Async extends _Tracked {
  @override
  Future<int> wrapReduce(Reducer<int> reduce) async {
    wrapCalls++;
    return (await reduce())!;
  }
}

class _SyncNullable extends _Tracked {
  @override
  // Intentionally invalid: Store must reject synchronous wrappers.
  // ignore: async_redux_lints/wrap_reduce_return_type
  int? wrapReduce(Reducer<int> reduce) {
    wrapCalls++;
    return null;
  }
}

class _Sync extends _Tracked {
  @override
  // Intentionally invalid: Store must reject synchronous wrappers.
  // ignore: async_redux_lints/wrap_reduce_return_type
  int wrapReduce(Reducer<int> reduce) {
    wrapCalls++;
    return 0;
  }
}
