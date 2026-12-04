import 'package:flutter_riverpod/flutter_riverpod.dart';

/// واجهة الإعلانات. المرحلة القادمة: تنفيذ AdMob وتبديل المزوّد أدناه.
abstract class AdsService {
  Future<void> initialize();
  bool get adsEnabled;
}

class NoopAdsService implements AdsService {
  @override
  Future<void> initialize() async {}

  @override
  bool get adsEnabled => false;
}

final adsServiceProvider = Provider<AdsService>((ref) => NoopAdsService());
