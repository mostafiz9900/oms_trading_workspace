import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../core/values/colors.dart';
import '../../../../core/values/storage.dart';
import '../../../../data/services/socket_db_service.dart';
import '../../../../data/services/storage_service.dart';
import '../../../../global_widgets/visible_get_builder.dart';
import '../../../home/controllers/home_controller.dart';
import '../../../portfolio/controllers/position_controller.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';
import 'trade_guide_sheet.dart';

import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';

class TradeClientCodeWidget extends StatelessWidget {
  const TradeClientCodeWidget({super.key});

  /// Stable key for widget tests verifying the live saleable position text.
  static const Key saleableQtyKey = Key('trade_saleable_qty');

  /// Opens the "How to trade" guide (key for tests).
  static const Key guideButtonKey = Key('trade_guide_button');

  String _formatBalance(dynamic rawAmount) {
    final value = double.tryParse('$rawAmount') ?? 0.0;
    final parts = value.toStringAsFixed(2).split('.');
    final intPart = parts[0].replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]},',
    );
    return '$intPart.${parts[1]}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final mutedLabelStyle = theme.textTheme.labelSmall?.copyWith(
      fontSize: 10.5,
      color: QuoteUIHelper.labelColor(context),
    );

    return GetBuilder<HomeController>(
      id: 'user_balance_update',
      builder: (homeConBalance) {
        // No balance yet: the card stays hidden, the guide stays reachable.
        if (homeConBalance.userBalanceData == null) {
          return const Align(
            alignment: Alignment.centerRight,
            child: _GuideButton(compact: true),
          );
        }

        final clientCode =
            homeConBalance.userInfo.userDetail?.investorCode
                    ?.trim()
                    .isNotEmpty ==
                true
            ? homeConBalance.userInfo.userDetail!.investorCode!.trim()
            : '--';
        final formattedBalance = _formatBalance(
          homeConBalance.userBalanceData?.amount,
        );

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: isDark
                  ? theme.colorScheme.surfaceContainerHigh.withValues(
                      alpha: 0.5,
                    )
                  : theme.colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                width: 0.8,
                color: context.borderSideColor.withValues(alpha: 0.65),
              ),
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.badge_outlined,
                              size: 14,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 5),
                            Text('ID:', style: mutedLabelStyle),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                clientCode,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        _SaleablePositionRow(mutedLabelStyle: mutedLabelStyle),
                      ],
                    ),
                  ),
                  Container(
                    width: 1,
                    margin: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 2,
                    ),
                    color: context.borderSideColor.withValues(alpha: 0.6),
                  ),
                  Expanded(
                    flex: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.account_balance_wallet_outlined,
                              size: 14,
                              color: Color(0xFF16A34A),
                            ),
                            const SizedBox(width: 4),
                            Text('Bal:', style: mutedLabelStyle),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'BDT $formattedBalance',
                          maxLines: 1,
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Container(
                  //   width: 1,
                  //   margin: const EdgeInsets.only(
                  //     left: 8,
                  //     right: 4,
                  //     top: 2,
                  //     bottom: 2,
                  //   ),
                  //   color: context.borderSideColor.withValues(alpha: 0.6),
                  // ),
                  // const _GuideButton(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// "Guide": opens the step-by-step "How to trade" manual.
class _GuideButton extends StatelessWidget {
  const _GuideButton({this.compact = false});

  /// One line ("How to trade"), used while the account card is hidden.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final accent = ColorConstants.secondaryColorLight;
    final label = Theme.of(context).textTheme.labelSmall
        ?.copyWith(fontSize: 10.5, fontWeight: FontWeight.w700, color: accent);
    return Semantics(
      button: true,
      label: 'How to trade guide',
      child: InkWell(
        key: TradeClientCodeWidget.guideButtonKey,
        borderRadius: BorderRadius.circular(8),
        onTap: TradeGuideSheet.open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: compact
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Icon(Icons.menu_book_rounded, size: 15, color: accent),
                    Text('How to trade', style: label),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 2,
                  children: [
                    Icon(Icons.menu_book_rounded, size: 18, color: accent),
                    // At most 48 px wide: a large phone font shrinks the label.
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 48),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Guide', maxLines: 1, style: label),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Displays the selected instrument's live saleable position (`sellable_position`)
/// directly under the client ID. Subscribes only to instrument changes and
/// [PositionController.saleableUpdateId] so 500ms market ticks do not rebuild it.
class _SaleablePositionRow extends StatelessWidget {
  const _SaleablePositionRow({required this.mutedLabelStyle});

  final TextStyle? mutedLabelStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return VisibleGetBuilder<HomeController>(
      id: 'selectedInstrument',
      builder: (homeCon) {
        if (!Get.isRegistered<PositionController>()) {
          if (StorageService.readSync<String>(StorageConstants.token) != null &&
              Get.isRegistered<WebSocketService>()) {
            final posCon = Get.put(PositionController());
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!posCon.isClosed && !posCon.isInitialized) {
                posCon.initializePosition();
              }
            });
          } else {
            return _buildRow(theme, valueText: '0', hasHoldings: false);
          }
        }
        return VisibleGetBuilder<PositionController>(
          id: PositionController.saleableUpdateId,
          builder: (posCon) {
            if (!posCon.isInitialized &&
                !posCon.isLoading &&
                posCon.positions.data == null &&
                StorageService.readSync<String>(StorageConstants.token) !=
                    null &&
                (homeCon.userInfo.userDetail?.investorCode?.trim().isNotEmpty ??
                    false)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!posCon.isClosed && !posCon.isInitialized) {
                  posCon.initializePosition();
                }
              });
            }
            if (posCon.isPositionSnapshotPending) {
              return _buildRow(theme, valueText: '...', hasHoldings: false);
            }
            final qty = posCon.saleableQtyFor(homeCon.marketData);
            final formatted = NumberFormatter.bdFormat(qty, decimalPlaces: 0);
            return _buildRow(theme, valueText: formatted, hasHoldings: qty > 0);
          },
        );
      },
    );
  }

  Widget _buildRow(
    ThemeData theme, {
    required String valueText,
    required bool hasHoldings,
  }) {
    final accentColor = hasHoldings
        ? const Color(0xFF16A34A)
        : theme.textTheme.bodySmall?.color?.withValues(alpha: 0.7);
    return Row(
      children: [
        Icon(Icons.inventory_2_outlined, size: 13.5, color: accentColor),
        const SizedBox(width: 5),
        Text('Pos:', style: mutedLabelStyle),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            valueText,
            key: TradeClientCodeWidget.saleableQtyKey,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: hasHoldings ? const Color(0xFF16A34A) : null,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
