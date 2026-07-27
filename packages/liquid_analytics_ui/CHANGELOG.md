# Changelog

## 0.1.1

- Now requires `liquid_analytics` ^0.1.1, which fixes two correctness bugs in
  the core: consent is re-checked when the delivery queue drains (a revoked
  grant could previously still ship queued events, even after a restart), and
  event order is preserved when middleware is asynchronous.
- Add an `example/` with the consent banner, inspector and screen tracking.

## 0.1.0

- Initial release of `liquid_analytics_ui` (consent widgets, inspector, GoRouter helpers).
- Published under this name because `liquid_ui` is already taken on pub.dev.
