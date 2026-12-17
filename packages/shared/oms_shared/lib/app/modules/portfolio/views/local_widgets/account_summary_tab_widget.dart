import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../core/values/colors.dart';
import '../../../../data/services/exchange_service.dart';
import '../../../../global_widgets/visible_get_builder.dart';
import '../../../home/controllers/home_controller.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';
import '../../../../global_widgets/loaders/order_list_loader.dart';
import '../../controllers/position_controller.dart';

class AccountSummaryTabWidget extends StatelessWidget {
  const AccountSummaryTabWidget({super.key});

  @override
  Widget build(BuildContext context) {
    // Same registration as the Position tab (shared controller).
    if (!Get.isRegistered<PositionController>()) Get.put(PositionController());

    return GetBuilder<HomeController>(
      id: 'user_balance_update',
      builder: (homeCont) {
        if (homeCont.userBalanceData == null) {
          return const OrderListLoader();
        }

        final user = homeCont.userBalanceData;
        final bool hasWib = user?.canUsedIntradayAmount == true;
        final String clientCode = user?.clientCode ?? '';

        return RefreshIndicator(
          onRefresh: () async {
            Get.find<PositionController>().initializePosition();
            homeCont.userBalance();
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 16),
            child: Center(
              // Readable width on tablets / web; full width on phones.
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    _BalanceCard(
                      amount: user?.amount ?? 0,
                      intradayAmount: user?.intradayAmount ?? 0,
                      clientCode: clientCode,
                      hasWib: hasWib,
                    ),
                    // Live: rebuilds on exchange switch, position updates, and
                    // throttled price ticks ('marketList'), only while visible.
                    Obx(() {
                      if (Get.isRegistered<ExchangeService>()) {
                        ExchangeService.currentFor(ExchangeScope.portfolio);
                      }
                      return VisibleGetBuilder<HomeController>(
                        id: 'marketList',
                        builder: (_) => VisibleGetBuilder<PositionController>(
                          builder: (positionCont) => _PortfolioCard(
                            positionCont: positionCont,
                            cashBalance: user?.amount ?? 0.0,
                          ),
                        ),
                      );
                    }),
                    _AccountDetailsCard(homeCont: homeCont, hasWib: hasWib),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ----------------------------------------------------------------------
//  Shared building blocks
// ----------------------------------------------------------------------
class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.child, this.title, this.icon});

  final String? title;
  final IconData? icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.borderSideColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? 0.18 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            if (title != null)
              Row(
                spacing: 8,
                children: [
                  Icon(icon, size: 18, color: ColorConstants.unchangedColor),
                  Expanded(
                    child: Text(
                      title!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: context.textColor,
                      ),
                    ),
                  ),
                ],
              ),
            child,
          ],
        ),
      ),
    );
  }
}

/// Amount with a small "BDT" suffix; scales down rather than overflowing.
class _Amount extends StatelessWidget {
  const _Amount({
    required this.value,
    required this.fontSize,
    this.color,
    this.prefix = '',
    this.alignEnd = false,
    this.showCurrency = true,
  });

  final double value;
  final double fontSize;
  final Color? color;
  final String prefix;
  final bool alignEnd;
  final bool showCurrency;

  @override
  Widget build(BuildContext context) {
    final Color muted = context.textColor.withValues(alpha: 0.55);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: 4,
        children: [
          Text(
            '$prefix${NumberFormatter.bdFormat(value)}',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontSize: fontSize,
              fontWeight: FontWeight.bold,
              color: color ?? context.textColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (showCurrency)
            Text(
              'BDT',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: (fontSize * 0.45).clamp(10, 14),
                fontWeight: FontWeight.w600,
                color: muted,
              ),
            ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        fontSize: 12,
        color: context.textColor.withValues(alpha: 0.6),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------
//  1. Cash balance
// ----------------------------------------------------------------------
class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.amount,
    required this.intradayAmount,
    required this.clientCode,
    required this.hasWib,
  });

  final double amount;
  final double intradayAmount;
  final String clientCode;
  final bool hasWib;

  @override
  Widget build(BuildContext context) {
    final Color accent = ColorConstants.unchangedColor;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: context.isDark ? 0.28 : 0.14),
            context.cardColor,
          ],
        ),
        border: Border.all(color: context.borderSideColor),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Row(
              spacing: 7,
              children: [
                Icon(
                  Icons.account_balance_wallet_rounded,
                  size: 17,
                  color: accent,
                ),
                const Expanded(child: _Label('Available Cash Balance')),
                if (hasWib) _Pill(text: 'WIB', color: ColorConstants.success),
              ],
            ),
            _Amount(value: amount, fontSize: 25),
            const SizedBox(height: 4),
            Divider(height: 1, color: context.dividerColor),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      const _Label('Intraday Limit'),
                      _Amount(
                        value: intradayAmount,
                        fontSize: 15,
                        color: hasWib ? ColorConstants.success : null,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    spacing: 2,
                    children: [
                      const _Label('Client ID'),
                      Text(
                        clientCode.isNotEmpty ? clientCode : 'N/A',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: context.textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------
//  2. Portfolio snapshot (same figures as the Position tab)
// ----------------------------------------------------------------------
class _PortfolioCard extends StatelessWidget {
  const _PortfolioCard({
    required this.positionCont,
    required this.cashBalance,
  });

  final PositionController positionCont;
  final double cashBalance;

  @override
  Widget build(BuildContext context) {
    final double invested = positionCont.totalInvestment;
    final double marketValue = positionCont.currentPortfolioValue;
    // `cashBalance` (`userBalanceData.amount`) already includes intraday
    // buying power when enabled — never add `intradayAmount` on top.
    final double netWorth = cashBalance + marketValue;
    final double pnl = positionCont.totalUnrealizedPnL;
    final double pnlPct = positionCont.totalUnrealizedPnLPercentage;
    final double dayPnl = positionCont.totalDayPnL;
    final double dayPnlPct = positionCont.totalDayPnLPercentage;
    final double realizedPnl = positionCont.totalRealizedPnL;
    final bool showRealized = realizedPnl.abs() >= 0.01;
    final int holdingsCount = (positionCont.positions.data ?? const [])
        .where((item) => (item.totalQty ?? 0) > 0)
        .length;

    final Color posColor = QuoteUIHelper.positiveColor(context);
    final Color negColor = QuoteUIHelper.negativeColor(context);
    final Color pnlColor = pnl >= 0 ? posColor : negColor;
    final Color dayColor = dayPnl >= 0 ? posColor : negColor;
    final Color realizedColor = realizedPnl >= 0 ? posColor : negColor;
    final String sign = pnl > 0 ? '+' : '';
    final String daySign = dayPnl > 0 ? '+' : '';
    final String realizedSign = realizedPnl > 0 ? '+' : '';

    return _SectionCard(
      title: 'Portfolio Snapshot',
      icon: Icons.pie_chart_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 9,
        children: [
          // Total Net Worth (Available Cash + Portfolio Market Value)
          DecoratedBox(
            decoration: BoxDecoration(
              color: ColorConstants.secondaryColorLight.withValues(
                alpha: context.isDark ? 0.14 : 0.07,
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: ColorConstants.secondaryColorLight.withValues(alpha: 0.28),
                width: 0.8,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          spacing: 6,
                          children: [
                            const Flexible(child: _Label('Total Net Worth')),
                            if (holdingsCount > 0)
                              _Pill(
                                text: '$holdingsCount ${holdingsCount == 1 ? 'stock' : 'stocks'}',
                                color: ColorConstants.secondaryColorLight,
                              ),
                          ],
                        ),
                        KeyedSubtree(
                          key: const Key('account_summary_net_worth'),
                          child: _Amount(value: netWorth, fontSize: 19),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    const _Label('Investment'),
                    _Amount(value: invested, fontSize: 15, showCurrency: false),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 2,
                  children: [
                    const _Label('Market Value'),
                    _Amount(
                      value: marketValue,
                      fontSize: 15,
                      alignEnd: true,
                      showCurrency: false,
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Gain / loss: label + amount on the left, % chip on the right,
          // both vertically centred.
          DecoratedBox(
            decoration: BoxDecoration(
              color: pnlColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: pnlColor.withValues(alpha: 0.25)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: LayoutBuilder(
                builder: (context, constraints) => Row(
                  spacing: 10,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: pnlColor.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Icon(
                          pnl >= 0
                              ? Icons.trending_up_rounded
                              : Icons.trending_down_rounded,
                          size: 18,
                          color: pnlColor,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 1,
                        children: [
                          const _Label('Gain / Loss'),
                          _Amount(
                            value: pnl,
                            prefix: sign,
                            fontSize: 16.5,
                            color: pnlColor,
                            showCurrency: false,
                          ),
                        ],
                      ),
                    ),
                    // Natural width at the end; capped so tiny screens shrink
                    // it instead of overflowing.
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * 0.35,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: pnlColor,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            child: Text(
                              '$sign${pnlPct.toStringAsFixed(2)}%',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Divider(height: 1, color: context.dividerColor),
          // Today's Day P&L & Realized P&L (or Day Change % when realized is 0)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    const _Label("Today's Day P&L"),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        showRealized
                            ? '$daySign${NumberFormatter.bdFormat(dayPnl)} ($daySign${dayPnlPct.toStringAsFixed(2)}%)'
                            : '$daySign${NumberFormatter.bdFormat(dayPnl)}',
                        key: const Key('account_summary_day_pnl'),
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: dayColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 3,
                  children: [
                    _Label(showRealized ? 'Realized P&L' : 'Day Change'),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        showRealized
                            ? '$realizedSign${NumberFormatter.bdFormat(realizedPnl)}'
                            : '$daySign${dayPnlPct.toStringAsFixed(2)}%',
                        key: Key(
                          showRealized
                              ? 'account_summary_realized_pnl'
                              : 'account_summary_day_pct',
                        ),
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: showRealized ? realizedColor : dayColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------
//  3. Account details
// ----------------------------------------------------------------------
class _AccountDetailsCard extends StatelessWidget {
  const _AccountDetailsCard({required this.homeCont, required this.hasWib});

  final HomeController homeCont;
  final bool hasWib;

  @override
  Widget build(BuildContext context) {
    final profile = homeCont.userInfo;
    final detail = profile.userDetail;

    final rows = <(IconData, String, String?)>[
      (Icons.person_rounded, 'Investor Name', detail?.investorName),
      (Icons.badge_rounded, 'Investor Code', detail?.investorCode),
      (Icons.account_tree_rounded, 'BO ID', detail?.boId),
      (Icons.support_agent_rounded, 'Trader', detail?.traderCode),
      (Icons.email_rounded, 'Email', profile.email),
      (Icons.phone_rounded, 'Mobile', profile.mobile),
    ].where((r) => (r.$3 ?? '').trim().isNotEmpty).toList();

    return _SectionCard(
      title: 'Account Details',
      icon: Icons.manage_accounts_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final r in rows)
            _DetailRow(icon: r.$1, label: r.$2, value: r.$3!),
          _DetailRow(
            icon: Icons.currency_exchange_rounded,
            label: 'Currency',
            value: 'BDT',
          ),
          _DetailRow(
            icon: Icons.bolt_rounded,
            label: 'Intraday (WIB)',
            trailing: _Pill(
              text: hasWib ? 'Enabled' : 'Disabled',
              color: hasWib ? ColorConstants.success : ColorConstants.gray,
            ),
            showDivider: false,
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    this.value,
    this.trailing,
    this.showDivider = true,
  });

  final IconData icon;
  final String label;
  final String? value;
  final Widget? trailing;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final Color muted = context.textColor.withValues(alpha: 0.55);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: showDivider
            ? Border(bottom: BorderSide(color: context.dividerColor))
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        // Label keeps its natural width (capped at half the row so tiny
        // screens never overflow); the value fills the rest, right-aligned.
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            spacing: 10,
            children: [
              Icon(icon, size: 18, color: muted),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * 0.5,
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: 13,
                    color: muted,
                  ),
                ),
              ),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child:
                      trailing ??
                      Text(
                        value ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: context.textColor,
                        ),
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
