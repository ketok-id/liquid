# Changelog

## 0.2.0

- Initial release. `LiquidGoRouterObserver` and `LiquidGoRouterBinding` moved
  here from `liquid_analytics_ui` 0.1.x so that package no longer depends on
  `go_router`.

  Migration: add `liquid_go_router` to your dependencies and change the import
  from `package:liquid_analytics_ui/liquid_analytics_ui.dart` to
  `package:liquid_go_router/liquid_go_router.dart`. The classes are otherwise
  unchanged.
