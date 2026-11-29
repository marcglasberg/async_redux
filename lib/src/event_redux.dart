// Developed by Marcelo Glasberg (2019) https://glasberg.dev and https://github.com/marcglasberg
// Based upon packages redux by Brian Egan, and flutter_redux by Brian Egan and John Ryan.
// Uses code from package equatable by Felix Angelov.
// For more info: https://asyncredux.com AND https://pub.dev/packages/async_redux

import 'dart:math';

import 'package:flutter/foundation.dart';

/// Events are one-time notifications stored in the Redux state, used to trigger
/// side effects in widgets such as showing dialogs, clearing text fields, or
/// navigating to new screens.
///
/// Unlike regular state values, events are automatically "consumed" (marked as
/// spent) after being read, ensuring they only trigger once.
///
/// ## Main Usage: The `event` Extension
///
/// The recommended way to use events is with the `context.event()` extension
/// method. First, define an extension in your code:
///
/// ```dart
/// extension BuildContextExtension on BuildContext {
///   R? event<R>(Evt<R> Function(AppState state) selector) => getEvent<AppState, R>(selector);
/// }
/// ```
///
/// **Example with a boolean (value-less) event:**
///
/// ```dart
/// // In your state
/// class AppState {
///   final Evt clearTextEvt;
///   AppState({required this.clearTextEvt});
/// }
///
/// // In your action
/// class ClearTextAction extends ReduxAction<AppState> {
///   @override
///   AppState reduce() => state.copy(clearTextEvt: Evt());
/// }
///
/// // In your widget
/// Widget build(BuildContext context) {
///   var clearText = context.event((state) => state.clearTextEvt);
///   if (clearText) controller.clear();
///   ...
/// }
/// ```
///
/// **Example with a typed event:**
///
/// ```dart
/// // In your state
/// class AppState {
///   final Evt<String> changeTextEvt;
///   AppState({required this.changeTextEvt});
/// }
///
/// // In your action
/// class ChangeTextAction extends ReduxAction<AppState> {
///   @override
///   Future<AppState> reduce() async {
///     String newText = await fetchTextFromApi();
///     return state.copy(changeTextEvt: Evt<String>(newText));
///   }
/// }
///
/// // In your widget
/// Widget build(BuildContext context) {
///   var newText = context.event((state) => state.changeTextEvt);
///   if (newText != null) controller.text = newText;
///   ...
/// }
/// ```
///
/// ## Return Values
///
/// - For events with **no generic type** (`Evt`): `Evt.consume()`
///   returns **true** if the event was dispatched, or **false** if it was
///   already spent.
///
/// - For events with **a value type** (`Evt<T>`): `Evt.consume()` returns
///   the **value** if the event was dispatched, or **null** if it was already
///   spent.
///
/// ## Important Notes
///
/// - Events are consumed only once. After consumption, they are marked as "spent".
/// - Each event can be consumed by **one single widget**.
/// - Always initialize events as spent: `Evt.spent()` or `Evt<T>.spent()`.
/// - The widget will rebuild when a new event is dispatched, even if it has the
///   same internal value as a previous event, because each event instance is
///   unique.
///
/// For more info: https://asyncredux.com AND https://pub.dev/packages/async_redux
///
/// Note: For `Evt<bool>()` with no value provided, the value defaults to
/// `true` (not `null`), so that `consume()` returns `true` as expected.
///
class Evt<T> {
  bool _spent;
  final T? _evtInfo;

  Evt([T? evtInfo])
      : _evtInfo = (T == bool && evtInfo == null) ? (true as T) : evtInfo,
        _spent = false;

  Evt.spent()
      : _evtInfo = null,
        _spent = true;

  bool get isSpent => _spent;

  bool get isNotSpent => !isSpent;

  /// Returns the event state and consumes the event.
  ///
  /// After consumption, the event is marked as spent and will not trigger again.
  ///
  /// - For events with no generic type (`Evt`): Returns **true** if the event
  ///   was dispatched, or **false** if it was already spent.
  ///
  /// - For events with a value type (`Evt<T>`): Returns the **value** if the
  ///   event was dispatched, or **null** if it was already spent.
  ///
  /// This method is called internally by `context.getEvent()`
  /// (or `context.event()`) so you usually will not use it directly.
  /// However, when using the dumb/smart widget pattern, you may use it inside
  /// a presentation widget when the event
  /// was passed as a constructor parameter by a smart widget.
  T? consume() {
    T? saveState = state;
    _spent = true;
    return saveState;
  }

  /// Returns the event state without consuming it.
  ///
  /// Unlike [consume], this method does not mark the event as spent, so the
  /// event can be read multiple times.
  ///
  /// This is useful in rare cases where you need to check the event value
  /// without consuming it, but most use cases should use [consume] via
  /// `context.getEvent()` (or `context.event()`).
  T? get state {
    if (T == dynamic && _evtInfo == null) {
      if (_spent)
        return (false as T);
      else {
        return (true as T);
      }
    } else {
      if (_spent)
        return null;
      else {
        return _evtInfo;
      }
    }
  }

  @override
  String toString() => 'Evt('
      '${state.toString()}'
      '${_spent == true ? ', spent' : ''}'
      ')';

  /// Consumes from more than one event, prioritizing the first event.
  ///
  /// If the first event is not spent, it will be consumed, and the second will
  /// not. If the first event is spent, the second one will be consumed.
  ///
  /// This is useful when you have multiple sources for the same event and want
  /// to consume from whichever one is available.
  ///
  /// **Note:** If both events are NOT spent, the method will have to be called
  /// twice to consume both. If both are spent, returns null.
  ///
  /// **Example:**
  /// ```dart
  /// String? message = Evt.consumeFrom(localMessageEvt, remoteMessageEvt);
  /// ```
  static T? consumeFrom<T>(Evt<T> evt1, Evt<T> evt2) {
    T? evt = evt1.consume();
    evt ??= evt2.consume();
    return evt;
  }

  /// Special equality implementation for events to ensure correct rebuild
  /// behavior.
  ///
  /// Events use a custom equality check where:
  /// - **Unspent events** are never considered equal to any other event,
  ///   ensuring widgets always rebuild when a new event is dispatched.
  /// - **Spent events** are all considered equal to each other, since they are
  ///   "empty" and should not trigger rebuilds.
  ///
  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Evt &&
            runtimeType == other.runtimeType

            /// 1) Events not spent are never considered equal to any other,
            /// and they will always "fire", forcing the widget to rebuild.
            /// 2) Spent events are considered "empty", so they are all equal.
            &&
            (isSpent && other.isSpent);
  }

  /// 1) If two objects are equal according to the equals method, then hashcode
  /// of both must be the same. Since spent events are all equal, they should
  /// produce the same hashcode.
  /// 2) If two objects are NOT equal, hashcode may be the same or not, but it's
  /// better when they are not the same. However, events are mutable, and this
  /// could mean the hashcode of the state could be changed when an event is
  /// consumed. To avoid this, we make events always return the same hashCode.
  @override
  int get hashCode => 0;
}

/// An event-like class that generates a "pulse" to trigger widget updates,
/// but is NEVER CONSUMED.
///
/// Unlike [Evt] which is consumed after being read, [EvtState] can be used
/// with multiple widgets and will trigger rebuilds each time a new instance is
/// created.
///
/// Each [EvtState] instance is unique, even if created with the same value:
///
/// ```dart
/// print(EvtState() == EvtState()); // false
/// print(EvtState<String>('abc') == EvtState<String>('abc')); // false
/// ```
///
/// **Usage with stateful widgets:**
///
/// When a new [EvtState] is created in the state, it will trigger a widget
/// rebuild. Then, the `didUpdateWidget` method will be called. Since `evt`
/// is now different from `oldWidget.evt`, it will run your side effect:
///
/// ```dart
/// @override
/// void didUpdateWidget(MyWidget oldWidget) {
///   super.didUpdateWidget(oldWidget);
///
///   if (evt != oldWidget.evt) doSomethingWith(evt.value);
/// }
/// ```
///
/// **Key difference from Evt:**
///
/// The [EvtState] class is never "consumed" (like the [Evt] class is), which
/// means you can use it with more than one widget. Use [EvtState] when you need
/// multiple widgets to react to the same trigger. Use [Evt] when you need
/// one-time consumption by a single widget.
///
/// Note: For `Evt<bool>()` with no value provided, the value defaults to
/// `true` (not `null`), so that `consume()` returns `true` as expected.
///
@immutable
class EvtState<T> {
  static final _random = Random.secure();

  final T? value;
  final int _rand;

  EvtState([this.value]) : _rand = _random.nextInt(1 << 32);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EvtState &&
          runtimeType == other.runtimeType &&
          value == other.value &&
          _rand == other._rand;

  @override
  int get hashCode => value.hashCode ^ _rand.hashCode;
}
