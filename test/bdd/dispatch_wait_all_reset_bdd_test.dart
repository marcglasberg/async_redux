import 'dart:async';

import 'package:async_redux/async_redux.dart';
import 'package:bdd_framework/bdd_framework.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

// These tests observe completion order and explicitly inspect the final statuses.
// ignore_for_file: async_redux_lints/then_on_dispatch_and_wait

void main() {
  final feature = BddFeature('Dispatching several actions without extra scheduling');

  for (final mode in ['empty', 'sync', 'async', 'error']) {
    Bdd(feature)
        .scenario('Normal completion keeps the original microtask order: $mode')
        .given('the original implementation using await Future.wait')
        .when('the same actions run through dispatchAndWaitAll')
        .then('completion occurs between exactly the same microtask markers')
        .run((_) {
          expect(_trace(mode, original: false), _trace(mode, original: true));
        });
  }

  for (final fail in [false, true]) {
    Bdd(feature)
        .scenario('Reset keeps waiting for the pending action: failure=$fail')
        .given('action A has finished and action B is waiting for external work')
        .when('the store resets before B returns')
        .then('the Future remains pending and later returns the same action list')
        .and('A keeps its successful status and B records StoreResetException')
        .run((_) async {
          final store = Store<int>(initialState: 0);
          addTearDown(store.teardown);
          final gate = Completer<void>();
          final first = _Sync();
          final second = _Held(gate.future, fail: fail);
          final actions = <ReduxAction<int>>[first, second];
          var completed = false;
          final pending = store.dispatchAndWaitAll(actions).then((value) {
            completed = true;
            return value;
          });
          expect(first.status.isCompletedOk, isTrue);
          await store.reset(UpdateStateAction(10), initialState: 10);
          expect(completed, isFalse);
          expect(second.status.isCompleted, isFalse);
          gate.complete();
          expect(await pending, same(actions));
          expect(first.status.isCompletedOk, isTrue);
          expect(second.status.isCompleted, isTrue);
          expect(second.status.isCompletedFailed, isTrue);
          expect(second.status.isCompletedOk, isFalse);
          expect(second.status.isDispatchAborted, isTrue);
          expect(second.status.originalError, isA<StoreResetException>());
          expect(second.status.wrappedError, isA<StoreResetException>());
          expect(second.status.hasFinishedMethodAfter, isFalse);
          expect(store.state, 10);
          expect(store.errors, isEmpty);
        });
  }

  Bdd(feature)
      .scenario('A reset during dispatch still waits for children already started')
      .given('a pending child followed by a child that resets and a third child')
      .when('reset changes storeId while the list is being dispatched')
      .then('the third child is not started and the Future waits for the first')
      .and('it then fails with StoreResetException for the interrupted dispatch')
      .run((_) async {
        final store = Store<int>(initialState: 0);
        addTearDown(store.teardown);
        final gate = Completer<void>();
        final first = _Held(gate.future);
        final third = _Sync();
        var completed = false;
        final pending = store.dispatchAndWaitAll([first, _Reset(), third]);
        final observed = pending.then<void>(
          (_) => fail('Dispatch was interrupted'),
          onError: (Object error) {
            completed = true;
            expect(error, isA<StoreResetException>());
          },
        );
        await pumpEventQueue();
        expect(completed, isFalse);
        expect(third.status.isDispatched, isFalse);
        gate.complete();
        await observed;
        expect(first.status.originalError, isA<StoreResetException>());
        expect(store.state, 10);
      });
}

List<String> _trace(String mode, {required bool original}) {
  final events = <String>[];
  fakeAsync((clock) {
    final store = Store<int>(initialState: 0);
    final gate = Completer<void>();
    final actions = <ReduxAction<int>>[
      if (mode != 'empty') _Sync(fail: mode == 'error'),
      if (mode == 'async' || mode == 'error') _Held(gate.future),
    ];
    final pending = original
        ? _originalDispatchAndWaitAll(store, actions)
        : store.dispatchAndWaitAll(actions);
    pending.then<void>(
      (_) => events.add('done'),
      onError: (Object error) {
        expect(error, isA<StateError>());
        events.add('error');
      },
    );
    void marker(int index) {
      if (index == 20) return;
      scheduleMicrotask(() {
        events.add('microtask $index');
        marker(index + 1);
      });
    }

    marker(0);
    gate.complete();
    clock.flushMicrotasks();
    expect(events, contains(mode == 'error' ? 'error' : 'done'));
    store.teardown();
    clock.flushMicrotasks();
  });
  return events;
}

// This is the dispatchAndWaitAll algorithm from before reset was introduced.
Future<List<ReduxAction<int>>> _originalDispatchAndWaitAll(
  Store<int> store,
  List<ReduxAction<int>> actions,
) async {
  final futures = <Future<ActionStatus>>[];
  for (final action in actions) {
    try {
      futures.add(store.dispatchAndWait(action));
    } catch (error, stackTrace) {
      futures.add(Future.error(error, stackTrace));
    }
  }
  await Future.wait(futures);
  return actions;
}

class _Sync extends ReduxAction<int> {
  _Sync({this.fail = false});
  final bool fail;

  @override
  int reduce() {
    if (fail) throw StateError('failure');
    return state + 1;
  }
}

class _Held extends ReduxAction<int> {
  _Held(this.gate, {this.fail = false});
  final Future<void> gate;
  final bool fail;

  @override
  Future<int> reduce() async {
    await gate;
    if (fail) throw StateError('late failure');
    return state + 1;
  }
}

class _Reset extends ReduxAction<int> {
  @override
  int? reduce() {
    store.reset(UpdateStateAction(10), initialState: 10);
    return null;
  }
}
