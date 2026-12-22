import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart' as cupertino;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:getxify/getxify.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/utils/extensions/app_context.dart';
import '../../../core/utils/helpers/app_helper.dart';
import '../../../core/utils/helpers/log_helper.dart';
import '../../../core/values/app_config.dart';
import '../../../core/values/assets.dart';
import '../../../core/values/colors.dart';
import '../controllers/home_controller.dart';
import '../controllers/update_controller.dart';
import 'local_widgets/force_update_dialog.dart';
import '../../watchlist/views/fav_market_view.dart';
import '../../market/views/market_widget.dart';
import '../../portfolio/views/portfolio_widget.dart';
import '../../quote/views/quote_widget.dart';
import '../../trade/views/trade_widget.dart';
import '../../watchlist/views/watch_list_widget.dart';
import '../../../global_widgets/secure_screen.dart';

class HomeView extends StatelessWidget {
  const HomeView({super.key});

  @override
  Widget build(BuildContext context) {
    final homeController = Get.find<HomeController>();
    final UpdateController updateController =
        Get.isRegistered<UpdateController>()
        ? Get.find<UpdateController>()
        : Get.put(UpdateController());
    return GetBuilder<UpdateController>(
      builder: (_) {
        // Show alert dialog if app is outdated
        // Show alert dialog if app is outdated
        if (updateController.forceUpdate) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!Get.isDialogOpen!) {
              Get.dialog(
                PopScope(
                  canPop: false, // disable back gesture
                  child: ForceUpdateDialog(
                    houseName: AppConfig.houseName,
                    currentVersion: updateController.currentVersion,
                    latestVersion: GetPlatform.isIOS
                        ? updateController.iosLatestVersion
                        : updateController.androidLatestVersion,
                    isIOS: GetPlatform.isIOS,
                    onUpdate: () async {
                      final safe = UpdateController.safeStoreUrl(
                        updateController.updateUrl,
                        fallback: GetPlatform.isIOS
                            ? updateController.iosUrl
                            : updateController.androidUrl,
                      );
                      final url = Uri.parse(safe);
                      if (await canLaunchUrl(url)) {
                        await launchUrl(
                          url,
                          mode: LaunchMode.externalApplication,
                        );
                      }
                    },
                  ),
                ),
                barrierDismissible: false, // cannot dismiss
              );
            }
          });
        }
        return PopScope(
          canPop: false, // system back button handle
          onPopInvokedWithResult: (didPop, result) async {
            if (didPop) return;

            printLog("🔙 Hardware Back Button Pressed");

            // 🚀 কন্ট্রোলার থেকে চেক করে দেখবে হিস্ট্রি শেষ কিনা
            bool shouldExit = homeController.goBack();

            if (shouldExit) {
              // যদি হিস্ট্রি শেষ হয়ে যায় (মানে ইউজার একদম প্রথম ট্যাবে চলে এসেছে), তখন Exit ডায়ালগ দেখাবে
              Helpers.openCustomAlertDialog(
                () {
                  Get.back(); // ডায়ালগ বন্ধ
                  // 👉 socket disconnect ও clean-up
                  homeController.disconnect();
                  // 👉 app exit
                  exit(0); // force exit
                },
                title: "Exit App",
                bodyText: "Do you really want to exit the app?",
              );
            }
          },
          child: GetBuilder<HomeController>(
            builder: (homeCon) {
              return buildScafoldWidget(homeCon, context);
            },
          ),
        );
      },
    );
  }

  /// Tab indexes of Portfolio and Trade (see the IndexedStack below).
  static const _secureTabs = {4, 5};

  Scaffold buildScafoldWidget(HomeController homeCon, BuildContext context) {
    return Scaffold(
      // const tabs: a bare HomeController update() (tab change, etc.) must
      // not rebuild all six pages. Each page redraws itself through its own
      // GetBuilders; only id-less ones still follow a bare update().
      // Portfolio (4) and Trade (5) are hidden from screenshots / recent
      // apps while shown (OWASP M-2); the other tabs are not.
      body: SecureScreen(
        enabled: _secureTabs.contains(homeCon.currentIndex),
        child: _LazyHomeTabs(currentIndex: homeCon.currentIndex),
      ),

      bottomNavigationBar: _buildPlatformNavigationBar(homeCon, context),
    );
  }

  Widget _buildPlatformNavigationBar(
    HomeController homeCon,
    BuildContext context,
  ) {
    final items = <BottomNavigationBarItem>[
      /// 3️⃣ Market
      BottomNavigationBarItem(
        icon: SvgPicture.asset(
          AssetsConstants.marketIconSvg,
          colorFilter: ColorFilter.mode(context.unselectColor, BlendMode.srcIn),
        ),
        activeIcon: SvgPicture.asset(
          AssetsConstants.marketIconSvg,
          colorFilter: ColorFilter.mode(
            ColorConstants.secondaryColorLight,
            BlendMode.srcIn,
          ),
        ),
        label: 'Home',
      ),

      /// 1️⃣ Quote
      BottomNavigationBarItem(
        icon: SvgPicture.asset(
          AssetsConstants.tradeIconSvg,
          colorFilter: ColorFilter.mode(context.unselectColor, BlendMode.srcIn),
        ),
        activeIcon: SvgPicture.asset(
          AssetsConstants.tradeIconSvg,
          colorFilter: ColorFilter.mode(
            ColorConstants.secondaryColorLight,
            BlendMode.srcIn,
          ),
        ),
        label: 'Details',
      ),

      /// 2️⃣ Watch List
      BottomNavigationBarItem(
        icon: SvgPicture.asset(
          AssetsConstants.watchListIconSvg,
          colorFilter: ColorFilter.mode(context.unselectColor, BlendMode.srcIn),
        ),
        activeIcon: SvgPicture.asset(
          AssetsConstants.watchListIconSvg,
          colorFilter: ColorFilter.mode(
            ColorConstants.secondaryColorLight,
            BlendMode.srcIn,
          ),
        ),
        label: 'Watch List',
      ),

      /// 6️⃣ Favorite (Newly Added)
      BottomNavigationBarItem(
        icon: SvgPicture.asset(
          AssetsConstants.starIconSvg, // 🔹 তোমার SVG path এখানে দাও
          height: 25,
          width: 25,
          colorFilter: ColorFilter.mode(context.unselectColor, BlendMode.srcIn),
        ),
        activeIcon: SvgPicture.asset(
          AssetsConstants.starIconSvg,
          height: 25,
          width: 25,
          colorFilter: ColorFilter.mode(
            ColorConstants.secondaryColorLight,
            BlendMode.srcIn,
          ),
        ),
        label: 'Favorite',
      ),

      /// 4️⃣ Portfolio
      BottomNavigationBarItem(
        icon: SvgPicture.asset(
          AssetsConstants.portfolioIconSvg,
          colorFilter: ColorFilter.mode(context.unselectColor, BlendMode.srcIn),
        ),
        activeIcon: SvgPicture.asset(
          AssetsConstants.portfolioIconSvg,
          colorFilter: ColorFilter.mode(
            ColorConstants.secondaryColorLight,
            BlendMode.srcIn,
          ),
        ),
        label: 'Portfolio',
      ),

      /// 5️⃣ Trade
      BottomNavigationBarItem(
        icon: SvgPicture.asset(
          AssetsConstants.quoteIconSvg,
          colorFilter: ColorFilter.mode(context.unselectColor, BlendMode.srcIn),
        ),
        activeIcon: SvgPicture.asset(
          AssetsConstants.quoteIconSvg,
          colorFilter: ColorFilter.mode(
            ColorConstants.secondaryColorLight,
            BlendMode.srcIn,
          ),
        ),
        label: 'Trade',
      ),
    ];

    if (Theme.of(context).platform == TargetPlatform.iOS) {
      return cupertino.CupertinoTabBar(
        currentIndex: homeCon.currentIndex,
        onTap: homeCon.changeCurrentIndex2,
        activeColor: ColorConstants.secondaryColorLight,
        inactiveColor: context.unselectColor,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        iconSize: 25,
        height: 54,
        items: items,
      );
    }

    return BottomNavigationBar(
      currentIndex: homeCon.currentIndex,
      onTap: homeCon.changeCurrentIndex2,
      type: BottomNavigationBarType.fixed,
      selectedItemColor: ColorConstants.secondaryColorLight,
      unselectedItemColor: context.unselectColor,
      showUnselectedLabels: true,
      selectedLabelStyle: TextStyle(
        color: ColorConstants.secondaryColorLight,
        fontWeight: FontWeight.bold,
        fontSize: 12,
      ),
      unselectedLabelStyle: TextStyle(
        color: ColorConstants.unselectedItemColor,
        fontWeight: FontWeight.normal,
        fontSize: 10,
      ),
      items: items,
    );
  }
}

/// Keeps the same six-tab [IndexedStack] state preservation as before, but
/// mounts each tab lazily on its first visit instead of building all six
/// heavy screens on frame 1 at startup.
class _LazyHomeTabs extends StatefulWidget {
  const _LazyHomeTabs({required this.currentIndex});

  final int currentIndex;

  @override
  State<_LazyHomeTabs> createState() => _LazyHomeTabsState();
}

class _LazyHomeTabsState extends State<_LazyHomeTabs> {
  static const List<Widget> _tabs = <Widget>[
    MarketWidget(),
    QuoteWidget(),
    WatchListWidget(),
    FavMarketView(),
    PortfolioWidget(),
    TradeWidget(),
  ];

  final Set<int> _activatedTabs = <int>{};

  @override
  void initState() {
    super.initState();
    _activatedTabs.add(widget.currentIndex);
  }

  @override
  void didUpdateWidget(covariant _LazyHomeTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    _activatedTabs.add(widget.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.currentIndex,
      children: List<Widget>.generate(
        _tabs.length,
        (index) => _activatedTabs.contains(index)
            ? _tabs[index]
            : const SizedBox.shrink(),
        growable: false,
      ),
    );
  }
}
