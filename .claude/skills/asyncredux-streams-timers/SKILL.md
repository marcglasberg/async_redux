---
name: asyncredux-streams-timers
description: Own AsyncRedux streams and timers in store props, dispatch updates from callbacks, and bind start/stop to the Flutter lifecycle.
---

# Manage streams and timers

Keep stream subscriptions and timers in store props, outside immutable state.
Start them in an action or store-scoped service. Each tick or received value
dispatches a fresh action that updates state. Route stream errors through the
app's error handling and ignore updates from subscriptions that are no longer current
when teardown and callbacks can overlap.

Use a stable prop key and dispose any previous resource before replacing it.
Create a stop action using `await disposeProp(key)`. At store teardown, call
`await disposeProps()` inside a cleanup action to release remaining resources,
before calling `store.shutdown()`. Props are private to the store; access them
through action methods, which reject an old storeId. A rejected `setProp`
cleans up a supplied timer/subscription/sink/future before throwing. For regular server polling,
prefer the `Polling` mixin.

Disposal removes selected props immediately and awaits subscription cancellation
and consumer closing. All selected cleanups are attempted; handle errors from the
returned Future. Stored Futures are ignored, not awaited. Await the cleanup action
with `dispatchAndWait` before shutting down the store.

`store.reset(..., initialState: ...)` removes all props, cleans up recognized
resources, awaits subscription/consumer cleanup, and stops old polling. The reset
action can initialize props for the new session. Callbacks using an action's dispatch helper retain the old
storeId and throw `StoreResetException` after reset. Detached callbacks must
handle that exception themselves. Direct calls to `store.dispatch` do not preserve
the originating action's storeId. Reset cannot cancel arbitrary asynchronous
work, and old actions skip `after()`; use local `try/finally` for local resources.

For a screen-scoped resource, pass start and stop callbacks already bound to the
store to a stateful widget. Invoke them from `initState` and `dispose`. This avoids
an inherited-widget lookup during disposal. Test both callbacks by pumping the
screen, then replacing it.

## References

- [Streams and timers](https://asyncredux.com/flutter/miscellaneous/streams-and-timers)
- [Testing widget lifecycle](https://asyncredux.com/flutter/testing/testing-oninit-ondispose)
- [Control mixins](https://asyncredux.com/flutter/advanced-actions/control-mixins)
