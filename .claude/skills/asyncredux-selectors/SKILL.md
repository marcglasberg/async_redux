---
name: asyncredux-selectors
description: Write pure AsyncRedux selectors, share them between actions and widgets, and memoize expensive derived data.
---

# Write and cache selectors

Keep selectors pure and read from the state argument. Call shared selectors with
current `state` in actions and inside the widget's top-level `context.select`. If
a widget-specific selector helper calls `context.select` itself, invoke that helper
directly from `build`. Avoid nesting subscriptions.

Memoize expensive derived results by keying on the smallest immutable inputs.
Choose a `cache...` helper for the number of state inputs and parameters. Hoist the
cache outside the selector invocation and return immutable results.

```dart
import 'package:async_redux/async_redux.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';

final _filterNames = cache1state_1param(
  (IList<String> names) => (String prefix) =>
      names.where((name) => name.startsWith(prefix)).toIList(),
);

IList<String> namesStartingWith(IList<String> names, String prefix) =>
    _filterNames(names)(prefix);
```

Pass an immutable list that retains its identity while unchanged. For a widget that
renders the result, call the selector inside `context.select` with the list from the
state argument.

Selectors compare results with their own `==`. By default, returning a Dart List,
Set, or Map throws; use IList, ISet, or IMap instead, or a record for several fields.
`[st.name, st.counter].lock` is valid. Only the direct result is checked: objects,
record fields, and collection elements are not inspected. Other Iterable types are
allowed, but a fresh lazy iterable normally compares by identity. Convert it to a
FIC collection when content equality is needed. The `select_collection_literal`
lint rejects provably fresh SDK lazy results too. It leaves ambiguous receivers
and custom overrides alone. Fresh results cause extra rebuilds on selector
reevaluation after store notifications, not automatically on every display frame.

`StoreOptions(forbidDartCollections: false)` allows ordinary collections without
changing equality. Disable `select_collection_literal` and, for state fields,
`prefer_immutable_collections` separately if opting out.

## References

- [Widget selectors](https://asyncredux.com/flutter/miscellaneous/widget-selectors)
- [Action selectors](https://asyncredux.com/flutter/advanced-actions/action-selectors)
- [Cached selectors](https://asyncredux.com/flutter/miscellaneous/cached-selectors)
