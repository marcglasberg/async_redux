import 'package:async_redux/async_redux.dart';
import 'package:bdd_framework/bdd_framework.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Selector equality follows FIC configuration'
      ': '
      'An IList configured for identity equality is not forced to deep equality'
      '\nGiven '
      'a selector returning an IList with isDeepEquals false'
      '\nWhen '
      'equal contents arrive in another IList and then the same instance is reused'
      '\nThen '
      'the new instance rebuilds and the repeated instance does not', (tester) async {
    final first = IList.withConfig([1], const ConfigList(isDeepEquals: false));
    final second = IList.withConfig([1], const ConfigList(isDeepEquals: false));
    final store = Store<_Selection>(initialState: _Selection(first));
    addTearDown(store.teardown);
    var builds = 0;
    await tester.pumpWidget(_view(store, (_) => builds++));
    store.dispatchSync(UpdateStateAction<_Selection>(_Selection(second)));
    await tester.pump();
    await tester.pump();
    expect(builds, 2);
    store.dispatchSync(UpdateStateAction<_Selection>(_Selection(second)));
    await tester.pump();
    await tester.pump();
    expect(builds, 2);
  });
  final collections = <String, (Object, Object, Object, String)>{
    'List': ([1], [1].lock, [2].lock, 'IList'),
    'Set': ({1}, {1}.lock, {2}.lock, 'ISet'),
    'Map': ({1: 2}, {1: 2}.lock, {1: 3}.lock, 'IMap'),
  };
  for (final entry in collections.entries) {
    final (dart, immutable, changed, replacement) = entry.value;
    testWidgets('Selector collection contract'
        ': '
        '${entry.key} is rejected on a later update, with an actionable replacement'
        '\nGiven '
        'a widget initially selecting $replacement'
        '\nWhen '
        'an action replaces it with a Dart ${entry.key}'
        '\nThen '
        'the selector rejects it and explains the FIC replacement '
        'and StoreOptions opt-out', (tester) async {
      final store = Store<_Selection>(initialState: _Selection(immutable));
      addTearDown(store.teardown);
      await tester.pumpWidget(_view(store, (_) {}));
      expect(tester.takeException(), isNull);
      store.dispatchSync(UpdateStateAction<_Selection>(_Selection(dart)));
      await tester.pump();
      await tester.pump();
      final error = tester.takeException();
      expect(error, isA<StoreException>());
      expect(error.toString(), contains(replacement));
      expect(error.toString(), contains('fast_immutable_collections'));
      expect(error.toString(), contains('forbidDartCollections'));
    });

    testWidgets('Selector equality'
        ': '
        '$replacement uses its own equality without comparison modes'
        '\nGiven '
        'a widget selecting an immutable collection'
        '\nWhen '
        'the store replaces it by equal content and then different content'
        '\nThen '
        'only the changed content rebuilds the widget', (tester) async {
      Object equal() => switch (entry.key) {
        'List' => [1].lock,
        'Set' => {1}.lock,
        _ => {1: 2}.lock,
      };
      final store = Store<_Selection>(initialState: _Selection(immutable));
      addTearDown(store.teardown);
      var builds = 0;
      await tester.pumpWidget(_view(store, (_) => builds++));
      store.dispatchSync(UpdateStateAction<_Selection>(_Selection(equal())));
      await tester.pump();
      await tester.pump();
      expect(builds, 1);
      store.dispatchSync(UpdateStateAction<_Selection>(_Selection(changed)));
      await tester.pump();
      await tester.pump();
      expect(builds, 2);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Selector opt-out'
      ': '
      'Allowing Dart collections retains identity equality'
      '\nGiven '
      'a Store configured with forbidDartCollections false'
      '\nWhen '
      'a selector sees the same list and then another list with equal content'
      '\nThen '
      'only the different instance rebuilds and a second Store still forbids lists', (
    tester,
  ) async {
    final list = [1];
    final store = Store<_Selection>(
      initialState: _Selection(list),
      options: StoreOptions(forbidDartCollections: false),
    );
    final strict = Store<_Selection>(initialState: _Selection(list));
    addTearDown(store.teardown);
    addTearDown(strict.teardown);
    var builds = 0;
    await tester.pumpWidget(_view(store, (_) => builds++));
    store.dispatchSync(UpdateStateAction<_Selection>(_Selection(list)));
    await tester.pump();
    await tester.pump();
    expect(builds, 1);
    store.dispatchSync(UpdateStateAction<_Selection>(const _Selection([1])));
    await tester.pump();
    await tester.pump();
    expect(builds, 2);
    expect(
      () => MockBuildContext(strict).getSelect<_Selection, Object?>((s) => s.value),
      throwsA(isA<StoreException>()),
    );
  });

  Bdd(BddFeature('Immediate selector results'))
      .scenario('Collections inside records and objects are outside the restriction')
      .given('a record, a state object, and an IList containing ordinary lists')
      .when('the selector returns these outer values')
      .then('they are accepted without recursively inspecting their contents')
      .run((_) {
        for (final value in <Object>[
          ([1], 2),
          const _Selection([1]),
          [
            [1],
          ].lock,
        ]) {
          final store = Store<_Selection>(initialState: _Selection(value));
          addTearDown(store.teardown);
          expect(
            MockBuildContext(store).getSelect<_Selection, Object?>((s) => s.value),
            same(value),
          );
        }
      });

  testWidgets('Custom immutable Iterable'
      ': '
      'A custom iterable can define equality without being enumerated'
      '\nGiven '
      'an immutable Iterable whose iterator throws if inspected'
      '\nWhen '
      'equal and different instances are selected after store updates'
      '\nThen '
      'the selector uses equality and never reads the iterator', (tester) async {
    // Distinct instances must exercise equality, not const canonicalization.
    // ignore: prefer_const_constructors
    final store = Store<_Selection>(initialState: _Selection(_ImmutableRange(1)));
    addTearDown(store.teardown);
    var builds = 0;
    await tester.pumpWidget(_view(store, (_) => builds++));
    // ignore: prefer_const_constructors
    store.dispatchSync(UpdateStateAction<_Selection>(_Selection(_ImmutableRange(1))));
    await tester.pump();
    await tester.pump();
    expect(builds, 1);
    store.dispatchSync(
      UpdateStateAction<_Selection>(const _Selection(_ImmutableRange(2))),
    );
    await tester.pump();
    await tester.pump();
    expect(builds, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Lazy iterable rebuild behavior'
      ': '
      'Lazy results rebuild on notifications, not on every display frame'
      '\nGiven '
      'one lazy selector and one selector converting the same values to IList'
      '\nWhen '
      '120 idle frames pass and then three store updates occur'
      '\nThen '
      'idle frames rebuild neither widget and updates rebuild only the lazy selector', (
    tester,
  ) async {
    final store = Store<int>(initialState: 0);
    addTearDown(store.teardown);
    var lazy = 0;
    var locked = 0;
    await tester.pumpWidget(
      StoreProvider<int>(
        store: store,
        child: Column(
          children: [
            Builder(
              builder: (context) {
                // Deliberately demonstrate the case rejected by the selector lint.
                context.getSelect<int, Iterable<int>>(
                  // ignore: async_redux_lints/select_collection_literal
                  (s) => [1, 2].where((x) => x > 0),
                );
                lazy++;
                return const SizedBox();
              },
            ),
            Builder(
              builder: (context) {
                context.getSelect<int, IList<int>>(
                  (s) => [1, 2].where((x) => x > 0).toIList(),
                );
                locked++;
                return const SizedBox();
              },
            ),
          ],
        ),
      ),
    );
    for (var frame = 0; frame < 120; frame++) {
      await tester.pump(const Duration(microseconds: 8333));
    }
    expect([lazy, locked], [1, 1]);
    for (var update = 1; update <= 3; update++) {
      store.dispatchSync(UpdateStateAction<int>(update));
      await tester.pump();
      await tester.pump();
    }
    expect([lazy, locked], [4, 1]);
  });

  Bdd(BddFeature('Evt replaces event wrappers'))
      .scenario('Consume payloads directly and transform them in application code')
      .given('two typed events with the same payload')
      .when('their payloads are consumed and transformed without MappedEvent')
      .then('each event fires once, and consumed events compare as spent')
      .run((_) {
        final first = Evt<String>('hello');
        final second = Evt<String>('hello');
        expect(first, isNot(second));
        expect(first.consume()?.toUpperCase(), 'HELLO');
        expect(first.consume(), isNull);
        expect(second.consume(), 'hello');
        expect(first, second);
        expect(first, Evt<String>.spent());
      });

  Bdd(BddFeature('Evt replaces event wrappers'))
      .scenario(
        'Spent, value-less and null-valued events have explicit consumption semantics',
      )
      .given('spent events and fresh events with no payload')
      .when('each event is consumed twice')
      .then(
        'untyped events yield true then false; typed events become spent after one read',
      )
      .run((_) {
        final plain = Evt();
        final boolean = Evt<bool>();
        final nullable = Evt<String>();
        expect([plain.consume(), plain.consume()], [true, false]);
        expect([boolean.consume(), boolean.consume()], [true, null]);
        expect(nullable.consume(), isNull);
        expect(nullable.isSpent, isTrue);
        expect(Evt<String>.spent().consume(), isNull);
        expect(Evt.spent().consume(), isFalse);
      });

  Bdd(BddFeature('Evt replaces event wrappers'))
      .scenario('consumeFrom gives explicit priority without EventMultiple')
      .given('two fresh events and one spent event')
      .when('the caller repeatedly consumes from the first two')
      .then(
        'the first payload wins, the second remains available, then both are exhausted',
      )
      .run((_) {
        final first = Evt<int>(1);
        final second = Evt<int>(2);
        expect(Evt.consumeFrom(first, second), 1);
        expect(second.isNotSpent, isTrue);
        expect(Evt.consumeFrom(first, second), 2);
        expect(Evt.consumeFrom(first, second), isNull);
        expect(Evt.consumeFrom(Evt<int>.spent(), Evt<int>(3)), 3);
      });

  testWidgets('Evt widget consumption'
      ': '
      'Equal payloads can fire again but unrelated state does not replay an event'
      '\nGiven '
      'a widget observing an initially spent event'
      '\nWhen '
      'two distinct events with the same payload are dispatched '
      'around an unrelated update'
      '\nThen '
      'the widget consumes the payload exactly twice', (tester) async {
    final spent = Evt<String>.spent();
    final store = Store<_EventState>(initialState: _EventState(spent, 0));
    addTearDown(store.teardown);
    final seen = <String>[];
    await tester.pumpWidget(
      StoreProvider<_EventState>(
        store: store,
        child: Builder(
          builder: (context) {
            final value = context.getEvent<_EventState, String>((s) => s.evt);
            if (value != null) seen.add(value);
            return const SizedBox();
          },
        ),
      ),
    );
    final first = Evt<String>('go');
    store.dispatchSync(UpdateStateAction<_EventState>(_EventState(first, 1)));
    await tester.pump();
    await tester.pump();
    expect(seen, ['go']);
    store.dispatchSync(UpdateStateAction<_EventState>(_EventState(first, 2)));
    await tester.pump();
    await tester.pump();
    expect(seen, ['go']);
    final repeated = _EventState(Evt<String>('go'), 3);
    store.dispatchSync(UpdateStateAction<_EventState>(repeated));
    await tester.pump();
    await tester.pump();
    expect(seen, ['go', 'go']);
  });
}

class _Selection {
  const _Selection(this.value);
  final Object? value;
}

class _EventState {
  _EventState(this.evt, this.counter);
  final Evt<String> evt;
  final int counter;
}

Widget _view(Store<_Selection> store, void Function(Object?) onBuild) =>
    StoreProvider<_Selection>(
      store: store,
      child: Builder(
        builder: (context) {
          onBuild(context.getSelect<_Selection, Object?>((s) => s.value));
          return const SizedBox();
        },
      ),
    );

class _ImmutableRange extends Iterable<int> {
  const _ImmutableRange(this.end);
  final int end;
  @override
  Iterator<int> get iterator => throw StateError('Do not inspect contents');
  @override
  bool operator ==(Object other) => other is _ImmutableRange && end == other.end;
  @override
  int get hashCode => end.hashCode;
}
