import 'package:material_ui/material_ui.dart';

import '../data/models/market_identifier.dart';

import 'package:getxify/getxify.dart';

import '../core/utils/extensions/app_context.dart';
import '../data/enums/app_enum.dart';
import '../data/models/response/market_model.dart';
import '../data/services/exchange_service.dart';
import '../modules/home/controllers/home_controller.dart';
import '../modules/watchlist/views/local_widgets/favourite_bottom_sheet.dart';

class SharedMarketLogic {
  /// 🚀 Common Text Highlighter
  static List<TextSpan> buildHighlightText(
    String text,
    String query,
    BuildContext context, {
    double fontSize = 14,
  }) {
    // 🚀 ১. ডিফল্ট টেক্সটের কালার
    final defaultStyle =
        Get.context!.textTheme.titleMedium?.copyWith(
          color: context.textColor,
          fontWeight: FontWeight.w500,
          fontSize: fontSize,
          letterSpacing: 0.5,
        ) ??
        const TextStyle();

    final highlightStyle = defaultStyle.copyWith(
      color: context.buttonColor,
      fontWeight: FontWeight.w900,
    );

    if (query.isEmpty) return [TextSpan(text: text, style: defaultStyle)];

    final String lowerText = text.toLowerCase();
    final String lowerQuery = query.toLowerCase();
    final int startIndex = lowerText.indexOf(lowerQuery);

    if (startIndex == -1) return [TextSpan(text: text, style: defaultStyle)];

    return [
      TextSpan(text: text.substring(0, startIndex), style: defaultStyle),
      TextSpan(
        text: text.substring(startIndex, startIndex + query.length),
        style: highlightStyle,
      ),
      TextSpan(
        text: text.substring(startIndex + query.length),
        style: defaultStyle,
      ),
    ];
  }
}

class MarketDialogHelper {
  // 🚀 ১. Common Buy/Sell Dialog
  static void showBuySellDialog({
    required BuildContext context,
    required MarketIdentifier orderBookId,
    required String shortName,
    ExchangeScope sourceScope = ExchangeScope.quoteTrade,
    MarketModel? selectedMarket,
  }) {
    final homeCon = Get.find<HomeController>();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Choose Action"),
        content: const Text("Do you want to Buy or Sell?"),
        actions: [
          TextButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF22C665),
            ),
            onPressed: () {
              homeCon.goBottomNabBarPage(
                5,
                orderBookId,
                sourceScope: sourceScope,
                selectedMarket: selectedMarket,
              );
              homeCon.setBuySellActive(SideType2.BUY);
              homeCon.loadComanyDividentEPS(shortName);
              Get.back();
            },
            child: Text(
              "Buy",
              style: Get.context!.textTheme.bodyLarge!.copyWith(
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 10),
          TextButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF70042),
            ),
            onPressed: () {
              homeCon.goBottomNabBarPage(
                5,
                orderBookId,
                sourceScope: sourceScope,
                selectedMarket: selectedMarket,
              );
              homeCon.setBuySellActive(SideType2.SELL);
              homeCon.loadComanyDividentEPS(shortName);
              Get.back();
            },
            child: Text(
              "Sell",
              style: Get.context!.textTheme.bodyLarge!.copyWith(
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 🚀 ২. Common Favourite Bottom Sheet (delegates to unified pro sheet + login guard)
  static void showFavouriteBottomSheet(BuildContext ctx, MarketModel model) {
    final homeCon = Get.find<HomeController>();
    final shortName = model.shortName?.trim();
    if (shortName != null && shortName.isNotEmpty) {
      homeCon.changeShortName(shortName);
    }
    favouriteBottomSheet(ctx, model);
  }
}
