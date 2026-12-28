import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import 'access.dart';

/// Google Play subscriptions. The two products must exist in Play Console.
class Billing extends ChangeNotifier {
  Billing(this._access) {
    _updates = _play.purchaseStream.listen(_onPurchases, onError: (Object e) => debugPrint('Purchases: $e'));
    unawaited(refresh());
  }

  static const monthly = 'delear_pro_monthly', yearly = 'delear_pro_yearly';
  static const _ids = {monthly, yearly};
  final Access _access;
  final _play = InAppPurchase.instance;
  late final StreamSubscription<List<PurchaseDetails>> _updates;

  List<ProductDetails> products = const [];
  bool busy = false;

  /// Something to tell the user, or null.
  String? message;

  /// Asks Google Play what is on sale and what this user already has.
  Future<void> refresh() async {
    try {
      if (!await _play.isAvailable()) return;
      final found = await _play.queryProductDetails(_ids);
      products = [...found.productDetails]..sort((a, b) => a.rawPrice.compareTo(b.rawPrice));
      final past = await _play.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>().queryPastPurchases();
      // Play lists only live subscriptions, so an empty list means none.
      if (past.error == null) {
        await _access.setPro(past.pastPurchases.any((p) => _ids.contains(p.productID) && p.status != PurchaseStatus.pending));
        for (final p in past.pastPurchases) {
          if (p.pendingCompletePurchase) await _play.completePurchase(p);
        }
      }
    } catch (e) {
      debugPrint('Google Play is unavailable: $e');
    }
    notifyListeners();
  }

  Future<void> buy(ProductDetails p) async {
    busy = true;
    message = null;
    notifyListeners();
    try {
      if (!await _play.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: p))) _stop('Google Play could not start the purchase.');
    } catch (e) {
      debugPrint('Purchase failed: $e');
      _stop('Google Play could not start the purchase. Please try again.');
    }
  }

  void _stop([String? text]) {
    busy = false;
    message = text;
    notifyListeners();
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    if (list.isEmpty) return _stop();
    for (final p in list) {
      switch (p.status) {
        case PurchaseStatus.pending:
          _stop('Your payment is being processed. Pro starts as soon as Google Play confirms it.');
        case PurchaseStatus.purchased || PurchaseStatus.restored:
          if (_ids.contains(p.productID)) await _access.setPro(true);
          _stop();
        case PurchaseStatus.error:
          debugPrint('Purchase error: ${p.error}');
          _stop('The payment did not go through. You have not been charged by Delear.');
        case PurchaseStatus.canceled:
          _stop();
      }
      // Google refunds purchases that are never acknowledged.
      if (p.pendingCompletePurchase) await _play.completePurchase(p);
    }
  }

  @override
  void dispose() {
    _updates.cancel();
    super.dispose();
  }
}
