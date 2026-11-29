import 'package:analysis_server_plugin/registry.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/error/error.dart';
import 'package:async_redux_lints/main.dart';
import 'package:async_redux_lints/src/rules/select_collection_literal_rule.dart';
import 'package:async_redux_lints/src/rules/sequential_rules.dart';
import 'package:async_redux_lints/src/rules/state_contents_rules.dart';
import 'package:test/test.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';

import 'rule_test_base.dart';
import 'widget_rule_test_base.dart';

void main() {
  test('Given default plugin registration, when enabled, '
      'then both collection rules are errors and no separate lazy rule exists', () {
    final registry = _Registry();
    AsyncReduxLintsPlugin().register(registry);
    final names = registry.defaults.map((rule) => rule.name).toList();
    expect(names.where((name) => name == 'prefer_immutable_collections'), hasLength(1));
    expect(names.where((name) => name == 'select_collection_literal'), hasLength(1));
    expect(names, isNot(contains('select_lazy_iterable')));
    expect(PreferImmutableCollectionsRule.code.severity, DiagnosticSeverity.ERROR);
    expect(SelectCollectionLiteralRule.code.severity, DiagnosticSeverity.ERROR);
  });
  defineReflectiveSuite(() {
    defineReflectiveTests(SelectorMigrationBddTest);
    defineReflectiveTests(StateCollectionsMigrationBddTest);
    defineReflectiveTests(SequentialMigrationBddTest);
  });
}

class _Registry implements PluginRegistry {
  final defaults = <AnalysisRule>[];
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #registerWarningRule) {
      defaults.add(invocation.positionalArguments.first as AnalysisRule);
    }
    return null;
  }
}

const _fic = '''
abstract class ImmutableCollection {}
class IList<T> extends Iterable<T> implements ImmutableCollection {
  @override Iterator<T> get iterator => throw 0;
}
class ISet<T> extends Iterable<T> implements ImmutableCollection {
  @override Iterator<T> get iterator => throw 0;
}
class IMap<K, V> implements ImmutableCollection {}
extension LockList<T> on List<T> { IList<T> get lock => IList<T>(); }
extension LockSet<T> on Set<T> { ISet<T> get lock => ISet<T>(); }
extension LockMap<K, V> on Map<K, V> { IMap<K, V> get lock => IMap<K, V>(); }
extension LockIterable<T> on Iterable<T> { IList<T> toIList() => IList<T>(); }
''';
const _import =
    "import 'package:fast_immutable_collections/fast_immutable_collections.dart';";

@reflectiveTest
class SelectorMigrationBddTest extends AsyncReduxWidgetRuleTest {
  @override
  void setUp() {
    rule = SelectCollectionLiteralRule();
    newPackage(
      'fast_immutable_collections',
    ).addFile('lib/fast_immutable_collections.dart', _fic);
    super.setUp();
  }

  Future<void>
  test_givenDartCollections_whenLocked_thenBothSelectorEntrypointsPass() async {
    var code = '$_import\n$widgetHeader';
    final positions = <(int, int)>[];
    var index = 0;
    for (final method in ['select', 'getSelect<AppState, Object>']) {
      for (final expression in [
        '[st.counter]',
        '{st.counter}',
        "{'n': st.counter}",
        '[st.counter].toList()',
        '[st.counter].toSet()',
      ]) {
        // Given the old selector, migrate it with lock. Only the old code errors.
        final before =
            'void before${index}(BuildContext context) { '
            'context.$method((st) => $expression); }\n';
        positions.add((code.length + before.indexOf(expression), expression.length));
        code += before;
        code +=
            'void after${index}(BuildContext context) { '
            'context.$method((st) => ($expression).lock); }\n';
        index++;
      }
    }
    await assertDiagnostics(code, [
      for (final (offset, length) in positions) lint(offset, length),
    ]);
  }

  Future<void>
  test_givenRuntimeOptOut_whenSelectingList_thenLintStillRequiresOptOut() async {
    final code = '''$widgetHeader
class StoreOptions { StoreOptions({required bool forbidDartCollections}); }
final options = StoreOptions(forbidDartCollections: false);
void before(BuildContext context, List<int> items) {
  context.select((st) => items);
}
void after(BuildContext context, List<int> items) {
  // ignore: select_collection_literal
  context.select((st) => items);
}
''';
    // Runtime permission alone does not disable the rule; explicit lint opt-out does.
    await assertDiagnostics(code, [lintAt(code, 'items);', length: 5)]);
  }

  Future<void> test_givenSdkLazyViews_whenMaterializedAsFic_thenAccepted() async {
    var code = '$_import\n$widgetHeader';
    final positions = <(int, int)>[];
    var index = 0;
    for (final expression in [
      '[st.counter].where((n) => n > 0)',
      '[st.counter].whereType<int>()',
      '[st.counter].map((n) => n + 1)',
      '[st.counter].expand((n) => [n])',
    ]) {
      final before =
          'void before${index}(BuildContext context) { '
          'context.select((st) => $expression); }\n';
      positions.add((code.length + before.indexOf(expression), expression.length));
      code += before;
      code +=
          'void after${index}(BuildContext context) { '
          'context.select((st) => $expression.toIList()); }\n';
      index++;
    }
    await assertDiagnostics(code, [
      for (final (offset, length) in positions) lint(offset, length),
    ]);
  }

  Future<void> test_givenCustomOrAmbiguousWhere_whenSelected_thenNoGuessing() async {
    // Same method name is insufficient: a custom implementation can be immutable.
    await assertNoDiagnostics('''$widgetHeader
class Frozen extends Iterable<int> {
  @override dynamic noSuchMethod(Invocation invocation) => throw 0;
  @override Iterator<int> get iterator => throw 0;
  @override Frozen where(bool Function(int) test) => this;
}
void render(BuildContext context, Iterable<int> erased, List<int> list) {
  context.select((st) => Frozen().where((n) => true));
  context.select((st) => erased.where((n) => true));
  context.select((st) => list.where((n) => true));
  context.select((st) => (Frozen() as Iterable<int>).where((n) => true));
  context.select((st) => (items: [st.counter], count: st.counter));
}
''');
  }
}

@reflectiveTest
class StateCollectionsMigrationBddTest extends AsyncReduxRuleTest {
  @override
  void setUp() {
    rule = PreferImmutableCollectionsRule();
    newPackage(
      'fast_immutable_collections',
    ).addFile('lib/fast_immutable_collections.dart', _fic);
    super.setUp();
  }

  Future<void> test_givenMutableState_whenMigrated_thenImmutableFieldsPass() async {
    final code =
        '''$_import
$header
@stateClass
class Before {
  final List<int> items;
  final Set<int> selected;
  final Map<int, int> quantities;
  Before(this.items, this.selected, this.quantities);
}
@stateClass
class After {
  final IList<int> items;
  final ISet<int> selected;
  final IMap<int, int> quantities;
  After(this.items, this.selected, this.quantities);
}
''';
    await assertDiagnostics(code, [
      lintAt(code, 'items;', length: 5, correctionContains: 'IList'),
      lintAt(code, 'selected;', length: 8, correctionContains: 'ISet'),
      lintAt(code, 'quantities;', length: 10, correctionContains: 'IMap'),
    ]);
  }
}

@reflectiveTest
class SequentialMigrationBddTest extends AsyncReduxRuleTest {
  @override
  void setUp() {
    rule = SequentialDeadlockRule();
    super.setUp();
  }

  Future<void> test_givenDefaultQueues_whenParentWaitsForChild_thenNoDeadlock() async {
    await assertNoDiagnostics(_source(''));
  }

  Future<void>
  test_givenExplicitSharedKey_whenParentWaits_thenDeadlockIsReported() async {
    final code = _source("@override Object computeSequentialKey() => 'shared';");
    await assertDiagnostics(code, [lintAt(code, 'Child()')]);
  }

  Future<void> test_givenUnknownKey_whenParentWaits_thenNoSpeculativeError() async {
    await assertNoDiagnostics(
      _source('''
  final Object key;
  Base(this.key);
  @override Object computeSequentialKey() => key;
''', constructors: true),
    );
  }

  String _source(String key, {bool constructors = false}) =>
      '''$header
abstract class Base extends ReduxAction<AppState> with Sequential {
  $key
}
class Child extends Base {
  ${constructors ? 'Child() : super(Object());' : ''}
  @override AppState? reduce() => null;
}
class Parent extends Base {
  ${constructors ? 'Parent() : super(Object());' : ''}
  @override Future<AppState?> reduce() async {
    await dispatchAndWait(Child());
    return null;
  }
}
''';
}
