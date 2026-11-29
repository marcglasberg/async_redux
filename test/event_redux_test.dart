import 'package:async_redux/async_redux.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Boolean event equals.', () {
    // Spent events are always equal.
    expect(Evt.spent(), Evt.spent());
    expect(Evt.spent(), Evt.spent());

    // Not-spent events are always different.
    expect(Evt(), isNot(Evt()));

    // An event not-spent is always different from a spent event.
    expect(Evt.spent(), isNot(Evt()));
  });

  test('String event equals.', () {
    // Spent events are always equal.
    expect(Evt<String>.spent(), Evt<String>.spent());

    // Not-spent events are always different.
    expect(Evt<String>('String'), isNot(Evt<String>('String')));

    // An event not-spent is always different from a spent event.
    expect(Evt<String>.spent(), isNot(Evt<String>()));
  });

  test('Number event equals.', () {
    // Spent events are always equal.
    expect(Evt<int>.spent(), Evt<int>.spent());

    // Not-spent events are always different.
    expect(Evt<int>(123), isNot(Evt<int>(123)));

    // An event not-spent is always different from a spent event.
    expect(Evt<int>.spent(), isNot(Evt<int>()));
  });





  test('Typedef EvtState.', () {
    expect((EvtState).toString(), 'EvtState<dynamic>');
    expect((EvtState<String>()).runtimeType.toString(), 'EvtState<String>');
  });

  test('Boolean event equals.', () {
    expect(EvtState() == EvtState(), isFalse);
    expect(EvtState<String>('abc') == EvtState<String>('abc'), isFalse);
    expect(EvtState<String>('abc') == EvtState<String>('123'), isFalse);

    expect(EvtState().hashCode == EvtState().hashCode, isFalse);
    expect(EvtState<String>('abc').hashCode == EvtState<String>('abc').hashCode, isFalse);
    expect(EvtState<String>('abc').hashCode == EvtState<String>('123').hashCode, isFalse);

    var x = EvtState();
    var y = x;
    expect(x == y, isTrue);
    expect(x.hashCode == y.hashCode, isTrue);
  });

  test('Getting the value. It is not consumed.', () {
    expect(EvtState().value, isNull);

    expect(EvtState<String>('abc').value, 'abc');
    expect(EvtState<String>('abc').value, 'abc');

    expect(EvtState<int>(123).value, 123);
    expect(EvtState<int>(123).value, 123);
  });
}
