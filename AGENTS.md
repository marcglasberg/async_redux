# async_redux

## Formatting

- Lines are at most 90 columns. Format with `dart format`, which reads `page_width: 90`
  from `analysis_options.yaml` (or pass `--page-width=90` explicitly).
- Most existing files in `lib/` and `test/` are not `dart format` output yet. Format the
  files you create, but don't reformat whole existing files without asking, because
  that creates large diffs. In existing files, wrap your changes at 90 columns by hand.
- `async_redux_lints/` is fully formatted, so run `dart format lib test` there freely.

## Access

- You can access the local code of projects `async_redux`, `async_redux_lints`, and
  `asyncredux.com` but do not ever access code of other projects.

## The docs

- The root `README.md` file is an overview, not detailed docs. Avoid adding more
  information to it. If it becomes stale because of breaking changes, fix it, but keep
  the current level of detail. New features and complete details go into
  the `asyncredux.com` website. Details about lint rules go
  into `async_redux/async_redux_lints/README.md` instead.

## Changelog

- Describe only public API changes and behavior relevant to package users.
- Do not include added tests, BDD scenarios, or implementation details.
