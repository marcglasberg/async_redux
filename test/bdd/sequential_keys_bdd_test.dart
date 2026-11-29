import 'dart:async';

import 'package:async_redux/async_redux.dart';
import 'package:bdd_framework/bdd_framework.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Bdd(BddFeature('Sequential queue identity'))
      .scenario('The default serializes one type and lets another type progress')
      .given('two requests of one type and another type with the same null parameters')
      .when('all three are dispatched before the first finishes')
      .then('only the request of the same type waits, and FIFO resumes after release')
      .run((_) async {
        final store = _store();
        final first = _Job();
        final second = _Job();
        final other = _OtherJob();
        final futures = [
          for (final a in [first, second, other]) store.dispatchAndWait(a),
        ];
        await pumpEventQueue();
        expect(first.started, isTrue);
        expect(second.started, isFalse);
        expect(other.started, isTrue);
        expect(first.sequentialKeyParams(), isNull);
        first.release.complete();
        await futures.first;
        await pumpEventQueue();
        expect(second.started, isTrue);
        second.release.complete();
        other.release.complete();
        expect((await Future.wait(futures)).every((s) => s.isCompletedOk), isTrue);
        expect(store.state, 3);
      });

  Bdd(BddFeature('Sequential queue identity'))
      .scenario('Record parameters partition a type without sharing across types')
      .given('requests for users 1 and 2, including equal user-1 keys')
      .when('they are dispatched together')
      .then(
        'equal parameters serialize within a type; other users and '
        'types run independently',
      )
      .run((_) async {
        final store = _store();
        final jobs = [
          _Job(params: ('user', 1)),
          _Job(params: ('user', 1)),
          _Job(params: ('user', 2)),
          _OtherJob(params: ('user', 1)),
        ];
        final futures = [for (final a in jobs) store.dispatchAndWait(a)];
        await pumpEventQueue();
        expect(jobs.map((a) => a.started), [true, false, true, true]);
        for (final a in jobs) {
          a.release.complete();
        }
        await Future.wait(futures);
        expect(store.state, 4);
      });

  Bdd(BddFeature('Sequential queue identity'))
      .scenario(
        'An explicit complete key shares across types and stays captured for cleanup',
      )
      .given('different action types overriding the complete key with the same value')
      .when('the first changes its key field after acquiring the queue')
      .then('the second waits for the original queue; parameters are never computed')
      .run((_) async {
        final store = _store();
        final first = _Job(fullKey: 'shared', throwParams: true);
        final second = _OtherJob(fullKey: 'shared', throwParams: true);
        final f1 = store.dispatchAndWait(first);
        final f2 = store.dispatchAndWait(second);
        await pumpEventQueue();
        first.fullKey = 'changed';
        expect(second.started, isFalse);
        first.release.complete();
        await f1;
        await pumpEventQueue();
        expect(second.started, isTrue);
        second.release.complete();
        await f2;
        final next = _Job(fullKey: 'shared');
        final f3 = store.dispatchAndWait(next);
        await pumpEventQueue();
        expect(next.started, isTrue);
        next.release.complete();
        await f3;
        expect(store.state, 3);
        expect(first.keyCalls, 1);
        expect(second.keyCalls, 1);
      });

  for (final discard in [false, true]) {
    Bdd(BddFeature('Sequential queue failures'))
        .scenario('Failure ${discard ? 'discards' : 'releases'} its shared queue')
        .given('a failing owner, a queued request and another independent queue')
        .when('the owner fails')
        .then('the configured discard policy affects only that queue')
        .run((_) async {
          final store = _store();
          final owner = _Job(fullKey: 'shared', failure: true, discard: discard);
          final waiter = _OtherJob(fullKey: 'shared');
          final independent = _Job(fullKey: 'other');
          final f1 = store.dispatchAndWait(owner);
          final f2 = store.dispatchAndWait(waiter);
          final f3 = store.dispatchAndWait(independent);
          await pumpEventQueue();
          owner.release.complete();
          expect((await f1).isCompletedFailed, isTrue);
          await pumpEventQueue();
          expect(independent.started, isTrue);
          expect(waiter.started, !discard);
          if (!discard) waiter.release.complete();
          final status = await f2;
          expect(status.isDispatchAborted, discard);
          expect(status.isCompletedOk, !discard);
          independent.release.complete();
          await f3;
          expect(store.state, discard ? 1 : 2);
        });
  }

  Bdd(BddFeature('Sequential queue identity'))
      .scenario('A key computation failure does not strand unrelated work')
      .given('a key method that throws and another action with the intended key')
      .when('both are dispatched')
      .then('the first reports failure and the second starts and completes')
      .run((_) async {
        final store = _store();
        final broken = _Job(throwKey: true);
        final next = _OtherJob();
        expect((await store.dispatchAndWait(broken)).isCompletedFailed, isTrue);
        final pending = store.dispatchAndWait(next);
        await pumpEventQueue();
        expect(broken.started, isFalse);
        expect(next.started, isTrue);
        next.release.complete();
        expect((await pending).isCompletedOk, isTrue);
      });

  Bdd(BddFeature('Sequential queue identity'))
      .scenario('Equal complete keys in separate stores never share a queue')
      .given('two stores dispatching the same type and explicit key')
      .when('neither request has completed')
      .then('both start independently and each changes only its own store')
      .run((_) async {
        final first = _store();
        final second = _store();
        final a = _Job(fullKey: 'shared');
        final b = _Job(fullKey: 'shared');
        final fa = first.dispatchAndWait(a);
        final fb = second.dispatchAndWait(b);
        await pumpEventQueue();
        expect([a.started, b.started], [true, true]);
        a.release.complete();
        await fa;
        expect([first.state, second.state], [1, 0]);
        b.release.complete();
        await fb;
        expect([first.state, second.state], [1, 1]);
      });

  Bdd(BddFeature('Sequential parent and child'))
      .scenario('A parent can await a different type using default queues')
      .given('a Sequential parent and child with no key overrides')
      .when('the parent awaits dispatchAndWait of the child')
      .then('both finish without sharing the old global queue')
      .run((_) async {
        final store = _store();
        final status = await store
            .dispatchAndWait(_Parent())
            .timeout(const Duration(seconds: 1));
        expect(status.isCompletedOk, isTrue);
        expect(store.state, 2);
      });
}

Store<int> _store() {
  final store = Store<int>(initialState: 0);
  addTearDown(store.teardown);
  return store;
}

class _Job extends ReduxAction<int> with Sequential {
  _Job({
    this.params,
    this.fullKey,
    this.throwParams = false,
    this.throwKey = false,
    this.failure = false,
    this.discard = false,
  });
  final Object? params;
  Object? fullKey;
  final bool throwParams, throwKey, failure, discard;
  final release = Completer<void>();
  bool started = false;
  int keyCalls = 0;
  @override
  Object? sequentialKeyParams() {
    if (throwParams) throw StateError('Parameters must be bypassed');
    return params;
  }

  @override
  Object computeSequentialKey() {
    keyCalls++;
    if (throwKey) throw const UserException('No queue key');
    return fullKey ?? super.computeSequentialKey();
  }

  @override
  bool discardQueueOnError(Object error) => discard;
  @override
  Future<int?> reduce() async {
    started = true;
    await release.future;
    if (failure) throw const UserException('Request failed');
    return state + 1;
  }
}

class _OtherJob extends _Job {
  _OtherJob({super.params, super.fullKey, super.throwParams});
}

class _Parent extends ReduxAction<int> with Sequential {
  @override
  Future<int?> reduce() async {
    await dispatchAndWait(_Child());
    return state + 1;
  }
}

class _Child extends ReduxAction<int> with Sequential {
  @override
  Future<int?> reduce() async {
    await microtask;
    return state + 1;
  }
}
