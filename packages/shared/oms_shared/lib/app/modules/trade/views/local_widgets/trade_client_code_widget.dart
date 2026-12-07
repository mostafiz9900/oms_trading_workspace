import '../../../../core/utils/extensions/app_context.dart';
import '../../../home/controllers/home_controller.dart';

import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';

class TradeClientCodeWidget extends StatelessWidget {
  const TradeClientCodeWidget({super.key});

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

    return GetBuilder<HomeController>(
      id: 'user_balance_update',
      builder: (homeConBalance) {
        if (homeConBalance.userBalanceData == null) return const SizedBox();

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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
            child: Row(
              children: [
                Icon(
                  Icons.badge_outlined,
                  size: 14,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 5),
                Text(
                  'ID:',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    color: theme.textTheme.bodySmall?.color?.withValues(
                      alpha: 0.7,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    clientCode,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Container(
                  height: 14,
                  width: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  color: context.borderSideColor.withValues(alpha: 0.6),
                ),
                const Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 14,
                  color: Color(0xFF16A34A),
                ),
                const SizedBox(width: 5),
                Text(
                  'Bal:',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 11,

                    color: theme.textTheme.bodySmall?.color?.withValues(
                      alpha: 0.7,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'BDT $formattedBalance',
                    maxLines: 1,
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
