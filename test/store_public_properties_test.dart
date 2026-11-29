import 'dart:async';

import 'package:async_redux/async_redux.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/props_probe.dart';

void main() {
  group('Store construction and injected values', () {
    test('defaults are independent and nullable state is preserved', () async {
      final first = Store<int?>(initialState: null);
      final second = Store<int?>(initialState: 2);
      expect(first.state, isNull);
      expect(first.environment, isNull);
      expect(first.configuration, isNull);
      expect(first.dependencies, isNull);
      expect(first.dispatchCount, 0);
      expect(first.reduceCount, 0);
      expect(PropsProbe(first).snapshot, isEmpty);
      expect(first.isShutdown, isFalse);
      expect(first.errors, isEmpty);
      expect(first.internalHasErrors, isFalse);
      PropsProbe(first).write('first', 1);
      expect(PropsProbe(second).snapshot, isEmpty);
      await first.teardown();
      await second.teardown();
    });

    test(
      'configuration precedes dependencies and both see the initialized store',
      () async {
        final environment = Object();
        final configuration = Object();
        final dependencies = Object();
        final calls = <String>[];
        final receivedStores = <Store<int>>[];
        final store = Store<int>(
          initialState: 7,
          environment: environment,
          props: {'seed': 10},
          configuration: (store) {
            calls.add('configuration');
            receivedStores.add(store);
            expect(store.state, 7);
            expect(store.environment, same(environment));
            expect(store.configuration, isNull);
            expect(store.dependencies, isNull);
            expect(PropsProbe(store).read<int>('seed'), 10);
            PropsProbe(store).write('configured', true);
            return configuration;
          },
          dependencies: (store) {
            calls.add('dependencies');
            receivedStores.add(store);
            expect(store.configuration, same(configuration));
            expect(store.environment, same(environment));
            expect(store.dependencies, isNull);
            expect(PropsProbe(store).read<bool>('configured'), isTrue);
            return dependencies;
          },
        );
        expect(calls, ['configuration', 'dependencies']);
        expect(receivedStores, everyElement(same(store)));
        expect(store.environment, same(environment));
        expect(store.configuration, same(configuration));
        expect(store.dependencies, same(dependencies));
        // Reading injected values never invokes a factory again.
        expect(store.configuration, same(configuration));
        expect(store.dependencies, same(dependencies));
        expect(calls, ['configuration', 'dependencies']);
        await store.teardown();
      },
    );

    test('factories may return null and are scoped to each store', () async {
      var calls = 0;
      Object? config(Store<int> store) {
        calls++;
        return null;
      }

      Object? deps(Store<int> store) {
        calls++;
        expect(store.configuration, isNull);
        return null;
      }

      final first = Store<int>(
        initialState: 0,
        configuration: config,
        dependencies: deps,
      );
      final second = Store<int>(
        initialState: 1,
        configuration: config,
        dependencies: deps,
      );
      expect(calls, 4);
      expect(first.configuration, isNull);
      expect(first.dependencies, isNull);
      expect(second.configuration, isNull);
      expect(second.dependencies, isNull);
      await first.teardown();
      await second.teardown();
    });

    for (final failingFactory in ['configuration', 'dependencies']) {
      test('$failingFactory errors escape construction unchanged', () {
        final error = StateError(failingFactory);
        final calls = <String>[];
        expect(
          () => Store<int>(
            initialState: 0,
            configuration: (store) {
              calls.add('configuration');
              if (failingFactory == 'configuration') throw error;
              return 'configuration';
            },
            dependencies: (store) {
              calls.add('dependencies');
              expect(store.configuration, 'configuration');
              throw error;
            },
          ),
          throwsA(same(error)),
        );
        expect(
          calls,
          failingFactory == 'configuration'
              ? ['configuration']
              : ['configuration', 'dependencies'],
        );
      });
    }
  });

  group('Store properties', () {
    test('constructor copies the map, preserving values by reference', () async {
      final value = <int>[1];
      final initial = <Object?, Object?>{'value': value, null: 'null key'};
      final store = Store<int>(initialState: 0, props: initial);
      expect(PropsProbe(store).snapshot, isNot(same(initial)));
      expect(PropsProbe(store).read<List<int>>('value'), same(value));
      expect(PropsProbe(store).read<String>(null), 'null key');
      initial['external'] = true;
      initial.remove('value');
      expect(PropsProbe(store).snapshot.containsKey('external'), isFalse);
      expect(PropsProbe(store).read<List<int>>('value'), same(value));
      PropsProbe(store).write('internal', true);
      expect(initial.containsKey('internal'), isFalse);
      value.add(2);
      expect(PropsProbe(store).read<List<int>>('value'), [1, 2]);
      await store.teardown();
    });

    test('action props replace values without notifying', () async {
      final store = Store<int>(initialState: 0, syncStream: true);
      final action = PropsProbe(store);
      final dispatchCount = store.dispatchCount;
      final reduceCount = store.reduceCount;
      final changes = <int>[];
      final subscription = store.onChange.listen(changes.add);
      action.write('direct', 'visible');
      expect(action.read<String>('direct'), 'visible');
      action.write('direct', 42);
      expect(action.read<int>('direct'), 42);
      action.write(null, null);
      expect(action.snapshot.containsKey(null), isTrue);
      expect(action.read<Object?>(null), isNull);
      expect(store.state, 0);
      expect(store.dispatchCount, dispatchCount);
      expect(store.reduceCount, reduceCount);
      expect(changes, isEmpty);
      await subscription.cancel();
      await store.teardown();
    });

    test('typed reads reject wrong types and missing non-null values', () async {
      final store = Store<int>(initialState: 0, props: {'value': 42, 'null': null});
      expect(PropsProbe(store).read<int>('value'), 42);
      expect(PropsProbe(store).read<num>('value'), 42);
      expect(PropsProbe(store).read<int?>('missing'), isNull);
      expect(PropsProbe(store).read<int?>('null'), isNull);
      expect(() => PropsProbe(store).read<String>('value'), throwsA(isA<TypeError>()));
      expect(() => PropsProbe(store).read<int>('missing'), throwsA(isA<TypeError>()));
      expect(() => PropsProbe(store).read<int>('null'), throwsA(isA<TypeError>()));
      await store.teardown();
    });

    test('default disposal handles all resources and retains ordinary values', () async {
      final store = Store<int>(initialState: 0);
      final timer = Timer(const Duration(days: 1), () => fail('timer survived disposal'));
      final future = Completer<void>();
      var cancelled = false;
      final controller = StreamController<int>(onCancel: () => cancelled = true);
      final received = <int>[];
      final subscription = controller.stream.listen(received.add);
      final consumer = _Consumer();
      final sink = _Sink();
      const stream = Stream<int>.empty();
      <Object?, Object?>{
        'timer': timer,
        'future': future.future,
        'subscription': subscription,
        'consumer': consumer,
        'sink': sink,
        'ordinary': 42,
        'null': null,
        'stream': stream,
      }.forEach(PropsProbe(store).write);
      PropsProbe(store).disposeAll();
      expect(timer.isActive, isFalse);
      expect(cancelled, isTrue);
      expect(consumer.closes, 1);
      expect(sink.closes, 1);
      expect(PropsProbe(store).snapshot,
          {'ordinary': 42, 'null': null, 'stream': stream});
      // Ignoring a Future must handle eventual errors, not merely remove its key.
      future.completeError(StateError('disposed future'));
      controller.add(1);
      await pumpEventQueue();
      expect(received, isEmpty);
      await subscription.cancel();
      PropsProbe(store).disposeAll();
      expect(consumer.closes, 1);
      expect(sink.closes, 1);
      await controller.close();
      await store.teardown();
    });

    test(
      'predicate sees original entries and only selected resources are closed',
      () async {
        final retained = _Sink();
        final removed = _Consumer();
        final store = Store<int>(
          initialState: 0,
          props: {'keep': retained, 'remove': removed, 'ordinary': 42, null: null},
        );
        final visited = <Object?, Object?>{};
        PropsProbe(store).disposeAll(({key, value}) {
          visited[key] = value;
          return key != 'keep';
        });
        expect(visited, {
          'keep': retained,
          'remove': removed,
          'ordinary': 42,
          null: null,
        });
        expect(retained.closes, 0);
        expect(removed.closes, 1);
        expect(PropsProbe(store).snapshot, {'keep': retained});
        PropsProbe(store).disposeAll();
        expect(retained.closes, 1);
        await store.teardown();
      },
    );

    test('false predicate retains every value and resource', () async {
      final sink = _Sink();
      final store = Store<int>(initialState: 0, props: {'sink': sink, null: 42});
      PropsProbe(store).disposeAll(({key, value}) => false);
      expect(PropsProbe(store).snapshot, {'sink': sink, null: 42});
      expect(sink.closes, 0);
      PropsProbe(store).disposeAll(({key, value}) => true);
      expect(PropsProbe(store).snapshot, isEmpty);
      expect(sink.closes, 1);
      await store.teardown();
    });

    test('disposeProp selects by equality, supports null and is idempotent', () async {
      final removed = _Sink();
      final retained = _Sink();
      final store = Store<int>(
        initialState: 0,
        props: {_Key(1): removed, _Key(2): retained, null: 42},
      );
      PropsProbe(store).disposeOne(_Key(1));
      expect(removed.closes, 1);
      expect(retained.closes, 0);
      expect(PropsProbe(store).snapshot.containsKey(_Key(1)), isFalse);
      expect(PropsProbe(store).read<_Sink>(_Key(2)), same(retained));
      PropsProbe(store).disposeOne(_Key(1));
      PropsProbe(store).disposeOne('absent');
      expect(removed.closes, 1);
      PropsProbe(store).disposeOne(null);
      expect(PropsProbe(store).snapshot.containsKey(null), isFalse);
      PropsProbe(store).disposeAll();
      await store.teardown();
    });

    test('predicate and synchronous disposal errors propagate to the caller', () async {
      final error = StateError('cannot dispose');
      final sink = _Sink(error: error);
      final store = Store<int>(initialState: 0, props: {'sink': sink});
      expect(
        () => PropsProbe(store).disposeAll(({key, value}) => throw error),
        throwsA(same(error)),
      );
      expect(sink.closes, 0);
      await expectLater(PropsProbe(store).disposeOne('sink'), throwsA(same(error)));
      expect(PropsProbe(store).read<Object?>('sink'), isNull);
      expect(sink.closes, 1);
      PropsProbe(store).write('sink', null);
      await store.teardown();
    });
  });

  group('Store mixin properties', () {
    test('mixin locks are isolated between stores', () async {
      final first = Store<int>(initialState: 0);
      final second = Store<int>(initialState: 0);
      final gate = Completer<void>();
      final pending = first.dispatchAndWait(_Locked(gate.future));
      final duplicate = _Locked(Future.value());
      first.dispatch(duplicate);
      expect(duplicate.status.isDispatchAborted, isTrue);
      expect((await second.dispatchAndWait(_Locked(Future.value())))
          .isCompletedOk, isTrue);
      gate.complete();
      await pending;
      expect((await first.dispatchAndWait(_Locked(Future.value())))
          .isCompletedOk, isTrue);
      await first.teardown();
      await second.teardown();
    });

    test('connectivity callback changes are isolated between stores', () async {
      final first = Store<int>(initialState: 0);
      final second = Store<int>(initialState: 0);
      final secondCheck = second.options.hasConnection;
      var online = false;
      first.options.hasConnection = () async => online;
      expect(await first.options.hasConnection(), isFalse);
      expect(second.options.hasConnection, same(secondCheck));
      online = true;
      expect(await first.options.hasConnection(), isTrue);
      await first.teardown();
      await second.teardown();
    });

    test('actions reread the connectivity callback on each dispatch', () async {
      final store = Store<int>(initialState: 0);
      var online = false;
      var calls = 0;
      store.options.hasConnection = () async {
        calls++;
        return online;
      };
      final failed = await store.dispatchAndWait(_NeedsInternet());
      expect(failed.originalError, isA<UserException>());
      expect(store.state, 0);
      expect(calls, greaterThan(0));
      calls = 0;
      online = true;
      final succeeded = await store.dispatchAndWait(_NeedsInternet());
      expect(succeeded.isCompletedOk, isTrue);
      expect(store.state, 1);
      expect(calls, greaterThan(0));
      calls = 0;
      store.options.hasConnection = () async => false;
      final failedAgain = await store.dispatchAndWait(_NeedsInternet());
      expect(failedAgain.originalError, isA<UserException>());
      expect(store.state, 1);
      expect(calls, 0);
      await store.teardown();
    });
  });
}

class _Sink implements Sink<Object?> {
  final Object? error;
  int closes = 0;

  _Sink({this.error});

  @override
  void add(Object? data) {}

  @override
  void close() {
    closes++;
    if (error != null) throw error!;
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

class _Key {
  final int value;

  _Key(this.value);

  @override
  bool operator ==(Object other) => other is _Key && value == other.value;

  @override
  int get hashCode => value.hashCode;
}


class _NeedsInternet extends ReduxAction<int> with CheckInternet {
  @override
  int reduce() => state + 1;
}

class _Locked extends ReduxAction<int> with NonReentrant {
  _Locked(this.gate);
  final Future<void> gate;

  @override
  Future<int?> reduce() async {
    await gate;
    return state + 1;
  }
}
