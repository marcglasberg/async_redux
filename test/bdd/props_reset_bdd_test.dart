import 'dart:async';

import 'package:async_redux/async_redux.dart';
import 'package:bdd_framework/bdd_framework.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final feature = BddFeature('Action props respect storeId');

  Bdd(feature)
      .scenario('Current actions share props and dispose only selected resources')
      .given('two actions dispatched to the same store')
      .when('one stores values and timers and the other reads and disposes them')
      .then('ordinary values remain and only selected timers are cancelled')
      .run((_) async {
        final store = Store<int>(initialState: 0);
        addTearDown(store.teardown);
        final first = _Props();
        final second = _Props();
        store.dispatchSync(first);
        store.dispatchSync(second);
        final timer = Timer(const Duration(days: 1), () {});
        final retained = Timer(const Duration(days: 1), () {});
        first.write('timer', timer);
        first.write('retained', retained);
        first.write(null, 42);
        expect(second.read<int>(null), 42);
        second.disposeOne('timer');
        expect(timer.isActive, isFalse);
        expect(retained.isActive, isTrue);
        expect(first.read<Object?>('timer'), isNull);
        second.disposeAll();
        expect(retained.isActive, isFalse);
        expect(first.read<int>(null), 42);
        second.disposeAll(({key, value}) => true);
        expect(first.read<Object?>(null), isNull);
      });

  Bdd(feature)
      .scenario('Reset removes every prop before the initializer runs')
      .given('constructor props and action props containing ordinary and custom values')
      .when('reset runs an initializer that stores a new session value')
      .then('the initializer sees empty props and its new value remains available')
      .and('custom objects are removed without calling their dispose methods')
      .run((_) async {
        final custom = _CustomProp();
        final store = Store<int>(initialState: 0, props: {
          'number': 7,
          'flag': true,
          'text': 'old session',
          'nullable': null,
          null: 'null key',
          'custom': custom,
          'stream': const Stream<int>.empty(),
        });
        addTearDown(store.teardown);
        final previous = _Props();
        store.dispatchSync(previous);
        previous.write('added by action', Object());
        for (var session = 1; session <= 2; session++) {
          final initializer = _InitializeProps();
          await store.reset(initializer, initialState: session);
          expect(initializer.seenProps, isEmpty);
          expect(initializer.status.isCompletedOk, isTrue);
          final current = _Props();
          store.dispatchSync(current);
          final props = <Object?, Object?>{};
          current.disposeAll(({key, value}) {
            props[key] = value;
            return false;
          });
          expect(props, {'session': session});
          expect(custom.disposed, isFalse);
        }
      });

  for (final asynchronous in [false, true]) {
    Bdd(feature)
        .scenario('All props are removed even if cleanup fails: async=$asynchronous')
        .given('a failing resource, other resources and ordinary values in props')
        .when('reset attempts cleanup')
        .then('all props are removed and the other resources are cleaned up')
        .and('the reset fails without running its initializer')
        .run((_) async {
          final failure = StateError('cancel failed');
          final controller = asynchronous
              ? StreamController<int>(onCancel: () => Future<void>.error(failure))
              : null;
          final failingSink = _Sink(true);
          final sink = _Sink(false);
          final timer = Timer(const Duration(days: 1), () => fail('Timer survived'));
          final store = Store<int>(initialState: 0, props: {
            'failing': asynchronous ? controller!.stream.listen((_) {}) : failingSink,
            'timer': timer,
            'sink': sink,
            'ordinary': 42,
            'nullable': null,
          });
          addTearDown(store.teardown);
          final initializer = _InitializeProps();
          await expectLater(
            store.reset(initializer, initialState: 10),
            throwsA(asynchronous ? same(failure) : isA<StateError>()),
          );
          expect(timer.isActive, isFalse);
          expect(sink.closes, 1);
          expect(initializer.status.isDispatched, isFalse);
          final current = _Props();
          store.dispatchSync(current);
          var remaining = 0;
          current.disposeAll(({key, value}) {
            remaining++;
            return false;
          });
          expect(remaining, 0);
          if (controller != null) await controller.close();
        });
  }

  for (final operation in ['read', 'write', 'disposeOne', 'disposeAll']) {
    Bdd(feature)
        .scenario('An old action cannot $operation props after reset')
        .given('an old action and a timer stored by a new action after reset')
        .when('the old action tries to access the same property')
        .then('StoreResetException is synchronous and the new timer remains intact')
        .run((_) async {
          final store = Store<int>(initialState: 0);
          addTearDown(store.teardown);
          final old = _Props();
          final current = _Props();
          store.dispatchSync(old);
          await store.reset(current, initialState: 10);
          final timer = Timer(const Duration(days: 1), () {});
          current.write('shared', timer);
          var predicateCalled = false;
          expect(() {
            switch (operation) {
              case 'read':
                old.read<Object?>('shared');
              case 'write':
                old.write('shared', 99);
              case 'disposeOne':
                old.disposeOne('shared');
              case 'disposeAll':
                old.disposeAll(({key, value}) {
                  predicateCalled = true;
                  return true;
                });
            }
          }, throwsA(isA<StoreResetException>()));
          expect(predicateCalled, isFalse);
          expect(timer.isActive, isTrue);
          expect(current.read<Timer>('shared'), same(timer));
          expect(store.state, 10);
          current.disposeAll();
        });
  }

  Bdd(feature)
      .scenario('A rejected setProp cancels a newly created periodic timer')
      .given('an action whose storeId has changed')
      .when('it constructs a timer before passing it to setProp')
      .then('the timer is cancelled before StoreResetException reaches the caller')
      .run(
        (_) => fakeAsync((clock) {
          final store = Store<int>(initialState: 0);
          final old = _Props();
          store.dispatchSync(old);
          store.reset(_Props(), initialState: 10);
          clock.flushMicrotasks();
          final timer = Timer.periodic(const Duration(seconds: 1), (_) {
            fail('Rejected timer fired');
          });
          expect(() => old.write('timer', timer), throwsA(isA<StoreResetException>()));
          expect(timer.isActive, isFalse);
          clock.elapse(const Duration(minutes: 1));
          store.teardown();
          clock.flushMicrotasks();
        }),
      );

  Bdd(feature)
      .scenario('A rejected subscription starts cancellation without waiting for it')
      .given('a subscription with asynchronous cancellation')
      .when('an old action passes it to setProp')
      .then('cancellation starts and the reset error is thrown immediately')
      .run((_) async {
        final store = Store<int>(initialState: 0);
        addTearDown(store.teardown);
        final old = _Props();
        store.dispatchSync(old);
        await store.reset(_Props(), initialState: 10);
        final cleanup = Completer<void>();
        var cancelled = false;
        final controller = StreamController<int>(
          onCancel: () {
            cancelled = true;
            return cleanup.future;
          },
        );
        final subscription = controller.stream.listen((_) => fail('Received event'));
        expect(() => old.write('sub', subscription), throwsA(isA<StoreResetException>()));
        expect(cancelled, isTrue);
        expect(cleanup.isCompleted, isFalse);
        controller.add(1);
        cleanup.complete();
        await subscription.cancel();
        await controller.close();
      });

  Bdd(feature)
      .scenario('A rejected Future is ignored without claiming to cancel its work')
      .given('an outstanding Future and an action with an old storeId')
      .when('setProp rejects it and the Future later fails')
      .then('StoreResetException is immediate and the Future error is handled')
      .run((_) async {
        final store = Store<int>(initialState: 0);
        addTearDown(store.teardown);
        final old = _Props();
        store.dispatchSync(old);
        await store.reset(_Props(), initialState: 10);
        final work = Completer<void>();
        expect(() => old.write('work', work.future), throwsA(isA<StoreResetException>()));
        expect(work.isCompleted, isFalse);
        work.completeError(StateError('work still ran'));
        await pumpEventQueue();
      });

  for (final resource in ['sink', 'consumer', 'throwing sink', 'value', 'null']) {
    Bdd(feature)
        .scenario('Rejected setProp handles $resource')
        .given('an action from before reset')
        .when('it passes a $resource to setProp')
        .then('recognized resources are closed and StoreResetException is thrown')
        .run((_) async {
          final store = Store<int>(initialState: 0);
          addTearDown(store.teardown);
          final old = _Props();
          final current = _Props();
          store.dispatchSync(old);
          await store.reset(current, initialState: 10);
          final sink = _Sink(resource == 'throwing sink');
          final consumer = _Consumer();
          final Object? value = switch (resource) {
            'sink' || 'throwing sink' => sink,
            'consumer' => consumer,
            'value' => 42,
            _ => null,
          };
          expect(() => old.write('rejected', value), throwsA(isA<StoreResetException>()));
          expect(sink.closes, resource.contains('sink') ? 1 : 0);
          expect(consumer.closes, resource == 'consumer' ? 1 : 0);
          expect(current.read<Object?>('rejected'), isNull);
        });
  }

  Bdd(feature)
      .scenario('A rejected prop write interrupts an old async reducer')
      .given('a reducer awaiting an external operation')
      .when('reset completes and the reducer resumes by calling setProp')
      .then('the following statements and after do not run')
      .run((_) async {
        final store = Store<int>(initialState: 0);
        addTearDown(store.teardown);
        final action = _PendingProps();
        final pending = store.dispatchAndWait(action);
        await store.reset(_Props(), initialState: 10);
        action.gate.complete();
        expect((await pending).isDispatchAborted, isTrue);
        expect(action.continued, isFalse);
        expect(action.afterCalled, isFalse);
        expect(store.state, 10);
      });

  for (final all in [false, true]) {
    Bdd(feature)
        .scenario('Old throttle cleanup cannot unlock new actions (all=$all)')
        .given('a throttle lock acquired again after reset')
        .when('the old action tries to remove its lock or all locks')
        .then('it throws and duplicates remain throttled until the new owner unlocks')
        .run((_) async {
          final store = Store<int>(initialState: 0);
          addTearDown(store.teardown);
          final old = _Throttled();
          final current = _Throttled();
          store.dispatchSync(old);
          await store.reset(current, initialState: 10);
          expect(
            all ? old.removeAllLocks : old.removeLock,
            throwsA(isA<StoreResetException>()),
          );
          expect(store.dispatchSync(_Throttled()).isDispatchAborted, isTrue);
          if (all) {
            current.removeAllLocks();
          } else {
            current.removeLock();
          }
          expect(store.dispatchSync(_Throttled()).isCompletedOk, isTrue);
        });

    Bdd(feature)
        .scenario('Old freshness cleanup cannot invalidate new results (all=$all)')
        .given('freshness established again after reset')
        .when('the old action tries to remove its key or all keys')
        .then('it throws and the new result remains fresh')
        .run((_) async {
          final store = Store<int>(initialState: 0);
          addTearDown(store.teardown);
          final old = _Fresh();
          final current = _Fresh();
          store.dispatchSync(old);
          await store.reset(current, initialState: 10);
          expect(
            all ? old.removeAllKeys : old.removeKey,
            throwsA(isA<StoreResetException>()),
          );
          expect(store.dispatchSync(_Fresh()).isDispatchAborted, isTrue);
          if (all) {
            current.removeAllKeys();
          } else {
            current.removeKey();
          }
          expect(store.dispatchSync(_Fresh()).isCompletedOk, isTrue);
        });
  }
}

abstract class _PropsAccess extends ReduxAction<int> {
  V read<V>(Object? key) => prop<V>(key);
  void write(Object? key, Object? value) => setProp(key, value);
  Future<void> disposeOne(Object? key) => disposeProp(key);
  Future<void> disposeAll([bool Function({Object? key, Object? value})? predicate]) =>
      disposeProps(predicate);
}

class _Props extends _PropsAccess {
  @override
  int? reduce() => null;
}

class _PendingProps extends _PropsAccess {
  final gate = Completer<void>();
  bool continued = false;
  bool afterCalled = false;

  @override
  Future<int?> reduce() async {
    await gate.future;
    write('old', 99);
    continued = true;
    return 99;
  }

  @override
  void after() => afterCalled = true;
}

class _Throttled extends ReduxAction<int> with Throttle {
  @override
  Duration get throttle => const Duration(days: 1);

  @override
  int? reduce() => null;
}

class _Fresh extends ReduxAction<int> with Fresh {
  @override
  Duration get freshFor => const Duration(days: 1);

  @override
  int? reduce() => null;
}

class _Sink implements Sink<Object?> {
  _Sink(this.throwsOnClose);
  final bool throwsOnClose;
  int closes = 0;

  @override
  void add(Object? value) {}

  @override
  void close() {
    closes++;
    if (throwsOnClose) throw StateError('close failed');
  }
}

class _Consumer implements StreamConsumer<Object?> {
  int closes = 0;

  @override
  Future<void> addStream(Stream<Object?> stream) => stream.drain<void>();

  @override
  Future<void> close() async {
    closes++;
  }
}

class _InitializeProps extends _PropsAccess {
  final seenProps = <Object?, Object?>{};

  @override
  int? reduce() {
    disposeProps(({key, value}) {
      seenProps[key] = value;
      return false;
    });
    setProp('session', state);
    return null;
  }
}

class _CustomProp {
  bool disposed = false;

  void dispose() => disposed = true;
}
