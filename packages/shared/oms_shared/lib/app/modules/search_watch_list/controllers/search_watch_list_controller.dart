import 'package:material_ui/material_ui.dart';

import '../../../data/models/response/market_model.dart';
import '../../../core/utils/helpers/log_helper.dart';
import '../../home/controllers/home_controller.dart';

import 'package:getxify/getxify.dart';

class SearchWatchListController extends GetxController {
  HomeController _homeController = Get.find<HomeController>();

  /// Follows the live HomeController: logout deletes it and login puts a new
  /// one, while this controller can outlive it.
  HomeController get homeController =>
      _homeController = HomeController.live ?? _homeController;
  final TextEditingController textController = TextEditingController();

  List<MarketModel> allItems = [];
  var filteredItems = <MarketModel>[];
  String? selectSector;

  @override
  void onInit() {
    super.onInit();
    allItems.addAll(homeController.marketList);
    filteredItems = List.from(allItems);
    selectSector = homeController.filtersSectorList.firstOrNull;
    textController.addListener(_onTextChanged);
    update();
  }

  void _onTextChanged() {
    search(textController.text);
  }

  @override
  void onClose() {
    textController.removeListener(_onTextChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      textController.dispose();
    });
    super.onClose();
  }

  void search(String query) {
    if (query.isEmpty) {
      filteredItems = allItems;
    } else {
      filteredItems = allItems
          .where(
            (item) => (item.filterName ?? "").toLowerCase().contains(
              query.toLowerCase(),
            ),
          )
          .toList();
    }
    update();
  }

  /// Closes the search and opens Details (tab 1) on [item], like the global
  /// search. It used to open tab 0 (Market) and threw on a row without an
  /// order-book id, so the tap did nothing.
  void openDetails(MarketModel item) {
    final orderBook = item.orderBook;
    if (orderBook == null) {
      printLog('search watch list: ${item.shortName} has no order book id');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    Get.back();
    homeController.goBottomNabBarPage(1, orderBook, selectedMarket: item);
  }

  void searchSector(String query) {
    selectSector = query;
    if (query == 'All') {
      filteredItems = allItems;
    } else {
      filteredItems = allItems
          .where(
            (item) =>
                (item.sector ?? "").toLowerCase().contains(query.toLowerCase()),
          )
          .toList();
    }
    update();
  }
}
