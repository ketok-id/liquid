# Contributing

## Setup

```bash
flutter pub get
dart pub global activate melos 7.8.2   # if `melos` is not on PATH
dart run melos run ci
```

Use Flutter **3.41.9** (matches CI) when possible.

## Layout

| Path | Purpose |
|---|---|
| `packages/liquid_analytics` | Core library |
| `packages/liquid_*` | Provider adapters and DX packages |
| `examples/liquid_example` | Runnable demo |
| `.github/workflows/ci.yml` | Format, analyze, test |

## Pull requests

1. Keep commits short; do not add co-author trailers unless required by your org.
2. Run `dart run melos run ci` before pushing.
3. Prefer pure, unit-tested mappers for new adapters (see `liquid_firebase`).
4. No emoji in docs or UI copy.

## New adapter checklist

1. Package under `packages/liquid_<provider>` with `resolution: workspace`
2. Pure property/event mapper + thin sink
3. Unit tests without a live project
4. Package README with message mapping table
5. Root README package table + workspace entry
