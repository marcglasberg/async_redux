_Visit
the <a href="https://github.com/marcglasberg/SameAppDifferentTech/blob/main/MobileAppFlutterRedux/README.md">
AsyncRedux App Example GitHub Repo</a> for a full-fledged example app
showcasing the fundamentals and best practices._

## 31.0.0-dev.1

* `ReduxAction.disposeProp()` and `disposeProps()` now return `Future<void>`.
  Await them to finish subscription cancellation and resource closing. Props are
  removed immediately; all selected cleanups are attempted, and cleanup errors
  are reported through the returned Future. Stored Futures are ignored, not awaited.

* **Breaking:** Removed `ReduxAction.ifWrapReduceOverridden`,
  `ifWrapReduceOverridden_Sync`, and `ifWrapReduceOverridden_Async` from the public API.

* **Breaking — removed CloudSync:** Removed `CloudSync`, the `cloudSync` constructor
  parameter in `Store` and `MockStore`, and all cloud persistence methods. The store
  now manages only its local `Persistor`; application actions/services own remote I/O.
* Added `await store.reset(..., initialState: ...)`. It changes the storeId,
  pauses persistence, removes all props and cleans up recognized resources
  (awaiting asynchronous cleanup), clears mixins, queued actions, failures and dialogs,
  deletes local persistence, installs and saves the initial state, resumes persistence,
  then dispatches the initialization action. The Future does not await that action.
  Dispatches are rejected during the transition. A shut down store cannot reset.
  Cleanup/persistence failures propagate, leave persistence paused and do not start
  the initialization action; there is no rollback, and dispatches are unblocked.
* **Reset lifecycle contract:** Actions keep their original storeId. Old results
  are discarded, and action dispatch helpers throw `StoreResetException` synchronously
  instead of dispatching children. This bypasses error wrappers, UI failures and
  retries. Invalidated executions skip `after()`, but local `finally` blocks still
  run. Their completed status is aborted and failed, with `StoreResetException`
  in `originalError`, without claiming that `after()` ran.
  Old `waitCondition`/`waitAllActions` waits fail with `StoreResetException`;
  `dispatchAndWait` and `dispatchAndWaitAll` still await their actions.
  Activity queries cover the current storeId.
  Direct `store.dispatch` calls do not carry an originating action's storeId;
  reset does not cancel external operations or arbitrary application code.
* Fixed persistence recovery after `saveInitialStateInPersistence` fails.
* **Breaking:** Removed `Store.props`, `Store.prop`, `Store.setProp`,
  `Store.disposeProp`, `Store.disposeProps`, and `Store.internalMixinProps`.
  Use the corresponding prop methods inside actions. They reject an old storeId
  with `StoreResetException`; a rejected `setProp` also cleans up its supplied resource.

* **Breaking — Sequential:** The default queue key is now
  `(runtimeType, sequentialKeyParams())`, computed by the new
  `computeSequentialKey()`. Different action types no longer share a queue by
  default, even if they return equal parameters. `sequentialKeyParams()` still
  defaults to null and is the usual customization point within one action type.
  To preserve cross-type sharing, override `computeSequentialKey()` in each
  participating type with the same complete key (or one common constant for a
  single queue). Queue sharing remains scoped to each store. Updated
  `sequential_deadlock` and `missing_key_params` lint checks for this API.
* Clarified the key APIs of NonReentrant, OptimisticCommand, Fresh, Polling,
  OptimisticSync, OptimisticSyncWithPush, ServerPush, and Sequential: use key
  parameters for normal customization; overriding the complete key also replaces
  the automatic type component. ServerPush uses its associated action's type.

* **Breaking:** Removed `dispatchAndWaitAllActions`. In tests, use
  `dispatchAndWait(action)` followed by
  `waitAllActions([], completeImmediately: true, timeout: timeout)`.
* **Breaking:** Removed `CompareBy` and `StoreOptions.collectionEquality`.
  Selectors always compare with the selected value's own `==`.
  `StoreOptions.forbidDartCollections` defaults to true: selectors reject immediate
  Dart List, Set, and Map results, suggesting IList, ISet, or IMap from
  fast_immutable_collections. Other Iterables are allowed. No nested inspection
  or iteration is performed. Set the option to false to allow Dart collections.
* `prefer_immutable_collections` and `select_collection_literal` are errors enabled
  by default. The selector rule also detects nonliteral List, Set, and Map results,
  while accepting FIC conversions such as `[a, b].lock`. It also rejects provably
  fresh SDK lazy results, without reporting ambiguous receivers or custom overrides.
  This extra check is static only; runtime still permits other Iterables.

* **Breaking:** `dispatch` now returns `void` in stores, actions and widget
  extensions. Use `dispatchAndWait` for `Future<ActionStatus>` or `dispatchSync`
  for a synchronous `ActionStatus`. Execution timing and error handling are unchanged.

* **Breaking:** Action mixins now use `Duration` for `throttle`, `debounce`, and
  `freshFor`. Wait methods use `Duration? timeout` instead of `timeoutMillis`, and
  `StoreOptions.defaultTimeout` replaces `defaultTimeoutMillis`. Defaults are
  unchanged; a negative duration still disables wait timeouts.
* **Breaking:** `Evt` is now the event class. Removed the `Event` name,
  `EventMultiple`, `MappedEvent`, and the `from` and `map` event factories.
  Replace `Event` with `Evt`; consume events directly and transform their values.

## 31.0.0-dev.0

* **Breaking:** Use the new `options` param in `Store(options: StoreOptions(...))`
  to configure wait timeouts with `StoreOptions.defaultTimeoutMillis` instead of
  `Store.defaultTimeoutMillis`, and set the device id with `StoreOptions.deviceId`
  instead of `OptimisticSyncWithPush.deviceId`.

* **Breaking:** Renamed `ConnectionException.noConnectivity` to `.noConnection`, and
  `ConnectionException.noConnectivityWithRetry` to `.noConnectionWithRetry`.

* **Breaking:** In the action mixins, the `checkConnectivity()` method was replaced with
  `Future<bool> hasConnection()`. Connection results are now interpreted by
  `StoreOptions`, so action mixins receive only the final boolean. Override
  `CheckInternet.connectionException()` without arguments to customize its error.

* **Breaking:** Removed `Store.forceInternetOnOffSimulation` and
  `internetOnOffSimulation` from the `CheckInternet`, `AbortWhenNoInternet`, and
  `UnlimitedRetryCheckInternet` mixins. Now, for per-action connection checks, override
  `Future<bool> hasConnection()` and return `true` or `false`. In tests, set
  `hasConnection` in the store constructor, like so:
  `Store(options: StoreOptions(hasConnection: () async => true))`.

* **Breaking:** Removed `context.getState()`. It existed to allow humans easy access to
  the state with `context.state` and later replace it with `context.select()`. Now, AI
  agents can write `context.select()` directly, so `context.getState()` is not useful
  anymore.

* **Breaking:** Removed `StoreConnector`, `StoreConnectorInterface`, `Vm`,
  `VmFactory`, `VmEquals`, and connector callback typedefs. Use
  `context.select()` to subscribe to state and rebuild widgets when selected
  values change. Use `context.read()` for one-time reads in callbacks and
  `initState`.

* **Breaking:** Removed `Wait`, `WaitAction`, `WaitOperation`, and `WaitReducer`.
  Use the action type with `context.isWaiting()`. To distinguish instances of
  the same action type, define the action's `statusKey` and pass it to
  `context.isWaiting(MyAction, statusKey: key)`.

* **Breaking:** Removed `ConnectorTester` and `Store.getConnectorTester()`.
  Use `MockBuildContext` to test widgets that use context extensions without
  mounting them. Use Flutter widget tests to verify rebuilds and lifecycle behavior.

* **Breaking:** Removed `ModelObserver`, `DefaultModelObserver`,
  `Store.modelObserver`, and `Store.defaultDistinct`. These APIs belonged to the
  removed connector and view-model pipeline and have no direct replacements.

* **Breaking:** Replaced `Store.immutableCollectionEquality` with
  `StoreOptions.collectionEquality`, applied to selectors for ordinary Dart
  List/Set/Map/Iterable and FIC IList/ISet/IMap/IMapOfSets. The non-nullable option
  defaults to `CompareBy.byEquals`, using the selected value's own `==`:
  ordinary collections normally compare by identity,
  and FIC collections respect their configuration. Ordinary collections previously
  used recursive deep comparison in selectors. Use `CompareBy.byDeepEquals` to
  opt into recursive comparison of ordinary collections and FIC item comparison (without
  recursion inside FIC). `CompareBy.byIdentity` uses object identity or
  FIC's `same`. Records and other objects retain their own `==` in all modes.

* **Breaking:** Most action mixins (like `Fresh`, `Debounce`, `NonReentrant` etc.) now
  work without having to override action methods like `before` and `after`. This change
  reduced complexity, and simplified the API. This is usually not breaking, unless you
  were extending those mixins. If so, you can still copy the previous mixin code from the
  previous AsyncRedux version `30.1.0` into your app code, and extend it from there.

* **Breaking:** `UserExceptionDialog` now listens directly to the store, without needing
  a `StoreConnector`. This is not breaking, but if you used this widget as inspiration
  for creating your own widgets (for example, like a `UserExceptionToast`) you will need
  to redo it.

* Added `StoreOptions.connectionException` to customize offline errors for all
  `CheckInternet` actions. Defaults to `ConnectionException.noConnection`. Use
  `ConnectionException.noConnectionWithRetry` to retry when the error dialog is closed.

* Customize connectivity checks through `StoreOptions.hasConnection` or an
  action's `hasConnection()` override. Set it to `() async => false` or `() async => true`
  to simulate connectivity in tests.

* Added the `Connection` enum and `Connection.checkConnections()` to check for an internet
  connection without importing `connectivity_plus`.

* The `async_redux_lints/select_collection_literal` lint rule warns of fresh collection
  literals returned by selectors. For example,
  `context.select((st) => [st.name, st.counter]);` is wrong because the new `List`
  is always different when compared its `==` operator (which compares by identity).
  The linter recommends using records to group fields, or suppress the
  warning when intentionally using `CompareBy.byDeepEquals` (in `StoreOptions`).

## 30.1.0

* Deprecated `context.getState<St>()`. This shortcut helped developers writing
  widgets by hand start with a whole-store subscription. AI agents can generate
  selectors from the start: Use `context.select()` for rendering and `context.read()`
  in callbacks and `initState`.

## 30.0.0

* **Breaking:** Error dialogs and dialog helpers now use package:material_ui and package:
  cupertino_ui. Migrate consumer Material/Cupertino imports to the standalone packages.
* Require Dart >=3.13.0 and Flutter >=3.47.0.

* Require async_redux_core >=1.5.2 so apps can resolve i18n_extension_core 5.x or 6.x
  together with i18n_extension 16.

## 29.3.2

* New **`statusKey`** getter on actions, to tell apart the actions of the same class in
  `isWaiting`, `isFailed`, `exceptionFor` and `clearExceptionFor` (in the store, in
  actions,
  in `context.isWaiting()` and the other `BuildContext` extensions, and in view-models).
  Override it to return a value made from the action's own fields, like
  `Object? get statusKey => userId;`, and pass the same value in the new named parameter:
  `context.isWaiting(LoadUser, statusKey: userId)`. Without the parameter, the methods
  consider all actions of the type, as before. The key must always return the same value
  for the same action. Use a record, like `(userId, cartId)`, for a composite key.

    - `clearExceptionFor(LoadUser, statusKey: userId)` clears one key, and
      `clearExceptionFor(LoadUser)` clears all keys of the type. New
      `clearAllExceptions()`
      (store and action) clears all types. `store.internalMixinProps.clear()` (the usual
      logout call) and `store.shutdown()` now call it, so the failures of the previous
      user don't stay in memory.
    - For each failure, the store keeps only the action type, its `statusKey` and the
      error.
      Without `statusKey` there is at most one record per action class; with it, one per
      key that failed, replaced when the same key fails again and removed when an action
      with that key is dispatched again.

* **Deprecated** `Wait`, `WaitAction`, `WaitOperation` and `WaitReducer`. Use `statusKey`
  instead: the "flag" is the action type, and the "ref" is the `statusKey`. Where you had
  `dispatch(WaitAction.add(index))` in `before` and `dispatch(WaitAction.remove(index))`
  in `after`, now you only write `Object? get statusKey => index;` in the action, and
  where you had `state.wait.isWaiting(index)` you write
  `context.isWaiting(MyAction, statusKey: index)`.
  Nothing needs to be added to the state, and nothing is left behind when the action
  fails. The `Wait` classes still work, but will be removed in a future version.

* Fix: a widget that calls only `isFailed` or `exceptionFor` (not `isWaiting`) for an
  action type is now rebuilt when an action of that type fails with a
  `UserException.noDialog`, or with any error that is not a `UserException`. Before, it
  was only rebuilt when the exception opened a dialog, or when the widget also called
  `isWaiting`.

* New `shouldRetry(error, attempt)` method in the `Retry` and
  `UnlimitedRetryCheckInternet` mixins, to give up retrying on some errors. By default,
  every error is retried, including
  `UserException`s. Override `shouldRetry` to return `false` for errors that will fail
  again anyway (like a 404 or a 401), and the action fails right away with that error.
  It's called after each failed attempt that still has retries left, with the error and
  the attempt number (starting at 1). With `UnlimitedRetryCheckInternet`, it's the only
  way to stop a permanent error from being retried forever, and it's not called when there
  is no internet.
  With `OptimisticCommand` combined with `Retry`, it's called after each failed
  `sendCommandToServer`, and the command then rolls back and fails right away.

  ```dart
  class LoadUser extends ReduxAction<AppState> with Retry {
    @override
    bool shouldRetry(Object error, int attempt) => error is! NotFoundException;
    ...
  }
  ```

* Fix: The `Retry` and `UnlimitedRetryCheckInternet` mixins, and `OptimisticCommand`
  combined with `Retry`, no longer retry an `AbortDispatchException`. Before, an action
  that aborted itself by throwing an `AbortDispatchException` from `reduce` (or from
  `sendCommandToServer`) was retried like any other error. Now it's aborted right away,
  and `shouldRetry` is not called for it.

* Fix: `isFailed` is now `true` when the action failed with **any** error. Note,
  `exceptionFor` still returns only a `UserException`, or `null` for other errors.
  Errors swallowed by `wrapError` or the `GlobalErrorObserver`, and
  `AbortDispatchException`, still don't count as failures.

* The store now keeps, for each failed action type, only the error, instead of the whole
  action object. The action and everything it holds can now be garbage collected as soon
  as it finishes.

## 29.2.3

* Fix: `store.internalMixinProps.clear()` (and `store.shutdown()`, which calls it) now
  discards the actions waiting in the `Sequential` queues. They are aborted without
  running. Now, when you reset during logout, the actions queued by the previous user
  don't run afterwards.

* Fix: Throttle's `removeLockOnError` now tracks lock ownership so a failed action only
  removes the lock it originally took, not a newer lock taken by a subsequent action after
  the throttle period expired.

* Fix: If the state went back to the last persisted state object (for example, with an
  undo) while a save was running, it was not saved again when that save finished. So the
  saved state was the one before the undo, until the next state change.

* Fix: `deleteStateFromPersistence()`, `saveInitialStateInPersistence()` and
  `readStateFromPersistence()` now wait for a running save to finish first.

* Fix: A `PersistAction` dispatched while a save is running now saves the state as soon
  as that save finishes, ignoring the throttle.

* Fix: `persistAndPausePersistor()` called while a save is running now saves the state
  at the time of the call as soon as that save finishes, and then stays paused.

## 29.2.2

* Fix: When a sync action in `dispatchAndWaitAll()` failed, the actions after it in the
  list were never dispatched, and the error was thrown without waiting for the other
  actions. Now all actions are always dispatched and waited for, and only then the error
  of a failed action is thrown.

* Fix: When a sync action in `dispatchAll()` failed, the actions after it in the list
  were never dispatched. Now all actions are always dispatched, and only then the error
  of the first failed sync action is thrown.

* Fix: a situation where `isFailed` and `exceptionFor` kept returning an old error after
  the action was dispatched again.

## 29.2.0

* New package [async_redux_lints](https://pub.dev/packages/async_redux_lints): an
  analyzer plugin that helps AI agents develop with AsyncRedux and also reports, while
  you type, AsyncRedux mistakes that would otherwise only fail at runtime. Most come with
  a quick fix. See its README for how to install it.

* `context.select` and `context.event` now also work in `didChangeDependencies`.
  Breaking change: the `debug` parameter of `getSelect` and `getEvent` was removed.
  If you passed `debug: false`, just remove it.

* New `@stateClass` annotation, that you should use to annotate all state classes like
  `AppState`, and classes used inside the state. The `async_redux_lints` plugin reports
  state classes that have non-final fields, that don't implement `==` and `hasCode` and
  more. Prefer using `@stateClass` instead of `@immutable` for state classes, because the
  linter is going to be more complete.

* Fixed bugs with `exceptionFor`, `isFailed` and `clearExceptionFor`.

## 29.0.0

* Breaking change: Removed the following, which were already deprecated:

    - `ErrorObserver`: Use `GlobalErrorObserver` instead.
    - `DevelopmentErrorObserver`: Use `GlobalErrorObserverForDevelopment` instead.
    - `SwallowErrorObserver`: Use `SwallowGlobalErrorObserver` instead.
    - `GlobalWrapError`: Use `GlobalErrorObserver` instead.
    - `GlobalWrapErrorDummy`: Use `GlobalErrorObserver` (for example,
      `GlobalErrorObserverDummy`) instead.
    - The `errorObserver` parameter of `Store` and `MockStore`: Use `globalErrorObserver`
      instead.
    - The `globalWrapError` parameter of `Store` and `MockStore`: Use
      `globalErrorObserver`
      instead.
    - `Store.dispatchAsync`: Use `dispatchAndWait` instead.
    - `MockStore.dispatchAsync`: Use `dispatchAndWait` instead.
    - `ReduxAction.dispatchAsync`: Use `dispatchAndWait` instead.
    - `VmFactory.dispatchAsync`: Use `dispatchAndWait` instead.
    - The `DispatchAsync` typedef: Use `DispatchAndWait` instead.
    - `VmFactory.widget`: Use `connector` instead.

* Breaking change: Removed the following, which were used only for tests:

    - `StoreTester`: Use the `Store` (or `MockStore`) directly instead, with
      `dispatchAndWait`, `waitCondition`, `waitAllActions`, `waitActionType`,
      `waitAllActionTypes` and the other wait methods.
    - `TestErrorObserver`: Use the `Store` directly instead of `StoreTester`.
    - `TestInfoList`: Use the `Store` directly instead of `StoreTester`.
    - `StoreExceptionTimeout`: Use the `Store` directly instead of `StoreTester`.
    - The `StateCondition` typedef: Use `Store.waitCondition` instead.
    - `TestInfo` and the `TestInfoPrinter` typedef: Use `ActionObserver` and
      `StateObserver` instead.
    - The `testInfoPrinter` parameter of `Store` and `MockStore`: Use the
      `actionObservers`
      and `stateObservers` parameters instead.
    - `Store.testInfoPrinter`, `Store.initTestInfoPrinter`, `Store.initTestInfoController`
      and `Store.createTestInfoSnapshot`: Use `ActionObserver` and `StateObserver`
      instead.
    - `Store.onReduce`: Use `ActionObserver` and `StateObserver` instead, or
      `Store.onChange`
      to listen to state changes.

* Breaking change: `GlobalErrorObserver.action` is now nullable (`ReduxAction<St>?`).
  It's `null` when the error didn't come from an action, but from somewhere else, such
  as from the `Persistor` (see below). If your observer uses the action, you now have to
  check for `null`. For example:

  ```dart
  class MyGlobalErrorObserver extends GlobalErrorObserver<AppState> {
    @override
    Object? observe() {
      if (action == null) log('Persistence error: $error');
      else log('Error in ${action.runtimeType}: $error');
      return error;
    }
  }
  ```

* New feature: Errors thrown by the `Persistor` (and by the `cloudSync`) when saving the
  state are now handled by the store. Before, an error thrown by
  `Persistor.persistDifference` would become an unhandled async error, which was not seen
  by the `GlobalErrorObserver`. Now:

    - The error is first given to the new `Persistor.wrapError` method, which works the
      same way as `ReduxAction.wrapError`: Return the error unaltered to keep it, return
      another error to replace it (for example, a `UserException`), or return `null` to
      swallow it. By default, it returns the error unaltered.

    - Then, the error is given to the `GlobalErrorObserver`, with a `null` action, so that
      you can log it, or change it, or swallow it, the same way you do with action errors.
      Here, `error` is the error after `Persistor.wrapError`, and `originalError` is the
      error before it. If `Persistor.wrapError` returns `null`, the observer is not
      called.

    - If the error is a `UserException` (either thrown by the persistor, or returned by
      the
      `GlobalErrorObserver`), it goes to the store's error queue, so that it can be shown
      to the user, for example by the `UserExceptionDialog`. As usual, a `UserException`
      with `noDialog` is not added to the queue.

    - If the `GlobalErrorObserver` returns `null`, the error is swallowed.

    - Any other error is still thrown as an unhandled async error, as before.

    - In any case, the store keeps working, and the persistor will keep persisting the
      state in the future.

* New feature: The `Persistor` now has an `addError` method, to report errors even
  before the store is created. This is useful in `readState`, which is usually called
  when the app starts, before the store exists, so it can't show errors to the user by
  throwing them. For example, if the saved data is in the format of an old version of
  the app, and can't be read, you may delete it and let the user know:

  ```dart
  Future<AppState?> readState() async {
    try {
      return await _read();
    } on FormatException catch (error) {
      await deleteState();
      addError(UserException('Could not read your data, so it was reset.').addCause(error));
      return null;
    }
  }
  ```

  The errors are kept by the persistor until the store gets them with
  `Persistor.getAndRemoveFirstError`, which happens when the store is created, and then
  again after each persistence operation (reading, deleting or saving the state). Each
  error is given to the `GlobalErrorObserver` (with a `null` action). Then, if the
  resulting error is a `UserException`, it goes to the store's error queue, so that it's
  shown to the user. Other errors are thrown as unhandled async errors. Note these errors
  are not given to `Persistor.wrapError`, since you are adding them on purpose.

* Breaking change: A `Persistor` must now be created with `extends Persistor`, and not
  with
  `implements Persistor`, since it now keeps its own private error queue.

* Bug fix: The `UserExceptionDialog` now shows the errors that were already in the store's
  error queue when it was mounted. Before, those errors were lost. This is important
  for the errors added with `Persistor.addError` in `readState` (see above), but also for
  actions that fail before the app starts.

* Bug fix: The `PersistorPrinterDecorator` now prints the new state correctly.

* Bug fix: When `Persistor.persistDifference` failed, the new state was still considered
  persisted, and the next call to `persistDifference` would receive it as its
  `lastPersistedState`. For persistors that save only the difference, the changes of the
  failed call would be lost. Now, when saving fails, `lastPersistedState` is kept as the
  last state that was actually persisted, so the next call includes the failed changes.

## 28.4.0

* Bug fix: The `Polling` mixin now really waits for each run to finish before
  scheduling the next tick, as documented. Note: While the documented behavior is
  unchanged, the actual behavior is. If your code depended on ticks happening at a fixed
  rate, see the new `pollWaitsForRun` param below.

* Bug fix: Improved `Poll.start`, `Poll.stop` and `Poll.runNowAndRestart`.

* New feature: The `Polling` mixin now has a `pollWaitsForRun` getter, to choose between
  the two behaviors. It defaults to `true`, meaning runs never overlap, as described
  above. Make it return `false` to get ticks at a fixed rate, measured from the start of
  each run. In that case runs may overlap, so consider adding `NonReentrant`, `Throttle`
  or `Sequential` to the action returned by `createPollingAction`.

  ```dart
  class PollPrices extends AppAction with Polling {
    @override
    bool get pollWaitsForRun => false;
    ...
  }
  ```

* Documentation: When combining `Polling` with `CheckInternet`,
  `AbortWhenNoInternet`, `NonReentrant`, `Throttle`, `Fresh` or `Sequential`, add
  those mixins to the action returned by `createPollingAction`, and NOT to the
  action that starts and stops the polling. All of them can abort or fail a
  dispatch, and they can't tell a `Poll.stop` apart from a regular tick. So, on
  the polling controller, they may block the `Poll.stop` itself, leaving you
  unable to stop the polling. For example, a `Poll.stop` dispatched inside a
  `Throttle` period is silently ignored, and a `Poll.stop` dispatched with
  `CheckInternet` and no internet fails in `before`, so it never reaches
  `wrapReduce`.

## 28.3.1

* New `Sequential` mixin. Actions that use it enter a shared FIFO queue and run
  one at a time, in the exact order they were dispatched, across all participating action
  types. The queue position is reserved synchronously at dispatch time, and the next
  action is released when the previous one completes, fails, or is aborted. Override
  `sequentialKeyParams` to have independent queues (the default key is `null`, a
  single global queue), and override boolean `discardQueueOnError` to abort the queue
  when an action fails:

  ```dart
  class SaveItem extends ReduxAction<AppState> with Sequential {
    Future<AppState?> reduce() async { ... }
  }
  ```

  Important: an action that holds the queue must not `await dispatchAndWait(...)` another
  action of the same queue, because that would deadlock. Use `dispatch(...)` without
  awaiting instead.

  The `Sequential` mixin can be combined with `CheckInternet`, `NoDialog`,
  `AbortWhenNoInternet`, `NonReentrant`, `Retry`, `UnlimitedRetries`, `Throttle`, `Fresh`
  and `OptimisticCommand`. It can also be combined with `Polling`, but preferably on the
  action returned by `createPollingAction`, and not on the action that starts and stops
  the polling.

  It cannot be combined with `Debounce`, `OptimisticSync`, `OptimisticSyncWithPush` or
  `ServerPush`, which all need the action (or its optimistic state change) to happen as
  soon as it is dispatched, and not when it gets its turn in the queue. It also cannot be
  combined with `UnlimitedRetryCheckInternet`, which drops a dispatch while another action
  of the same type is in progress; since a queued action does count as being in progress,
  actions of the same type would be silently dropped instead of being ordered. All these
  combinations now throw an assertion error in debug mode. See the `Sequential`
  documentation, and `mixin_compatibility.md`, for the details.

* You can now use `waitActionType` and `waitAllActionTypes` inside the reducer of an
  action, to wait for actions of the given types that may be running right now, before
  continuing. If no action of the given types is running, they complete at once.

  ```dart
  // If a LoadUserProfile is running, wait for it to finish. Otherwise, continue at once.
  await waitActionType(LoadUserProfile);

  // Same, but wait for all LoadUserProfile and LoadUserSettings actions.
  await waitAllActionTypes([LoadUserProfile, LoadUserSettings]);
  ```

  IMPORTANT: These methods are meant for one-directional dependencies, such as waiting for
  data that another action may be loading right now. They are NOT locks or queues, and
  must NOT be used to make actions run one at a time. Use the `Sequential` mixin for that.
  Circular waits deadlock: if `ActionA` waits for `ActionB` while `ActionB` waits for
  `ActionA`, both hang forever. Only wait for actions that never wait for you, directly or
  indirectly. The docs of these methods lists all the cases to avoid.

  Waiting for the type of the current action itself would also deadlock, so
  `waitActionType` throws a `StoreException` if given the current action's own type, while
  `waitAllActionTypes` simply ignores it. Likewise, `waitAllActions` now ignores the
  current action instance if present in its list.

* `ReduxAction.waitAllActions` no longer times out (it used to fail with a
  `TimeoutException` after 10 minutes). Like `waitActionType` and `waitAllActionTypes`
  above, it now waits for as long as it takes for the given actions to finish. Its
  `completeImmediately` parameter is unchanged, and the `Store.waitAllActions` method used
  in tests is also unchanged.

## 28.1.0

* New extension methods `thenIfCompletedOk` and `thenIfCompletedFailed`
  on `Future<ActionStatus>`, which is the type returned by `dispatchAndWait`.
  They let you chain code that should run only if the action completed OK,
  or only if it failed. This is important because `dispatchAndWait` completes
  with an `ActionStatus` even when the action fails, so a plain `.then()`
  would run regardless of success or failure:

  ```dart
  // The `PollBlockNumber` action will be dispatched only
  // if `InitializeWeb3` succeeds:
  dispatchAndWait(InitializeWeb3())
      .thenIfCompletedOk((_) => dispatch(PollBlockNumber()));

  // You can chain both, to handle success and failure:
  dispatchAndWait(InitializeWeb3())
      .thenIfCompletedOk((_) => dispatch(PollBlockNumber()))
      .thenIfCompletedFailed((status) => log(status.wrappedError));
  ```

## 28.0.0

* **DEPRECATION WARNING:** `Store.globalWrapError` and `Store.errorObserver`
  are now deprecated. Use the new `globalErrorObserver` instead.

* You can now provide a _global error observer_ using the `globalWrapError` parameter in
  the `Store` constructor:

  ```dart
  var store = Store<AppState>(
    initialState: AppState(),
    globalErrorObserver: (store) => MyGlobalErrorObserver(),
  );   
  
  class MyGlobalErrorObserver extends GlobalErrorObserver {
  
    @override
    Object? observe() {  
      // ...  
    }
  }
  ```     

  # Use cases

    1. Use this to set up your app to use 3rd-party services like Sentry or Firebase
       Crashlytics to monitor your app for errors in production, and print them to the
       console in development and testing. Since you are setting it up in a centralized
       way, you don't have to "pollute" your code with logging calls.

    2. Use this to have a global place to convert some exceptions into `UserException`s.
       For example, Firebase may throw some `PlatformException`s in response to a bad
       connection to the server. In this case, you may want to show the user a dialog
       explaining that the connection is bad, which you can do by converting it to
       a `UserException`. Note, this could also be done in the `ReduxAction.wrapError`,
       but then you'd have to add it to all actions that use Firebase.

* **BREAKING:** Removed the deprecated `Store.wrapError`.
  Use the new `globalErrorObserver` instead.

* **BREAKING:** Removed the deprecated:
    - `ActionStatus.isBeforeDone` (replace with `hasFinishedMethodBefore`)
    - `isReduceDone` (replace with `hasFinishedMethodReduce`)
    - `isAfterDone` (replace with `hasFinishedMethodAfter`)
    - `isFinished` (replace with `isBeforeDone && isReduceDone && isAfterDone`)

## 27.1.1

* Added `store.removeError(source)` to remove `UserException` errors from the error queue.
  You can pass it a `UserException`, an `ActionStatus`, or a `ReduxAction`.
  This is sometimes useful in tests. For example:

  ```dart                       
  // Dispatch some action
  var status = await store.dispatchAndWait(SomeAction());
  
  // Check the action failed as expected    
  expect(status.originalError, isError<CloudException>('Insufficient balance.'));  
    
  // Make sure there are no more errors
  store.removeError(status);  
  expect(store.errors, isEmpty);
  ```   

* `ActionStatus.context` now has a reference to the action and the store.

## 27.0.0

* **BREAKING:** This version is only a breaking change if you are using the `enviroment`
  parameter of the `Store` constructor to do dependency injection.

  The `Store` constructor now accepts `dependencies` and `configuration` parameters,
  in addition to `environment`. See file `main_dependency_injection.dart` in the `example`
  directory for an example.

  This provides for very granular
  dependency injection, for all app needs:

    - `environment`: Specifies if the app is running in production, staging, development,
      testing, etc. Should be immutable and not change during app execution. Example:

      ```dart
      enum Environment {
        production, staging, testing;        
        bool get isProduction => this == Environment.production;
        bool get isStaging => this == Environment.staging;
        bool get isTesting => this == Environment.testing;
      }
      ```

        - `dependencies`: A container for injected dependencies (like services,
          repositories, APIs, etc.), created via a factory that receives the `Store`,
          so it can vary based on the environment and/or the configuration. Example:

          ```dart
          abstract class Dependencies {
        
            factory Dependencies(Store store) {
              if (store.environment == Environment.production) {
                return DependenciesProduction();
              } else if (store.environment == Environment.staging) {
                return DependenciesStaging();
              } else {
                return DependenciesTesting();
              }
            }
          }
          ```

    - `configuration`: For feature flags and other configuration values.

      ```dart
      class Config {
         // Add whatever configuration values you need here, if any.
         bool isABtestingOn = false;         
         bool showAdminConsole = false;
         ...
      }  
      ```

    - `configuration`: For feature flags and other configuration values.

This is how you create a store with these three parameters:

  ```dart
  store = Store<AppState>(
    initialState: AppState.initial(),
    environment: Environment.production,
    dependencies: (store) => Dependencies(store),
    configuration: (store) => Configuration(store),
  );
  ```

* **BREAKING:** `Store.env` has been renamed to `Store.environment`.

* **BREAKING:** Removed `ReduxAction.env`. Access it through `store.environment` instead.
  It's recommended to define a typed getter in your base action class:

  ```dart
  abstract class Action extends ReduxAction<AppState> {
    Dependencies get dependencies => super.store.dependencies as Dependencies;
    Environment get environment => super.store.environment as Environment;
    Config get config => super.store.configuration as Config;
  }
  ```

* **BREAKING:** Removed `VmFactory.env`. Access dependencies through `store.dependencies`
  instead. Define a typed getter in your base factory class:

  ```dart
  abstract class AppFactory<T extends Widget?, Model extends Vm>
      extends VmFactory<AppState, T, Model> {
    AppFactory([T? connector]) : super(connector);
  
    Dependencies get dependencies => store.dependencies as Dependencies;
    Environment get environment => store.environment as Environment;
    Config get config => store.configuration as Config;
  }
  ```  

* **Final thoughts**: Why is AsyncRedux now providing dependency injection features?
  The reason is testing. When you create a store in a test, you provide the environment,
  dependencies, and configuration as parameters. As soon as the test ends, and the store
  is disposed, the environment, dependencies and configuration are disposed with it.
  This makes tests less verbose and less prone to memory leaks.

## 26.4.2

* Added the `Polling` mixin and `Poll` enum.

  Use this mixin to periodically dispatch an action at a fixed interval,
  keeping data fresh by fetching it from a server. This is useful for
  refreshing prices, checking for new messages, or monitoring wallet balances.

  Control polling with the `Poll` enum: `Poll.start` to begin polling (also runs the
  action immediately), `Poll.stop` to cancel it,
  `Poll.runNowAndRestart` to run immediately and restart the timer, and `Poll.once`
  to run immediately without affecting the timer.

  The default interval is 10 seconds, but you can override `pollInterval`.

  ```dart
  class PollPrices extends AppAction with Polling {
    @override final Poll poll;
    PollPrices({this.poll = Poll.start});

    @override
    ReduxAction<AppState> createPollingAction() => PollPrices();

    @override
    Future<AppState?> reduce() async {
      final prices = await api.getPrices();
      return state.copy(prices: prices);
    }
  }

  // Start polling (also runs reduce immediately):
  dispatch(PollPrices());

  // Stop polling:
  dispatch(PollPrices(poll: Poll.stop));
  ```

  ### Flexible architecture:

  You can use a single action for both polling control and work, or separate them into two
  action types. For example, you could have a `ControlPricePolling` action that only
  starts/stops the polling, and a separate `FetchPrices` action that does the actual
  fetching.

## 26.3.3

* Added Claude Code **Skills** to help developers use `async_redux` with AI assistants.
  See: https://github.com/marcglasberg/async_redux/tree/master/.claude/skills

## 26.2.2

* Improved the `Fresh` mixin.

* Improved mixin docs.

## 26.2.1

* Improved the `OptimisticSyncWithPush` mixin.

## 26.2.0

* Added the `OptimisticCommand` mixin.

  Use this mixin for command-based operations where you want to optimistically
  update the UI immediately, send a command to the server, and automatically
  rollback if the server request fails.

  This is useful for **blocking** user interactions like adding a todo item,
  deleting a record, or updating user settings, where you want instant UI
  feedback but also need to ensure consistency with the server.

  It's blocking in the sense that the user cannot perform other operation
  in the same state until the command completes (success or failure).

  See file `example/lib/main_optimistic_command.dart` for an example app
  demonstrating the use of `OptimisticCommand` in a like button.

  ```dart
  class SaveTodo extends AppAction with OptimisticCommand {
    final Todo newTodo;
    SaveTodo(this.newTodo);
 
    // The new Todo is going to be optimistically applied to the state, right away.
    @override
    Object? optimisticValue() => newTodo;
 
    // We teach the action how to read the Todo from the state.
    @override
    Object? getValueFromState(AppState state) => state.todoList.getById(newTodo.id);
 
    // We teach the action how to add the new Todo to the state.
    @override
    AppState applyValueToState(AppState state, Object? value)
      => state.copy(todoList: state.todoList.add(newTodo));
 
    // Contact the server to send the command (save the Todo). I
    @override
    Future<Todo> sendCommandToServer(Object? newTodo) async => await saveTodo(newTodo);
                
    // If the server returns a value, we may apply it to the state.
    @override
    AppState applyServerResponseToState(AppState state, Todo todo)
      => state.copy(todoList: state.todoList.add(todo));

    // Reload from the cloud (in case of error).
    @override
    Future<Object?> reloadFromServer() async => await loadTodo();
  }
  ```

  ### Key features:

    - **Instant UI update**: The state is updated immediately when the action
      is dispatched, before the server request completes.

    - **Automatic rollback**: If `sendCommandToServer` fails, the mixin checks
      if the current state still contains the optimistic value. If so, it
      safely rolls back to the initial value.

    - **Non-reentrant by default**: Concurrent dispatches of the same action
      type are prevented. Use `nonReentrantKeyParams()` to allow parallel
      execution for different parameters (e.g., different item IDs).

    - **Optional reload**: Override `reloadFromServer()` to fetch fresh data
      from the server after the command completes (success or failure).


* Added the `OptimisticSync` mixin.

  Use this mixin for **non-blocking** user interactions where you want instant
  UI feedback and automatic synchronization with the server.
  It's non-blocking in the sense that the user can continue performing other
  operations in the same state while synchronization is in progress.
  The mixin handles rapid user interactions gracefully by coalescing requests
  and ensuring eventual consistency.

  This is ideal for toggle buttons (like/unlike, follow/unfollow), sliders,
  switches, or any control where the user might interact multiple times
  before the server responds.

  See file `example/lib/main_optimistic_sync.dart` for an example app
  demonstrating the use of `OptimisticSync` in a like button.

  ```dart
  class ToggleLike extends ReduxAction<AppState>
      with OptimisticSync<AppState, bool> {
    final String itemId;
    ToggleLike(this.itemId);

    // Differentiate by item ID so different items can sync independently.
    Object? optimisticSyncKeyParams() => itemId;

    // The value to apply optimistically (toggle current state).
    bool valueToApply() => !state.items[itemId].isLiked;

    // Apply the value to the state.
    AppState applyOptimisticValueToState(AppState state, bool isLiked)
        => state.copyWith(items: state.items.setLiked(itemId, isLiked));

    // Get the current value from the state.
    bool getValueFromState(AppState state) => state.items[itemId].isLiked;

    // Send the value to the server.
    Future<Object?> sendValueToServer(Object? value) async {
      var response = await api.setLiked(itemId, value as bool);
      return response.liked; // Return server-confirmed value, or null.
    }

    // Apply server response to the state (optional).
    AppState? applyServerResponseToState(AppState state, Object response)
        => state.copyWith(items: state.items.setLiked(itemId, response as bool));
  }
  ```

  ### How it works:

    1. **Optimistic update**: When dispatched, the UI is updated immediately.

    2. **Request coalescing**: If the user interacts again while a request is
       in flight, the new value is applied to the UI but no new request is
       sent yet. The mixin waits for the current request to complete.

    3. **Follow-up requests**: After the request completes, the mixin checks
       if the state value differs from what was sent. If so, it sends a
       follow-up request with the latest value.

    4. **Server response**: When the state finally stabilizes, the server
       response is applied (if provided).

  ### Example scenario:

  User rapidly clicks a like button: Like → Unlike → Like

    1. First click: UI shows "liked", request sent with `true`
    2. Second click: UI shows "unliked", no new request yet (one in flight)
    3. Third click: UI shows "liked", no new request yet
    4. First request completes: Mixin sees state (`true`) matches what was
       sent (`true`), so no follow-up needed
    5. UI remains "liked", server is in sync

  ### Customization:

  Override `onFinish()` to run code after synchronization completes:

  ```dart
  Future<AppState?> onFinish(Object? error) async {
    if (error != null) {
      // Reload from server on error
      var data = await api.loadItem(itemId);
      return state.copyWith(items: state.items.update(itemId, data));
    }
    return null;
  }
  ```

* Added the `OptimisticSyncWithPush` and `ServerPush` mixins.

  Use these mixins together when your app receives server-pushed updates (WebSockets,
  Server-Sent Events, Firebase, etc.) that may modify the same
  state your actions control.

  Read the documentation in their own code to understand how they work.

  **Important:** If your app does NOT receive server-pushed updates, you should
  use the simpler `OptimisticSync` mixin instead.

  See file `example/lib/main_optimistic_sync_with_push.dart` for an example app
  demonstrating the use of `OptimisticSyncWithPush` in a like button.

## 26.1.0

* Updated website documentation in [asyncredux.com](https://asyncredux.com).

* Added the `Fresh` mixin.

  Suppose you want to load from the server the information needed to show a
  `UserProfileScreen`. You can dispatch action `LoadUserProfile` from the
  `initState()` method of your widget:

  ```dart 
  class UserProfileScreen extends StatefulWidget {
    _UserProfileScreenState createState() => _UserProfileScreenState();
  }

  class _UserProfileScreenState extends State<UserProfileScreen> {
    void initState() {
      super.initState();
      store.dispatch(LoadUserProfile()); // Here!
    }

    Widget build(BuildContext context) => ...
  }
  ```

  Now, add `with Fresh` to the `LoadUserProfile` action, which loads the user
  profile:

  ```dart
  class LoadUserProfile extends AppAction with Fresh {

    Future<AppState> reduce() async {
      var profile = await loadUserProfile();
      return state.copy(profile: profile);
    }
  }
  ```           

  To keep the data fresh for one minute, override `freshFor`, which is in
  milliseconds.

  ```dart
  class LoadUserProfile extends AppAction with Fresh {
     int freshFor = 60000; // Here!
     ...
  }
  ```

  Now, if the user leaves the screen and returns in less than a minute, the
  profile will not be loaded again, because it is still fresh. If the user
  returns later, the information is loaded again.

  ### Another example

  Suppose widget `UserAvatar` loads its own information when mounted:

  ```dart
    class UserAvatar extends StatefulWidget {
        final String userId;
        UserAvatar(this.userId);
        _UserAvatarState createState() => _UserAvatarState();
    }
  
    class _UserAvatarState extends State<UserAvatar> {
        void initState() {
          super.initState();
          store.dispatch(LoadUserAvatar(widget.userId)); // Here!
        }
  
        Widget build(BuildContext context) => ...
    }
  ```      

  Now add `with Fresh` to the `LoadUserAvatar` action, which loads the user
  avatar, and also override `freshKeyParams()` so that each different user id
  has its own fresh period:

  ```dart
  class LoadUserAvatar extends AppAction with Fresh {
    final String userId;
    LoadUserAvatar(this.userId);
  
    Object? freshKeyParams() => userId; // Here!
    
    Future<AppState> reduce() async {
      var avatar = await loadUserAvatar(userId);
      return state.copy(avatars: {...state.avatars, userId: avatar});
    }
  }
  ```     

  Now, if the avatar for a given user is shown more than once in the screen, it
  will only be loaded for that user once, effectively deduplicating
  the loading of the same avatar multiple times.

  ### In more detail

  The `Fresh` mixin lets you mark the result of an action as "fresh" for a set
  amount of time. While the result is fresh, repeated dispatches of the same
  action (or of other actions that share the same fresh key) are skipped because
  the current state already has valid data. When the fresh period ends, the
  result becomes "stale" and the next dispatch runs the action again.

  This is useful for actions that load information from a server. You can think
  of the fresh period as the time during which the loaded data is still good to
  use.

  ### Fresh-keys

  By default, the fresh-key is based on the action `runtimeType` and the value
  returned by `freshKeyParams()`. If you need separate fresh periods per id,
  url, or some other field, override `freshKeyParams()`:

  ```dart
  class LoadUserCart extends AppAction with Fresh {
    final String userId;
    LoadUserCart(this.userId);

    // Each different `userId` in action LoadUserCart has its own fresh period.
    Object? freshKeyParams() => userId;
    ...
  }
  ```

  You can also return a tuple if you want the key to depend on more than one
  field:

  ```dart
  // Each different `LoadUserCart`, `userId`, and `cartId` combination has its own fresh period.
  Object? freshKeyParams() => (userId, cartId);
  ```

  The `Fresh` mixin has many other useful features. See the documentation at
  [asyncredux.com](https://asyncredux.com) to learn about `ignoreFresh`,
  `computeFreshKey()`, and more.

* Mixins now warn you when you use incompatible mixins together.

* Now, you can simply use `dispatch(action)` in widgets, instead of
  `context.dispatch(action)`. For example:

  ```dart
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: () {
        dispatch(MyAction()); // Here!
      },
    child: Text('Press me'),
    );
  }
  ```

  The same applies to the other dispatch extension methods like
  `dispatchAndWait()`, `dispatchAll()`, `dispatchAndWaitAll()`,
  and `dispatchSync()`.

  Note this works only when your app has a single StoreProvider, which is
  recommended and almost always true. Otherwise, you need to continue using
  `context.dispatch()` etc.

## 26.0.0

* **BREAKING**: This version requires newer Android tooling (Android Gradle
  Plugin 8.12.1 or higher, Gradle 8.13 or higher, and Kotlin 2.2.0). Projects
  using older Android setups must update their environment before upgrading to
  this release. Workaround: If you want to keep using older Gradle plugins,
  simply add the following to the dependencies in your `pubspec.yaml` file:
  `connectivity_plus: ^6.0.0`.


* You can now use the new `MockBuildContext` to test **connector widgets**
  (smart widgets) that rely on `BuildContext` extensions like `context.state`,
  `context.select()`, `context.dispatch()`, and others.

  This lets you test both state and callbacks without putting the widget in the
  widget tree (regular `test` calls, no need to use `testWidgets`).
  For example:

  ```dart
  // Define your smart widget (connector) using context extensions.
  class MyConnector extends StatelessWidget {
    @override
    Widget build(BuildContext context) {
      return MyWidget(
        name: context.state.name,
        onChangeName: () => context.dispatch(ChangeName('Bob')),
      );
    }
  }
  
  class ChangeName extends ReduxAction<AppState> {
    final String newName;
    ChangeName(this.newName);
    AppState reduce() => state.copy(name: newName);
  }

  // Test the connector.
  test('MyConnector', () {
    // Create a store with the desired state.
    var store = Store<AppState>(initialState: AppState(name: 'John'));

    // Create a mock context and build the widget.
    var context = MockBuildContext(store);
    var widget = MyConnector().build(context) as MyWidget;

    // Test the widget state.
    expect(widget.name, 'John');

    // Test the widget callbacks. 
    widget.onChangeName();
    expect(store.state.name, 'Bob');
  });
  ```                       

  Note, the dumb widget `MyWidget` is a simple widget that takes `name` and
  `onChangeName`. You can test it with normal presentation tests (using
  `testWidgets`) without a store. Just pass the needed values to its
  constructor. For example:

  ```dart
  // Define your dumb widget.
  class MyWidget extends StatelessWidget {
    final String name;
    final VoidCallback onChangeName;
    const MyWidget({required this.name, required this.onChangeName});

    @override
    Widget build(BuildContext context) {
      return TextButton(onPressed: onChangeName, child: Text(name));
    }
  }
       
  // Test it.
  testWidgets('MyWidget', (tester) async {
    bool called = false;
    await tester.pumpWidget(MaterialApp(
      home: MyWidget(name: 'John', onChangeName: () => called = true),
    ));

    expect(find.text('John'), findsOneWidget);
    await tester.tap(find.byType(TextButton));
    expect(called, true);
  });
  ```

* `StoreConnector` is now considered deprecated.
  It will **not** be marked as deprecated and will **never** be removed,
  but you don't need to use it for new code.
  For new code, when you want to implement the smart/dumb widget pattern,
  prefer `BuildContext` extensions to implement the pattern,
  along with `MockBuildContext` for testing, as shown above.

  The goal of `StoreConnector` was to separate dumb widgets from smart widgets
  and let you test the view model without mounting it. Then you could test the
  dumb widget with simple presentation tests.
  `MockBuildContext` gives you the same benefits, because the dumb widget
  itself, when built with a mock context, works as the view model you can
  inspect and use to call callbacks.

  This makes `StoreConnector` unnecessary. `MockBuildContext` is simpler to use
  and avoids extra view model classes and factories.

## 25.6.3

* You can now use context extensions to dispatch actions from the `initState()`
  and `dispose()` methods of a `StatefulWidget`.

  ```dart
  class MyScreen extends StatefulWidget {    
    State<MyScreen> createState() => _MyScreenState();
  }

  class _MyScreenState extends State<MyScreen> {
    
    void initState() {
      super.initState();
      context.dispatch(LoadDataAction());
    }

    void dispose() {
      context.dispatch(CleanupAction());
      super.dispose();
    }

    Widget build(BuildContext context) => Text(context.state.data);
  }
  ```                                            

  Note: For this feature to work, your app must have a single `StoreProvider`
  (that's usually the case).

## 25.6.2

* You can now use the selector extension `context.select((state) => ...)` to
  select only the part of the state you need in your widget, so that your widget
  only rebuilds when that particular part of the state changes. For example:

  ```dart
  var myInfo = context.select((state) => state.myInfo);
  ```                          

  Note you can also access your state directly with `context.state.myInfo`,
  but that will rebuild your widget whenever **any** part of the state changes.
  Using `context.select()` is more efficient because it only rebuilds
  your widget when the selected part of the state changes.

  Suggestion: When creating the first draft of your widget, you may
  use `context.state` just to get started quickly, and then later change it
  to use `context.select()` to optimize the rebuilds.

  If you want to read your state and NOT rebuild your widget when the state
  changes, you can use `context.read()`. For example:

  ```dart
  var myInfo = context.read().myInfo;
  ```

  However, to use `context.select()`, `context.read()`, and `context.state`
  as shown above, you need to define the following extension method in your
  own code (assuming your state class is called `AppState`):

  ```dart  
  extension BuildContextExtension on BuildContext {        
    R select<R>(R Function(AppState state) selector) => getSelect<AppState, R>(selector);    
  }
  ```

  Note, you can also use the other context extension methods like
  `context.dispatch`, `context.isWaiting`, `context.isFailed`,
  `context.exceptionFor`, `context.event`, `context.clearExceptionFor`,
  `context.env`, and much more.

  See
  the: <a href="https://github.com/marcglasberg/async_redux/blob/master/example/lib/main_select.dart">
  Select Example</a>.

* You can now use the event extension `context.event((state) => ...)` to consume
  events from the state. These are one-time notifications used to trigger side
  effects in widgets, such as showing dialogs, clearing text fields, or
  navigating to new screens. Unlike regular state values, events are
  automatically "consumed" (marked as spent) after being read, ensuring they
  only trigger once.

  First, define events in your state class and initialize them as spent:

  ```dart
  class AppState {
    final Evt clearTextEvt;
    final Evt<String> changeTextEvt;

    AppState({required this.clearTextEvt, required this.changeTextEvt});

    static AppState initialState() => AppState(
      clearTextEvt: Evt.spent(),
      changeTextEvt: Evt<String>.spent(),
    );
  }
  ```

  Then, your actions create new events by adding them in the state:

  ```dart          
  // Boolean event.
  class ClearText extends AppAction {    
    AppState reduce() => state.copy(clearTextEvt: Evt());
  }
                
  // Event with a String payload.
  class ChangeText extends AppAction {    
    Future<AppState> reduce() async {
      String newText = await fetchTextFromApi();
      return state.copy(changeTextEvt: Evt<String>(newText));
    }
  }
  ```

  Finally, use `context.event((state) => ...)` to consume events
  in the build method of your widgets:

  ```dart
  bool clearText = context.event((state) => state.clearTextEvt);
  if (clearText) controller.clear();

  String? newText = context.event((state) => state.changeTextEvt);
  if (newText != null) controller.text = newText;
  ```

  To use `context.event()` as shown above, you need to define the following
  extension method in your own code (assuming your state class is called
  `AppState`):

  ```dart
  extension BuildContextExtension on BuildContext {    
    R? event<R>(Evt<R> Function(AppState state) selector) => getEvent<AppState, R>(selector);
  }
  ```

  Important notes:
    - Events are consumed only once. After consumption, they are marked as "
      spent"
      and won't trigger again until a new event is dispatched.
    - Each event can be consumed by **only one widget**. If you need multiple
      widgets to react to the same trigger, use separate events in the state.
    - Initialize events in the state as spent: `Evt.spent()` or
      `Evt<T>.spent()`.
    - For events with **no generic type** (`Evt`): Returns **true** if the event
      was dispatched, or **false** if it was already spent.
    - For events with **a value type** (`Evt<T>`): Returns the **value** if the
      event was dispatched, or **null** if it was already spent.

  See
  the: <a href="https://github.com/marcglasberg/async_redux/blob/master/example/lib/main_event.dart">
  Event Example</a>.

* You can now use the environment extension `context.env` to access the store
  "environment" for dependency injection. This environment is a container for
  injected services that can be accessed from both widgets and actions.

  First, define your environment interface and implementation:

  ```dart
  abstract class Environment {
    ApiService get api;
    AuthService get auth;
  }

  class EnvironmentImpl implements Environment {    
    final ApiService api = ApiServiceImpl();
    final AuthService auth = AuthServiceImpl();
  }
  ```

  Then, provide the environment when creating the store:

  ```dart
  var store = Store<AppState>(
    initialState: AppState.initialState(),
    environment: EnvironmentImpl(),
  );
  ```

  To access the environment in your actions, extend `ReduxAction` to provide
  typed access:

  ```dart
  abstract class Action extends ReduxAction<AppState> {    
    Environment get env => super.env as Environment;
  }
                                       
  // Usage
  class LoadUserAction extends Action {    
    Future<AppState> reduce() async {
      var user = await env.api.getUser();
      return state.copy(user: user);
    }
  }
  ```

  To access the environment in your widgets, define an extension method:

  ```dart
  extension BuildContextExtension on BuildContext {    
    Environment get env => getEnvironment<AppState>() as Environment;
  }
  ```

  Then use it in your widgets:

  ```dart
  Widget build(BuildContext context) {
    final env = context.env;
    // Use env.api, env.auth, etc.
    ...
  }
  ```

  Benefits of using the environment:
    - **Dependency Injection**: Inject services, repositories, and other
      dependencies.
    - **Testability**: Easily swap implementations for testing (mock services,
      test APIs, etc.).
    - **Clean Architecture**: Keep your actions and widgets decoupled from
      concrete implementations.

  See
  the: <a href="https://github.com/marcglasberg/async_redux/blob/master/example/lib/main_dependency_injection.dart">
  Environment Example</a>.

## 25.4.0

* Added `Store.disposeProp(key)` and `Action.disposeProp(key)` methods to
  dispose and remove Futures/Timers/Streams that were previously set
  using `setProp()`.
  See [Streams and Timers](https://asyncredux.com/flutter/miscellaneous/streams-and-timers/).

## 25.3.1

* In tests, you can now use `store.dispatchAndWaitAllActions`. It first
  dispatches an `action`, and then it waits until ALL current actions in
  progress finish dispatching. In other words, it helps make sure that the
  app state "settled" before you check the state.

  ```dart
  await store.dispatchAndWaitAllActions(MyAction());
  ```

* Some internal properties used by the provided mixins are now tied to the
  `Store` so that they reset when the store is recreated. This is useful to make
  sure tests are not affected by previous tests. For example, if you dispatch an
  action that has some throttle, then recreate the store for another test, you
  can dispatch the same action again without waiting for the throttle to expire.
  You can also manually delete all those properties by calling
  `store.internalMixinProps.clear()`.

* If you are running tests, you can change `store.forceInternetOnOffSimulation`
  to simulate the internet connection as ON or OFF for the provided mixins
  `CheckInternet`, `AbortWhenNoInternet`, and `UnlimitedRetryCheckInternet`:

  ```dart           
  // There is internet
  store.forceInternetOnOffSimulation = () => false;
  
  // There is no internet
  store.forceInternetOnOffSimulation = () => false;
  
  // Uses the real internet connection status (default).
  store.forceInternetOnOffSimulation = () => null;
  ```

## 25.1.1

* The `Throttle` action mixin now has an `ignoreThrottle` parameter, which
  allows you to ignore the throttle period for a specific action. This is useful
  when you want to bypass the throttle for certain actions, while still applying
  it to others. For example:

  ```dart
  class MyAction extends ReduxAction<AppState> with Throttle {
     final bool force;
     MyAction({this.force = false});  
     bool get ignoreThrottle => force; // Here!   
     ...
  }
  ```

* The `Throttle` action mixin now has a `removeLockOnError` parameter, which
  removes the lock when an error occurs. This is useful when you want to allow
  a failed action to run again within the throttle period. For example:

  ```dart
  class MyAction extends ReduxAction<AppState> with Throttle {
     bool removeLockOnError = true; // Here!
     ...
  }
  ```

* If your app uses AsyncRedux and your server
  uses [Serverpod](https://serverpod.dev/), you can add the Dart-only core
  package https://pub.dev/packages/async_redux_core to your server side.
  Now, if you throw a `UserException` in your backend code, that exception will
  automatically be thrown in the frontend. As long as the Serverpod cloud
  function is called inside an action, AsyncRedux will display the
  exception message to the user in a dialog (or other UI element that you can
  customize). Note: This can also be used
  with [package i18n_extension_core](https://pub.dartlang.org/packages/i18n_extension_core)
  to make sure the error message gets translated to the user's language.
  For example: `UserException('The password you typed is invalid'.i18n);` in the
  backend, will reach the frontend already translated as
  `UserException('La contraseña que ingresaste no es válida')` if the user
  device is in Spanish.

  Setup: For all this to work in Serverpod, after you import `async_redux_core`
  in the `pubspec.yaml` file of the server project, you must add the
  `UserException` class to your `generator.yaml` file, in its `extraClasses`
  section:

  ```yaml  
  type: server
  ...
  
    extraClasses:
      - package:async_redux_core/async_redux_core.dart:UserException
  ```  

  Note: AsyncRedux also works with [Celest](https://celest.dev/) since 22.1.0.

## 25.0.0

* **BREAKING**: The action's `wrapReduce` method now returns `FutureOr<St?>`
  instead of returning `FutureOr<St?> Function()`
  This breaking change is unlikely to affect you in any way, because the
  `wrapReduce` is an advanced feature mostly used to implement action mixins,
  like `Retry` and `Debounce`.


* You can now use the `Debounce` action mixin.
  Debouncing delays the execution of a function until after a certain period
  of inactivity. Each time the debounced function is called, the period of
  inactivity (or wait time) is reset.

  The function will only execute after it stops being called for the duration
  of the wait time. Debouncing is useful in situations where you want to
  ensure that a function is not called too frequently and only runs after
  some “quiet time.”

  For example, it’s commonly used for handling input validation in text fields,
  where you might not want to validate the input every time the user presses
  a key, but rather after they've stopped typing for a certain amount of time.

  The `debounce` value is given in milliseconds, and the default is 333
  milliseconds (1/3 of a second). You can override this default:

  ```dart
  class MyAction extends ReduxAction<AppState> with Debounce {
     final int debounce = 1000; // Here!
     ...
  }
  ```

  ### Advanced debounce usage

  The debounce is, by default, based on the action `runtimeType`. This means
  it will reset the debounce period when another action of the same
  runtimeType was is dispatched within the debounce period. In other words,
  the runtimeType is the "lock". If you want to debounce based on a different
  lock, you can override the `lockBuilder` method. For example, here
  we debounce two different actions based on the same lock:

  ```dart
  class MyAction1 extends ReduxAction<AppState> with Debounce {
     Object? lockBuilder() => 'myLock';
     ...
  }
  
  class MyAction2 extends ReduxAction<AppState> with Debounce {
     Object? lockBuilder() => 'myLock';
     ...
  }
  ```

  Another example is to debounce based on some field of the action:

  ```dart
  class MyAction extends ReduxAction<AppState> with Debounce {
     final String lock;
     MyAction(this.lock);
     Object? lockBuilder() => lock;
     ...
  }
  ```

  See
  the [Documentation](https://asyncredux.com/flutter/advanced-actions/action-mixins#debounce).


* You can now use the `Throttle` action mixin.
  Throttling ensures the action will be dispatched at most once in the
  specified throttle period. In other words, it prevents the action from
  running too frequently.

  If an action is dispatched multiple times within a throttle period, it will
  only execute the first time, and the others will be aborted. After the
  throttle period has passed, the action will be allowed to execute again,
  which will reset the throttle period.

  If you use the action to load information, the throttle period may be
  considered as the time the loaded information is "fresh". After the
  throttle period, the information is considered "stale" and the action will
  be allowed to load the information again.

  For example, if you are using a `StatefulWidget` that needs to load some
  information, you can dispatch the loading action when widget is created,
  and specify a throttle period so that it doesn't load the information again
  too often.

  If you are using a `StoreConnector`, you can use the `onInit` parameter:

  ```dart
  class MyScreenConnector extends StatelessWidget {
    Widget build(BuildContext context) => StoreConnector<AppState, _Vm>(
      vm: () => _Factory(),
      onInit: _onInit, // Here!
      builder: (context, vm) {
        return MyScreenConnector(
          information: vm.information,
          ...
        ),
      );
  
    void _onInit(Store<AppState> store) {
      store.dispatch(LoadAction());
    }
  }
  ```

  and then:

  ```dart
  class LoadAction extends ReduxAction<AppState> with Throttle {
  
    final int throttle = 5000;
  
    Future<AppState?> reduce() async {
      var information = await loadInformation();
      return state.copy(information: information);
    }
  }
  ```

  The `throttle` is given in milliseconds, and the default is 1000
  milliseconds (1 second). You can override this default:

  ```dart
  class MyAction extends ReduxAction<AppState> with Throttle {
     final int throttle = 500; // Here!
     ...
  }
  ```

  ### Advanced throttle usage

  The throttle is, by default, based on the action `runtimeType`. This means
  it will throttle an action if another action of the same runtimeType was
  previously dispatched within the throttle period. In other words, the
  runtimeType is the "lock". If you want to throttle based on a different
  lock, you can override the `lockBuilder` method. For example, here
  we throttle two different actions based on the same lock:

  ```dart
  class MyAction1 extends ReduxAction<AppState> with Throttle {
     Object? lockBuilder() => 'myLock';
     ...
  }
  
  class MyAction2 extends ReduxAction<AppState> with Throttle {
     Object? lockBuilder() => 'myLock';
     ...
  }
  ```

  Another example is to throttle based on some field of the action:

  ```dart
  class MyAction extends ReduxAction<AppState> with Throttle {
     final String lock;
     MyAction(this.lock);
     Object? lockBuilder() => lock;
     ...
  }
  ```   

  See
  the [Documentation](https://asyncredux.com/flutter/advanced-actions/action-mixins#throttle).

## 24.0.7

* Added some missing params to `MockStore` constructor.

## 24.0.6

* Fixed translation typo bug.

## 24.0.2

* `LocalPersist` and `LocalJsonPersist` now allow you to define the base
  directory by
  setting the `useBaseDirectory` static field. The default is, as before, the
  application's documents directory. Other options are the cache directory
  (`LocalPersist.useAppCacheDir`), the downloads directory
  (`LocalPersist.useAppDownloadsDir`), or any other custom directory
  (`LocalPersist.useCustomBaseDirectory`).

## 23.2.0

* You can now use the `UnlimitedRetryCheckInternet` to check if there is
  internet when you
  run some action that needs it. If there is no internet, the action will abort
  silently
  and then retried unlimited times, until there is internet. It will also retry
  if there
  is internet but the action failed.


* You can provide a `CloudSync` object to the store constructor. It's similar to
  the `Persistor`, but can be used to synchronize the state of the application
  with the server. This is experimental.


* Fixed `isWaiting()` for checking multiple actions and when state doesn't
  change.

## 23.1.1

* New: AsyncRedux website at https://asyncredux.com

* New: [AsyncRedux for React](https://www.npmjs.com/package/async-redux-react)

## 23.0.2

* Fixed `isWaiting()` when action fails.

## 23.0.1

* Fixed `disposeProps`.

## 23.0.0

* Now using `connectivity_plus: 6.0.3` or up.

## 22.5.0

* You can now use `dispatchAll()` and `dispatchAndWaitAll()` to dispatch
  multiple actions
  in parallel. For example:

  ```dart   
  class BuyAndSell extends Action {
    Future<AppState> reduce() async {
       
      await dispatchAndWaitAll([
        BuyAction('IBM'), 
        SellAction('TSLA')
      ]);
  
      return state.copy(message: 'New cash balance is ${state.cash}');
    }
  }
  ```  

## 22.4.9

* For those who use `flutter_hooks`, you can now use the
  new https://pub.dev/packages/flutter_hooks_async_redux package
  to add Redux to flutter_hooks.

## 22.3.0

* In the `reduce` method of your actions you can now access the _initial state_
  of the action, by using the `initialState` getter. In other words, you have
  access to a copy of the state as it was when the action was first dispatched.
  This is useful when you need to calculate some value asynchronously, and then
  you only want to apply the result to the state if that value hasn't changed in
  the meantime. For example:

  ```dart
  class MyAction extends ReduxAction<AppState> {
    Future<AppState> reduce() async {
      var newValue = await someAsyncStuff();
      if (state.value == initialState.value) return state.copyWith(value: newValue);
      else return null;
    }
  }
  ```   

## 22.1.0

* You can now use `var isWaiting = context.isWaiting(MyAction)` to check if an
  async action of the given type is currently being processed. You can then use
  this
  boolean to show a loading spinner in your widget.
  Note: Inside your `VmFactory` you can also use
  `isWaiting: isWaiting(MyAction)`. See
  the <a href="https://github.com/marcglasberg/async_redux/blob/master/example/lib/main_show_spinner.dart">
  Show Spinner Example</a>.


* You can now use `var isFailed = context.isFailed(MyAction)` to check if an
  action of the given type has thrown an `UserException`. You can then use this
  boolean to show an error message.
  You can also get the exception with
  `var exception = context.exceptionFor(MyAction)` to
  use its error message, and clear the exception with
  `context.clearExceptionFor(MyAction)`.
  Note: Inside your `VmFactory` you can also use `isFailed: isFailed(MyAction)`
  etc. See
  the <a href="https://github.com/marcglasberg/async_redux/blob/master/example/lib/main_show_error_dialog.dart">
  Show Error Dialog Example</a>.


* You can add **mixins** to your actions, to accomplish common tasks:

    - `CheckInternet` ensures actions only run with internet, otherwise an error
      dialog
      prompts users to check their connection:

      ```dart
      class LoadText extends ReduxAction<AppState> with CheckInternet {
          
      Future<String> reduce() async {
          var response = await http.get('http://numbersapi.com/42');
          ...      
      }}
      ```

    - `NoDialog` can be added to `CheckInternet` so that no dialog is opened.
      Instead, you can display some information in your widgets:

      ```dart
      class LoadText extends Action with CheckInternet, NoDialog { ... }
      
      if (context.isFailed(LoadText)) Text('No Internet connection');
      ```

    - `AbortWhenNoInternet` aborts the action silently (without showing any
      dialogs)
      if there is no internet connection.

    - `NonReentrant` prevents reentrant actions, so that when you dispatch an
      action
      that's already running it gets aborted (no errors are shown).

    - `Retry` retries the action a few times with exponential backoff, if it
      fails.
      Add `UnlimitedRetries` to retry the action indefinitely:

      ```dart
      class LoadText extends ReduxAction<AppState> with Retry, UnlimitedRetries, NonReentrant { 
      ```

  Other mixins will be provided in the future, for Throttling, Debouncing and
  Caching.


* Some features of the `async_redux` package are now available in a standalone
  Dart-only core package: https://pub.dev/packages/async_redux_core. You may use
  that core package when you are developing a Dart server (backend)
  with [Celest](https://celest.dev/), or when developing your own Dart-only
  package that does not depend on Flutter.
  Note: For the moment, the core package simply contains the `UserException`,
  and nothing else.
  If you now import `async_redux_core` in your Celest server code and throw an
  `UserException` there, the exception message will automatically be shown in a
  dialog to the user in your client app (if you use the `UserExceptionDialog`
  feature).

  > **For Flutter applications nothing changes.**
  > You don't need to import the core package directly.
  > You should continue to use this async_redux package, which already exports
  > the code that's now in the core package.

* You can now access the store inside of widgets, and have your widgets rebuild
  when the state changes, by using `context.state` and `context.dispatch` etc.
  This is only useful when you want to access the store state, and dispatch
  actions directly inside your widgets, instead of using the `StoreConnector` (dumb
  widget / smart widget pattern). For example:

  ```dart
  // Read state (will rebuild when the state changes) 
  var myInfo = context.state.myInfo;
  
  // Dispatch action
  context.dispatch(MyAction());
  
  // Use isWaiting to show a spinner
  if (context.isWaiting(MyAction)) return CircularProgressIndicator();
  
  // Use isFailed to show an error message
  if (context.isFailed(MyAction)) return Text('Loading failed');
                                                                   
  // Use exceptionFor to get the error message from the exception
  if (context.isFailed(MyAction)) return Text(context.exceptionFor(MyAction).message);
  
  // Use clearExceptionFor to clear the error
  context.clearExceptionFor(MyAction);
  ```      

  However, to use `context.state` as shown above, you need to define the
  following extension method in your own code (assuming your state class is
  called `AppState`):

  ```dart  
  extension BuildContextExtension on BuildContext {
     AppState get state => getState<AppState>();       
  }
  ```     

  See
  the: <a href="https://github.com/marcglasberg/async_redux/blob/master/example/lib/store_connector_examples/main_extension_vs_store_connector.dart">
  Connector vs Provider Example</a>.


* You can now get and set properties in the `Store` using the `prop` and
  `setProp` methods.
  These methods are available in `Store`, in `ReduxAction`, and in `VmFactory`.
  They can be used to save global values, but scoped to the store.
  For example, you could save timers, streams or futures used by actions:

  ```dart  
  setProp("timer", Timer(Duration(seconds: 1), () => print("tick")));
  var timer = prop<Timer>("timer");
  timer.cancel();
  ```   

  You can later use `store.disposeProps` to stop, close or ignore, all stream
  related objects, timers and futures, saved as props in the store. It will also
  remove them from there.

## 22.0.0

* **BREAKING**: `StoreConnector.model` was removed, after being deprecated
  for a long time. Please, use the `vm` parameter instead. See classes
  `VmFactory` and `Vm`.

* **BREAKING**: `ReduxAction.reduceWithState()` was removed, after being
  deprecated for a long time.

* **BREAKING**: `StoreProvider.of` was removed. See `context.state` and
  `context.dispatch` etc, in version 22.1.0 above.

* **BREAKING**: The `UserException` class was modified so that it was
  possible to move it to the `async_redux_core`. If your use of `UserException`
  was limited to specifying the error message, then you don't need to change
  anything:
  `throw UserException('Error message')` will continue to work as before.
  However, for other more advanced features you will have to read the
  `UserException`
  documentation and adapt. In the new public API of `UserException` you can now
  specify a `message`, `reason`, `code`, `errorText` and `ifOpenDialog` in the
  constructor, and then you can use methods `addCallbacks`, `addCause`,
  `addProps`,
  `withErrorText` and `noDialog` to add more information:

  ```dart
  throw UserException('Invalid number', reason: 'Must be less than 42')
     .addCallbacks(onOk: () => print('OK'), onCancel: () => print('CANCEL'))
     .addCause(FormatException('Invalid input'))
     .addProps({'number': 42}))                                                  
     .withErrorText('Type a smaller number')
     .noDialog;
  ```                  

  Note the `code` parameter can only be a number now. If you were using a
  different type,
  for example enums, you can now include it in the props, like
  so: `throw UserException('').addProps({'code': myError.invalidInput}).` or you
  can even
  create an extension method which allows you to
  write `throw UserException('').withCode(myError.invalidInput).`
  However, please read the new `UserException` documentation to learn about the
  recommended way to use `code` to define the text of the error messages, and
  even easily
  translate them to the user language by using
  the [i18n_extension](https://pub.dev/packages/i18n_extension) translations
  package.

* To test the view-model generated by a `VmFactory`, you can now use the static
  method `Vm.createFrom(store, factory)`. The method will return the view-model,
  which you
  can use to inspect the view-model properties directly, or call any of the
  view-model
  callbacks. Example:

  ```dart
  var store = Store(initialState: User("Mary"));
  var vm = Vm.createFrom(store, MyFactory());
  
  // Checking a view-model property.    
  expect(vm.user.name, "Mary");
  
  // Calling a view-model callback and waiting for the action to finish.  
  vm.onChangeNameTo("Bill"); // Dispatches SetNameAction("Bill").
  await store.waitActionType(SetNameAction);
  expect(store.state.name, "Bill");    
  
  // Calling a view-model callback and waiting for the state to change.
  vm.onChangeNameTo("Bill"); // Dispatches SetNameAction("Bill").
  await store.waitCondition((state) => state.name == "Bill");
  expect(store.state.name, "Bill");
  ```

* DEPRECATION WARNING: While the `StoreTester` is a powerful tool with advanced
  features
  that are beneficial for the most complex testing scenarios, for **almost all
  tests**
  it's now recommended to use the `Store` directly. This approach involves
  waiting for an
  action to complete its dispatch process or for the store state to meet a
  certain
  condition. After this, you can verify the current state or action using the
  new
  methods `store.dispatchAndWait`, `store.waitCondition`,
  `store.waitActionCondition`,
  `store.waitAllActions`, `store.waitActionType`, `store.waitAllActionTypes`,
  and `store.waitAnyActionTypeFinishes`. For example:

  ```dart
  // Wait for some action to dispatch and check the state. 
  await store.dispatchAndWait(MyAction());
  expect(store.state.name, 'John')
  
  // Wait for some action to dispatch, and check for errors in the action status.
  var status = await dispatchAndWait(MyAction());
  expect(status.originalError, isA<UserException>());
  
  // Dispatches two actions in SERIES (one after the other).
  await dispatchAndWait(SomeAsyncAction());
  await dispatchAndWait(AnotherAsyncAction());
  
  // Dispatches two actions in PARALLEL and wait for their TYPES.
  expect(store.state.portfolio, ['TSLA']);
  dispatch(BuyAction('IBM'));
  dispatch(SellAction('TSLA'));
  await store.waitAllActionTypes([BuyAction, SellAction]);
  expect(store.state.portfolio, ['IBM']);
  
  // Dispatches two actions in PARALLEL and wait for them.
  let action1 = BuyAction('IBM');
  let action2 = BuyAction('TSLA');
  dispatch(action1);
  dispatch(action2);
  await store.waitAllActions([action1, action2]);
  expect(store.state.portfolio.containsAll('IBM', 'TSLA'), isFalse);
  
  // Wait until no actions are in progress.
  dispatch(BuyStock('IBM'));
  dispatch(BuyStock('TSLA'));  
  await waitAllActions([]);                 
  expect(state.stocks, ['IBM', 'TSLA']);
  
  // Wait for some action of a given type.
  dispatch(ChangeNameAction());
  var action = store.waitActionType(ChangeNameAction);
  expect(action, isA<ChangeNameAction>());
  expect(action.status.isCompleteOk, isTrue);
  expect(store.state.name, 'Bill');
  
  // Wait until any action of the given types finishes dispatching.
  dispatch(BuyOrSellAction());   
  var action = store.waitAnyActionTypeFinishes([BuyAction, SellAction]);  
  expect(store.state.portfolio.contains('IBM'), isTrue);
  
  // Wait for some state condition.
  expect(store.state.name, 'John')               
  dispatch(ChangeNameAction("Bill"));
  var action = await store.waitCondition((state) => state.name == "Bill");
  expect(action, isA<ChangeNameAction>());
  expect(store.state.name, 'Bill');  
  ```                          

  Note the `StoreTester` will NOT be removed, now or in the future. It's just
  not the
  recommended
  way to test the store anymore.

## 21.7.1

* DEPRECATION WARNING:
    - Replace `action.isFinished` with `action.status.isCompletedOk`
    - Replace `action.status.isBeforeDone` with
      `action.status.hasFinishedMethodBefore`
    - Replace `action.status.isReduceDone` with
      `action.status.hasFinishedMethodReduce`
    - Replace `action.status.isAfterDone` with
      `action.status.hasFinishedMethodAfter`
    - Replace `action.status.isFinished` with `action.status.isCompletedOk`


* The `action.status` now has a few more values:
    - `isCompleted` if the action has completed executing, either with or
      without errors.
    - `isCompletedOk` if the action has completed with no errors.
    - `isCompletedFailed` if the action has completed with errors.
    - `originalError` Holds the error thrown by the action's before/reduce
      methods, if
      any.
    - `wrappedError` Holds the error thrown by the action, after it was
      processed by the
      action's `wrapError` and the `globalWrapError`.

## 21.6.0

* DEPRECATION WARNING: The `wrapError` parameter of the `Store` constructor is
  now
  deprecated in
  favor of the `globalWrapError` parameter. The reason for this deprecation is
  that the
  new `GlobalWrapError` works in the same way as the action's
  `ReduxAction.wrapError`,
  while `WrapError` does not. The difference is that when `WrapError` returns
  `null`, the
  original
  error is not modified, while with `GlobalWrapError` returning `null` will
  instead
  disable the
  error. In other words, where your old `WrapError` returned `null`, your new
  `GlobalWrapError`
  should return the original `error`:

  ```
  // WrapError (deprecated):
  Object? wrap(error, stackTrace, action) {
     if (error is MyException) return null; // Keep the error unaltered.
     else return processError(error);
  }
  
  // GlobalWrapError:
  Object? wrap( error, stackTrace, action) {
     if (error is MyException) return error; // Keep the error unaltered.
     else return processError(error);
  }
  ```
  Also note, `GlobalWrapError` is more powerful because it can disable the
  error,
  whereas `WrapError` cannot.

* Throwing an error in the action's `wrapError` or in the `GlobalWrapError` was
  disallowed (you needed to make sure it never happened). Now, it's allowed. If instead of
  RETURNING
  an error
  you THROW an error inside these wrappers, AsyncRedux will catch it and use it
  instead
  the original
  error. In other words, returning an error or throwing an error from inside the
  wrappers
  now has
  the same effect. However, it is still recommended to return the error rather
  than
  throwing it.

## 21.5.0

* DEPRECATION WARNING: Method `dispatchAsync` was renamed to `dispatchAndWait`.
  The old
  name is
  still available, but deprecated and will be removed. The new name is more
  descriptive of
  what the
  method does, and the fact that `dispatchAndWait` can be used to dispatch both
  sync and
  async
  actions. The only difference between `dispatchAndWait` and `dispatch` is that
  `dispatchAndWait`
  returns a `Future` which can be awaited to know when the action is finished.

## 21.1.1

* `await StoreTester.dispatchAndWait(action)` dispatches an action, and then
  waits until
  it
  finishes. This is the same as
  doing: `storeTester.dispatch(action); await storeTester.wait(action);`.

## 21.0.2

* Flutter 3.16.0 compatible.

## 20.0.2

* Fixed `WrapReduce` (which may be used to wrap the reducer to allow for some
  pre- or
  post-processing) to avoid async reducers to be called twice.

## 20.0.0

* Flutter 3.10.0 and Dart 3.0.0

## 19.0.2

* Docs improvement.

## 19.0.1

* Flutter 3.7.5, Dart 2.19.2, fast_immutable_collections: 9.0.0.

* **BREAKING**: The `Action.wrapError(error, stackTrace)` method now also
  gets the
  stacktrace
  instead of just the error. If your code breaks, just add the extra parameter,
  like so:
  `Object wrapError(error) => ...` turns into
  `Object wrapError(error, _) => ...`

<br>

* **BREAKING**: When a `Persistor` is provided to the Store, it now considers
  the
  `initialState` is already persisted. Before this change, it considered nothing
  was
  persisted. Note: Before you create the store, you are allowed to call the
  `Persistor`
  methods
  directly: `Persistor.saveInitialState()`, `readState()` and `deleteState()`.
  However, after you create the store, please don't call those methods yourself
  anymore.
  If you do it, AsyncRedux cannot keep track of which state was persisted. After
  store
  creation,
  if necessary, you should use the corresponding methods
  `Store.saveInitialStateInPersistence()`,
  `Store.readStateFromPersistence()` and `Store.deleteStateFromPersistence()`.
  These
  methods let
  AsyncRedux keep track of the persisted state, so that it's able to call
  `Persistor.persistDifference()` with the appropriate parameters.

<br>

* Method `Store.getLastPersistedStateFromPersistor()` returns the state that was
  last persisted to the local persistence. It's unlikely you will use this
  method yourself.

<br>

* **BREAKING**: The factory declaration used to have two type parameters, but
  now it
  has three:
  `class Factory extends VmFactory<AppState, MyConnector, MyViewModel>`
  With that change, you can now reference the view-model inside the Factory
  methods, by
  using
  the `vm` getter. Example:
    ```
    ViewModel fromStore() =>
      ViewModel(
        value: _calculateValue(),
        onTap: _onTap);
    }  
    
    void _onTap() => dispatch(SaveValueAction(vm.value)); // Use the value from the vm.
    ```

  Note 1: You can only use the `vm` getter after the `fromStore()` method is
  called, which
  means
  you cannot reference the `vm` inside of the `fromStore()` method itself. If
  you do that,
  you'll get a `StoreException`. You also cannot use the `vm` getter if the
  view-model is
  null.

  Note 2: To reduce boilerplate, and not having to pass the `AppState` type
  parameter
  whenever you
  create a Factory, I recommend you define a base Factory, like so:
    ```
    abstract class BaseFactory<T extends Widget?, Model extends Vm> extends VmFactory<AppState, T, Model> {
        BaseFactory([T? connector]) : super(connector);
    }
    ```

* Added class LocalJsonPersist to help persist the state as pure Json.

## 18.0.2

* Fixed small bug when persistor is paused before being used once.

## 18.0.0

* Version bump of dependencies.

## 17.0.1

* Fixed issue with the StoreConnector.shouldUpdateModel method when the widget
  updates.

## 17.0.0

* The `StateObserver.observe()` method signature changed to include an `error`
  parameter:
  ```
  void observe(
     ReduxAction<St> action,
     St stateIni,
     St stateEnd,
     Object? error,
     int dispatchCount,
     );
  ```

  The state-observers are now also called when the action reducer complete with
  a error.
  In this case, the `error` object will not be null. This makes it easier to use
  state-observers
  for metrics. Please, see the documentation for the recommended clean-code way
  to do
  this.

## 16.1.0

* Added another cache function, for 2 states and 3 parameters:
  `cache2states_3params`.

## 16.0.0

* **BREAKING**: Async `reduce()` methods (those that return Futures) are now
  called
  synchronously (in the same microtask of their dispatch), just like a regular
  async
  function is.
  In other words, now dispatching a sync action works just the same as calling a
  sync
  function,
  and dispatching an async action works just the same as calling an async
  function.

  ```
  // Example: The below code will print: "BEFORE a1 f1 AFTER a2 f2"  
  
  print('BEFORE');
  dispatch(MyAsyncAction());
  asyncFunction();
  print('AFTER');     
          
  class MyAsyncAction extends ReduxAction<AppState> {
     Future<AppState?> reduce() async {
        print('a1');
        await microtask;
        print('a2');
        return state;
        }  
  }
  
  Future<void> asyncFunction() async {
     print('f1');
     await Future.microtask((){});
     print('f2');     
     } 

  ```  

  Before version `16.0.0`, the `reduce()` method was called in a later
  microtask. Please
  note, the
  async `reduce()` methods continue to return and apply the state in a later
  microtask (this did
  not change).

  The above breaking change is unlikely to affect you in any way, but if you
  want the old behavior, just add `await microtask;` to the first line of your
  `reduce()` method.

<br>

* **BREAKING**: When your reducer is async (i.e., returns `Future<AppState>`)
  you must
  make sure
  you **do not return a completed future**, meaning all execution paths of the
  reducer
  must pass
  through at least one `await` keyword. In other words, don't return a Future if
  you don't
  need it.
  If your reducer has no `await`s, you must return `AppState?` instead of
  `Future<AppState?>`, or
  add `await microtask;` to the start of your reducer, or return `null`. For
  example:

  ```dart 
  // These are right:
  AppState? reduce() { return state; }
  AppState? reduce() { someFunc(); return state; }
  Future<AppState?> reduce() async { await someFuture(); return state; }
  Future<AppState?> reduce() async { await microtask; return state; }
  Future<AppState?> reduce() async { if (state.someBool) return await calculation(); return null; }
  
  // But these are wrong:
  Future<AppState?> reduce() async { return state; }
  Future<AppState?> reduce() async { someFunc(); return state; }
  Future<AppState?> reduce() async { if (state.someBool) return await calculation(); return state; }
  ```

  If you don't follow this rule, AsyncRedux may seem to work ok, but will
  eventually misbehave.

  It's generally easy to make sure you are not returning a completed future.
  In the rare case your reducer function is very complex, and you are unsure
  that all code paths pass through an `await`, just
  add `assertUncompletedFuture();` at the very END of your `reduce`
  method, right before the `return`. If you do that, an error will be shown in
  the console if the `reduce` method ever returns a completed future.

  If you're an advanced user interested in the details, check the
  <a href="https://github.com/marcglasberg/async_redux/blob/master/test/sync_async_test.dart">
  sync/async tests</a>.

<br>

* When the `Event` class was created, Flutter did not have another class with
  that name.
  Now there is. For this reason, a typedef now allows you to use `Evt` instead.
  If you need, you can hide one of them, by importing AsyncRedux like this:

  ```dart
  import 'package:async_redux/async_redux.dart' hide Event;
  ```
  or

  ```dart
  import 'package:async_redux/async_redux.dart' hide Evt;  
  ```

## 15.0.0

* Flutter 3.0 support.

## 14.1.4

* `NavigateAction.popUntilRouteName()` can print the routes (for debugging).

## 14.1.2

* Better stacktrace for wrapped errors in actions.

## 14.1.1

* The store persistor can now be paused and resumed, with methods
  `store.pausePersistor()`,
  `store.persistAndPausePersistor()` and `store.resumePersistor()`. This may be
  used
  together with
  the app lifecycle, to prevent a persistence process to start when the app is
  being shut
  down. For
  example:

  ```     
  child: StoreProvider<AppState>(
  store: store,
    child: AppLifecycleManager( // Add this widget here to capture lifecycle events.
      child: MaterialApp( 
  ...     
  
  class AppLifecycleManager extends StatefulWidget {
    final Widget child;
    const AppLifecycleManager({Key? key, required this.child}) : super(key: key);  
    _AppLifecycleManagerState createState() => _AppLifecycleManagerState();
  }
  
  class _AppLifecycleManagerState extends State<AppLifecycleManager> with WidgetsBindingObserver {
  
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }
  
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    store.dispatch(ProcessLifecycleChange_Action(lifecycle));
  }
  
  Widget build(BuildContext context) => widget.child;
  }

  class ProcessLifecycleChangeAction extends ReduxAction<AppState> {
     final AppLifecycleState lifecycle;
     ProcessLifecycleChangeAction(this.lifecycle);

     Future<AppState?> reduce() async {
       if (lifecycle == AppLifecycleState.resumed || lifecycle == AppLifecycleState.inactive) {
         store.resumePersistor();  
       } else if (lifecycle == AppLifecycleState.paused || lifecycle == AppLifecycleState.detached) {
         store.persistAndPausePersistor();
       } else
         throw AssertionError(lifecycle);

       return null;
     }
   }
  ```  

* When logging out of the app, you can call `store.deletePersistedState()` to
  ask the
  persistor to
  delete the state from disk.

* **BREAKING**: This is a very minor change, unlikely to affect you. The
  signature for
  the `Action.wrapError` method has changed from `Object? wrapError(error)`
  to `Object? wrapError(Object error)`. If you get an error when you upgrade,
  you can fix
  it by
  changing the method that broke into `Object? wrapError(dynamic error)`.

* **BREAKING**: Context is now nullable for these StoreConnector methods:
  ```
  void onInitialBuildCallback(BuildContext? context, Store<St> store, Model viewModel);
  void onDidChangeCallback(BuildContext? context, Store<St> store, Model viewModel);
  void onWillChangeCallback(BuildContext? context, Store<St> store, Model previousVm, Model newVm);
  ```   

## 13.3.1

* Version bump of dependencies.

## 13.2.2

* Version bump of dependencies.

## 13.2.1

* Fixed `MockStore.dispatchAsync()` and `MockStore.dispatchSync()` methods.
  Note: `dispatchAsync` was later renamed to `dispatchAndWait`.

## 13.2.0

* `delay` parameter for `WaitAction.add()` and `WaitAction.remove()` methods.

## 13.1.0

* Added missing `dispatchSync` and `dispatchAsync` to `StoreTester`.
  Note: `dispatchAsync` was later renamed to `dispatchAndWait`.

## 13.0.6

* Added missing `dispatchSync` to `VmFactory`.

## 13.0.5

* Sometimes, the store state is such that it's not possible to create a
  view-model. In
  those cases,
  the `fromStore()` method in the `Factory` can now return a `null` view-model.
  In that
  case,
  the `builder()` method in the `StoreConnector` can detect that the view-model
  is `null`,
  and then
  return some widget that does not depend on the view-model. For example:

  ```
  return StoreConnector<AppState, ViewModel?>(
    vm: () => Factory(this),
    builder: (BuildContext context, ViewModel? vm) {
      return (vm == null)
        ? Text("The user is not logged in")
        : MyHomePage(user: vm.user)
  
  ...              
         
  class Factory extends VmFactory<AppState, MyHomePageConnector, ViewModel> {   
  ViewModel? fromStore() {
    return (store.state.user == null)
        ? null
        : ViewModel(user: store.state.user)
  
  ...
  
  class ViewModel extends Vm {
    final User user;  
    ViewModel({required this.user}) : super(equals: [user]);
  ```

## 13.0.4

* `dispatch` can be used to dispatch both sync and async actions. It returns a
  `FutureOr`.
  You can
  await the result or not, as desired.

* `dispatchAsync` can also be used to dispatch both sync and async actions. But
  it always
  returns a
  `Future` (not a `FutureOr`). Use this only when you explicitly need a
  `Future`, for
  example, when
  working with the `RefreshIndicator` widget. Note: `dispatchAsync` was later
  renamed
  to `dispatchAndWait`.

* `dispatchSync` allows you to dispatch SYNC actions only. In that case,
  `dispatchSync(action)` is
  exactly the same as `dispatch(action)`. However, if your action is ASYNC,
  `dispatchSync`
  will
  throw an error. Use this only when you need to make sure an action is sync (meaning it
  impacts the
  store state immediately when it returns). This is not very common. Important:
  An action
  is sync if
  and only if both its `before` and `reduce` methods are sync. If any or both
  these
  methods return a
  Future, then the action is async and will throw an error when used with
  `dispatchSync`.

* `StoreTester.getConnectorTester` helps test `StoreConnector`s methods, such as
  `onInit`,
  `onDispose` and `onWillChange`. For example, suppose you have a
  `StoreConnector` which
  dispatches `SomeAction` on its `onInit`. You could test it like this:

  ``` 
  class MyConnector extends StatelessWidget { 
     Widget build(BuildContext context) => StoreConnector<AppState, Vm>(
        vm: () => _Factory(), 
        onInit: _onInit, 
        builder: (context, vm) { ... } 
     } 
  
  void _onInit(Store<AppState> store) => store.dispatch(SomeAction()); 
  } 
  
  var storeTester = StoreTester(...); 
  var connectorTester = storeTester.getConnectorTester(MyConnector()); 
  connectorTester.runOnInit(); 
  var info = await tester.waitUntil(SomeAction);  
  ```
  For more information, see section **Testing the StoreConnector** in the
  README.md file.

* Fix: `UserExceptionDialog` now shows all `UserException`s. It was discarding
  some of
  them under
  some circumstances, in a regression created in version 4.0.4.

* In the `Store` constructor you can now set `maxErrorsQueued` to control the
  maximum
  number of
  errors the `UserExceptionDialog` error-queue can hold. Default is `10`.

* `ConsoleActionObserver` is now provided to print action details to the
  console.

* `WaitAction.toString()` now returns a better description.

## 12.0.4

* `NavigateAction.toString()` now returns a better description, like
  `Action NavigateAction.pop()`.

* Fixed `NavigateAction.popUntilRouteName` and
  `NavigateAction.pushNamedAndRemoveAll` to
  return the
  correct `.type`.

* Added section `Dependency Injection` in README.md.

## 12.0.3

* Improved error messages when the reducer returns an invalid type.

* New `StoreTester` methods: `waitUntilAll()` and `waitUntilAllGetLast()`.

* Passing an environment to the store, to help with dependency injection:
  `Store(environment: ...)`

## 12.0.0

* **BREAKING**: Improved state typing for some `Store` parameters. You will
  now have to use `Persistor<AppState>` instead of `Persistor`, and `WrapError<AppState>`
  instead of `WrapError` etc.

* Global `Store(wrapReduce: ...)`. You may now globally wrap the reducer to
  allow for some
  pre or
  post-processing. Note: if the action also have a wrapReduce method, this
  global wrapper
  will be
  called AFTER (it will wrap the action's wrapper which wraps the action's
  reducer).

* Downgraded dev_dependencies `test: ^1.16.0`

## 11.0.1

* You can now provide callbacks `onOk` and `onCancel` to an `UserException`.
  This allows
  you to
  dispatch actions when the user dismisses the error dialog. When using the
  default `UserExceptionDialog`: (i) if only `onOk` is provided, it will be
  called when
  the dialog
  is dismissed, no matter how. (ii) If both `onOk` and `onCancel` are provided,
  then
  `onOk` will be
  called only when the OK button is pressed, while `onCancel` will be called
  when the
  dialog is
  dismissed by any other means.

## 11.0.0

* **BREAKING**: The `dispatchFuture` function is not necessary anymore. Just
  rename it
  to `dispatch`, since now the `dispatch` function always returns a future, and
  you can
  await it or
  not, as desired.

* **BREAKING**: `ReduxAction.hasFinished()` has been deprecated. It should be
  renamed to `isFinished`.

* The `dispatch` function now returns an `ActionStatus`. Usually you will
  discard this
  info, but you
  may use it to know if the action completed with no errors. For example,
  suppose a
  `SaveAction`
  looks like this:

  ```                                      
  class SaveAction extends ReduxAction<AppState> {      
    Future<AppState> reduce() async {
	  bool isSaved = await saveMyInfo(); 
      if (!isSaved) throw UserException("Save failed.");	 
	  ...
    }
  }
  ```

  Then, when you save some info, you want to leave the current screen if and
  only if the
  save
  process succeeded:

  ```
  var status = await dispatch(SaveAction(info));
  if (status.isFinished) dispatch(NavigateAction.pop()); // Or: Navigator.pop(context) 
  ```              

## 10.0.1

* **BREAKING**: The new `UserExceptionDialog.useLocalContext` parameter now
  allows the `UserExceptionDialog` to be put in the `builder` parameter of the
  `MaterialApp` widget. Even if you use this dialog, it is unlikely this will be a
  breaking change for you. But if it is, and your error dialog now has problems, simply
  make `useLocalContext: true` to return to the old behavior.

* **BREAKING**: `StoreConnector` parameters `onInitialBuild`, `onDidChange`
  and `onWillChange` now also get the context and the store. For example, where
  you previously
  had `onInitialBuild(vm) {...}` now you have
  `onInitialBuild(context, store, vm) {...}`.

## 9.0.9

* LocalPersist `saveJson()` and `loadJson()` methods.

## 9.0.8

* FIC and weak-map version bump.

## 9.0.7

* NNBD improvements.
* FIC version bump.

## 9.0.1

* Downgrade to file: ^6.0.0 to improve compatibility.

## 9.0.0

* Nullsafe.

## 8.0.0

* Uses nullsafe dependencies (it's not yet itself nullsafe).

* **BREAKING**: Cache functions (for memoization) have been renamed and extended.

## 7.0.2

* LocalPersist: Better handling of mock file-systems.

## 7.0.1

* **BREAKING**:

  Now the `vm` parameter in the `StoreConnector` is a function that creates a
  `VmFactory` (instead
  of being a `VmFactory` object itself).

  So, to upgrade, you just need to provide this:

  ```
  vm: () => MyFactory(this),
  ```

  Instead of this:

  ```                
  // Deprecated.
  vm: MyFactory(this), 
  ```

  Now the `StoreConnector` will create a `VmFactory` every time it needs a
  view-model. The
  Factory
  will have access to:

    1) `state` getter: The state the store was holding when the factory and the
       view-model
       were
       created. This state is final inside the factory.

    2) `currentState()` method: The current (most recent) store state. This will
       return
       the current
       state the store holds at the time the method is called.

* New store parameter `immutableCollectionEquality` lets you override the
  equality used
  for
  immutable collections from
  the <a href="https://pub.dev/packages/fast_immutable_collections">
  fast_immutable_collections</a> package.

## 6.0.3

* StoreTester.dispatchState ().

## 6.0.2

* VmFactory.getAndRemoveFirstError ().

## 6.0.1

* `NavigateAction` now closely follows the `Navigator` api:  `push()`,
  `pop()`, `popAndPushNamed()`, `pushNamed()`, `pushReplacement()`,
  `pushAndRemoveUntil()`,
  `replace()`, `replaceRouteBelow()`, `pushReplacementNamed()`,
  `pushNamedAndRemoveUntil()`,
  `pushNamedAndRemoveAll()`, `popUntil()`, `removeRoute()`,
  `removeRouteBelow()`,
  `popUntilRouteName()` and `popUntilRoute()`.

## 1.0.0

* Initial commit: 2019/Aug05
