---
name: asyncredux-action-scheduling
description: Use AsyncRedux Fresh, Polling, and Sequential for freshness windows, periodic actions, and FIFO execution.
---

# Schedule AsyncRedux actions

## Freshness

Use `Fresh` to skip fetches within a freshness window. Override `freshFor` with a
Duration and return an immutable entity key from `freshKeyParams()` when needed.
Override `ignoreFresh` for a forced fetch. A failed run restores the previous key
state. Use `removeKey()` to invalidate the current key.

## Polling

Use `Polling` for periodic reads. Its `poll` value controls one-shot, start, and stop
dispatches, plus `Poll.runNowAndRestart` for an immediate run that resets the
schedule. `createPollingAction()` creates a fresh tick action each time. Use
`pollingKeyParams()` to scope independent jobs, and use the same key when stopping.
The default schedule waits for the previous run to finish. Place connectivity and
execution controls on the tick action so they cannot prevent a stop command.

## Sequential work

Use `Sequential` for FIFO execution within a queue. Each action type has its own
queue per store by default: `(runtimeType, sequentialKeyParams())`. Normally,
override `sequentialKeyParams()` to distinguish entities within the same type.
Use stable immutable values, or records for multiple parameters, not new Lists.
For cross-type sharing, explicitly override `computeSequentialKey()` in each type
with the same complete key, such as `('userChanges', userId)`. This replaces the
automatic type component and parameter call. Never await an action queued behind
the current action in the same queue. Store manages queue admission and release,
so Sequential does not require super calls in before/after. Override
`discardQueueOnError` only when pending actions depend on the failed action.

This example uses the state and base action from the setup skill.

```dart
class SaveCounter extends AppAction with Sequential<AppState> {
  SaveCounter(this.counterId, this.value, this.save);
  final String counterId;
  final int value;
  final Future<void> Function(String, int) save;

  @override
  Object sequentialKeyParams() => ('counter', counterId);

  @override
  Future<AppState?> reduce() async {
    await save(counterId, value);
    return null;
  }
}
```

## References

- [Control mixins](https://asyncredux.com/flutter/advanced-actions/control-mixins)
- [Action mixin compatibility](https://asyncredux.com/flutter/advanced-actions/action-mixins)
