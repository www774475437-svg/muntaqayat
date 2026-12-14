import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'cloud.dart';

/// «منتقيات+» paid inside the store (Google Play and the App Store): monthly ($1.99) or yearly ($11.99).
/// What the store says is written on the reader's own record as `paid` {store, id, until, at}:
/// he counts as a subscriber until that day, and each renewal the store reports moves it on.
class Pay extends ChangeNotifier {
  Pay._();
  static final i = Pay._();

  /// The same name in both stores.
  static const monthly = 'muntaqayat_plus_monthly';
  static const yearly = 'muntaqayat_plus_yearly';

  bool ready = false, busy = false;
  final products = <String, ProductDetails>{};
  ProductDetails? get product => products[monthly] ?? products[yearly];
  String error = '';
  StreamSubscription<List<PurchaseDetails>>? _sub;

  bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS));
  String priceOf(String id) => products[id]?.price ?? '';

  /// Listens to the store from the start (a renewal or a purchase finished while the app was closed arrives here),
  /// and reads the product's price in the reader's currency.
  Future<void> start() async {
    if (!supported || _sub != null) return;
    try {
      final s = InAppPurchase.instance;
      _sub = s.purchaseStream.listen(_onPurchases, onError: (_) {});
      if (!await s.isAvailable()) return;
      final r = await s.queryProductDetails({monthly, yearly});
      for (final p in r.productDetails) {
        products[p.id] = p;
      }
      ready = products.isNotEmpty;
      notifyListeners();
      // a reader who paid: the store tells again what is still running
      if (Cloud.i.signedIn && Cloud.i.profile['paid'] is Map) await s.restorePurchases();
    } catch (_) {}
  }

  Future<String?> buy(String id) async {
    if (!supported) return 'الاشتراك من داخل التطبيق في الجوال.';
    if (!Cloud.i.signedIn) return 'ادخل بحسابك أولاً ليُحفظ اشتراكك فيه.';
    if (products[id] == null) {
      await start();
      if (products[id] == null) return 'تعذّر الوصول إلى المتجر الآن. حاول بعد قليل.';
    }
    busy = true;
    error = '';
    notifyListeners();
    try {
      final ok = await InAppPurchase.instance.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: products[id]!, applicationUserName: Cloud.i.uid));
      if (!ok) {
        busy = false;
        notifyListeners();
        return 'لم يبدأ الدفع. حاول ثانية.';
      }
      return null;
    } catch (_) {
      busy = false;
      notifyListeners();
      return 'تعذّر بدء الدفع.';
    }
  }

  Future<void> restore() async {
    if (!supported) return;
    busy = true;
    notifyListeners();
    try {
      await InAppPurchase.instance.restorePurchases();
    } catch (_) {}
    Future.delayed(const Duration(seconds: 6), () {
      busy = false;
      notifyListeners();
    });
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      if (p.productID != monthly && p.productID != yearly) continue;
      final days = p.productID == yearly ? 368 : 32;
      if (p.status == PurchaseStatus.purchased || p.status == PurchaseStatus.restored) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final at = int.tryParse(p.transactionDate ?? '') ?? now;
        // the App Store gives every month's renewal with its own date; Google Play gives only what is running now
        final until = (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS)
            ? at + days * 86400000
            : (p.status == PurchaseStatus.purchased ? now + days * 86400000 : now + 4 * 86400000);
        await Cloud.i.setPaid((defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS) ? 'apple' : 'google', p.purchaseID ?? '', until, fresh: p.status == PurchaseStatus.purchased, plan: p.productID);
      } else if (p.status == PurchaseStatus.error) {
        error = p.error?.message ?? 'تعذّر الدفع';
      }
      if (p.pendingCompletePurchase) {
        try {
          await InAppPurchase.instance.completePurchase(p);
        } catch (_) {}
      }
      busy = false;
    }
    notifyListeners();
  }
}
