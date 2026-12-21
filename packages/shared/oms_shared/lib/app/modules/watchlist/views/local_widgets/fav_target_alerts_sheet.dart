import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../data/models/response/market_model.dart';
import '../../../../data/services/local_notification_service.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';
import '../../data/fav_target_alert_service.dart';

/// Compact toolbar pill button for the Favourites toolbar showing live unread
/// count of locally triggered Buy Zone & Target Sell notifications.
class FavAlertsPillButton extends StatelessWidget {
  const FavAlertsPillButton({super.key, required this.onTap});

  final VoidCallback onTap;

  static const Key buttonKey = Key('fav_target_alerts_pill');
  static const Key badgeKey = Key('fav_target_alerts_pill_badge');

  @override
  Widget build(BuildContext context) {
    FavTargetAlertService.ensureLoaded();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final muted = QuoteUIHelper.labelColor(context);

    return ValueListenableBuilder<int>(
      valueListenable: FavTargetAlertService.unreadCount,
      builder: (context, count, _) {
        final hasUnread = count > 0;
        final bgColor = hasUnread
            ? primary.withValues(alpha: isDark ? 0.18 : 0.09)
            : (isDark
                  ? theme.colorScheme.surfaceContainerHigh.withValues(
                      alpha: 0.5,
                    )
                  : theme.colorScheme.surfaceContainerLowest);
        final borderColor = hasUnread
            ? primary.withValues(alpha: 0.45)
            : context.borderSideColor.withValues(alpha: 0.65);

        return Material(
          color: bgColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(7),
            side: BorderSide(color: borderColor, width: 0.8),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: buttonKey,
            onTap: onTap,
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    hasUnread
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_none_rounded,
                    size: 14,
                    color: hasUnread ? primary : muted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Alerts',
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: hasUnread ? primary : context.textColor,
                    ),
                  ),
                  if (hasUnread) ...[
                    const SizedBox(width: 4),
                    Container(
                      key: badgeKey,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 0.5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.redAccent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        count > 99 ? '99+' : '$count',
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// AppBar bell icon with a live red badge showing unread triggered target
/// alerts for the user's Favourites watchlist.
class FavAlertsBellButton extends StatelessWidget {
  const FavAlertsBellButton({super.key, required this.onTap});

  final VoidCallback onTap;

  static const Key buttonKey = Key('fav_target_alerts_bell');
  static const Key badgeKey = Key('fav_target_alerts_badge');

  @override
  Widget build(BuildContext context) {
    FavTargetAlertService.ensureLoaded();
    return ValueListenableBuilder<int>(
      valueListenable: FavTargetAlertService.unreadCount,
      builder: (context, count, _) {
        return Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              key: buttonKey,
              tooltip: 'Target alerts',
              visualDensity: VisualDensity.compact,
              onPressed: onTap,
              icon: Icon(
                count > 0
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_none_rounded,
                size: 22,
                color: count > 0
                    ? Theme.of(context).colorScheme.primary
                    : context.iconDefColor,
              ),
            ),
            if (count > 0)
              Positioned(
                right: 4,
                top: 4,
                child: IgnorePointer(
                  child: Container(
                    key: badgeKey,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 16,
                      minHeight: 16,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      count > 99 ? '99+' : '$count',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Opens the Favourites Target Alerts sheet showing all locally triggered
/// Buy Zone & Target Sell notifications plus a 1-tap Test Notification button
/// and device notification permission banner.
Future<void> showFavTargetAlertsSheet(
  BuildContext context, {
  required List<MarketModel> availableMarkets,
  ValueChanged<MarketModel>? onOpenStock,
}) {
  FavTargetAlertService.markAllRead();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _FavTargetAlertsSheet(
      availableMarkets: availableMarkets,
      onOpenStock: onOpenStock,
    ),
  );
}

class _FavTargetAlertsSheet extends StatefulWidget {
  const _FavTargetAlertsSheet({
    required this.availableMarkets,
    this.onOpenStock,
  });

  final List<MarketModel> availableMarkets;
  final ValueChanged<MarketModel>? onOpenStock;

  @override
  State<_FavTargetAlertsSheet> createState() => _FavTargetAlertsSheetState();
}

class _FavTargetAlertsSheetState extends State<_FavTargetAlertsSheet> {
  bool _notificationsEnabled = true;

  @override
  void initState() {
    super.initState();
    _checkPermission();
  }

  Future<void> _checkPermission() async {
    final enabled = await FavTargetAlertService.areNotificationsEnabled();
    if (mounted && enabled != _notificationsEnabled) {
      setState(() => _notificationsEnabled = enabled);
    }
  }

  Future<void> _enableNotifications() async {
    final granted = await LocalNotificationService.requestPermission();
    if (!mounted) return;
    if (granted) {
      setState(() => _notificationsEnabled = true);
      return;
    }
    await LocalNotificationService.openNotificationSettings();
    await _checkPermission();
  }

  Future<void> _sendTest() async {
    final ok = await FavTargetAlertService.sendTestNotification();
    if (!mounted) return;
    setState(() => _notificationsEnabled = ok);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      ok
          ? const SnackBar(
              content: Text('Test local notification sent'),
              duration: Duration(seconds: 2),
            )
          : SnackBar(
              content: const Text(
                'Notifications are off on this device. Enable them in Settings.',
              ),
              duration: const Duration(seconds: 4),
              action: SnackBarAction(
                label: 'Settings',
                onPressed: () {
                  LocalNotificationService.openNotificationSettings();
                },
              ),
            ),
    );
  }

  MarketModel? _resolveMarket(FavTriggeredAlert alert) {
    if (alert.orderBook != null) {
      for (final m in widget.availableMarkets) {
        if (m.orderBook == alert.orderBook) return m;
      }
    }
    final upper = alert.symbol.trim().toUpperCase();
    for (final m in widget.availableMarkets) {
      if ((m.shortName ?? '').trim().toUpperCase() == upper) return m;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final upColor = QuoteUIHelper.positiveColor(context);
    final muted = QuoteUIHelper.labelColor(context);
    final timeFormat = DateFormat('hh:mm a, dd MMM');

    return FractionallySizedBox(
      heightFactor: 0.72,
      child: Container(
        key: const Key('fav_target_alerts_sheet'),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: ValueListenableBuilder<int>(
          valueListenable: FavTargetAlertService.revision,
          builder: (context, _, _) {
            final alerts = FavTargetAlertService.alerts;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: muted.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: isDark ? 0.2 : 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.notifications_active_outlined,
                          size: 17,
                          color: primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Target Alerts',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: context.textColor,
                              ),
                            ),
                            Text(
                              'Live local alerts while app is active (DSE & CSE)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 11,
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        key: const Key('fav_target_test_notif_button'),
                        onPressed: _sendTest,
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: const Text(
                          'Test',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (alerts.isNotEmpty)
                        IconButton(
                          key: const Key('fav_target_clear_alerts_button'),
                          tooltip: 'Clear history',
                          onPressed: FavTargetAlertService.clearHistory,
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 19,
                            color: muted,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(Icons.close_rounded, size: 20, color: muted),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
                if (!_notificationsEnabled)
                  Container(
                    key: const Key('fav_target_permission_banner'),
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: isDark ? 0.18 : 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.amber.withValues(alpha: 0.45),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.notifications_off_outlined,
                          size: 18,
                          color: Colors.amber,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Device notifications are off. Enable to receive tray alerts.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11.5,
                              color: context.textColor,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _enableNotifications,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const Text(
                            'Enable',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 1),
                Expanded(
                  child: alerts.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.notifications_paused_outlined,
                                  size: 38,
                                  color: muted.withValues(alpha: 0.55),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'No target alerts triggered yet',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: context.textColor,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Set a Buy Zone or Target Sell on any favourite stock. While live prices stream, a notification fires in your tray and appears here.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                          itemCount: alerts.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final alert = alerts[index];
                            final isBuy =
                                alert.kind == FavTargetAlertKind.buyZone;
                            final accent = isBuy ? upColor : primary;
                            final resolved = _resolveMarket(alert);

                            return Material(
                              color: isDark
                                  ? theme.colorScheme.surfaceContainerHigh
                                        .withValues(alpha: 0.45)
                                  : theme.colorScheme.surfaceContainerLowest,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: BorderSide(
                                  color: accent.withValues(alpha: 0.35),
                                  width: 0.8,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () {
                                  if (resolved != null &&
                                      widget.onOpenStock != null) {
                                    Navigator.of(context).pop();
                                    widget.onOpenStock!(resolved);
                                  } else if (FavTargetAlertService
                                      .handleNotificationPayload(
                                        alert.payload,
                                      )) {
                                    Navigator.of(context).pop();
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(11),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: accent.withValues(
                                                alpha: isDark ? 0.22 : 0.12,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                            ),
                                            child: Text(
                                              alert.kind.label,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w700,
                                                    color: accent,
                                                  ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            alert.symbol,
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  color: context.textColor,
                                                ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            alert.exchange,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  fontSize: 10,
                                                  color: muted,
                                                ),
                                          ),
                                          const Spacer(),
                                          Text(
                                            timeFormat.format(
                                              alert.triggeredAt,
                                            ),
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  fontSize: 10,
                                                  color: muted,
                                                ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        'Hit ${NumberFormatter.bdFormat(alert.hitPrice)} '
                                        '(${isBuy ? '≤' : '≥'} ${NumberFormatter.bdFormat(alert.targetPrice)})',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: context.textColor,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                      ),
                                      if (alert.note.trim().isNotEmpty) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          alert.note.trim(),
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                fontSize: 11.5,
                                                fontStyle: FontStyle.italic,
                                                color: muted,
                                              ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
