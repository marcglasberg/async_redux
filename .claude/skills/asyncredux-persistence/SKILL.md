---
name: asyncredux-persistence
description: Restore and persist AsyncRedux store state with Persistor, including startup fallback, write failures, and lifecycle handling.
---

# Persist store state

Extend `Persistor<AppState>`. Implement `readState`, `deleteState`, and
`persistDifference` with your storage backend. Persist only the durable data and
recreate transient state on load. The persistor serializes saves and coalesces
changes within its throttle window. Override `throttle` when you need a different
duration or return `null` to disable throttling.

This startup helper uses `AppState` from the setup skill and accepts the app's
persistor implementation.

```dart
Future<Store<AppState>> restoreStore(Persistor<AppState> persistor) async {
  final savedState = await persistor.readState();
  final initialState = savedState ?? const AppState();

  if (savedState == null) {
    await persistor.saveInitialState(initialState);
  }

  return Store<AppState>(initialState: initialState, persistor: persistor);
}
```

Use `WidgetsFlutterBinding.ensureInitialized()` before startup I/O when the persistor
uses Flutter plugins. Distinguish missing data from read errors. If recovery calls
for resetting data, use `addError` to queue an explanation for processing after the
store is created. During writes, use `wrapError` for known storage failures and the
store's `globalErrorObserver` for reporting. The next save still compares against
the last successfully persisted state.

`PersistAction<AppState>` requests a flush that bypasses throttling. For lifecycle
handling use `persistAndPausePersistor` and `resumePersistor`.

For logout, finish application-specific sign-out first, then call:

```dart
await store.reset(
  RestartServicesAction(),
  initialState: AppState.initialState(),
);
return null;
```

Reset pauses persistence, removes all props and cleans up recognized resources, clears
mixins and old errors, deletes persisted data, installs and saves the initial state, resumes
persistence, then dispatches the supplied action. Its Future does not await that
initialization action. Explicit reads/saves/deletes work while persistence is paused.
On reset failure, persistence stays paused and initialization does not start; there
is no rollback. Handle/report reset failure as an operation failure, not a normal
abort due to an old storeId. Reset fails if the Store is shut down.

The calling action keeps the old storeId: its result is discarded and its
`after()` is skipped. Put continuation dispatches in the initialization action.
Use local `try/finally` for resources that must be released even on reset.
Remote I/O belongs to application services/actions; the Store has one Persistor.

## References

- [Persistence](https://asyncredux.com/flutter/miscellaneous/persistence)
- [Error monitoring](https://asyncredux.com/flutter/miscellaneous/error-monitoring)
