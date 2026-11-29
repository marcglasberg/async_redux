## Unreleased

* Update `sequential_deadlock` for Sequential's new `(runtimeType, parameters)`
  default and explicit `computeSequentialKey` sharing. Different default action
  types no longer trigger false deadlock errors. Preserve checks for older APIs.
  `missing_key_params` also recognizes `computeSequentialKey` overrides.

* Extend `select_collection_literal` to reject provably fresh SDK lazy iterable
  results. Unknown receivers and custom overrides are not reported. The check uses
  resolved SDK methods and known construction sites, not internal class names.
  Existing collections and results converted to FIC are not reported as lazy.

* `select_collection_literal` is an error enabled by default for immediate Dart
  List, Set, and Map selector results, including nonliteral values,
  constants, constructors, `.toList()`, and selector tear-offs. FIC results such as
  `[a, b].lock` and other Iterable implementations are accepted. No nested
  collection inspection is performed.
* `prefer_immutable_collections` is now an error enabled by default. Users allowing
  Dart collections through StoreOptions must disable these rules separately.

* Remove `internet_simulation_in_production` for AsyncRedux 31. The internet mixins
  no longer expose the `internetOnOffSimulation` getter that this rule checked.
* Remove view-model rules and fixes (`vm_field_not_in_equals` and
  `vm_create_from_reused_factory`) for AsyncRedux 31. Remove checks specific to
  `VmFactory`, `ModelObserver` and `context.getState()`. Keep checks for custom
  whole-state getters and the current context APIs.

## 1.2.0

* New `missing_state_class` lint, with a quick fix that adds `@stateClass`.

## 1.1.0

* New `async_mixin_in_sync_action` lint.

## 1.0.2

* Initial release of lint rules and quick fixes.
