import 'package:async_redux_lints/src/rules/select_collection_literal_rule.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';
import 'package:analyzer/error/error.dart';
import 'package:test/test.dart';

import 'widget_rule_test_base.dart';

void main() {
  defineReflectiveSuite(() {
    defineReflectiveTests(SelectCollectionLiteralTest);
  });
}

@reflectiveTest
class SelectCollectionLiteralTest extends AsyncReduxWidgetRuleTest {
  @override
  void setUp() {
    rule = SelectCollectionLiteralRule();
    newPackage('fast_immutable_collections').addFile(
      'lib/fast_immutable_collections.dart',
      r'''abstract class ImmutableCollection {}
class IList<T> extends Iterable<T> implements ImmutableCollection {
  @override
  Iterator<T> get iterator => throw 0;
}
class ISet<T> extends Iterable<T> implements ImmutableCollection {
  @override
  Iterator<T> get iterator => throw 0;
}
class IMap<K, V> implements ImmutableCollection {}
extension LockList<T> on List<T> { IList<T> get lock => IList<T>(); }
extension LockSet<T> on Set<T> { ISet<T> get lock => ISet<T>(); }
extension LockMap<K, V> on Map<K, V> { IMap<K, V> get lock => IMap<K, V>(); }
extension ToIList<T> on Iterable<T> { IList<T> toIList() => IList<T>(); }
''',
    );
    super.setUp();
    // The mock SDK omits these constructors. Add their public signatures only
    // to this test's in-memory SDK, before creating the analysis context.
    final core = getFile('$dartSdkPath/lib/core/core.dart');
    final source = core.readAsStringSync();
    final declaration = RegExp(r'class Iterable<E>[^\{]*\{').firstMatch(source)!;
    newFile(
      core.path,
      source.replaceFirst(declaration.group(0)!, '''
${declaration.group(0)}
  factory Iterable.generate(int count, [E Function(int)? generator]) => throw 0;
  factory Iterable.withIterator(Iterator<E> Function() iteratorFactory) => throw 0;
'''),
    );
  }

  Future<void> _error(
    String selector,
    String literal, {
    bool getSelect = false,
    int occurrence = 1,
  }) async {
    var method = getSelect ? 'getSelect<AppState, Object>' : 'select';
    var code =
        '''$widgetHeader
void f(BuildContext context) {
  context.$method($selector);
}
''';
    await assertDiagnostics(code, [lintAt(code, literal, occurrence: occurrence)]);
  }

  Future<void> _ok(String selector) async {
    await assertNoDiagnostics('''$widgetHeader
void f(BuildContext context) {
  context.select($selector);
}
''');
  }

  Future<void> test_list() =>
      _error('(st) => [st.name, st.counter]', '[st.name, st.counter]');

  Future<void> test_set() =>
      _error('(st) => {st.name, st.counter}', '{st.name, st.counter}');

  Future<void> test_map() => _error("(st) => {'name': st.name}", "{'name': st.name}");

  Future<void> test_emptyTypedList() => _error('(st) => <int>[]', '<int>[]');

  Future<void> test_emptyMap() => _error('(st) => {}', '{}');

  Future<void> test_getSelect() =>
      _error('(st) => [st.counter]', '[st.counter]', getSelect: true);

  Future<void> test_blockBody() =>
      _error('(st) { return [st.counter]; }', '[st.counter]');

  Future<void> test_parenthesized() => _error('(st) => (([st.counter]))', '[st.counter]');

  Future<void> test_conditional() =>
      _error('(st) => st.counter > 0 ? [st.name] : st.name', '[st.name]');

  Future<void> test_switch() =>
      _error('(st) => switch (st.counter) { 0 => [st.name], _ => st.name }', '[st.name]');

  Future<void> test_cast() => _error('(st) => [st.counter] as Object', '[st.counter]');

  Future<void> test_nullableFallback() =>
      _error('(st) => st.maybeUser?.name ?? [st.counter]', '[st.counter]');

  Future<void> test_spread() => _error('(st) => [...[st.counter]]', '[...[st.counter]]');

  Future<void> test_record() => _ok('(st) => (st.name, st.counter)');

  Future<void> test_constList() => _error('(st) => const [1, 2]', 'const [1, 2]');

  Future<void> test_constSet() => _error('(st) => const {1, 2}', 'const {1, 2}');

  Future<void> test_constMap() => _error("(st) => const {'a': 1}", "const {'a': 1}");

  Future<void> test_existingValue() => _ok('(st) => st.user');

  Future<void> test_literalUsedInComputation() => _ok('(st) => [st.name].length');

  Future<void> test_nestedCallbackReturn() => _ok('''(st) {
    Object helper() => [st.counter];
    helper();
    return st.name;
  }''');

  void test_errorSeverity() {
    expect(SelectCollectionLiteralRule.code.severity, DiagnosticSeverity.ERROR);
  }

  Future<void> test_toList() =>
      _error('(st) => [st.counter].toList()', '[st.counter].toList()');

  Future<void> test_toSet() =>
      _error('(st) => [st.counter].toSet()', '[st.counter].toSet()');

  Future<void> test_lazyIterable() => _error(
    '(st) => [st.counter].where((n) => n > 0)',
    '[st.counter].where((n) => n > 0)',
  );

  Future<void> test_lazyWhereType() =>
      _error('(st) => [st.counter].whereType<int>()', '[st.counter].whereType<int>()');

  Future<void> test_lazyMap() =>
      _error('(st) => [st.counter].map((n) => n + 1)', '[st.counter].map((n) => n + 1)');

  Future<void> test_lazyExpand() => _error(
    '(st) => [st.counter].expand((n) => [n])',
    '[st.counter].expand((n) => [n])',
  );

  Future<void> test_lazySet() =>
      _error('(st) => {st.counter}.map((n) => n + 1)', '{st.counter}.map((n) => n + 1)');

  Future<void> test_lazySdkListFactory() => _error(
    '(st) => List<int>.of([st.counter]).where((n) => n > 0)',
    'List<int>.of([st.counter]).where((n) => n > 0)',
  );

  Future<void> test_lazySdkSetFactory() =>
      _error('(st) => Set<int>().where((n) => n > 0)', 'Set<int>().where((n) => n > 0)');

  Future<void> test_lazyChain() => _error(
    '(st) => [st.counter].where((n) => n > 0).map((n) => n + 1)',
    '[st.counter].where((n) => n > 0).map((n) => n + 1)',
  );

  Future<void> test_lazyGenerate() =>
      _error('(st) => Iterable.generate(2, (n) => n)', 'Iterable.generate(2, (n) => n)');

  Future<void> test_lazyWithIterator() => _error(
    '(st) => Iterable.withIterator(() => [st.counter].iterator)',
    'Iterable.withIterator(() => [st.counter].iterator)',
  );

  Future<void> test_lazyGenerateUnknownCount() =>
      _ok('(st) => Iterable.generate(st.counter, (n) => n)');

  Future<void> test_emptyIterable() => _ok('(st) => const Iterable<int>.empty()');

  Future<void> test_zeroGenerate() => _ok('(st) => Iterable.generate(0, (n) => n)');

  Future<void> test_lazyUsedInComputation() =>
      _ok('(st) => [st.counter].where((n) => n > 0).length');

  Future<void> test_lazyNestedInRecord() =>
      _ok('(st) => ([st.counter].where((n) => n > 0), st.name)');

  Future<void> test_lazyConditional() => _error(
    '(st) => st.counter > 0 ? [st.counter].where((n) => n > 0) : st.name',
    '[st.counter].where((n) => n > 0)',
  );

  Future<void> test_lazyBlockReturn() => _error(
    '(st) { return [st.counter].where((n) => n > 0); }',
    '[st.counter].where((n) => n > 0)',
  );

  Future<void> test_unknownReceiversAndStoredResults() async {
    await assertNoDiagnostics('''$widgetHeader
void f(BuildContext context, Iterable<int> items, List<int> list, Set<int> set) {
  context.select((st) => items.where((n) => n > 0));
  context.select((st) => list.where((n) => n > 0));
  context.select((st) => set.map((n) => n + 1));
  context.select((st) => items.whereType<int>());
  context.select((st) => items.expand((n) => [n]));
  final stored = [1, 2].where((n) => n > 0);
  context.select((st) => stored);
}
''');
  }

  Future<void> test_customOverrideAndErasedReceiver() async {
    await assertNoDiagnostics('''$widgetHeader
class Frozen extends Iterable<int> {
  @override
  Frozen where(bool Function(int) test) => this;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
class BroadFrozen extends Iterable<int> {
  @override
  Iterable<int> where(bool Function(int) test) => this;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
void f(BuildContext context, Iterable<int> erased, Frozen frozen) {
  context.select((st) => frozen.where((n) => n > 0));
  context.select((st) => Frozen().where((n) => n > 0));
  context.select((st) => BroadFrozen().where((n) => n > 0));
  context.select((st) => erased.where((n) => n > 0));
  context.select((st) => (Frozen() as Iterable<int>).where((n) => n > 0));
}
''');
  }

  Future<void> test_customFactoryMayReturnOverride() async {
    await assertNoDiagnostics('''$widgetHeader
class Base extends Iterable<int> {
  factory Base() => Frozen();
  Base.generative();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
class Frozen extends Base {
  Frozen() : super.generative();
  @override
  Iterable<int> where(bool Function(int) test) => this;
}
void f(BuildContext context) {
  context.select((st) => Base().where((n) => n > 0));
}
''');
  }

  Future<void> test_implementsIterableUsesNoSuchMethod() async {
    await assertNoDiagnostics('''$widgetHeader
class OwnIterable implements Iterable<int> {
  @override
  dynamic noSuchMethod(Invocation invocation) => this;
}
void f(BuildContext context) {
  context.select((st) => OwnIterable().where((n) => n > 0));
}
''');
  }

  Future<void> test_exactInstanceInheritsSdkMethod() async {
    var code = '''$widgetHeader
class OwnIterable extends Iterable<int> {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
void f(BuildContext context) {
  context.select((st) => OwnIterable().where((n) => n > 0));
}
''';
    await assertDiagnostics(code, [lintAt(code, 'OwnIterable().where((n) => n > 0)')]);
  }

  Future<void> test_constructor() =>
      _error('(st) => List<int>.empty()', 'List<int>.empty()');

  Future<void> test_localVariable() => _error(
    '(st) { final items = [st.counter]; return (items); }',
    'items',
    occurrence: 2,
  );

  Future<void> test_recordWithList() => _ok('(st) => ([st.name], st.counter)');

  Future<void> test_fieldAndTearOff() async {
    var code = '''$widgetHeader
class Collections {
  final List<int> list = [];
  final Set<int> set = {};
  final Map<int, int> map = {};
  final Iterable<int> iterable = [];
}
final values = Collections();
List<int> selectList(AppState st) => values.list;
void f(BuildContext context) {
  context.select((st) => values.list);
  context.select((st) => values.set);
  context.select((st) => values.map);
  context.select((st) => values.iterable);
  context.select(selectList);
}
''';
    await assertDiagnostics(code, [
      lintAt(code, 'values.list', occurrence: 2),
      lintAt(code, 'values.set'),
      lintAt(code, 'values.map'),
      lintAt(code, 'selectList', occurrence: 2),
    ]);
  }

  Future<void> test_ficConversionsAndReferences() async {
    await assertNoDiagnostics('''import
  'package:fast_immutable_collections/fast_immutable_collections.dart';
$widgetHeader
IList<int> selectList(AppState st) => [st.counter].lock;
void f(BuildContext context) {
  context.select((st) => [st.counter, st.counter + 1].lock);
  context.select((st) => {st.counter}.lock);
  context.select((st) => {st.counter: st.counter}.lock);
  context.select((st) => [st.counter].where((n) => n > 0).toIList());
  context.select(selectList);
}
''');
  }

  Future<void> test_castToList() async {
    var code = '''$widgetHeader
void f(BuildContext context, dynamic value) {
  context.select((st) => value as List<int>);
}
''';
    await assertDiagnostics(code, [lintAt(code, 'value as List<int>')]);
  }

  Future<void> test_listSubtype() async {
    var code = '''$widgetHeader
abstract class CustomList implements List<int> {}
void f(BuildContext context, CustomList value) {
  context.select((st) => value);
}
''';
    await assertDiagnostics(code, [lintAt(code, 'value);', length: 5)]);
  }

  Future<void> test_nullableAndSubtype() async {
    var code = '''$widgetHeader
abstract class CustomIterable extends Iterable<int> {
  @override
  Iterator<int> get iterator => throw 0;
}
void f(BuildContext context, List<int>? items, CustomIterable custom) {
  context.select((st) => items);
  context.select((st) => custom);
}
''';
    await assertDiagnostics(code, [lintAt(code, 'items);', length: 5)]);
  }

  Future<void> test_unrelatedSelect() async {
    await assertNoDiagnostics('''$widgetHeader
class Other {
  Object select(Object Function(AppState) selector) => selector(AppState());
}
void f(Other other) {
  other.select((st) => [st.name, st.counter]);
}
''');
  }
}
