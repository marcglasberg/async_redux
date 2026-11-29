import 'dart:async';

import 'package:async_redux/async_redux.dart';
import 'package:bdd_framework/bdd_framework.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/props_probe.dart';

void main() {
  final feature = BddFeature('Await resource disposal');

  for (final single in [true, false]) {
    for (final fails in [false, true]) {
      Bdd(feature)
          .scenario('Await subscription cancellation: single=$single, fails=$fails')
          .given('a subscription whose cancellation has not finished')
          .when('its property is disposed')
          .then('the property disappears immediately but disposal waits for cleanup')
          .and('the caller receives the cleanup result')
          .run((_) async {
            final store = Store<int>(initialState: 0);
            addTearDown(store.teardown);
            final props = PropsProbe(store);
            final gate = Completer<void>();
            var started = false;
            final controller = StreamController<int>(
              onCancel: () {
                started = true;
                return gate.future;
              },
            );
            props.write('sub', controller.stream.listen((_) {}));
            props.write('ordinary', 42);
            var completed = false;
            final error = StateError('cancellation failed');
            final pending = (single ? props.disposeOne('sub') : props.disposeAll())
                .whenComplete(() => completed = true);
            final check = expectLater(pending, fails ? throwsA(same(error)) : completes);
            expect(started, isTrue);
            expect(props.read<Object?>('sub'), isNull);
            expect(props.read<int>('ordinary'), 42);
            await pumpEventQueue();
            expect(completed, isFalse);
            if (fails) {
              gate.completeError(error);
            } else {
              gate.complete();
            }
            await check;
            expect(completed, isTrue);
            await props.disposeOne('missing');
            await controller.close();
          });
    }
  }

  Bdd(feature)
      .scenario('A failed cleanup still waits for other resources')
      .given('a throwing sink, a pending consumer, a timer and an unfinished Future')
      .when('all props are disposed')
      .then('every cleanup starts and the error waits for consumer closing')
      .and('the stored Future is ignored without delaying disposal')
      .run((_) async {
        final store = Store<int>(initialState: 0);
        addTearDown(store.teardown);
        final props = PropsProbe(store);
        final error = StateError('close failed');
        final consumer = _Consumer();
        final timer = Timer(const Duration(days: 1), () => fail('Timer survived'));
        final work = Completer<void>();
        props.write('sink', _FailingSink(error));
        props.write('consumer', consumer);
        props.write('timer', timer);
        props.write('work', work.future);
        props.write(null, 7);
        var completed = false;
        final pending = props.disposeAll().whenComplete(() => completed = true);
        final check = expectLater(pending, throwsA(same(error)));
        expect(consumer.closes, 1);
        expect(timer.isActive, isFalse);
        expect(props.snapshot, {null: 7});
        await pumpEventQueue();
        expect(completed, isFalse);
        consumer.gate.complete();
        await check;
        expect(work.isCompleted, isFalse);
        work.completeError(StateError('ignored work'));
        await props.disposeAll(({key, value}) => true);
        expect(props.snapshot, isEmpty);
        await props.disposeAll();
      });

  Bdd(feature)
      .scenario('Await a single consumer and preserve replacement props')
      .given('a consumer registered under a key')
      .when('its cleanup is pending and a new value is stored under the same key')
      .then('cleanup finishes without removing the replacement')
      .run((_) async {
        final store = Store<int>(initialState: 0);
        addTearDown(store.teardown);
        final props = PropsProbe(store);
        final consumer = _Consumer();
        props.write(null, consumer);
        final pending = props.disposeOne(null);
        expect(consumer.closes, 1);
        props.write(null, 'replacement');
        consumer.gate.complete();
        await pending;
        expect(props.read<String>(null), 'replacement');
      });
}

class _Consumer implements StreamConsumer<Object?> {
  final gate = Completer<void>();
  int closes = 0;

  @override
  Future<void> addStream(Stream<Object?> stream) => stream.drain<void>();

  @override
  Future<void> close() {
    closes++;
    return gate.future;
  }
}

class _FailingSink implements Sink<Object?> {
  final Object error;
  _FailingSink(this.error);

  @override
  void add(Object? value) {}

  @override
  void close() => throw error;
}
