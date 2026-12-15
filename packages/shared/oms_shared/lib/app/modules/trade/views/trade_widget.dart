import '../../../core/values/storage.dart';
import '../../../data/services/socket_db_service.dart';
import '../../../data/services/storage_service.dart';
import '../../../global_widgets/custom_app_bar.dart';
import '../../../global_widgets/custom_drawer.dart';
import '../../../global_widgets/visible_get_builder.dart';
import '../../home/controllers/home_controller.dart';
import '../../portfolio/controllers/position_controller.dart';

import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';

import '../../../global_widgets/appbar_right_search_tap.dart';
import '../../../global_widgets/exchange/exchange_switcher.dart';
import '../../../global_widgets/select_instrument_empty_state.dart';
import '../../../data/services/exchange_service.dart';
import 'local_widgets/trade_client_code_widget.dart';
import 'local_widgets/bank_percentage_widget.dart';
import 'local_widgets/market_depth_sticky_delegate.dart';
import 'local_widgets/trade_guide_sheet.dart';
import 'local_widgets/trade_order_bar.dart';
import 'local_widgets/trade_order_form.dart';

class TradeWidget extends StatefulWidget {
  const TradeWidget({super.key});

  @override
  State<TradeWidget> createState() => _TradeWidgetState();
}

class _TradeWidgetState extends State<TradeWidget> {
  /// Advanced options open; shared by the form and the bottom bar (which
  /// opens it when type / validity is missing).
  final _advancedOpen = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    // Ensure PositionController is connected so TradeClientCodeWidget always
    // shows live saleable quantity even when Trade is opened before Portfolio.
    if (StorageService.readSync<String>(StorageConstants.token) != null &&
        Get.isRegistered<WebSocketService>()) {
      final posCon = Get.isRegistered<PositionController>()
          ? Get.find<PositionController>()
          : Get.put(PositionController());
      if (!posCon.isInitialized) {
        posCon.initializePosition();
      }
      if (Get.isRegistered<HomeController>()) {
        final homeCon = Get.find<HomeController>();
        if (!homeCon.isOrderConfirmConnected &&
            !homeCon.isLoadingUserOrder &&
            (homeCon.userOrder.data?.isEmpty ?? true) &&
            homeCon.userOrderList.isEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!homeCon.isClosed && !homeCon.isOrderConfirmConnected) {
              homeCon.getUserOrder();
            }
          });
        }
      }
    }
  }

  @override
  void dispose() {
    _advancedOpen.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // মেইন GetBuilder - শুধুমাত্র নতুন স্টক সিলেক্ট হলে পুরো পেজ রেন্ডার হবে
    return GetBuilder<HomeController>(
      id: 'trade_root',
      builder: (homeCon) {
        return Scaffold(
          drawer: const CustomDrawer(),
          appBar: CustomAppBar(
            isBackButtonIcon: true,
            backButtonOnClick: () {
              FocusManager.instance.primaryFocus?.unfocus();
              homeCon.changeCurrentIndex(0);
            },
            titleText: homeCon.marketData.shortName ?? '',
            right: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // DSE | CSE; shows only for houses on both exchanges.
                const ExchangeSwitcher(scope: ExchangeScope.quoteTrade),
                const SizedBox(width: 2),
                Tooltip(
                  message: 'How to trade',
                  child: InkWell(
                    key: const Key('trade_appbar_guide_button'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: TradeGuideSheet.open,
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        Icons.help_outline_rounded,
                        size: 19,
                        color: Theme.of(context).iconTheme.color,
                      ),
                    ),
                  ),
                ),
                // Search icon: the picked stock opens in Details. Tapping the
                // stock name (BankPercentageWidget) searches and stays here.
                const AppbarRightSearchTapWidget(targetIndex: 1),
              ],
            ),
          ),
          // Order value + Buy / Sell, always visible under the form.
          bottomNavigationBar: homeCon.marketData.orderBook == null
              ? null
              : TradeOrderBar(advancedOpen: _advancedOpen),
          body: homeCon.marketData.orderBook == null
              ? const SelectInstrumentEmptyState(targetIndex: 5)
              : GestureDetector(
                  onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
                  behavior: HitTestBehavior.translucent,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                    child: CustomScrollView(
                      physics: const BouncingScrollPhysics(),
                      slivers: [
                        // ==========================================
                        //  TOP SECTION
                        // ==========================================
                        SliverToBoxAdapter(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.start,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const TradeClientCodeWidget(),
                              const SizedBox(height: 4),
                              // শুধুমাত্র সকেটের রিয়েল-টাইম ডেটা আসলে এটি আপডেট হবে
                              VisibleGetBuilder<HomeController>(
                                id: 'trade_ticker_data',
                                builder: (tickerCon) => BankPercentageWidget(
                                  homeController: tickerCon,
                                ),
                              ),
                              const SizedBox(height: 4),
                            ],
                          ),
                        ),

                        // ==========================================
                        //  STICKY MARKET DEPTH SECTION
                        // ==========================================
                        VisibleGetBuilder<HomeController>(
                          id: 'market_depth',
                          builder: (depthCon) {
                            return SliverPersistentHeader(
                              pinned: true,
                              delegate: MarketDepthStickyDelegate(
                                homeController: depthCon,
                                backgroundColor: Theme.of(context)
                                    .scaffoldBackgroundColor,
                              ),
                            );
                          },
                        ),

                        // ==========================================
                        //  BOTTOM FORM SECTION
                        // ==========================================
                        SliverToBoxAdapter(
                          child: TradeOrderForm(
                            homeCon: homeCon,
                            advancedOpen: _advancedOpen,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }
}
