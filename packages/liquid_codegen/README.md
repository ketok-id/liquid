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

### Default values

An optional property is left out of `properties` when it is `null`. Give it a
default to send that value instead, for example when existing dashboards
expect every event to carry the key:

```yaml
events:
  bid_placed:
    properties:
      coupon: String? = '-'      # shorthand
      item_count:                # map form, same result
        type: int?
        default: 0
```

```dart
@override
Map<String, Object?> get properties => {
      'coupon': coupon ?? '-',
      'item_count': itemCount ?? 0,
    };
```

Defaults are supported for `String`, `int`, `double`, `num` and `bool`, and
only on nullable types, since a default replaces `null`. The value must match
the type: quote string defaults (`'-'`, not `-`), and an int default on a
`double` is emitted as a double (`0.0`).

Use the map form for a string default that contains `#` or `: `. In the
shorthand, YAML reads ` #` as the start of a comment and `: ` as a mapping
separator before the generator ever sees the value, so `String? = 'a #b'`
arrives as `String? = 'a` and fails to parse.

## Generate

```bash
dart run liquid_codegen:generate -i events.yaml -o lib/analytics/events.g.dart
```

## Use

```dart
import 'package:liquid_analytics/liquid_analytics.dart';
import 'analytics/events.g.dart';

liquid.log(const CheckoutStarted(cartValue: 42, isGift: true));
```

Generated classes are plain `LiquidEvent` subclasses — same as writing them by
hand.
