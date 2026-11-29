import 'dart:async';

import 'package:async_redux/async_redux.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('defaults combine the action type and null, preserving FIFO within a type', () {
    fakeAsync((clock) {
      final store = Store<int>(initialState: 0);
      final first = _Task();
      final second = _Task();
      expect(first.sequentialKeyParams(), isNull);
      expect(first.computeSequentialKey(), (_Task, null));
      store.dispatch(first);
      store.dispatch(second);
      expect(second.isWaitingInSequentialQueue, isTrue);
      clock.flushMicrotasks();
      expect(first.started, isTrue);
      expect(second.started, isFalse);
      first.gate.complete();
      clock.flushMicrotasks();
      expect(second.started, isTrue);
      second.gate.complete();
      clock.flushMicrotasks();
      expect(store.state, 2);
      expect(store.internalMixinProps.sequentialQueueMap, isEmpty);
      store.teardown();
      clock.flushMicrotasks();
    });
  });

  test('different types have independent default queues', () {
    fakeAsync((clock) {
      final store = Store<int>(initialState: 0);
      final first = _Task();
      final second = _OtherTask();
      store.dispatch(first);
      store.dispatch(second);
      clock.flushMicrotasks();
      expect(first.started, isTrue);
      expect(second.started, isTrue);
      expect(second.isWaitingInSequentialQueue, isFalse);
      expect(
        store.internalMixinProps.sequentialQueueMap.keys,
        unorderedEquals([(_Task, null), (_OtherTask, null)]),
      );
      second.gate.complete();
      clock.flushMicrotasks();
      expect(second.status.isCompletedOk, isTrue);
      expect(first.status.isCompleted, isFalse);
      first.gate.complete();
      clock.flushMicrotasks();
      expect(store.state, 2);
      expect(store.internalMixinProps.sequentialQueueMap, isEmpty);
      store.teardown();
      clock.flushMicrotasks();
    });
  });

  test('parameters separate entities while retaining type isolation', () {
    fakeAsync((clock) {
      final store = Store<int>(initialState: 0);
      final first = _KeyedTask(('user', 1));
      final same = _KeyedTask(('user', 1));
      final otherId = _KeyedTask(('user', 2));
      final otherType = _OtherKeyedTask(('user', 1));
      final tasks = [first, same, otherId, otherType];
      for (final task in tasks) {
        store.dispatch(task);
      }
      clock.flushMicrotasks();
      expect(same.started, isFalse);
      expect(same.isWaitingInSequentialQueue, isTrue);
      expect(otherId.started, isTrue);
      expect(otherType.started, isTrue);
      for (final task in tasks) {
        expect(task.parameterCalls, 1);
        task.gate.complete();
      }
      clock.flushMicrotasks();
      expect(store.state, 4);
      expect(store.internalMixinProps.sequentialQueueMap, isEmpty);
      store.teardown();
      clock.flushMicrotasks();
    });
  });

  test('complete keys share across types and bypass parameter computation', () {
    fakeAsync((clock) {
      final store = Store<int>(initialState: 0);
      final first = _SharedTask(('users', 1), 'ignored-a');
      final second = _OtherSharedTask(('users', 1), 'ignored-b');
      store.dispatch(first);
      store.dispatch(second);
      // The reserved key must also be used for cleanup after the field changes.
      first.key = 'changed after reservation';
      clock.flushMicrotasks();
      expect(first.started, isTrue);
      expect(second.started, isFalse);
      expect(second.isWaitingInSequentialQueue, isTrue);
      for (final task in [first, second]) {
        expect(task.keyCalls, 1);
        expect(task.parameterCalls, 0);
      }
      first.gate.complete();
      clock.flushMicrotasks();
      expect(second.started, isTrue);
      second.gate.complete();
      clock.flushMicrotasks();
      expect(store.state, 2);
      expect(store.internalMixinProps.sequentialQueueMap, isEmpty);
      store.teardown();
      clock.flushMicrotasks();
    });
  });

  test('discard affects only the explicitly shared complete key', () {
    fakeAsync((clock) {
      final store = Store<int>(initialState: 0);
      final owner = _SharedTask('shared', null)
        ..fail = true
        ..discard = true;
      final waiter = _OtherSharedTask('shared', null);
      final independent = _SharedTask('other', null);
      store.dispatch(owner);
      store.dispatch(waiter);
      store.dispatch(independent);
      clock.flushMicrotasks();
      owner.gate.complete();
      clock.flushMicrotasks();
      expect(owner.status.isCompletedFailed, isTrue);
      expect(waiter.wasDiscardedFromSequentialQueue, isTrue);
      expect(waiter.started, isFalse);
      expect(waiter.status.isDispatchAborted, isTrue);
      expect(independent.started, isTrue);
      independent.gate.complete();
      clock.flushMicrotasks();
      expect(store.state, 1);
      expect(store.internalMixinProps.sequentialQueueMap, isEmpty);
      store.teardown();
      clock.flushMicrotasks();
    });
  });

  test('a complete-key error does not strand another action', () {
    fakeAsync((clock) {
      final store = Store<int>(initialState: 0);
      final failed = _SharedTask('shared', null)..throwKey = true;
      final next = _OtherSharedTask('shared', null);
      store.dispatch(failed);
      store.dispatch(next);
      clock.flushMicrotasks();
      expect(failed.status.isCompletedFailed, isTrue);
      expect(failed.keyCalls, 1);
      expect(failed.started, isFalse);
      expect(next.started, isTrue);
      next.gate.complete();
      clock.flushMicrotasks();
      expect(store.state, 1);
      expect(store.internalMixinProps.sequentialQueueMap, isEmpty);
      store.teardown();
      clock.flushMicrotasks();
    });
  });

  test('equal complete keys in different stores do not share a queue', () {
    fakeAsync((clock) {
      final stores = [Store<int>(initialState: 0), Store<int>(initialState: 0)];
      final tasks = [_SharedTask('shared', null), _SharedTask('shared', null)];
      for (var i = 0; i < stores.length; i++) {
        stores[i].dispatch(tasks[i]);
      }
      clock.flushMicrotasks();
      for (var i = 0; i < stores.length; i++) {
        expect(tasks[i].started, isTrue);
        tasks[i].gate.complete();
        clock.flushMicrotasks();
        expect(stores[i].state, 1);
        expect(stores[i].internalMixinProps.sequentialQueueMap, isEmpty);
        stores[i].teardown();
        clock.flushMicrotasks();
      }
    });
  });

  test('a parent may await a different type with its independent default queue', () {
    fakeAsync((clock) {
      final store = Store<int>(initialState: 0);
      final parent = _Parent();
      store.dispatch(parent);
      clock.flushMicrotasks();
      expect(parent.status.isCompletedOk, isTrue);
      expect(store.state, 2);
      expect(store.internalMixinProps.sequentialQueueMap, isEmpty);
      store.teardown();
      clock.flushMicrotasks();
    });
  });
}

class _Task extends ReduxAction<int> with Sequential<int> {
  final gate = Completer<void>();
  bool started = false;
  bool fail = false;
  bool discard = false;

  @override
  bool discardQueueOnError(Object error) => discard;

  @override
  Future<int> reduce() async {
    started = true;
    await gate.future;
    if (fail) throw const UserException('Expected failure').noDialog;
    return state + 1;
  }
}

class _OtherTask extends _Task {}

class _KeyedTask extends _Task {
  _KeyedTask(this.parameter);
  final Object? parameter;
  int parameterCalls = 0;

  @override
  Object? sequentialKeyParams() {
    parameterCalls++;
    return parameter;
  }
}

class _OtherKeyedTask extends _KeyedTask {
  _OtherKeyedTask(super.parameter);
}

class _SharedTask extends _KeyedTask {
  _SharedTask(this.key, super.parameter);
  Object key;
  int keyCalls = 0;
  bool throwKey = false;

  @override
  Object computeSequentialKey() {
    keyCalls++;
    if (throwKey) throw const UserException('Expected key failure').noDialog;
    return key;
  }
}

class _OtherSharedTask extends _SharedTask {
  _OtherSharedTask(super.key, super.parameter);
}

class _Parent extends ReduxAction<int> with Sequential<int> {
  @override
  Future<int> reduce() async {
    await dispatchAndWait(_Child());
    return state + 1;
  }
}

class _Child extends ReduxAction<int> with Sequential<int> {
  @override
  int reduce() => state + 1;
}
