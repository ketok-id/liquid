import 'package:liquid_analytics/liquid_analytics.dart';

/// Typed shop events used by the example app.
///
/// These are hand-written to show the sealed-class style API. The same shape
/// can be generated with `liquid_codegen` from YAML.

/// User opened the product detail screen.
class ProductViewed extends LiquidEvent {
  /// Creates a product view event.
  const ProductViewed({required this.sku, required this.productName});

  /// Catalog SKU.
  final String sku;

  /// Display name.
  final String productName;

  @override
  String get name => 'product_viewed';

  @override
  Map<String, Object?> get properties => {
        'sku': sku,
        'product_name': productName,
      };
}

/// User added a product to the cart.
class ProductAdded extends LiquidEvent {
  /// Creates an add-to-cart event.
  const ProductAdded({required this.sku, required this.price});

  /// Catalog SKU.
  final String sku;

  /// Unit price.
  final double price;

  @override
  String get name => 'product_added';

  @override
  Map<String, Object?> get properties => {
        'sku': sku,
        'price': price,
      };
}

/// Checkout started with a cart total.
class CheckoutStarted extends LiquidEvent {
  /// Creates a checkout event.
  const CheckoutStarted({required this.cartValue, this.itemCount = 1});

  /// Total cart value.
  final double cartValue;

  /// Number of line items.
  final int itemCount;

  @override
  String get name => 'checkout_started';

  @override
  Map<String, Object?> get properties => {
        'cart_value': cartValue,
        'item_count': itemCount,
      };
}

/// Marketing attribution ping (gated by marketing consent).
class PromoTapped extends LiquidEvent {
  /// Creates a promo event.
  const PromoTapped({required this.campaign});

  /// Campaign id.
  final String campaign;

  @override
  String get name => 'promo_tapped';

  @override
  ConsentCategory get category => ConsentCategory.marketing;

  @override
  Map<String, Object?> get properties => {'campaign': campaign};
}
