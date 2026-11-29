import 'package:async_redux/async_redux.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _CollectionFactory = Object Function(List<int> items, bool isDeepEquals);

final _factories = <String, _CollectionFactory>{
  'IList': (items, deep) => IList.withConfig(items, ConfigList(isDeepEquals: deep)),
  'ISet': (items, deep) => ISet.withConfig(items, ConfigSet(isDeepEquals: deep)),
  'IMap': (items, deep) => IMap.withConfig({
    for (final item in items) item: item * 10,
  }, ConfigMap(isDeepEquals: deep)),
  'IMapOfSets': (items, deep) => IMapOfSets.withConfig({
    for (final item in items) item: [item * 10],
  }, ConfigMapOfSets(isDeepEquals: deep)),
};

void main() {
  for (final entry in _factories.entries) {
    final create = entry.value;

    testWidgets('${entry.key}: default honors item equality', (tester) async {
      final first = create([1, 2], true);
      await _expectBuilds(
        tester,
        values: [
          first,
          first,
          create([1, 2], true),
          create([1, 3], true),
        ],
        builds: [1, 1, 1, 2],
      );
    });

    testWidgets('${entry.key}: default honors identity equality', (tester) async {
      final first = create([1, 2], false);
      await _expectBuilds(
        tester,
        values: [
          first,
          first,
          create([1, 2], false),
          create([1, 3], false),
        ],
        builds: [1, 1, 2, 3],
      );
    });

    testWidgets('${entry.key}: default honors configuration differences', (tester) async {
      await _expectBuilds(
        tester,
        values: [
          create([1, 2], true),
          create([1, 2], false),
        ],
        builds: [1, 2],
      );
    });

    testWidgets('${entry.key}: insertion order uses own equality', (tester) async {
      await _expectBuilds(
        tester,
        values: [create([1, 2], true), create([2, 1], true)],
        builds: [1, entry.key == 'IList' ? 2 : 1],
      );
    });
  }
}

Future<void> _expectBuilds(
  WidgetTester tester, {
  required List<Object?> values,
  required List<int> builds,
}) async {
  final store = Store<_State>(
    initialState: _State(values.first),
  );
  addTearDown(store.teardown);
  var buildCount = 0;
  Object? rendered;
  await tester.pumpWidget(
    StoreProvider<_State>(
      store: store,
      child: Builder(
        builder: (context) {
          rendered = context.getSelect<_State, Object?>((state) => state.value);
          buildCount++;
          return const SizedBox();
        },
      ),
    ),
  );
  expect(buildCount, builds.first);
  for (var i = 1; i < values.length; i++) {
    store.dispatchSync(_SetValue(values[i]));
    await tester.pump();
    await tester.pump();
    expect(buildCount, builds[i], reason: 'State update $i');
    if (builds[i] > builds[i - 1]) expect(rendered, same(values[i]));
  }
}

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
