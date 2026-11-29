import 'dart:async';

import 'package:async_redux/async_redux.dart';
import 'package:bdd_framework/bdd_framework.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Bdd(BddFeature('Explicit dispatch contracts'))
      .scenario('Fire-and-forget preserves synchronous and asynchronous execution')
      .given('a counter and an asynchronous action held by a request')
      .when('both actions are dispatched without requesting a status')
      .then(
        'the sync state changes immediately and the async state changes after release',
      )
      .run((_) async {
        final store = _store();
        final request = Completer<void>();
        store.dispatch(_Increment());
        expect(store.state, 1);
        final asyncAction = _Held(request);
        store.dispatch(asyncAction);
        expect(store.state, 1);
        expect(store.isWaiting(asyncAction), isTrue);
        request.complete();
        await store.waitAllActions([], completeImmediately: true);
        expect(store.state, 2);
        expect(asyncAction.status.isCompletedOk, isTrue);
      });

  for (final asynchronous in [false, true]) {
    Bdd(BddFeature('Explicit dispatch contracts'))
        .scenario('dispatchAndWait returns a completed status (async=$asynchronous)')
        .given('an action that changes the counter')
        .when('the caller awaits dispatchAndWait')
        .then('both action kinds produce ActionStatus after their state is applied')
        .run((_) async {
          final store = _store();
          final ReduxAction<int> action = asynchronous
              ? _Held(Completer<void>()..complete())
              : _Increment();
          final Future<ActionStatus> completion = store.dispatchAndWait(action);
          final status = await completion;
          expect(status, same(action.status));
          expect(status.isCompletedOk, isTrue);
          expect(status.hasFinishedMethodAfter, isTrue);
          expect(store.state, 1);
        });
  }

  Bdd(BddFeature('Explicit dispatch contracts'))
      .scenario('dispatchSync rejects an asynchronous action before starting it')
      .given('an asynchronous action and a synchronous action')
      .when('both are offered to dispatchSync')
      .then('the async action stays undispatched and the sync action returns its status')
      .run((_) {
        final store = _store();
        final asyncAction = _Held(Completer<void>());
        // Verify the runtime rejection that this lint normally prevents.
        // ignore: async_redux_lints/dispatch_sync_async_action
        expect(() => store.dispatchSync(asyncAction), throwsA(isA<StoreException>()));
        expect(asyncAction.status.isDispatched, isFalse);
        expect(store.state, 0);
        final status = store.dispatchSync(_Increment());
        expect(status.isCompletedOk, isTrue);
        expect(store.state, 1);
      });

  Bdd(BddFeature('Explicit dispatch contracts'))
      .scenario('Returning void does not turn a synchronous error into an async error')
      .given('a sync action that throws an ordinary error')
      .when('the caller invokes dispatch inside a synchronous try/catch')
      .then('the same error escapes immediately and after still runs')
      .run((_) {
        final store = _store();
        final error = StateError('sync failure');
        final action = _Failure(error);
        expect(() => store.dispatch(action), throwsA(same(error)));
        expect(action.afterRan, isTrue);
        expect(store.state, 0);
      });

  Bdd(BddFeature('Explicit dispatch contracts'))
      .scenario('An async error remains asynchronous under void dispatch')
      .given('a reducer that fails after its pending request completes')
      .when('dispatch returns and the request later fails')
      .then('no error escapes the original call; the error reaches its async zone')
      .run((_) async {
        final store = _store();
        final error = StateError('async failure');
        final request = Completer<void>();
        final caught = Completer<Object>();
        var returned = false;
        runZonedGuarded(() {
          store.dispatch(_Held(request, failure: error));
          returned = true;
        }, (value, _) => caught.complete(value));
        expect(returned, isTrue);
        request.complete();
        expect(await caught.future, same(error));
        expect(store.state, 0);
      });

  Bdd(BddFeature('Explicit dispatch contracts'))
      .scenario('User-facing failures retain their UI contract')
      .given('an action that throws a UserException')
      .when('dispatchAndWait finishes')
      .then('it returns a failed status and exposes the user exception without throwing')
      .run((_) async {
        final store = _store();
        const error = UserException('Please try again');
        final status = await store.dispatchAndWait(_Failure(error));
        expect(status.isCompletedFailed, isTrue);
        expect(store.exceptionFor(_Failure), same(error));
        expect(store.errors.single, same(error));
      });

  for (final wait in [false, true]) {
    Bdd(BddFeature('Group dispatch'))
        .scenario('A sync failure does not prevent later group members (wait=$wait)')
        .given('a failing sync action, a held async action and another sync action')
        .when('the caller dispatches the entire group')
        .then('all start, and the waiting variant reports failure only after completion')
        .run((_) async {
          final store = _store();
          final failure = StateError('first');
          final request = Completer<void>();
          final actions = [_Failure(failure), _Held(request), _Increment()];
          var reported = false;
          Future<void>? completion;
          if (wait) {
            completion = store
                .dispatchAndWaitAll(actions)
                .then<void>(
                  (_) => fail('Expected the sync error'),
                  onError: (Object error) {
                    expect(error, same(failure));
                    reported = true;
                  },
                );
          } else {
            expect(() => store.dispatchAll(actions), throwsA(same(failure)));
          }
          expect(actions.every((a) => a.status.isDispatched), isTrue);
          expect(store.state, 1);
          expect(reported, isFalse);
          request.complete();
          if (completion != null) await completion;
          await store.waitAllActions([], completeImmediately: true);
          expect(store.state, 2);
          expect(reported, wait);
        });
  }

  Bdd(BddFeature('Explicit waiting instead of dispatchAndWaitAllActions'))
      .scenario('Wait for a parent, then for work it started independently')
      .given('a parent that starts a child request and finishes before the child')
      .when('the caller awaits the parent and then waitAllActions with an empty list')
      .then('the second wait includes the child and an idle store completes immediately')
      .run((_) async {
        final store = _store();
        final request = Completer<void>();
        final parent = _Spawn(request);
        final status = await store.dispatchAndWait(parent);
        expect(status.isCompletedOk, isTrue);
        expect(store.state, 1);
        var idle = false;
        final completion = store
            .waitAllActions(
              [],
              completeImmediately: true,
              timeout: const Duration(seconds: 1),
            )
            .then((_) => idle = true);
        await pumpEventQueue();
        expect(idle, isFalse);
        request.complete();
        await completion;
        expect(store.state, 2);
        const zero = Duration.zero;
        await store.waitAllActions([], completeImmediately: true, timeout: zero);
      });

  for (final duration in [Duration.zero, const Duration(microseconds: 37)]) {
    Bdd(BddFeature('Duration wait timeouts'))
        .scenario('An explicit timeout takes precedence: $duration')
        .given('a store with a one-hour default and a pending condition')
        .when('the explicit Duration expires')
        .then(
          'TimeoutException retains that Duration, including sub-millisecond precision',
        )
        .run(
          (_) => fakeAsync((clock) {
            final store = Store<int>(
              initialState: 0,
              options: StoreOptions(defaultTimeout: const Duration(hours: 1)),
            );
            Object? error;
            store
                .waitCondition((state) => state == 1, timeout: duration)
                .then<void>(
                  (_) => fail('The condition is false'),
                  onError: (Object value) => error = value,
                );
            clock.flushMicrotasks();
            if (duration > Duration.zero) {
              clock.elapse(duration - const Duration(microseconds: 1));
              expect(error, isNull);
            }
            const tick = Duration(microseconds: 1);
            clock.elapse(duration == Duration.zero ? Duration.zero : tick);
            expect(
              error,
              isA<TimeoutException>().having((e) => e.duration, 'duration', duration),
            );
            store.teardown();
            clock.flushMicrotasks();
          }),
        );
  }

  Bdd(BddFeature('Duration wait timeouts'))
      .scenario('Negative duration disables timeout and defaults remain store-scoped')
      .given('two stores with different timeout policies')
      .when('time passes and then the condition becomes true')
      .then('the finite default times out while the negative override still completes')
      .run(
        (_) => fakeAsync((clock) {
          final first = Store<int>(
            initialState: 0,
            options: StoreOptions(defaultTimeout: const Duration(microseconds: 10)),
          );
          final second = Store<int>(initialState: 0);
          expect(second.options.defaultTimeout, const Duration(minutes: 10));
          Object? timeout;
          var complete = false;
          first
              .waitCondition((s) => s == 1)
              .then<void>((_) {}, onError: (Object error) => timeout = error);
          second
              .waitCondition((s) => s == 1, timeout: const Duration(microseconds: -1))
              .then((_) => complete = true);
          clock.elapse(const Duration(days: 1));
          expect(timeout, isA<TimeoutException>());
          expect(complete, isFalse);
          second.dispatchSync(_Increment());
          clock.flushMicrotasks();
          expect(complete, isTrue);
          first.teardown();
          second.teardown();
          clock.flushMicrotasks();
        }),
      );

  Bdd(BddFeature('Duration mixins'))
      .scenario('Debounce keeps the last input at a sub-millisecond boundary')
      .given('two rapid inputs with a 50-microsecond debounce')
      .when('the debounce window expires')
      .then('only the latest reducer runs and both dispatch Futures finish')
      .run(
        (_) => fakeAsync((clock) {
          final store = Store<int>(initialState: 0);
          final first = _Debounced(1);
          final second = _Debounced(2);
          store.dispatch(first);
          clock.flushMicrotasks();
          clock.elapse(const Duration(microseconds: 10));
          store.dispatch(second);
          clock.flushMicrotasks();
          clock.elapse(const Duration(microseconds: 49));
          expect(store.state, 0);
          clock.elapse(const Duration(microseconds: 1));
          expect(store.state, 2);
          expect(first.ran, isFalse);
          expect(second.ran, isTrue);
          expect(first.status.isCompleted, isTrue);
          expect(second.status.isCompleted, isTrue);
          store.teardown();
          clock.flushMicrotasks();
        }),
      );

  for (final fresh in [false, true]) {
    Bdd(BddFeature('Duration mixins'))
        .scenario(
          '${fresh ? 'Fresh' : 'Throttle'} suppresses repeats but releases on failure',
        )
        .given('a long Duration and a failure that releases the key')
        .when('the failed operation is retried, followed by a duplicate')
        .then(
          'the retry succeeds and the duplicate is aborted within the configured period',
        )
        .run((_) async {
          final store = _store();
          ReduxAction<int> action(bool fail) => fresh ? _Fresh(fail) : _Throttled(fail);
          expect((await store.dispatchAndWait(action(true))).isCompletedFailed, isTrue);
          expect((await store.dispatchAndWait(action(false))).isCompletedOk, isTrue);
          expect((await store.dispatchAndWait(action(false))).isDispatchAborted, isTrue);
          expect(store.state, 1);
        });
  }
}

Store<int> _store() {
  final store = Store<int>(initialState: 0);
  addTearDown(store.teardown);
  return store;
}

class _Increment extends ReduxAction<int> {
  @override
  int reduce() => state + 1;
}

class _Held extends ReduxAction<int> {
  _Held(this.request, {this.failure});
  final Completer<void> request;
  final Object? failure;
  @override
  Future<int?> reduce() async {
    await request.future;
    if (failure != null) throw failure!;
    return state + 1;
  }
}

class _Failure extends ReduxAction<int> {
  _Failure(this.error);
  final Object error;
  bool afterRan = false;
  @override
  int reduce() => throw error;
  @override
  void after() => afterRan = true;
}

class _Spawn extends ReduxAction<int> {
  _Spawn(this.request);
  final Completer<void> request;
  @override
  int reduce() {
    dispatch(_Held(request));
    return state + 1;
  }
}

class _Debounced extends ReduxAction<int> with Debounce {
  _Debounced(this.value);
  final int value;
  bool ran = false;
  @override
  Duration get debounce => const Duration(microseconds: 50);
  @override
  Future<int?> reduce() async {
    await microtask;
    ran = true;
    return value;
  }
}

class _Fresh extends ReduxAction<int> with Fresh {
  _Fresh(this.fail);
  final bool fail;
  @override
  Duration get freshFor => const Duration(hours: 1);
  @override
  Future<int?> reduce() async {
    await microtask;
    if (fail) throw const UserException('retry');
    return state + 1;
  }
}

class _Throttled extends ReduxAction<int> with Throttle {
  _Throttled(this.fail);
  final bool fail;
  @override
  Duration get throttle => const Duration(hours: 1);
  @override
  bool get removeLockOnError => true;
  @override
  int reduce() {
    if (fail) throw const UserException('retry');
    return state + 1;
  }
}
