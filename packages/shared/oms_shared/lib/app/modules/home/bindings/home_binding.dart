import 'package:getxify/getxify.dart';

import '../../../data/repositories/home_repository.dart';
import '../controllers/home_controller.dart';
import '../../orders/controllers/order_summary_controller.dart';
import '../../market/controllers/companies_controller.dart';
import '../../quote/controllers/historical_volume_controller.dart';
import '../../market/controllers/live_index_controller.dart';
import '../../market/controllers/market_index_controller.dart';
import '../../auth/controllers/password_reset_controller.dart';

class HomeBinding extends Binding {
  @override
  void dependencies() {
    // Always replace HomeController (no fenix): with fenix: true, getxify kept
    // the factory across logout -> login and skipped adding it to the new
    // Home's GetDependencyScope, leaving the previous user's HomeController
    // (userInfo, balance, orders, favourites, sockets) alive for the next user.
    Get.lazyReplace<HomeController>(
      () => HomeController(homeRepository: Get.find()),
      fenix: false,
    );
    //লাইভ ইনডেক্স কন্ট্রোলারকে permanent করে দেওয়া হলো, যেন ট্যাব পাল্টালে ডিসপোজ না হয়
    if (!Get.isRegistered<LiveIndexController>()) {
      Get.put<LiveIndexController>(LiveIndexController(), permanent: true);
    }
    Get.lazyReplace<PasswordResetController>(
      () => PasswordResetController(Get.find()),
      fenix: false,
    );
    Get.lazyPut<CompaniesController>(() => CompaniesController(), fenix: true);
    // Register HistoricalVolumeController with dependency injection
    Get.lazyPut<HistoricalVolumeController>(
      () => HistoricalVolumeController(repository: Get.find<HomeRepository>()),
    );
    Get.lazyPut<MarketIndexController>(
      () => MarketIndexController(Get.find<HomeRepository>()),
    );
    Get.lazyReplace<OrderSummaryController>(
      () => OrderSummaryController(),
      fenix: false,
    );
  }
}
