import 'dart:async';

import 'package:async_redux/async_redux.dart';
import 'package:bdd_framework/bdd_framework.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/props_probe.dart';

void main() {
  for (final method in ['dispatch', 'sync', 'wait', 'all', 'waitAll', 'state']) {
    Bdd(BddFeature('Store reset interrupts old actions'))
        .scenario('The old $method helper stops the action at the dispatch boundary')
        .given('an old request with statements after dispatch and a finally cleanup')
        .when('the request returns after reset and tries to dispatch a child')
        .then(
          'the child and following statements never run; finally runs, '
          'after and wrappers do not',
        )
        .run((_) async {
          final store = _store();
          final trace = <String>[];
          final old = _OldSender(method, trace);
          final pending = store.dispatchAndWait(old);
          final captured = old.captureDispatch();
          await store.reset(_Set(11), initialState: 10);
          old.gate.complete();
          final status = await pending;
          expect(status.isDispatchAborted, isTrue);
          expect(status.isCompleted, isTrue);
          expect(status.hasFinishedMethodAfter, isFalse);
          expect(status.isCompletedFailed, isTrue);
          expect(status.originalError, isA<StoreResetException>());
          // A copied status remains a completed abort without a public reset flag.
          final copied = status.copy();
          expect(copied, status);
          expect(copied.isCompleted, isTrue);
          expect(copied.isCompletedOk, isFalse);
          expect(copied.isCompletedFailed, isTrue);
          expect(trace, ['finally']);
          expect(store.state, 11);
          expect(store.errors, isEmpty);
          expect(store.isFailed(_OldSender), isFalse);
          expect(captured, throwsA(isA<StoreResetException>()));
          store.dispatchSync(_Set(12)); // An explicit external dispatch is still valid.
          expect(store.state, 12);
        });
  }

  Bdd(BddFeature('Store reset waiters'))
      .scenario('Session-wide waits abort while the individual request remains pending')
      .given('a condition wait, a waitAllActions call, and an individual pending dispatch')
      .when('the store resets before the request finishes')
      .then(
        'old waits fail immediately and the individual dispatch '
        'completes as aborted later',
      )
      .run((_) async {
        final store = _store();
        final old = _Held(Completer<void>(), 99);
        final pending = store.dispatchAndWait(old);
        final condition = expectLater(
          store.waitCondition((s) => s == 99),
          throwsA(isA<StoreResetException>()),
        );
        final group = expectLater(
          store.waitAllActions([]),
          throwsA(isA<StoreResetException>()),
        );
        await store.reset(_Set(11), initialState: 10);
        await Future.wait([condition, group]);
        expect(old.status.isCompleted, isFalse);
        expect(store.isWaiting(old), isFalse);
        old.gate.complete();
        expect((await pending).isDispatchAborted, isTrue);
        expect(store.state, 11);
      });
  Bdd(BddFeature('Store reset and local persistence'))
      .scenario('Logout hands off to a new storeId after local storage is replaced')
      .given('a persisted session, an old request and services that need restarting')
      .when('logout awaits reset and the services finish later')
      .then(
        'storage is reset in order, old results are ignored, and '
        'navigation waits for services',
      )
      .run((_) async {
        final events = <String>[];
        final disk = _Disk(events);
        final store = _store(disk: disk);
        final oldGate = Completer<void>();
        final serviceGate = Completer<void>();
        final old = _Held(oldGate, 99);
        final oldDone = store.dispatchAndWait(old);
        final logout = _Logout(serviceGate, events);
        expect((await store.dispatchAndWait(logout)).isDispatchAborted, isTrue);
        expect(events, ['sign out', 'delete', 'save:10', 'reset returned']);
        expect(store.state, 10);
        expect(disk.saved, 10);
        expect(logout.afterRan, isFalse);
        serviceGate.complete();
        await store.waitAllActions([], completeImmediately: true);
        expect(events, [
          'sign out',
          'delete',
          'save:10',
          'reset returned',
          'services ready',
          'persist:11',
          'navigate',
        ]);
        oldGate.complete();
        expect((await oldDone).isDispatchAborted, isTrue);
        expect(old.afterRan, isFalse);
        expect(store.state, 11);
        expect(disk.saved, 11);
      });

  for (final stage in ['delete', 'save']) {
    Bdd(BddFeature('Store reset recovery'))
        .scenario('A $stage failure remains visible and can be retried')
        .given('local storage that fails during $stage')
        .when('reset fails, an ordinary action runs, and the application retries reset')
        .then(
          'initialization is skipped on failure, persistence stays '
          'paused, and retry recovers',
        )
        .run((_) async {
          final events = <String>[];
          final disk = _Disk(events)..fail = stage;
          final store = _store(disk: disk);
          final next = _Set(11);
          await expectLater(
            store.reset(next, initialState: 10),
            throwsA(same(disk.error)),
          );
          expect(next.status.isDispatched, isFalse);
          expect(store.state, stage == 'save' ? 10 : 1);
          final count = events.length;
          store.dispatchSync(_Set(15));
          await pumpEventQueue();
          expect(events.length, count);
          disk.fail = null;
          await store.reset(_Set(21), initialState: 20);
          await pumpEventQueue();
          expect(store.state, 21);
          expect(disk.saved, 21);
          expect(events.sublist(count), ['delete', 'save:20', 'persist:21']);
        });
  }

  Bdd(BddFeature('Store reset cleanup'))
      .scenario('Cleanup waits for subscriptions but does not cancel arbitrary Futures')
      .given('a timer, a subscription with pending cancellation and a stored Future')
      .when('reset starts and cancellation is released')
      .then(
        'dispatch is blocked during cleanup, the timer stops, and '
        'the Future stays pending',
      )
      .run((_) async {
        final cancel = Completer<void>();
        final work = Completer<void>();
        final controller = StreamController<int>(onCancel: () => cancel.future);
        final store = _store();
        PropsProbe(store).write('subscription', controller.stream.listen((_) {}));
        final timer = Timer(const Duration(days: 1), () => fail('Old timer fired'));
        PropsProbe(store).write('timer', timer);
        PropsProbe(store).write('work', work.future);
        PropsProbe(store).write('value', 7);
        var workFinished = false;
        work.future.then((_) => workFinished = true);
        final reset = store.reset(_Set(11), initialState: 10);
        expect(timer.isActive, isFalse);
        expect(() => store.dispatch(_Set(99)), throwsA(isA<StoreException>()));
        expect(store.state, 1);
        cancel.complete();
        await reset;
        expect(workFinished, isFalse);
        expect(PropsProbe(store).snapshot, isEmpty);
        work.complete();
        await pumpEventQueue();
        expect(workFinished, isTrue);
        await controller.close();
      });

  Bdd(BddFeature('Store reset admission'))
      .scenario('A shut down store fails reset without consuming initialization')
      .given('a shut down Store and a fresh initializer')
      .when('reset is requested')
      .then('StoreException is thrown and neither state nor initializer changes')
      .run((_) {
        final store = _store();
        final next = _Set(11);
        store.shutdown();
        expect(
          () => store.reset(next, initialState: 10),
          throwsA(isA<StoreException>()),
        );
        expect(store.state, 1);
        expect(next.status.isDispatched, isFalse);
      });

  Bdd(BddFeature('Store reset isolation'))
      .scenario('Reset affects only its own store')
      .given('two stores with pending requests of the same action type')
      .when('only the first store resets')
      .then(
        'only the first result is aborted; the second action and after finish normally',
      )
      .run((_) async {
        final first = _store();
        final second = _store();
        final a = _Held(Completer<void>(), 99);
        final b = _Held(Completer<void>(), 22);
        final fa = first.dispatchAndWait(a);
        final fb = second.dispatchAndWait(b);
        await first.reset(_Set(11), initialState: 10);
        a.gate.complete();
        b.gate.complete();
        expect((await fa).isDispatchAborted, isTrue);
        expect((await fb).isCompletedOk, isTrue);
        expect(a.afterRan, isFalse);
        expect(b.afterRan, isTrue);
        expect([first.state, second.state], [11, 22]);
      });

  testWidgets('Store reset UI'
      ': '
      'A mounted selector observes the new session and never an old response'
      '\nGiven '
      'a mounted counter widget and a pending request from its session'
      '\nWhen '
      'the store resets and that old request eventually returns'
      '\nThen '
      'the widget renders the new state and does not rebuild for the stale result', (
    tester,
  ) async {
    final store = _store();
    final old = _Held(Completer<void>(), 99);
    final oldDone = store.dispatchAndWait(old);
    final rendered = <int>[];
    await tester.pumpWidget(
      StoreProvider<int>(
        store: store,
        child: Builder(
          builder: (context) {
            rendered.add(context.getSelect<int, int>((s) => s));
            return const SizedBox();
          },
        ),
      ),
    );
    await store.reset(_Set(11), initialState: 10);
    await tester.pump();
    await tester.pump();
    expect(rendered.last, 11);
    final builds = rendered.length;
    old.gate.complete();
    await oldDone;
    await tester.pump();
    await tester.pump();
    expect(rendered.length, builds);
    expect(rendered, isNot(contains(99)));
  });
}

Store<int> _store({Persistor<int>? disk}) {
  final store = Store<int>(initialState: 1, persistor: disk);
  addTearDown(store.teardown);
  return store;
}

class _Set extends ReduxAction<int> {
  _Set(this.value);
  final int value;
  @override
  int reduce() => value;
}

class _Held extends ReduxAction<int> {
  _Held(this.gate, this.value);
  final Completer<void> gate;
  final int value;
  bool afterRan = false;
  @override
  Future<int?> reduce() async {
    await gate.future;
    return value;
  }

  @override
  void after() => afterRan = true;
}

class _Logout extends ReduxAction<int> {
  _Logout(this.gate, this.events);
  final Completer<void> gate;
  final List<String> events;
  bool afterRan = false;
  @override
  Future<int?> reduce() async {
    events.add('sign out');
    await store.reset(_Initialize(gate, events), initialState: 10);
    events.add('reset returned');
    return 99;
  }

  @override
  void after() => afterRan = true;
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
    events.add('services ready');
    return 11;
  }
}

class _Disk extends Persistor<int> {
  _Disk(this.events);
  final List<String> events;
  final error = StateError('disk failure');
  String? fail;
  int? saved = 1;
  @override
  Duration? get throttle => null;
  @override
  Future<int?> readState() async => saved;
  @override
  Future<void> deleteState() async {
    events.add('delete');
    if (fail == 'delete') throw error;
    saved = null;
  }

  @override
  Future<void> saveInitialState(int state) async {
    events.add('save:$state');
    if (fail == 'save') throw error;
    saved = state;
  }

  @override
  Future<void> persistDifference({
    required int? lastPersistedState,
    required int newState,
  }) async {
    events.add('persist:$newState');
    saved = newState;
  }
}

class _OldSender extends ReduxAction<int> {
  _OldSender(this.method, this.trace);
  final String method;
  final List<String> trace;
  final gate = Completer<void>();
  void Function() captureDispatch() {
    final saved = dispatch;
    return () => saved(_Set(99));
  }

  @override
  Future<int?> reduce() async {
    await gate.future;
    try {
      switch (method) {
        case 'dispatch':
          dispatch(_Set(99));
        case 'sync':
          dispatchSync(_Set(99));
        case 'wait':
          await dispatchAndWait(_Set(99));
        case 'all':
          dispatchAll([_Set(99)]);
        case 'waitAll':
          await dispatchAndWaitAll([_Set(99)]);
        case 'state':
          dispatchState(99);
      }
      trace.add('continued');
    } finally {
      trace.add('finally');
    }
    return null;
  }

  @override
  void after() => trace.add('after');
  @override
  Object wrapError(Object error, StackTrace stackTrace) {
    trace.add('wrap');
    return error;
  }
}
