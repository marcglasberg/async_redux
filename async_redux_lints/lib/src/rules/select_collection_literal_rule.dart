import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/error/error.dart';

import '../widget_types.dart';

/// Reports Dart collections and provably fresh SDK lazy selector results.
/// Unknown receivers may dispatch to custom overrides, so their lazy-looking
/// methods are deliberately not reported.
class SelectCollectionLiteralRule extends AnalysisRule {
  static const LintCode code = LintCode(
    'select_collection_literal',
    'This selector returns a Dart {0}. Use {1} from fast_immutable_collections.',
    correctionMessage:
        'Return a FIC collection or a record. To allow List/Set/Map, set '
        'StoreOptions(forbidDartCollections: false) and disable this rule separately.',
    severity: DiagnosticSeverity.ERROR,
  );

  SelectCollectionLiteralRule()
    : super(
        name: 'select_collection_literal',
        description:
            'Use FIC collections instead of Dart collections as selector results.',
      );

  @override
  LintCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(RuleVisitorRegistry registry, RuleContext context) {
    registry.addMethodInvocation(this, _Visitor(this));
  }
}

class _Visitor extends SimpleAstVisitor<void> {
  final AnalysisRule rule;

  _Visitor(this.rule);

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (stateAccessOfNode(node) != StateAccess.select) return;
    var selector =
        node.argumentList.arguments.firstOrNull?.argumentExpression.unParenthesized;
    if (selector == null) return;
    if (selector is! FunctionExpression) {
      final type = selector.staticType;
      if (type is FunctionType) _report(selector, type.returnType);
      return;
    }
    var body = selector.body;
    if (body is ExpressionFunctionBody) {
      _check(body.expression);
    } else {
      body.accept(_ReturnVisitor(_check));
    }
  }

  void _check(Expression? expression) {
    expression = expression?.unParenthesized;
    if (expression is ConditionalExpression) {
      _check(expression.thenExpression);
      _check(expression.elseExpression);
    } else if (expression is SwitchExpression) {
      for (var arm in expression.cases) {
        _check(arm.expression);
      }
    } else if (expression is AsExpression) {
      if (_dartCollection(expression.staticType) != null) {
        _report(expression, expression.staticType);
      } else {
        _check(expression.expression);
      }
    } else if (expression is BinaryExpression && expression.operator.lexeme == '??') {
      _check(expression.leftOperand);
      _check(expression.rightOperand);
    } else if (expression != null) {
      _report(expression, expression.staticType);
    }
  }

  void _report(Expression expression, DartType? type) {
    final collection =
        _dartCollection(type) ??
        (_isFreshSdkLazyIterable(expression) ? ('lazy Iterable', 'IList') : null);
    if (collection != null) {
      rule.reportAtNode(expression, arguments: [collection.$1, collection.$2]);
    }
  }

  /// Only SDK methods on a known receiver qualify. The resolved method alone
  /// is insufficient: an Iterable-typed parameter may hold a custom override.
  bool _isFreshSdkLazyIterable(Expression expression) {
    expression = expression.unParenthesized;
    if (expression is InstanceCreationExpression) {
      final constructor = expression.constructorName.element;
      if (constructor?.library.uri.toString() != 'dart:core' ||
          constructor?.enclosingElement.name != 'Iterable') {
        return false;
      }
      if (constructor?.name == 'withIterator') return true;
      if (constructor?.name == 'generate') {
        // Zero/unknown counts can take the SDK's empty-iterable shortcut.
        final count = expression.argumentList.arguments.firstOrNull;
        return count is IntegerLiteral && (count.value ?? 0) > 0;
      }
      return false;
    }
    if (expression is! MethodInvocation ||
        !const {
          'where',
          'whereType',
          'map',
          'expand',
        }.contains(expression.methodName.name)) {
      return false;
    }
    final method = expression.methodName.element?.baseElement;
    final library = method?.library?.uri.toString();
    if (library != 'dart:core' && library != 'dart:collection') return false;
    if (expression.staticType?.isDartCoreIterable != true) return false;
    final receiver = expression.realTarget?.unParenthesized;
    final declaringType = method?.enclosingElement;
    return receiver != null &&
        declaringType is InterfaceElement &&
        _hasKnownImplementation(receiver, declaringType);
  }

  bool _hasKnownImplementation(Expression receiver, InterfaceElement declaringType) {
    if (receiver is ListLiteral || (receiver is SetOrMapLiteral && receiver.isSet)) {
      return true;
    }
    if (_isFreshSdkLazyIterable(receiver)) return true;
    if (receiver is! InstanceCreationExpression) return false;
    final constructor = receiver.constructorName.element;
    if (constructor == null) return false;

    // A generative constructor creates exactly this class. Custom factories may
    // return a subtype with an override, even if its declared type looks safe.
    if (!constructor.isFactory) {
      return _inheritsImplementation(constructor.enclosingElement, declaringType, {});
    }
    if (constructor.library.uri.toString() != 'dart:core') return false;
    return switch (constructor.enclosingElement.name) {
      'List' => const {
        'empty',
        'filled',
        'generate',
        'of',
        'from',
        'unmodifiable',
      }.contains(constructor.name),
      'Set' => const {
        'new',
        'from',
        'of',
        'identity',
        'unmodifiable',
      }.contains(constructor.name),
      _ => false,
    };
  }

  /// `implements Iterable` does not inherit its method bodies. In particular,
  /// noSuchMethod may handle these calls even though they resolve to Iterable.
  bool _inheritsImplementation(
    InterfaceElement element,
    InterfaceElement declaringType,
    Set<InterfaceElement> visited,
  ) {
    if (element == declaringType) return true;
    if (!visited.add(element)) return false;
    return [
      if (element.supertype case final supertype?) supertype,
      ...element.mixins,
    ].any((type) => _inheritsImplementation(type.element, declaringType, visited));
  }

  (String, String)? _dartCollection(DartType? type) {
    if (type is TypeParameterType) return _dartCollection(type.bound);
    if (type is! InterfaceType) return null;
    final types = [type, ...type.allSupertypes];
    if (types.any((t) => t.isDartCoreList)) return ('List', 'IList');
    if (types.any((t) => t.isDartCoreSet)) return ('Set', 'ISet');
    if (types.any((t) => t.isDartCoreMap)) return ('Map', 'IMap');
    return null;
  }
}

/// Only visit returns belonging to the selector, not to nested functions.
class _ReturnVisitor extends RecursiveAstVisitor<void> {
  final void Function(Expression?) onReturn;

  _ReturnVisitor(this.onReturn);

  @override
  void visitFunctionExpression(FunctionExpression node) {}

  @override
  void visitReturnStatement(ReturnStatement node) => onReturn(node.expression);
}
