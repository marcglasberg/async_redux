import 'dart:async';

import 'package:async_redux/async_redux.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart' hide Retry;

void main() {
  for (final fail in [false, true]) {
    for (final mode in ['command', 'sync', 'push']) {
      test('reset prevents old $mode response/failure hooks (failure=$fail)', () async {
        final store = Store<int>(initialState: 0);
        addTearDown(store.teardown);
        final gate = Completer<void>();
        final effects = <String>[];
        final ReduxAction<int> old = switch (mode) {
          'command' => _Command(gate, effects, fail),
          'sync' => _Optimistic(gate, effects, fail),
          _ => _Push(gate, effects, fail),
        };
        final pending = store.dispatchAndWait(old);
        await pumpEventQueue();
        expect(effects, ['send']);
        await store.reset(_Set(10), initialState: 10);
        gate.complete();
        expect((await pending).isDispatchAborted, isTrue);
        expect(store.state, 10);
        expect(effects, ['send']);
        expect(store.errors, isEmpty);
      });
    }
  }

  for (final waits in [false, true]) {
    test('reset cancels polling and a pending run cannot reschedule (wait=$waits)', () {
      fakeAsync((clock) {
        final store = Store<int>(initialState: 0);
        final gate = Completer<void>();
        final ticks = <int>[];
        store.dispatch(_Poll(gate, ticks, waits));
        clock.flushMicrotasks();
        store.reset(_Set(10), initialState: 10);
        clock.flushMicrotasks();
        gate.complete();
        clock.flushMicrotasks();
        clock.elapse(const Duration(minutes: 1));
        expect(ticks, [1]);
        expect(store.state, 10);
        store.shutdown();
        store.teardown();
        clock.flushMicrotasks();
      });
    });
  }

  for (final grouped in ['all', 'waitAll']) {
    test('a reset in the first child interrupts the rest of $grouped', () async {
      final store = Store<int>(initialState: 0);
      addTearDown(store.teardown);
      final events = <String>[];
      final parent = _ParentGroup(grouped, events);
      final status = await store.dispatchAndWait(parent);
      expect(status.isDispatchAborted, isTrue);
      await pumpEventQueue();
      expect(events, isEmpty);
      expect(store.state, 10);
    });
  }

  test(
    'logout can await reset, then initializer awaits services and navigates',
    () async {
      final store = Store<int>(initialState: 0);
      addTearDown(store.teardown);
      final events = <String>[];
      final gate = Completer<void>();
      final status = await store.dispatchAndWait(_Logout(gate, events));
      expect(status.isDispatchAborted, isTrue);
      expect(events, ['signed out', 'reset returned']);
      expect(store.state, 10);
      gate.complete();
      await store.waitAllActions([], completeImmediately: true);
      expect(events, ['signed out', 'reset returned', 'services', 'navigate']);
      expect(store.state, 11);
    },
  );

  test('cleanup failure still attempts other resources and unblocks dispatch', () async {
    final failure = StateError('close');
    final failing = StreamController<int>(onCancel: () => Future<void>.error(failure));
    final timer = Timer(const Duration(days: 1), () {});
    final store = Store<int>(
      initialState: 0,
      props: {'subscription': failing.stream.listen((_) {}), 'timer': timer},
    );
    addTearDown(store.teardown);
    await expectLater(
      store.reset(_Set(11), initialState: 10),
      throwsA(same(failure)),
    );
    expect(timer.isActive, isFalse);
    expect(store.state, 0);
    store.dispatchSync(_Set(12));
    expect(store.state, 12);
    await failing.close();
  });

  test('MockStore cannot bypass transition rejection with a disabled mock', () async {
    final store = MockStore<int>(initialState: 0, mocks: {_Set: null});
    addTearDown(store.teardown);
    final reset = store.reset(_Set(11), initialState: 10);
    expect(() => store.dispatch(_Set(20)), throwsA(isA<StoreException>()));
    await reset;
    expect(store.state, 10);
  });

  test('MockStore rejects dispatch before invoking a mock during reset', () async {
    var mockCalls = 0;
    final store = MockStore<int>(initialState: 0, mocks: {
      _Set: (ReduxAction<int> action) {
        mockCalls++;
        return action;
      },
    });
    addTearDown(store.teardown);
    final reset = store.reset(_Set(11), initialState: 10);
    expect(() => store.dispatch(_Set(20)), throwsA(isA<StoreException>()));
    expect(() => store.dispatchSync(_Set(20)), throwsA(isA<StoreException>()));
    expect(() => store.dispatchAndWait(_Set(20)), throwsA(isA<StoreException>()));
    expect(mockCalls, 0);
    await reset;
    expect(mockCalls, 1);
    expect(store.state, 11);
  });
}

class _Set extends ReduxAction<int> {
  _Set(this.value, [this.events]);
  final int value;
  final List<String>? events;
  @override
  int reduce() {
    events?.add('child');
    return value;
  }
}

class _Command extends ReduxAction<int> with OptimisticCommand<int> {
  _Command(this.gate, this.effects, this.fail);
  final Completer<void> gate;
  final List<String> effects;
  final bool fail;
  @override
  Object optimisticValue() => 1;
  @override
  Object getValueFromState(int state) => state;
  @override
  int applyValueToState(int state, Object? value) => value as int;
  @override
  Future<Object?> sendCommandToServer(Object? value) async {
    effects.add('send');
    await gate.future;
    if (fail) throw const UserException('old');
    return 99;
  }

  @override
  int applyServerResponseToState(int state, Object? response) {
    effects.add('response');
    return 99;
  }

  @override
  Future<Object?> reloadFromServer() async {
    effects.add('reload');
    return 99;
  }
}

class _Optimistic extends ReduxAction<int> with OptimisticSync<int, int> {
  _Optimistic(this.gate, this.effects, this.fail);
  final Completer<void> gate;
  final List<String> effects;
  final bool fail;
  @override
  int valueToApply() => 1;
  @override
  int getValueFromState(int state) => state;
  @override
  int applyOptimisticValueToState(int state, int value) => value;
  @override
  Future<Object?> sendValueToServer(Object? value) async {
    effects.add('send');
    await gate.future;
    if (fail) throw const UserException('old');
    return 99;
  }

  @override
  int? applyServerResponseToState(int state, Object response) {
    effects.add('response');
    return 99;
  }

  @override
  Future<int?> onFinish(Object? error) async {
    effects.add('finish');
    return null;
  }
}

class _Push extends ReduxAction<int> with OptimisticSyncWithPush<int, int> {
  _Push(this.gate, this.effects, this.fail);
  final Completer<void> gate;
  final List<String> effects;
  final bool fail;
  @override
  int valueToApply() => 1;
  @override
  int getValueFromState(int state) => state;
  @override
  int applyOptimisticValueToState(int state, int value) => value;
  @override
  int getServerRevisionFromState(Object? key) => 0;
  @override
  Future<Object?> sendValueToServer(Object? value, int revision, int device) async {
    effects.add('send');
    await gate.future;
    if (fail) throw const UserException('old');
    informServerRevision(1);
    return 99;
  }

  @override
  int? applyServerResponseToState(int state, Object response) {
    effects.add('response');
    return 99;
  }

  @override
  Future<int?> onFinish(Object? error) async {
    effects.add('finish');
    return null;
  }
}

class _Poll extends ReduxAction<int> with Polling {
  _Poll(this.gate, this.ticks, this.waits);
  final Completer<void> gate;
  final List<int> ticks;
  final bool waits;
  @override
  Poll get poll => Poll.start;
  @override
  bool get pollWaitsForRun => waits;
  @override
  Duration get pollInterval => const Duration(seconds: 1);
  @override
  ReduxAction<int> createPollingAction() => _Set(99);
  @override
  Future<int?> reduce() async {
    ticks.add(1);
    await gate.future;
    return 99;
  }
}

class _ResetNow extends ReduxAction<int> {
  @override
  int? reduce() {
    store.reset(_Set(10), initialState: 10).ignore();
    return null;
  }
}

class _ParentGroup extends ReduxAction<int> {
  _ParentGroup(this.method, this.events);
  final String method;
  final List<String> events;
  @override
  Future<int?> reduce() async {
    await microtask;
    if (method == 'all') {
      dispatchAll([_ResetNow(), _Set(99, events)]);
    } else {
      await dispatchAndWaitAll([_ResetNow(), _Set(99, events)]);
    }
    events.add('continued');
    return null;
  }
}

class _Logout extends ReduxAction<int> {
  _Logout(this.gate, this.events);
  final Completer<void> gate;
  final List<String> events;
  @override
  Future<int?> reduce() async {
    events.add('signed out');
    await store.reset(_Initialize(gate, events), initialState: 10);
    events.add('reset returned');
    return 99;
  }

  @override
  void after() => events.add('old after');
}

class _Initialize extends ReduxAction<int> {
  _Initialize(this.gate, this.events);
  final Completer<void> gate;
  final List<String> events;
  @override
  Future<int?> reduce() async {
    await dispatchAndWait(_Services(gate, events));
    events.add('navigate');
    return null;
  }
}

class _Services extends ReduxAction<int> {
  _Services(this.gate, this.events);
  final Completer<void> gate;
  final List<String> events;
  @override
  Future<int?> reduce() async {
    await gate.future;
    events.add('services');
    return 11;
  }
}
