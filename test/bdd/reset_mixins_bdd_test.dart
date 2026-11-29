import 'dart:async';

import 'package:async_redux/async_redux.dart';
import 'package:bdd_framework/bdd_framework.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart' hide Retry;

void main() {
  for (final waits in [false, true]) {
    Bdd(BddFeature('Reset stops background work'))
        .scenario('Polling from the previous session cannot restart (waits=$waits)')
        .given('a polling request still waiting for a server response')
        .when('reset completes, the old response arrives, and several intervals pass')
        .then('the old response is ignored and no further polling requests run')
        .run(
          (_) => fakeAsync((clock) {
            final store = Store<int>(initialState: 0);
            final calls = <String>[];
            final poll = _Poll(waits, calls);
            store.dispatch(poll);
            clock.flushMicrotasks();
            expect(calls, ['request']);
            store.reset(_Set(11), initialState: 10);
            clock.flushMicrotasks();
            expect(store.state, 11);
            poll.gate.complete();
            clock.flushMicrotasks();
            clock.elapse(const Duration(minutes: 1));
            expect(calls, ['request']);
            expect(poll.status.isDispatchAborted, isTrue);
            expect(store.state, 11);
            store.shutdown();
            store.teardown();
            clock.flushMicrotasks();
          }),
        );
  }

  Bdd(BddFeature('Reset stops background work'))
      .scenario('Old retries and debounced input expire without executing again')
      .given('a failed request waiting to retry and an input waiting for debounce')
      .when('reset starts a new session before either delay finishes')
      .then('neither delayed operation runs in the new session or exposes an old error')
      .run(
        (_) => fakeAsync((clock) {
          final store = Store<int>(initialState: 0);
          final retry = _Retrying();
          final input = _Input();
          store.dispatch(retry);
          store.dispatch(input);
          clock.flushMicrotasks();
          expect(retry.calls, 1);
          expect(input.calls, 0);
          store.reset(_Set(11), initialState: 10);
          clock.flushMicrotasks();
          clock.elapse(const Duration(minutes: 1));
          expect(retry.calls, 1);
          expect(input.calls, 0);
          expect(retry.status.isDispatchAborted, isTrue);
          expect(input.status.isDispatchAborted, isTrue);
          expect(store.errors, isEmpty);
          expect(store.state, 11);
          store.shutdown();
          store.teardown();
          clock.flushMicrotasks();
        }),
      );

  Bdd(BddFeature('Sequential queues across reset'))
      .scenario('The new session has its own queue even while an old request is pending')
      .given('one running action and one queued action of the same type')
      .when('reset starts another action of that type and the old request finishes')
      .then('the new action starts independently and the old queued reducer never runs')
      .run((_) async {
        final store = Store<int>(initialState: 0);
        addTearDown(store.teardown);
        final first = _Queued();
        final queued = _Queued();
        final fresh = _Queued();
        final firstDone = store.dispatchAndWait(first);
        final queuedDone = store.dispatchAndWait(queued);
        await pumpEventQueue();
        expect(first.started, isTrue);
        expect(queued.started, isFalse);
        await store.reset(fresh, initialState: 10);
        await pumpEventQueue();
        expect(fresh.started, isTrue);
        expect(queued.started, isFalse);
        first.gate.complete();
        expect((await firstDone).isDispatchAborted, isTrue);
        expect((await queuedDone).isDispatchAborted, isTrue);
        expect(queued.started, isFalse);
        expect(store.state, 10);
        fresh.gate.complete();
        await store.waitAllActions([], completeImmediately: true);
        expect(fresh.status.isCompletedOk, isTrue);
        expect(store.state, 11);
      });
}

class _Set extends ReduxAction<int> {
  _Set(this.value);
  final int value;
  @override
  int reduce() => value;
}

class _Poll extends ReduxAction<int> with Polling {
  _Poll(this.waits, this.calls);
  final bool waits;
  final List<String> calls;
  final gate = Completer<void>();
  @override
  Poll get poll => Poll.start;
  @override
  bool get pollWaitsForRun => waits;
  @override
  Duration get pollInterval => const Duration(seconds: 1);
  @override
  ReduxAction<int> createPollingAction() => _NextPoll(calls);
  @override
  Future<int?> reduce() async {
    calls.add('request');
    await gate.future;
    return 99;
  }
}

class _NextPoll extends ReduxAction<int> {
  _NextPoll(this.calls);
  final List<String> calls;
  @override
  int reduce() {
    calls.add('next request');
    return 99;
  }
}

class _Retrying extends ReduxAction<int> with Retry {
  int calls = 0;
  @override
  Future<int?> reduce() async {
    calls++;
    await microtask;
    throw StateError('Server unavailable');
  }
}

class _Input extends ReduxAction<int> with Debounce {
  int calls = 0;
  @override
  Duration get debounce => const Duration(seconds: 1);
  @override
  Future<int?> reduce() async {
    calls++;
    await microtask;
    return 99;
  }
}

class _Queued extends ReduxAction<int> with Sequential {
  final gate = Completer<void>();
  bool started = false;
  @override
  Future<int?> reduce() async {
    started = true;
    await gate.future;
    return state + 1;
  }
}
