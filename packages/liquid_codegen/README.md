# liquid_codegen

Optional **YAML → typed `LiquidEvent`** generator for
[`liquid_analytics`](https://pub.dev/packages/liquid_analytics). Compatible with the hand-written
sealed-class API — no `build_runner`, no annotations at runtime.

## Install (dev dependency)

```yaml
dev_dependencies:
  liquid_codegen: ^0.1.0
```

## YAML schema

```yaml
# events.yaml
doc: Checkout and marketing events for the shop app.
events:
  checkout_started:
    category: analytics          # optional, default analytics
    properties:
      cart_value: double         # required
      is_gift: bool?             # optional (trailing ?)
  marketing_ping:
    category: marketing
    properties:
      campaign: String
  app_opened:                    # no properties
```

## Generate

```bash
dart run liquid_codegen -i events.yaml -o lib/analytics/events.g.dart
```

## Use

```dart
import 'package:liquid_analytics/liquid_analytics.dart';
import 'analytics/events.g.dart';

liquid.log(const CheckoutStarted(cartValue: 42, isGift: true));
```

Generated classes are plain `LiquidEvent` subclasses — same as writing them by
hand.
