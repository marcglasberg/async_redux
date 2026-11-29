import 'package:async_redux/async_redux.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final dartCollections = <String, Object>{
    'List': [1, 2],
    'Set': {1, 2},
    'Map': {1: 2},
    'const List': const [1, 2],
    'unmodifiable List': List<int>.unmodifiable([1, 2]),
    'unmodifiable Set': Set<int>.unmodifiable({1, 2}),
    'unmodifiable Map': Map<int, int>.unmodifiable({1: 2}),
    'empty List': <int>[],
  };

  for (final entry in dartCollections.entries) {
    final replacement = entry.value is Map
        ? 'IMap'
        : entry.value is Set
        ? 'ISet'
        : 'IList';

    test('MockBuildContext rejects ${entry.key} with migration advice', () {
      final store = Store<_State>(initialState: _State(entry.value));
      addTearDown(store.teardown);
      final context = MockBuildContext(store);
      expect(
        () => context.getSelect<_State, Object?>((st) => st.value),
        throwsA(_collectionError(replacement)),
      );
    });

    test('Opt-out accepts ${entry.key} without inspecting it', () {
      final store = Store<_State>(
        initialState: _State(entry.value),
        options: StoreOptions(forbidDartCollections: false),
      );
      addTearDown(store.teardown);
      final context = MockBuildContext(store);
      expect(context.getSelect<_State, Object?>((st) => st.value), same(entry.value));
    });
  }

  test('Only the direct result is checked', () {
    final values = <Object?>[
      null,
      [1, 2].where((item) => item > 0),
      _UninspectedIterable(),
      1,
      'name',
      ([1, 2], 3),
      _State([1, 2]),
      IList([
        [1, 2],
      ]),
      ISet([1, 2]),
      IMap({1: 2}),
      IMapOfSets({
        1: [2],
      }),
    ];
    for (final value in values) {
      final store = Store<_State>(initialState: _State(value));
      addTearDown(store.teardown);
      final context = MockBuildContext(store);
      expect(context.getSelect<_State, Object?>((st) => st.value), same(value));
    }
  });

  test('Collection restrictions belong to each store', () {
    final state = _State([1]);
    final restricted = Store<_State>(initialState: state);
    final unrestricted = Store<_State>(
      initialState: state,
      options: StoreOptions(forbidDartCollections: false),
    );
    addTearDown(restricted.teardown);
    addTearDown(unrestricted.teardown);
    expect(
      MockBuildContext(unrestricted).getSelect<_State, Object?>((st) => st.value),
      same(state.value),
    );
    expect(
      () => MockBuildContext(restricted).getSelect<_State, Object?>((st) => st.value),
      throwsA(_collectionError('IList')),
    );
  });

  testWidgets('A Dart collection fails during the first build', (tester) async {
    final store = Store<_State>(initialState: _State([1]));
    addTearDown(store.teardown);
    await tester.pumpWidget(_selectorWidget(store));
    expect(tester.takeException(), _collectionError('IList'));
  });

  testWidgets('A later Dart collection fails during dependency evaluation', (
    tester,
  ) async {
    final store = Store<_State>(initialState: _State(IList([1])));
    addTearDown(store.teardown);
    await tester.pumpWidget(_selectorWidget(store));
    expect(tester.takeException(), isNull);
    store.dispatchSync(_SetValue([2]));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), _collectionError('IList'));
  });

  testWidgets('Opt-out retains Dart collection identity equality', (tester) async {
    final first = [1, 2];
    final store = Store<_State>(
      initialState: _State(first),
      options: StoreOptions(forbidDartCollections: false),
    );
    addTearDown(store.teardown);
    var builds = 0;
    await tester.pumpWidget(_selectorWidget(store, onBuild: () => builds++));
    store.dispatchSync(_SetValue(first));
    await tester.pump();
    await tester.pump();
    expect(builds, 1);
    store.dispatchSync(_SetValue([1, 2]));
    await tester.pump();
    await tester.pump();
    expect(builds, 2);
  });

  testWidgets('Custom immutable Iterable uses its own equality without iteration', (
    tester,
  ) async {
    final store = Store<_State>(initialState: _State(_ValueIterable(1)));
    addTearDown(store.teardown);
    var builds = 0;
    await tester.pumpWidget(_selectorWidget(store, onBuild: () => builds++));
    store.dispatchSync(_SetValue(_ValueIterable(1)));
    await tester.pump();
    await tester.pump();
    expect(builds, 1);
    store.dispatchSync(_SetValue(_ValueIterable(2)));
    await tester.pump();
    await tester.pump();
    expect(builds, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Fresh lazy results rebuild on store notifications, not idle frames', (
    tester,
  ) async {
    final store = Store<int>(initialState: 0);
    addTearDown(store.teardown);
    var lazyBuilds = 0;
    var immutableBuilds = 0;
    await tester.pumpWidget(StoreProvider<int>(
      store: store,
      child: Column(children: [
        Builder(builder: (context) {
          // Deliberately demonstrate the rejected selector's rebuild behavior.
          // ignore: async_redux_lints/select_collection_literal
          context.getSelect<int, Iterable<int>>((st) => [1, 2].where((n) => n > 0));
          lazyBuilds++;
          return const SizedBox();
        }),
        Builder(builder: (context) {
          context.getSelect<int, IList<int>>(
            (st) => [1, 2].where((n) => n > 0).toIList(),
          );
          immutableBuilds++;
          return const SizedBox();
        }),
      ]),
    ));
    for (var frame = 0; frame < 120; frame++) {
      await tester.pump(const Duration(microseconds: 8333));
    }
    expect(lazyBuilds, 1);
    expect(immutableBuilds, 1);
    for (var update = 1; update <= 3; update++) {
      store.dispatchSync(UpdateStateAction<int>(update));
      await tester.pump();
      await tester.pump();
      expect(lazyBuilds, update + 1);
      expect(immutableBuilds, 1);
    }
    for (var frame = 0; frame < 120; frame++) {
      await tester.pump(const Duration(microseconds: 8333));
    }
    expect(lazyBuilds, 4);
    expect(immutableBuilds, 1);
  });

  testWidgets('Records with nested Dart lists use their own equality', (tester) async {
    final items = [1, 2];
    final store = Store<_State>(initialState: _State((items, 1)));
    addTearDown(store.teardown);
    var builds = 0;
    await tester.pumpWidget(_selectorWidget(store, onBuild: () => builds++));
    store.dispatchSync(_SetValue((items, 1)));
    await tester.pump();
    await tester.pump();
    expect(builds, 1);
    store.dispatchSync(_SetValue(([1, 2], 1)));
    await tester.pump();
    await tester.pump();
    expect(builds, 2);
    expect(tester.takeException(), isNull);
  });
}

Matcher _collectionError(String replacement) => isA<StoreException>()
    .having((e) => e.toString(), 'replacement', contains(replacement))
    .having((e) => e.toString(), 'package', contains('fast_immutable_collections'))
    .having(
      (e) => e.toString(),
      'opt-out',
      contains('StoreOptions(forbidDartCollections: false)'),
    );

Widget _selectorWidget(Store<_State> store, {VoidCallback? onBuild}) =>
    StoreProvider<_State>(
      store: store,
      child: Builder(
        builder: (context) {
          context.getSelect<_State, Object?>((st) => st.value);
          onBuild?.call();
          return const SizedBox();
        },
      ),
    );

class _State {
  _State(this.value);
  final Object? value;
}

class _SetValue extends ReduxAction<_State> {
  _SetValue(this.value);
  final Object? value;
  @override
  _State reduce() => _State(value);
}

class _UninspectedIterable extends Iterable<int> {
  @override
  Iterator<int> get iterator => throw StateError('Must not inspect the iterable');
}

class _ValueIterable extends _UninspectedIterable {
  _ValueIterable(this.value);
  final int value;

  @override
  bool operator ==(Object other) => other is _ValueIterable && other.value == value;

  @override
  int get hashCode => value.hashCode;
}
