import 'dart:async';

import 'package:async_redux/async_redux.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/props_probe.dart';

void main() {
  group('Add and dispose store properties', () {
    //

    // If you don't provide a predicate function, all properties which are `Timer`, `Future`, or
    // `Stream` related will be closed/cancelled/ignored as appropriate, and then removed from the
    // props. Other properties will not be removed.
    test('Predicate not provided', () async {
      final store = Store<int>(initialState: 1);

      // Future prop
      final future = Future.delayed(const Duration(seconds: 1), () => 'foo');
      PropsProbe(store).write('future', future);

      // Timer prop
      final timer = ManagedTimer(const Duration(milliseconds: 100), () => 'foo');
      PropsProbe(store).write('timer', timer);

      // Stream prop
      final sub = Stream.periodic(const Duration(milliseconds: 10), (i) => i).listen((event) {});
      PropsProbe(store).write('subscription', sub);

      // Regular prop
      PropsProbe(store).write('value', 'bar');

      expect(timer.isCancelled, isFalse);
      expect(PropsProbe(store).snapshot, hasLength(4));

      // Should dispose/cancel the `future` and `subscription` props
      // but keep the `value` prop.
      PropsProbe(store).disposeAll();

      expect(timer.isCancelled, isTrue);
      expect(PropsProbe(store).snapshot, hasLength(1));
      expect(PropsProbe(store).snapshot.containsKey('value'), isTrue);
    });

    test('Predicate provided, does not remove Future/Timer/Stream', () async {
      final store = Store<int>(initialState: 1);

      // Future prop
      PropsProbe(store).write(
          'future', Future.delayed(const Duration(seconds: 1), () => 'foo'));

      // Timer prop
      final timer = ManagedTimer(const Duration(milliseconds: 100), () => 'foo');
      PropsProbe(store).write('timer', timer);

      // Stream prop
      final sub = Stream.periodic(const Duration(milliseconds: 10), (i) => i).listen((event) {});
      PropsProbe(store).write('subscription', sub);

      // Regular prop
      PropsProbe(store).write('value', 'bar');

      expect(timer.isCancelled, isFalse);
      expect(PropsProbe(store).snapshot, hasLength(4));

      // Predicate: Only remove the regular prop.
      PropsProbe(store).disposeAll(({key, value}) => key == 'value');

      // Does NOT close the Timer.
      expect(timer.isCancelled, isFalse);

      // Does NOT close the Future/Timer/Stream.
      // Removes the regular prop.
      expect(PropsProbe(store).snapshot, hasLength(3));
      expect(PropsProbe(store).snapshot.containsKey('value'), isFalse);
    });
  });

  test('Predicate provided, removes Future/Timer/Stream', () async {
    final store = Store<int>(initialState: 1);

    // Future prop
    PropsProbe(store).write(
          'future', Future.delayed(const Duration(seconds: 1), () => 'foo'));

    // Timer prop
    final timer = ManagedTimer(const Duration(milliseconds: 100), () => 'foo');
    PropsProbe(store).write('timer', timer);

    // Stream prop
    final sub = Stream.periodic(const Duration(milliseconds: 10), (i) => i).listen((event) {});
    PropsProbe(store).write('subscription', sub);

    // Regular prop
    PropsProbe(store).write('value', 'bar');

    expect(timer.isCancelled, isFalse);
    expect(PropsProbe(store).snapshot, hasLength(4));

    // Predicate: Only remove the regular prop.
    PropsProbe(store).disposeAll(({key, value}) => true);

    // Closes the Timer.
    expect(timer.isCancelled, isTrue);

    // Removes all.
    expect(PropsProbe(store).snapshot, hasLength(0));
  });
}

class ManagedTimer implements Timer {
  Timer? _timer;
  bool _isCancelled = false;

  ManagedTimer(Duration duration, void Function() callback) {
    _timer = Timer(duration, callback);
  }

  @override
  void cancel() {
    _timer?.cancel();
    _isCancelled = true;
  }

  bool get isCancelled => _isCancelled;

  @override
  bool get isActive => throw UnimplementedError();

  @override
  int get tick => throw UnimplementedError();
}
