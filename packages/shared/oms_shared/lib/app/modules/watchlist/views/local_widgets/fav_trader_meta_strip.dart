import 'dart:async';

import 'package:flutter/services.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/extensions/market_model_extensions.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../data/models/response/market_model.dart';
import '../../../../data/services/exchange_service.dart';
import '../../../../data/services/local_notification_service.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';
import '../../data/fav_target_alert_service.dart';
import '../../data/fav_target_note_store.dart';

/// Compact trader metadata strip rendered under a Favourites list row:
/// - Holding pill (`Pos: <qty>`) when the user holds saleable shares
/// - Circuit pill (`UC` / `LC`) when LTP hits Upper or Lower Circuit
/// - Tappable personal Target / Buy Zone pill (`🎯 Buy Zone`, `🎯 Target`,
///   `Buy ≤ ... • Sell ≥ ...`, or subtle `+ Target`)
/// - Optional personal note preview
class FavTraderMetaStrip extends StatelessWidget {
  const FavTraderMetaStrip({
    super.key,
    required this.market,
    required this.saleableQty,
    required this.targetNote,
    required this.onEditTarget,
  });

  final MarketModel market;
  final int saleableQty;
  final FavTargetNote? targetNote;
  final VoidCallback onEditTarget;

  static Key targetButtonKey(Object? id) => ValueKey('fav_target_btn_$id');

  static bool isUpperCircuit(MarketModel m) {
    final ltp = m.activePrice;
    final up = m.dh ?? 0.0;
    return ltp > 0 && up > 0 && ltp >= up * 0.999;
  }

  static bool isLowerCircuit(MarketModel m) {
    final ltp = m.activePrice;
    final low = m.dl ?? 0.0;
    return ltp > 0 && low > 0 && ltp <= low * 1.001;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final upColor = QuoteUIHelper.positiveColor(context);
    final downColor = QuoteUIHelper.negativeColor(context);
    final muted = QuoteUIHelper.labelColor(context);
    final primary = theme.colorScheme.primary;
    final ltp = market.activePrice;

    final upperHit = isUpperCircuit(market);
    final lowerHit = !upperHit && isLowerCircuit(market);

    final note = targetNote;
    final buyHit = note?.isBuyZoneHit(ltp) ?? false;
    final sellHit = note?.isSellTargetHit(ltp) ?? false;
    final anyHit = buyHit || sellHit;

    final String targetLabel;
    final Color targetColor;
    final IconData targetIcon;
    if (buyHit) {
      targetLabel = 'Buy Zone ≤ ${NumberFormatter.bdFormat(note!.buyBelow!)}';
      targetColor = upColor;
      targetIcon = Icons.gps_fixed_rounded;
    } else if (sellHit) {
      targetLabel = 'Target ≥ ${NumberFormatter.bdFormat(note!.sellAbove!)}';
      targetColor = primary;
      targetIcon = Icons.gps_fixed_rounded;
    } else if (note != null && (note.hasBuyBelow || note.hasSellAbove)) {
      final parts = <String>[
        if (note.hasBuyBelow) 'Buy ≤ ${NumberFormatter.bdFormat(note.buyBelow!)}',
        if (note.hasSellAbove)
          'Sell ≥ ${NumberFormatter.bdFormat(note.sellAbove!)}',
      ];
      targetLabel = parts.join(' • ');
      targetColor = primary;
      targetIcon = Icons.flag_outlined;
    } else {
      targetLabel = '+ Target';
      targetColor = muted;
      targetIcon = Icons.add_alert_outlined;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 5),
      child: Wrap(
        spacing: 5,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (saleableQty > 0)
            _MetaPill(
              icon: Icons.inventory_2_outlined,
              label:
                  'Pos: ${NumberFormatter.bdFormat(saleableQty, decimalPlaces: 0)}',
              color: upColor,
              isDark: isDark,
              emphasized: true,
            ),
          if (upperHit)
            _MetaPill(
              icon: Icons.north_rounded,
              label: 'UC',
              color: upColor,
              isDark: isDark,
              emphasized: true,
            ),
          if (lowerHit)
            _MetaPill(
              icon: Icons.south_rounded,
              label: 'LC',
              color: downColor,
              isDark: isDark,
              emphasized: true,
            ),
          Material(
            color: anyHit
                ? targetColor.withValues(alpha: isDark ? 0.24 : 0.14)
                : targetColor.withValues(alpha: isDark ? 0.12 : 0.07),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(5),
              side: BorderSide(
                color: targetColor.withValues(alpha: anyHit ? 0.55 : 0.25),
                width: anyHit ? 0.9 : 0.6,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: targetButtonKey(market.orderBook ?? market.shortName),
              onTap: onEditTarget,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(targetIcon, size: 11.5, color: targetColor),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        targetLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight: anyHit
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: targetColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (note != null && note.hasNote)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: GestureDetector(
                onTap: onEditTarget,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.sticky_note_2_outlined, size: 11, color: muted),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        note.note,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontStyle: FontStyle.italic,
                          color: muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.icon,
    required this.label,
    required this.color,
    required this.isDark,
    this.emphasized = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool isDark;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: color.withValues(alpha: emphasized ? 0.4 : 0.2),
          width: 0.6,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens a pro Material 3 bottom sheet to set/edit/clear a local Buy Zone,
/// Target Sell price, and short personal note for [market].
/// Returns `true` when the stored target/note changed.
Future<bool> showFavTargetNoteSheet(
  BuildContext context, {
  required MarketModel market,
  FavTargetNote? initial,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _FavTargetNoteSheet(market: market, initial: initial),
  );
  return result == true;
}

class _FavTargetNoteSheet extends StatefulWidget {
  const _FavTargetNoteSheet({required this.market, this.initial});

  final MarketModel market;
  final FavTargetNote? initial;

  @override
  State<_FavTargetNoteSheet> createState() => _FavTargetNoteSheetState();
}

class _FavTargetNoteSheetState extends State<_FavTargetNoteSheet> {
  late final TextEditingController _buyController;
  late final TextEditingController _sellController;
  late final TextEditingController _noteController;

  static final _priceFormatter = FilteringTextInputFormatter.allow(
    RegExp(r'^\d*\.?\d{0,2}'),
  );

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    final hasSavedPlan = init != null && !init.isEmpty;
    final ltp = widget.market.activePrice;

    final String defaultBuy = hasSavedPlan
        ? (init.hasBuyBelow ? init.buyBelow!.toStringAsFixed(2) : '')
        : (ltp > 0 ? ltp.toStringAsFixed(2) : '');
    final String defaultSell = hasSavedPlan
        ? (init.hasSellAbove ? init.sellAbove!.toStringAsFixed(2) : '')
        : (ltp > 0 ? (ltp * 1.10).toStringAsFixed(2) : '');

    _buyController = TextEditingController(text: defaultBuy);
    _sellController = TextEditingController(text: defaultSell);
    _noteController = TextEditingController(text: init?.note ?? '');
  }

  @override
  void dispose() {
    _buyController.dispose();
    _sellController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _applyPercentPreset(TextEditingController target, double multiplier) {
    final ltp = widget.market.activePrice;
    if (ltp <= 0) return;
    final price = (ltp * multiplier).clamp(0.1, 9999999.0);
    target.text = price.toStringAsFixed(2);
    setState(() {});
  }

  Future<void> _save() async {
    final buy = double.tryParse(_buyController.text.trim());
    final sell = double.tryParse(_sellController.text.trim());
    final noteText = _noteController.text.trim();
    final updated = FavTargetNote(
      buyBelow: (buy != null && buy > 0) ? buy : null,
      sellAbove: (sell != null && sell > 0) ? sell : null,
      note: noteText,
    );
    await FavTargetNoteStore.save(widget.market, updated);
    if (updated.isEmpty) {
      FavTargetAlertService.onTargetCleared(widget.market);
    } else {
      if (updated.hasBuyBelow || updated.hasSellAbove) {
        unawaited(LocalNotificationService.ensurePermissionGranted());
      }
      final ex = Get.isRegistered<ExchangeService>()
          ? Get.find<ExchangeService>()
                .exchangeFor(ExchangeScope.favorites)
                .name
                .toUpperCase()
          : 'DSE';
      FavTargetAlertService.onTargetSaved(
        widget.market,
        exchange: ex,
        previous: widget.initial,
        updated: updated,
      );
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _clear() async {
    await FavTargetNoteStore.remove(widget.market);
    FavTargetAlertService.onTargetCleared(widget.market);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final upColor = QuoteUIHelper.positiveColor(context);
    final downColor = QuoteUIHelper.negativeColor(context);
    final muted = QuoteUIHelper.labelColor(context);
    final ltp = widget.market.activePrice;
    final symbol = widget.market.shortName?.trim().isNotEmpty == true
        ? widget.market.shortName!.trim()
        : 'Stock';

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Container(
        key: const Key('fav_target_note_sheet'),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: isDark ? 0.2 : 0.1),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(Icons.gps_fixed_rounded, size: 18, color: primary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$symbol Target & Note',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: context.textColor,
                          ),
                        ),
                        if (ltp > 0)
                          Text(
                            'LTP ${NumberFormatter.bdFormat(ltp)}'
                            '${(widget.market.dl ?? 0) > 0 && (widget.market.dh ?? 0) > 0 ? ' • Limit ${NumberFormatter.bdFormat(widget.market.dl!)}–${NumberFormatter.bdFormat(widget.market.dh!)}' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 11,
                              color: muted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: Icon(Icons.close_rounded, size: 20, color: muted),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Buy Zone (≤)',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: upColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        TextField(
                          key: const Key('fav_target_buy_field'),
                          controller: _buyController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [_priceFormatter],
                          decoration: InputDecoration(
                            hintText: 'e.g. 305.00',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                        ),
                        if (ltp > 0) ...[
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 4,
                            children: [
                              _PresetChip(
                                label: '-2%',
                                color: upColor,
                                onTap: () =>
                                    _applyPercentPreset(_buyController, 0.98),
                              ),
                              _PresetChip(
                                label: '-5%',
                                color: upColor,
                                onTap: () =>
                                    _applyPercentPreset(_buyController, 0.95),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Target Sell (≥)',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        TextField(
                          key: const Key('fav_target_sell_field'),
                          controller: _sellController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [_priceFormatter],
                          decoration: InputDecoration(
                            hintText: 'e.g. 340.00',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                        ),
                        if (ltp > 0) ...[
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 4,
                            children: [
                              _PresetChip(
                                label: '+5%',
                                color: primary,
                                onTap: () =>
                                    _applyPercentPreset(_sellController, 1.05),
                              ),
                              _PresetChip(
                                label: '+10%',
                                color: primary,
                                onTap: () =>
                                    _applyPercentPreset(_sellController, 1.10),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Personal Note (saved on this device)',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: muted,
                ),
              ),
              const SizedBox(height: 4),
              TextField(
                key: const Key('fav_target_note_field'),
                controller: _noteController,
                maxLength: 80,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  hintText: 'e.g. Watch Q3 EPS or volume breakout',
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (widget.initial != null && !widget.initial!.isEmpty) ...[
                    Expanded(
                      child: OutlinedButton(
                        key: const Key('fav_target_clear_button'),
                        onPressed: _clear,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: downColor,
                          side: BorderSide(color: downColor.withValues(alpha: 0.5)),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text('Clear'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      key: const Key('fav_target_save_button'),
                      onPressed: _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'Save Plan',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(5),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    );
  }
}
