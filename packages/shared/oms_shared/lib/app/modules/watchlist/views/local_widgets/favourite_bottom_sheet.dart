import 'package:flutter/services.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/extensions/market_model_extensions.dart';
import '../../../../core/utils/helpers/app_helper.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../core/utils/helpers/log_helper.dart';
import '../../../../core/values/colors.dart';
import '../../../../core/values/storage.dart';
import '../../../../data/models/request/add_fav_item_request.dart'
    show AddFavItemRequest;
import '../../../../data/models/response/market_model.dart';
import '../../../../data/services/storage_service.dart';
import '../../../home/controllers/home_controller.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';

/// Opens the Watchlist picker bottom sheet for [model].
/// If the user is not logged in, displays the standard login-required alert
/// (`Helpers.showLoginRequiredDialog()`) instead.
void favouriteBottomSheet(BuildContext ctx, MarketModel model) {
  final token = StorageService.readSync<String>(StorageConstants.token);
  if (token == null || token.trim().isEmpty) {
    Helpers.showLoginRequiredDialog();
    return;
  }

  final homeCon = Get.find<HomeController>();
  if (model.orderBook != null && homeCon.isFav(model.orderBook!)) {
    return;
  }
  if (homeCon.favCatList.isEmpty) {
    homeCon.getFavCategory();
  } else if (homeCon.selectFavCatId == 0 &&
      homeCon.favCatList.first.id != null) {
    homeCon.selectFavCatId = homeCon.favCatList.first.id!;
  }

  showModalBottomSheet<void>(
    context: ctx,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _FavouriteWatchlistSheet(model: model),
  );
}

/// Opens the unified pro bottom sheet for creating a new watchlist or renaming
/// an existing one, sharing the exact same visual language as [favouriteBottomSheet].
void showWatchlistNameSheet(
  BuildContext ctx, {
  bool isRename = false,
  String? initialName,
}) {
  final token = StorageService.readSync<String>(StorageConstants.token);
  if (token == null || token.trim().isEmpty) {
    Helpers.showLoginRequiredDialog();
    return;
  }

  final homeCon = Get.find<HomeController>();
  homeCon.watchlistTextEditField.text = isRename ? (initialName ?? '') : '';

  showModalBottomSheet<void>(
    context: ctx,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _WatchlistNameSheet(isRename: isRename),
  );
}

class _FavouriteWatchlistSheet extends StatelessWidget {
  const _FavouriteWatchlistSheet({required this.model});

  final MarketModel model;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final labelColor = QuoteUIHelper.labelColor(context);
    final dividerColor = context.dividerColor.withValues(alpha: 0.5);
    final accentColor = ColorConstants.secondaryColorLight;

    final symbol = model.shortName?.trim().isNotEmpty == true
        ? model.shortName!.trim()
        : '--';
    final fullName = model.fullName?.trim() ?? '';
    final price = model.activePrice;
    final pct = model.percentageChange;
    final Color pctColor = model.isGainer
        ? QuoteUIHelper.positiveColor(context)
        : (model.isLoser
              ? QuoteUIHelper.negativeColor(context)
              : ColorConstants.unchangedColor);

    final maxListHeight = (MediaQuery.sizeOf(context).height * 0.42).clamp(
      180.0,
      360.0,
    );

    return Container(
      key: const Key('favourite_watchlist_sheet'),
      decoration: BoxDecoration(
        color: isDark ? context.cardColor : theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(
          top: BorderSide(
            color: context.borderSideColor.withValues(alpha: 0.65),
            width: 0.8,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                decoration: BoxDecoration(
                  color: labelColor.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header: Heart icon + Title + Stock Summary + Close button
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 10, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.favorite_rounded,
                      color: Color(0xFFEF4444),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Add to Watchlist',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: context.textColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                fullName.isNotEmpty
                                    ? '$symbol · $fullName'
                                    : symbol,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 11.5,
                                  color: labelColor,
                                ),
                              ),
                            ),
                            if (price > 0) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: pctColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  '${NumberFormatter.bdFormat(price)} (${pct > 0 ? '+' : ''}${pct.toStringAsFixed(2)}%)',
                                  maxLines: 1,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: pctColor,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Get.back(),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: labelColor,
                    ),
                  ),
                ],
              ),
            ),

            Divider(height: 1, thickness: 0.7, color: dividerColor),

            // Watchlist category selector header + quick "+ New List" action
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'SELECT WATCHLIST',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                        color: labelColor,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('favourite_new_watchlist_button'),
                    onPressed: () => showWatchlistNameSheet(context),
                    style: TextButton.styleFrom(
                      foregroundColor: accentColor,
                      backgroundColor: accentColor.withValues(
                        alpha: isDark ? 0.14 : 0.08,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 15),
                    label: const Text(
                      'New List',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxListHeight),
              child: GetBuilder<HomeController>(
                builder: (homeCont) {
                  if (homeCont.isGetFavCat && homeCont.favCatList.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        ),
                      ),
                    );
                  }
                  if (homeCont.favCatList.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 20,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.bookmark_add_outlined,
                            size: 32,
                            color: labelColor.withValues(alpha: 0.7),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'No watchlists yet',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: context.textColor,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Create your first watchlist to save favourite stocks.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                              color: labelColor,
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () => showWatchlistNameSheet(context),
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Create New Watchlist'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: accentColor,
                              side: BorderSide(color: accentColor),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                    shrinkWrap: true,
                    itemCount: homeCont.favCatList.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final favCat = homeCont.favCatList.elementAt(index);
                      final id = favCat.id ?? 0;
                      final isSelected = homeCont.selectFavCatId == id && id > 0;

                      return Material(
                        key: ValueKey('fav_cat_$id'),
                        color: isSelected
                            ? accentColor.withValues(alpha: isDark ? 0.16 : 0.09)
                            : (isDark
                                  ? theme.colorScheme.surfaceContainerHigh
                                        .withValues(alpha: 0.4)
                                  : theme.colorScheme.surfaceContainerLowest),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: isSelected
                                ? accentColor
                                : context.borderSideColor.withValues(
                                    alpha: 0.55,
                                  ),
                            width: isSelected ? 1.2 : 0.8,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: id > 0
                              ? () => homeCont.changeFavCatId(id)
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.bookmark_rounded
                                      : Icons.bookmark_border_rounded,
                                  size: 19,
                                  color: isSelected ? accentColor : labelColor,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    favCat.name?.trim().isNotEmpty == true
                                        ? favCat.name!.trim()
                                        : 'Watchlist',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontSize: 14,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: isSelected
                                          ? accentColor
                                          : context.textColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  isSelected
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  size: 20,
                                  color: isSelected
                                      ? accentColor
                                      : labelColor.withValues(alpha: 0.55),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),

            const SizedBox(height: 6),
            Divider(height: 1, thickness: 0.7, color: dividerColor),

            // Footer actions: Cancel + Save
            GetBuilder<HomeController>(
              builder: (homeCon) {
                final ob = model.orderBook;
                final canSave =
                    !homeCon.isAddFavCat &&
                    homeCon.favCatList.isNotEmpty &&
                    homeCon.selectFavCatId > 0 &&
                    ob != null;

                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: OutlinedButton(
                          onPressed: homeCon.isAddFavCat
                              ? null
                              : () => Get.back(),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            side: BorderSide(color: context.borderColor),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Text(
                            'Cancel',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: context.textColor,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 6,
                        child: ElevatedButton(
                          key: const Key('favourite_save_button'),
                          onPressed: homeCon.isAddFavCat
                              ? null
                              : () {
                                  if (homeCon.selectFavCatId == 0) {
                                    Helpers.snackbarForErorr2(
                                      bodyText: 'Please select a watchlist',
                                    );
                                    return;
                                  }
                                  if (ob == null) {
                                    Helpers.snackbarForErorr2(
                                      bodyText: 'Select instrument',
                                    );
                                    return;
                                  }
                                  final requestData = AddFavItemRequest(
                                    tableId: homeCon.selectFavCatId,
                                    ticker:
                                        model.ticker ?? model.shortName ?? '',
                                    group:
                                        model.group ?? model.marketType ?? '',
                                    oderBook: ob,
                                  );
                                  printLog(
                                    'requestData ${requestData.toJson()}',
                                  );
                                  homeCon.addMarketDataToFav(requestData);
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: canSave
                                ? QuoteUIHelper.positiveColor(context)
                                : labelColor.withValues(alpha: 0.35),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            minimumSize: const Size(0, 44),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: homeCon.isAddFavCat
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'Save to Watchlist',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _WatchlistNameSheet extends StatefulWidget {
  const _WatchlistNameSheet({required this.isRename});

  final bool isRename;

  @override
  State<_WatchlistNameSheet> createState() => _WatchlistNameSheetState();
}

class _WatchlistNameSheetState extends State<_WatchlistNameSheet> {
  static const int _maxLength = 60;

  HomeController get _homeCon => Get.find<HomeController>();

  void _submit() {
    final name = _homeCon.watchlistTextEditField.text.trim();
    if (name.isEmpty) {
      Helpers.snackbarForErorr2(bodyText: 'Please enter a watchlist name');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    if (widget.isRename) {
      _homeCon.updateFavTableName();
    } else {
      _homeCon.createFavCategory();
    }
  }

  void _close() {
    FocusManager.instance.primaryFocus?.unfocus();
    _homeCon.watchlistTextEditField.clear();
    Get.back();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final labelColor = QuoteUIHelper.labelColor(context);
    final dividerColor = context.dividerColor.withValues(alpha: 0.5);
    final accentColor = ColorConstants.secondaryColorLight;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        key: const Key('create_watchlist_sheet'),
        decoration: BoxDecoration(
          color: isDark ? context.cardColor : theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border(
            top: BorderSide(
              color: context.borderSideColor.withValues(alpha: 0.65),
              width: 0.8,
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(top: 10, bottom: 8),
                  decoration: BoxDecoration(
                    color: labelColor.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 10, 12),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        widget.isRename
                            ? Icons.edit_outlined
                            : Icons.playlist_add_rounded,
                        color: accentColor,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.isRename
                                ? 'Rename Watchlist'
                                : 'Create New Watchlist',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: context.textColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.isRename
                                ? 'Update the name of your selected watchlist'
                                : 'Group your favourite stocks into a custom list',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 11.5,
                              color: labelColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      visualDensity: VisualDensity.compact,
                      onPressed: _close,
                      icon: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: labelColor,
                      ),
                    ),
                  ],
                ),
              ),

              Divider(height: 1, thickness: 0.7, color: dividerColor),

              // Input field
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _homeCon.watchlistTextEditField,
                  builder: (context, value, _) {
                    final charCount = value.text.trim().length;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'WATCHLIST NAME',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                color: labelColor,
                              ),
                            ),
                            Text(
                              '$charCount/$_maxLength',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10,
                                color: labelColor,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          key: const Key('create_watchlist_name_field'),
                          controller: _homeCon.watchlistTextEditField,
                          autofocus: true,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.done,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(_maxLength),
                          ],
                          onFieldSubmitted: (_) => _submit(),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: context.textColor,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            filled: true,
                            fillColor: isDark
                                ? theme.colorScheme.surfaceContainerHigh
                                      .withValues(alpha: 0.45)
                                : context.tapBg.withValues(alpha: 0.65),
                            hintText: 'e.g. Blue Chips, Swing Trades',
                            hintStyle: TextStyle(
                              fontSize: 13.5,
                              color: labelColor.withValues(alpha: 0.8),
                            ),
                            prefixIcon: Icon(
                              Icons.bookmark_border_rounded,
                              size: 19,
                              color: labelColor,
                            ),
                            suffixIcon: value.text.isNotEmpty
                                ? IconButton(
                                    tooltip: 'Clear',
                                    onPressed: () =>
                                        _homeCon.watchlistTextEditField.clear(),
                                    icon: Icon(
                                      Icons.cancel_rounded,
                                      size: 17,
                                      color: labelColor,
                                    ),
                                  )
                                : null,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(
                                color: context.borderSideColor.withValues(
                                  alpha: 0.65,
                                ),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(
                                color: context.borderSideColor.withValues(
                                  alpha: 0.65,
                                ),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(
                                color: accentColor,
                                width: 1.4,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),

              Divider(height: 1, thickness: 0.7, color: dividerColor),

              // Footer actions: Cancel + Save
              GetBuilder<HomeController>(
                builder: (logic) {
                  return ValueListenableBuilder<TextEditingValue>(
                    valueListenable: logic.watchlistTextEditField,
                    builder: (context, value, _) {
                      final hasText = value.text.trim().isNotEmpty;
                      final canSubmit = !logic.isCreateFavCat && hasText;
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 4,
                              child: OutlinedButton(
                                onPressed: logic.isCreateFavCat ? null : _close,
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                  side: BorderSide(color: context.borderColor),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: Text(
                                  'Cancel',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: context.textColor,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 6,
                              child: ElevatedButton(
                                key: const Key('create_watchlist_save_button'),
                                onPressed: logic.isCreateFavCat
                                    ? null
                                    : _submit,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: canSubmit
                                      ? QuoteUIHelper.positiveColor(context)
                                      : labelColor.withValues(alpha: 0.35),
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  minimumSize: const Size(0, 44),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: logic.isCreateFavCat
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Text(
                                        widget.isRename
                                            ? 'Save Changes'
                                            : 'Create Watchlist',
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
