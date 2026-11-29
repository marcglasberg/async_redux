import 'dart:async';

import 'package:async_redux/async_redux.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart' hide Retry;

import 'support/props_probe.dart';

void main() {
  Store<int> makeStore({
    Persistor<int>? persistor,
    Map<Object?, Object?> props = const {},
  }) {
    final store = Store<int>(initialState: 1, persistor: persistor, props: props);
    addTearDown(() async {
      store.shutdown();
      await store.teardown();
    });
    return store;
  }

  test('dispatchAndWaitAll still awaits old external work after reset', () async {
    final store = makeStore();
    final gate = Completer<void>();
    final old = _Work((_) async {
      await gate.future;
      return 99;
    });
    var completed = false;
    // Observe timing; assertions below check the final status.
    // ignore: async_redux_lints/then_on_dispatch_and_wait
    final pending = store.dispatchAndWaitAll([old]).then((actions) {
      completed = true;
      return actions;
    });
    await store.reset(_Set(11), initialState: 10);
    expect(completed, isFalse);
    expect(old.status.isCompleted, isFalse);
    gate.complete();
    expect(await pending, [old]);
    expect(old.status.isCompletedFailed, isTrue);
    expect(old.status.originalError, isA<StoreResetException>());
    expect(old.status.hasFinishedMethodAfter, isFalse);
    expect(store.state, 11);
  });

  test('reusing an old action cannot rebind its storeId', () async {
    final store = makeStore();
    final gate = Completer<void>();
    final old = _Work((_) async {
      await gate.future;
      return 99;
    });
    final pending = store.dispatchAndWait(old);
    await store.reset(_Set(11), initialState: 10);
    expect(() => store.dispatch(old), throwsA(isA<StoreException>()));
    expect(() => old.send('sync'), throwsA(isA<StoreResetException>()));
    gate.complete();
    expect((await pending).isDispatchAborted, isTrue);
    expect(store.state, 11);
  });

  test('old persistence errors cannot queue dialogs under the new storeId', () async {
    final persistor = _Persistence();
    final store = makeStore(persistor: persistor);
    store.dispatchSync(_Set(2));
    final reset = store.reset(_Set(10), initialState: 10);
    persistor.pending.removeAt(0).completeError(const UserException('old save'));
    await pumpEventQueue();
    expect(store.errors, isEmpty);
    persistor.pending.removeAt(0).complete();
    await pumpEventQueue();
    persistor.pending.removeAt(0).complete();
    await reset;
    expect(store.errors, isEmpty);
  });

  test('shutdown during reset prevents initialization', () async {
    final persistor = _Persistence();
    final store = makeStore(persistor: persistor);
    final next = _Set(11);
    final reset = store.reset(next, initialState: 10);
    final assertion = expectLater(reset, throwsA(isA<StoreException>()));
    await pumpEventQueue();
    store.shutdown();
    persistor.pending.removeAt(0).complete();
    await assertion;
    expect(next.status.isDispatched, isFalse);
    expect(store.state, 1);
  });

  for (final result in <int?>[null, 99]) {
    test(
      'discards old result $result and skips after without pretending success',
      () async {
        final store = makeStore();
        final gate = Completer<void>();
        final old = _Work((_) async {
          await gate.future;
          return result;
        });
        final pending = store.dispatchAndWait(old);
        expect(store.isWaiting(_Work), isTrue);
        await store.reset(_Set(11), initialState: 10);
        expect(store.state, 11);
        expect(store.isWaiting(_Work), isFalse);
        expect(old.status.isCompleted, isFalse);
        gate.complete();
        final status = await pending;
        expect(store.state, 11);
        expect(old.afters, 0);
        expect(status.isDispatchAborted, isTrue);
        expect(status.isCompleted, isTrue);
        expect(status.isCompletedOk, isFalse);
        expect(status.isCompletedFailed, isTrue);
        expect(status.originalError, isA<StoreResetException>());
        expect(status.hasFinishedMethodAfter, isFalse);
      },
    );
  }

  for (final method in ['dispatch', 'sync', 'wait', 'all', 'waitAll', 'state']) {
    test('old $method throws before child and interrupts following statements', () async {
      final store = makeStore();
      final gate = Completer<void>();
      var reached = false;
      var finallyRan = false;
      final old = _Work((a) async {
        await gate.future;
        try {
          a.send(method);
          reached = true;
        } finally {
          finallyRan = true;
        }
        return null;
      });
      final pending = store.dispatchAndWait(old);
      await store.reset(_Set(11), initialState: 10);
      gate.complete();
      expect((await pending).isDispatchAborted, isTrue);
      expect(reached, isFalse);
      expect(finallyRan, isTrue);
      expect(old.wrapped, 0);
      expect(old.afters, 0);
      expect(store.errors, isEmpty);
      expect(store.isFailed(_Work), isFalse);
      expect(store.state, 11);
    });
  }

  test('a captured dispatch keeps its origin even after the action finishes', () async {
    final store = makeStore();
    late void Function() saved;
    await store.dispatchAndWait(
      _Work((a) async {
        final dispatch = a.savedDispatch;
        saved = () => dispatch(_Set(99));
        await Future<void>.value();
        return null;
      }),
    );
    await store.reset(_Set(11), initialState: 10);
    expect(saved, throwsA(isA<StoreResetException>()));
    // Explicit Store access remains an external entry point.
    store.dispatchSync(_Set(12));
    expect(store.state, 12);
  });

  test('reset during before prevents reduce and after', () async {
    final store = makeStore();
    final gate = Completer<void>();
    var reduced = false;
    final old = _BeforeWork(gate, (_) async {
      reduced = true;
      return 99;
    });
    final pending = store.dispatchAndWait(old);
    await store.reset(_Set(11), initialState: 10);
    gate.complete();
    expect((await pending).isDispatchAborted, isTrue);
    expect(reduced, isFalse);
    expect(old.afters, 0);
  });

  test('normal abort still runs after', () async {
    final store = makeStore();
    final old = _Work((_) async {
      throw AbortDispatchException();
    });
    expect((await store.dispatchAndWait(old)).isDispatchAborted, isTrue);
    expect(old.afters, 1);
  });

  test('late errors never become errors of the new session', () async {
    final store = makeStore();
    final gate = Completer<void>();
    final old = _Work((_) async {
      await gate.future;
      throw const UserException('Old');
    });
    final pending = store.dispatchAndWait(old);
    await store.reset(_Set(11), initialState: 10);
    gate.complete();
    expect((await pending).isDispatchAborted, isTrue);
    expect(old.wrapped, 0);
    expect(store.errors, isEmpty);
    expect(store.isFailed(_Work), isFalse);
  });

  test(
    'reset fails pending condition/action waits, but not dispatch Futures',
    () async {
      final store = makeStore();
      final gate = Completer<void>();
      final old = _Work((_) async {
        await gate.future;
        return 99;
      });
      var finished = false;
      // Observe completion even when reset aborts this execution.
      // ignore: async_redux_lints/then_on_dispatch_and_wait
      final running = store.dispatchAndWait(old).then((s) {
        finished = true;
        return s;
      });
      final stateWait = expectLater(
        store.waitCondition((s) => s == 99),
        throwsA(isA<StoreResetException>()),
      );
      final actionsWait = expectLater(
        store.waitAllActions([]),
        throwsA(isA<StoreResetException>()),
      );
      await store.reset(_Set(11), initialState: 10);
      await Future.wait([stateWait, actionsWait]);
      expect(finished, isFalse);
      gate.complete();
      expect((await running).isDispatchAborted, isTrue);
    },
  );

  test('clears pending dialogs and failures', () async {
    final store = makeStore();
    await store.dispatchAndWait(
      _Work((_) async {
        throw const UserException('Old');
      }),
    );
    expect(store.errors, isNotEmpty);
    await store.reset(_Set(11), initialState: 10);
    expect(store.errors, isEmpty);
    expect(store.isFailed(_Work), isFalse);
  });

  test(
    'reset awaits cleanup, removes all props, and rejects external dispatch',
    () async {
      final cancelled = Completer<void>();
      final controller = StreamController<int>(onCancel: () => cancelled.future);
      // Ownership is transferred to the Store, which awaits cancellation on reset.
      // ignore: cancel_subscriptions
      final subscription = controller.stream.listen((_) {});
      final timer = Timer(const Duration(days: 1), () {});
      final store = makeStore(
        props: {'subscription': subscription, 'timer': timer, 'x': 7},
      );
      final reset = store.reset(_Set(11), initialState: 10);
      expect(timer.isActive, isFalse);
      expect(() => store.dispatch(_Set(99)), throwsA(isA<StoreException>()));
      expect(store.state, 1);
      cancelled.complete();
      await reset;
      expect(PropsProbe(store).snapshot, isEmpty);
      expect(store.state, 11);
      await controller.close();
    },
  );

  test(
    'reset serializes delete/save after a running save and starts action last',
    () async {
      final persistor = _Persistence();
      final store = makeStore(persistor: persistor);
      store.dispatchSync(_Set(2));
      expect(persistor.calls, ['persist:2']);
      final action = _Set(11);
      final reset = store.reset(action, initialState: 10);
      await pumpEventQueue();
      expect(persistor.calls, ['persist:2']);
      expect(action.status.isDispatched, isFalse);
      persistor.pending.removeAt(0).complete();
      await pumpEventQueue();
      expect(persistor.calls, ['persist:2', 'delete']);
      persistor.pending.removeAt(0).complete();
      await pumpEventQueue();
      expect(store.state, 10);
      expect(persistor.calls, ['persist:2', 'delete', 'initial:10']);
      expect(action.status.isDispatched, isFalse);
      persistor.pending.removeAt(0).complete();
      await reset;
      expect(store.state, 11);
      expect(persistor.calls, ['persist:2', 'delete', 'initial:10', 'persist:11']);
      persistor.pending.removeAt(0).complete();
      await pumpEventQueue();
    },
  );

  for (final operation in ['delete', 'initial']) {
    test('$operation failure is visible through the invalidated logout', () async {
      final persistor = _Persistence()..fail = operation;
      final store = makeStore(persistor: persistor);
      final next = _Set(11);
      final logout = _Work((a) async {
        await a.resetWith(10, next);
        return null;
      });
      final result = store.dispatchAndWait(logout);
      final assertion = expectLater(result, throwsA(same(persistor.failure)));
      await pumpEventQueue();
      if (operation == 'initial') {
        persistor.pending.removeAt(0).complete();
      }
      await assertion;
      expect(next.status.isDispatched, isFalse);
      expect(logout.afters, 0);
      final count = persistor.calls.length;
      store.dispatchSync(_Set(20)); // Reset gate released, persistence stays paused.
      await pumpEventQueue();
      expect(persistor.calls.length, count);
    });
  }

  test('synchronous initializer failure is not swallowed by old logout', () async {
    final store = makeStore();
    final failure = StateError('initializer');
    final logout = _Work((a) async {
      await a.resetWith(10, _Throw(failure));
      return null;
    });
    await expectLater(store.dispatchAndWait(logout), throwsA(same(failure)));
    expect(logout.afters, 0);
    expect(store.state, 10);
  });

  test('reset does not await the initialization action', () async {
    final store = makeStore();
    final gate = Completer<void>();
    final next = _Work((_) async {
      await gate.future;
      return 12;
    });
    await store.reset(next, initialState: 10);
    expect(next.status.isDispatched, isTrue);
    expect(next.status.isCompleted, isFalse);
    gate.complete();
    await store.waitAllActions([], completeImmediately: true);
    expect(store.state, 12);
    expect(next.afters, 1);
  });

  test('shutdown rejects reset without disposing resources', () async {
    final store = makeStore();
    final timer = Timer(const Duration(days: 1), () {});
    PropsProbe(store).write('timer', timer);
    store.shutdown();
    expect(
      () => store.reset(_Set(11), initialState: 10),
      throwsA(isA<StoreException>()),
    );
    expect(timer.isActive, isTrue);
    timer.cancel();
  });

  test('old NonReentrant owner cannot unlock a new owner with the same key', () async {
    final store = makeStore();
    final first = _Locked();
    final pending = store.dispatchAndWait(first);
    await store.reset(_Set(10), initialState: 10);
    final second = _Locked();
    final current = store.dispatchAndWait(second);
    first.gate.complete();
    await pending;
    final duplicate = _Locked();
    expect((await store.dispatchAndWait(duplicate)).isDispatchAborted, isTrue);
    second.gate.complete();
    expect((await current).isCompletedOk, isTrue);
  });

  test('queued Sequential action never starts; new queue is independent', () async {
    final store = makeStore();
    final first = _Queued();
    final second = _Queued();
    final f1 = store.dispatchAndWait(first);
    final f2 = store.dispatchAndWait(second);
    await pumpEventQueue();
    await store.reset(_Set(10), initialState: 10);
    final third = _Queued();
    final f3 = store.dispatchAndWait(third);
    await pumpEventQueue();
    expect(second.started, isFalse);
    expect(third.started, isTrue);
    first.gate.complete();
    third.gate.complete();
    expect((await f1).isDispatchAborted, isTrue);
    expect((await f2).isDispatchAborted, isTrue);
    expect((await f3).isCompletedOk, isTrue);
    expect(second.afters, 0);
  });

  test('retry and debounce do not run after their delay across reset', () {
    fakeAsync((clock) {
      final store = Store<int>(initialState: 1);
      final retry = _Retrying();
      final debounce = _Debounced();
      store.dispatch(retry);
      store.dispatch(debounce);
      clock.flushMicrotasks();
      expect(retry.runs, 1);
      store.reset(_Set(10), initialState: 10);
      clock.flushMicrotasks();
      clock.elapse(const Duration(minutes: 1));
      expect(retry.runs, 1);
      expect(debounce.runs, 0);
      expect(retry.status.isDispatchAborted, isTrue);
      expect(debounce.status.isDispatchAborted, isTrue);
      store.shutdown();
      store.teardown();
      clock.flushMicrotasks();
    });
  });

  test('action helpers and reset preserve MockStore substitution', () async {
    final store = MockStore<int>(initialState: 1, mocks: {_Set: (a) => _Replacement()});
    addTearDown(store.teardown);
    await store.dispatchAndWait(
      _Work((a) async {
        a.send('sync');
        await Future<void>.value();
        return null;
      }),
    );
    expect(store.state, 42);
    await store.reset(_Set(11), initialState: 10);
    expect(store.state, 42);
  });
}

class _Set extends ReduxAction<int> {
  _Set(this.value);
  final int value;
  @override
  int reduce() => value;
}

class _Replacement extends ReduxAction<int> {
  @override
  int reduce() => 42;
}

class _Work extends ReduxAction<int> {
  _Work(this.work);
  final Future<int?> Function(_Work) work;
  int afters = 0;
  int wrapped = 0;
  Dispatch<int> get savedDispatch => dispatch;
  Future<void> resetWith(int value, ReduxAction<int> next) =>
      store.reset(next, initialState: value);
  @override
  Future<int?> reduce() => work(this);
  @override
  void after() => afters++;
  @override
  Object wrapError(Object error, StackTrace stackTrace) {
    wrapped++;
    return error;
  }

  Object? send(String method) {
    switch (method) {
      case 'dispatch':
        dispatch(_Set(99));
        return null;
      case 'sync':
        return dispatchSync(_Set(99));
      case 'wait':
        return dispatchAndWait(_Set(99));
      case 'all':
        return dispatchAll([_Set(99)]);
      case 'waitAll':
        return dispatchAndWaitAll([_Set(99)]);
      case 'state':
        return dispatchState(99);
      default:
        throw StateError(method);
    }
  }
}

class _BeforeWork extends _Work {
  _BeforeWork(this.gate, super.work);
  final Completer<void> gate;
  @override
  Future<void> before() => gate.future;
}

class _Locked extends ReduxAction<int> with NonReentrant {
  final gate = Completer<void>();
  @override
  Future<int?> reduce() async {
    await gate.future;
    return state + 1;
  }
}

class _Queued extends ReduxAction<int> with Sequential {
  final gate = Completer<void>();
  bool started = false;
  int afters = 0;
  @override
  Future<int?> reduce() async {
    started = true;
    await gate.future;
    return state + 1;
  }

  @override
  void after() => afters++;
}

class _Retrying extends ReduxAction<int> with Retry {
  int runs = 0;
  @override
  Future<int?> reduce() async {
    runs++;
    await microtask;
    throw StateError('retry');
  }
}

class _Debounced extends ReduxAction<int> with Debounce {
  int runs = 0;
  @override
  Duration get debounce => const Duration(seconds: 1);
  @override
  Future<int?> reduce() async {
    runs++;
    await microtask;
    return 99;
  }
}

class _Persistence extends Persistor<int> {
  final calls = <String>[];
  final pending = <Completer<void>>[];
  final failure = StateError('disk');
  String? fail;
  @override
  Duration? get throttle => null;
  Future<void> run(String operation, String event) {
    calls.add(event);
    if (operation == fail) return Future.error(failure);
    final gate = Completer<void>();
    pending.add(gate);
    return gate.future;
  }

  @override
  Future<void> persistDifference({
    required int? lastPersistedState,
    required int newState,
  }) => run('persist', 'persist:$newState');
  @override
  Future<void> saveInitialState(int state) => run('initial', 'initial:$state');
  @override
  Future<void> deleteState() => run('delete', 'delete');
  @override
  Future<int?> readState() async => null;
}

class _Throw extends ReduxAction<int> {
  _Throw(this.failure);
  final Object failure;
  @override
  int reduce() => throw failure;
}
