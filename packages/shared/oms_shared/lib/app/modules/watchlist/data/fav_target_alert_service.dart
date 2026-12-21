import 'package:broker_config/broker_config.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/extensions/market_model_extensions.dart';
import '../../../core/utils/helpers/formatter_helper.dart';
import '../../../core/utils/helpers/log_helper.dart';
import '../../../data/models/market_identifier.dart';
import '../../../data/models/response/market_model.dart';
import '../../../data/services/cse_market_service.dart';
import '../../../data/services/exchange_service.dart';
import '../../../data/services/local_notification_service.dart';
import '../../../data/services/storage_service.dart';
import '../../home/controllers/home_controller.dart';
import 'fav_target_note_store.dart';

enum FavTargetAlertKind {
  buyZone('Buy Zone'),
  targetSell('Target Sell');

  const FavTargetAlertKind(this.label);
  final String label;
}

/// One triggered target alert recorded for the user's in-app alert center.
class FavTriggeredAlert {
  const FavTriggeredAlert({
    required this.id,
    required this.targetKey,
    required this.symbol,
    required this.exchange,
    required this.kind,
    required this.hitPrice,
    required this.targetPrice,
    required this.triggeredAt,
    this.orderBook,
    this.note = '',
    this.read = false,
  });

  final String id;
  final String targetKey;
  final String symbol;
  final String exchange;
  final FavTargetAlertKind kind;
  final double hitPrice;
  final double targetPrice;
  final DateTime triggeredAt;
  final MarketIdentifier? orderBook;
  final String note;
  final bool read;

  FavTriggeredAlert copyWith({bool? read}) => FavTriggeredAlert(
    id: id,
    targetKey: targetKey,
    symbol: symbol,
    exchange: exchange,
    kind: kind,
    hitPrice: hitPrice,
    targetPrice: targetPrice,
    triggeredAt: triggeredAt,
    orderBook: orderBook,
    note: note,
    read: read ?? this.read,
  );

  String get title => kind == FavTargetAlertKind.buyZone
      ? '$symbol Buy Zone Hit'
      : '$symbol Target Sell Hit';

  String get body {
    final op = kind == FavTargetAlertKind.buyZone ? '≤' : '≥';
    final base =
        '$symbol reached ${NumberFormatter.bdFormat(hitPrice)} '
        '(${kind.label} $op ${NumberFormatter.bdFormat(targetPrice)}) • $exchange';
    if (note.trim().isNotEmpty) {
      return '$base — ${note.trim()}';
    }
    return base;
  }

  String get payload =>
      'fav_target:${exchange.toUpperCase()}:$symbol:${orderBook ?? ''}';

  Map<String, dynamic> toJson() => {
    'id': id,
    'targetKey': targetKey,
    'symbol': symbol,
    'exchange': exchange,
    'kind': kind.name,
    'hitPrice': hitPrice,
    'targetPrice': targetPrice,
    'triggeredAt': triggeredAt.toIso8601String(),
    if (orderBook != null) 'orderBook': orderBook,
    if (note.isNotEmpty) 'note': note,
    'read': read,
  };

  factory FavTriggeredAlert.fromJson(Map<dynamic, dynamic> json) {
    final kindName = json['kind']?.toString();
    final kind = kindName == FavTargetAlertKind.buyZone.name
        ? FavTargetAlertKind.buyZone
        : FavTargetAlertKind.targetSell;
    return FavTriggeredAlert(
      id: json['id']?.toString() ?? '',
      targetKey: json['targetKey']?.toString() ?? '',
      symbol: json['symbol']?.toString() ?? '',
      exchange: json['exchange']?.toString() ?? 'DSE',
      kind: kind,
      hitPrice: (json['hitPrice'] as num?)?.toDouble() ?? 0.0,
      targetPrice: (json['targetPrice'] as num?)?.toDouble() ?? 0.0,
      triggeredAt:
          DateTime.tryParse(json['triggeredAt']?.toString() ?? '') ??
          DateTime.now(),
      orderBook: marketIdentifierFromJson(json['orderBook']),
      note: json['note']?.toString() ?? '',
      read: json['read'] == true,
    );
  }
}

typedef FavNotificationDispatcher =
    Future<void> Function({
      required int id,
      required String title,
      required String body,
      String? payload,
    });

typedef FavPermissionChecker = Future<bool> Function();
typedef FavInAppBannerHandler = void Function(FavTriggeredAlert alert);

/// Evaluates live DSE & CSE market quotes against saved [FavTargetNote] plans,
/// fires real OS local notifications via [LocalNotificationService] with
/// exchange-scoped edge-triggered anti-spam protection (persisted per trading
/// day), shows a non-blocking foreground alert banner, and routes notification
/// taps straight to the stock's Details page.
abstract final class FavTargetAlertService {
  static const String _historyStorageKey = 'fav_triggered_alerts_v1';
  static const String _armedStorageKey = 'fav_target_armed_v1';
  static const int _maxHistory = 50;

  /// Reactive unread badge count + history revision notifier.
  static final ValueNotifier<int> unreadCount = ValueNotifier<int>(0);
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Override in tests to intercept OS notifications without platform channels.
  @visibleForTesting
  static FavNotificationDispatcher dispatcher =
      LocalNotificationService.showTargetAlertNotification;

  /// Override in tests to control permission responses without platform channels.
  @visibleForTesting
  static FavPermissionChecker permissionChecker =
      LocalNotificationService.ensurePermissionGranted;

  /// Override in tests to control passive permission status checks in the UI.
  @visibleForTesting
  static FavPermissionChecker statusChecker =
      LocalNotificationService.areNotificationsEnabled;

  /// Override in tests to inspect or silence foreground in-app banners.
  @visibleForTesting
  static FavInAppBannerHandler inAppBannerHandler = _showDefaultInAppBanner;

  /// Override in tests to supply deterministic dates for daily armed resets.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  static List<FavTriggeredAlert>? _history;
  static String? _loadedHistoryScope;
  static Set<String>? _armedTriggeredKeys;
  static String? _loadedArmedScope;
  static String? _armedDateStamp;
  static int _notifSeq = 40000;
  static bool _tapRegistered = false;

  static String _scopedKey(String base, [String? scope]) {
    final s = scope ?? FavTargetNoteStore.activeUserScope();
    return s.isEmpty ? base : '${base}_$s';
  }

  /// Warms persisted history (so [unreadCount] reflects unread alerts right
  /// after app launch), restores today's armed state, and registers OS
  /// notification tap routing. Safe and O(1) to call repeatedly.
  static void ensureLoaded() {
    _loadHistory();
    _loadArmedKeys();
    if (!_tapRegistered) {
      _tapRegistered = true;
      LocalNotificationService.onTapPayload = handleNotificationPayload;
    }
  }

  static List<FavTriggeredAlert> get alerts {
    ensureLoaded();
    return List<FavTriggeredAlert>.unmodifiable(_loadHistory());
  }

  static String _todayStamp() {
    final now = clock();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String _normExchange(String exchange) {
    final upper = exchange.trim().toUpperCase();
    return upper.isEmpty ? 'DSE' : upper;
  }

  static int _nextNotificationId() {
    _notifSeq = (_notifSeq + 1) % 900000;
    return 40000 + _notifSeq;
  }

  static List<FavTriggeredAlert> _loadHistory() {
    final scope = FavTargetNoteStore.activeUserScope();
    final existing = _history;
    if (existing != null && _loadedHistoryScope == scope) return existing;

    final raw = StorageService.getMap(_scopedKey(_historyStorageKey, scope));
    final loaded = <FavTriggeredAlert>[];
    final items = raw?['items'];
    if (items is List) {
      for (final entry in items) {
        if (entry is Map) {
          final alert = FavTriggeredAlert.fromJson(entry);
          if (alert.symbol.isNotEmpty) {
            loaded.add(alert);
          }
        }
      }
    }
    _loadedHistoryScope = scope;
    _history = loaded;
    unreadCount.value = loaded.where((a) => !a.read).length;
    return loaded;
  }

  static Set<String> _loadArmedKeys() {
    final scope = FavTargetNoteStore.activeUserScope();
    final today = _todayStamp();
    if (_armedTriggeredKeys != null &&
        _armedDateStamp == today &&
        _loadedArmedScope == scope) {
      return _armedTriggeredKeys!;
    }

    final raw = StorageService.getMap(_scopedKey(_armedStorageKey, scope));
    final loaded = <String>{};
    if (raw != null && raw['date']?.toString() == today) {
      final keys = raw['keys'];
      if (keys is List) {
        for (final entry in keys) {
          final s = entry?.toString() ?? '';
          if (s.isNotEmpty) loaded.add(s);
        }
      }
    }
    _loadedArmedScope = scope;
    _armedDateStamp = today;
    _armedTriggeredKeys = loaded;
    return loaded;
  }

  static Future<void> _persistHistory(List<FavTriggeredAlert> list) async {
    await StorageService.saveMap(_scopedKey(_historyStorageKey), {
      'items': list.map((a) => a.toJson()).toList(),
    });
  }

  static Future<void> _persistArmedKeys(Set<String> keys) async {
    await StorageService.saveMap(_scopedKey(_armedStorageKey), {
      'date': _armedDateStamp ?? _todayStamp(),
      'keys': keys.toList(growable: false),
    });
  }

  static void _removeArmedSlotsForKey(
    String key, {
    required bool removeBuy,
    required bool removeSell,
  }) {
    final armed = _loadArmedKeys();
    var changed = false;
    final toRemove = <String>[];
    for (final slot in armed) {
      if (removeBuy && slot.endsWith(':$key:buy')) {
        toRemove.add(slot);
      } else if (removeSell && slot.endsWith(':$key:sell')) {
        toRemove.add(slot);
      }
    }
    for (final slot in toRemove) {
      if (armed.remove(slot)) changed = true;
    }
    if (changed) {
      _persistArmedKeys(armed);
    }
  }

  /// Called after the user saves or edits a target for [market].
  ///
  /// Only re-arms thresholds that actually changed (so editing only a personal
  /// note does not re-fire an already-triggered Buy Zone or Target Sell alert).
  static void onTargetSaved(
    MarketModel market, {
    String exchange = 'DSE',
    FavTargetNote? previous,
    FavTargetNote? updated,
  }) {
    final key = FavTargetNoteStore.keyFor(market);
    if (key == null) return;
    final buyChanged =
        previous == null ||
        updated == null ||
        previous.buyBelow != updated.buyBelow;
    final sellChanged =
        previous == null ||
        updated == null ||
        previous.sellAbove != updated.sellAbove;
    _removeArmedSlotsForKey(
      key,
      removeBuy: buyChanged,
      removeSell: sellChanged,
    );
    evaluateQuotes([market], exchange: exchange);
  }

  /// Called when a target is cleared for [market].
  static void onTargetCleared(MarketModel market) {
    final key = FavTargetNoteStore.keyFor(market);
    if (key == null) return;
    _removeArmedSlotsForKey(key, removeBuy: true, removeSell: true);
  }

  /// Evaluates [quotes] from the live DSE or CSE tick flush.
  ///
  /// Fast-paths in O(1) when the user has no saved price targets.
  static void evaluateQuotes(
    Iterable<MarketModel> quotes, {
    required String exchange,
  }) {
    if (!FavTargetNoteStore.hasAnyTargets) return;
    ensureLoaded();

    final normEx = _normExchange(exchange);
    final armed = _loadArmedKeys();
    var armedChanged = false;

    for (final quote in quotes) {
      final group = (quote.group ?? '').trim().toUpperCase();
      if (group.isNotEmpty && group != 'PUBLIC' && group != 'SPUBLIC') {
        continue;
      }
      final ltp = quote.activePrice;
      if (ltp <= 0) continue;

      final note = FavTargetNoteStore.forMarket(quote);
      if (note == null || (!note.hasBuyBelow && !note.hasSellAbove)) continue;

      final targetKey = FavTargetNoteStore.keyFor(quote);
      if (targetKey == null) continue;

      // Exchange-scoped Buy Zone edge trigger (re-arms only on the SAME
      // exchange when price rebounds >0.5% above buyBelow, preventing DSE vs
      // CSE price spreads from ping-ponging into infinite spam).
      final buySlot = '$normEx:$targetKey:buy';
      if (note.hasBuyBelow) {
        if (note.isBuyZoneHit(ltp)) {
          if (armed.add(buySlot)) {
            armedChanged = true;
            _fireAlert(
              targetKey: targetKey,
              quote: quote,
              exchange: normEx,
              kind: FavTargetAlertKind.buyZone,
              hitPrice: ltp,
              targetPrice: note.buyBelow!,
              note: note.note,
            );
          }
        } else if (ltp > note.buyBelow! * 1.005) {
          if (armed.remove(buySlot)) {
            armedChanged = true;
          }
        }
      }

      // Exchange-scoped Target Sell edge trigger (re-arms when price drops
      // >0.5% below sellAbove on the same exchange).
      final sellSlot = '$normEx:$targetKey:sell';
      if (note.hasSellAbove) {
        if (note.isSellTargetHit(ltp)) {
          if (armed.add(sellSlot)) {
            armedChanged = true;
            _fireAlert(
              targetKey: targetKey,
              quote: quote,
              exchange: normEx,
              kind: FavTargetAlertKind.targetSell,
              hitPrice: ltp,
              targetPrice: note.sellAbove!,
              note: note.note,
            );
          }
        } else if (ltp < note.sellAbove! * 0.995) {
          if (armed.remove(sellSlot)) {
            armedChanged = true;
          }
        }
      }
    }

    if (armedChanged) {
      _persistArmedKeys(armed);
    }
  }

  static void _fireAlert({
    required String targetKey,
    required MarketModel quote,
    required String exchange,
    required FavTargetAlertKind kind,
    required double hitPrice,
    required double targetPrice,
    required String note,
  }) {
    final symbol = quote.shortName?.trim().isNotEmpty == true
        ? quote.shortName!.trim()
        : (quote.ticker?.trim() ?? 'Stock');
    final now = clock();
    final alert = FavTriggeredAlert(
      id: '${now.microsecondsSinceEpoch}_${_nextNotificationId()}',
      targetKey: targetKey,
      symbol: symbol,
      exchange: exchange,
      kind: kind,
      hitPrice: hitPrice,
      targetPrice: targetPrice,
      triggeredAt: now,
      orderBook: quote.orderBook,
      note: note,
      read: false,
    );

    final list = _loadHistory();
    list.insert(0, alert);
    if (list.length > _maxHistory) {
      list.removeRange(_maxHistory, list.length);
    }
    unreadCount.value = list.where((a) => !a.read).length;
    revision.value++;
    _persistHistory(list);

    _dispatchOsNotification(alert);
    try {
      inAppBannerHandler(alert);
    } catch (e) {
      debugLog(() => 'In-app target banner skipped: $e');
    }
  }

  /// Passive check used by UI sheets to show a warning banner if device
  /// notifications are disabled.
  static Future<bool> areNotificationsEnabled() => statusChecker();

  /// Sends a real test local notification so the user can verify device
  /// notification permission, sound, and heads-up banner delivery immediately.
  ///
  /// Returns `true` only when OS notification permission is granted AND the
  /// OS notification was dispatched without error.
  static Future<bool> sendTestNotification() async {
    final granted = await permissionChecker();
    if (!granted) return false;

    final now = clock();
    final alert = FavTriggeredAlert(
      id: 'test_${now.microsecondsSinceEpoch}',
      targetKey: 'TEST',
      symbol: 'Target Alert',
      exchange: 'TEST',
      kind: FavTargetAlertKind.targetSell,
      hitPrice: 110.0,
      targetPrice: 110.0,
      triggeredAt: now,
      note: 'Local notifications are active on this device',
      read: true,
    );
    return _dispatchOsNotification(alert);
  }

  static Future<bool> _dispatchOsNotification(FavTriggeredAlert alert) async {
    try {
      await dispatcher(
        id: _nextNotificationId(),
        title: alert.title,
        body: alert.body,
        payload: alert.payload,
      );
      return true;
    } catch (e) {
      debugLog(() => 'Local target notification skipped: $e');
      return false;
    }
  }

  static void _showDefaultInAppBanner(FavTriggeredAlert alert) {
    if (Get.overlayContext == null ||
        WidgetsBinding.instance is! WidgetsFlutterBinding) {
      return;
    }
    final isBuy = alert.kind == FavTargetAlertKind.buyZone;
    Get.snackbar(
      alert.title,
      alert.body,
      snackPosition: SnackPosition.top,
      backgroundColor: isBuy
          ? const Color(0xFF1B5E20).withValues(alpha: 0.94)
          : const Color(0xFF0D47A1).withValues(alpha: 0.94),
      colorText: Colors.white,
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      borderRadius: 10,
      duration: const Duration(seconds: 4),
      icon: Icon(
        isBuy ? Icons.gps_fixed_rounded : Icons.notifications_active_rounded,
        color: Colors.white,
      ),
      onTap: (_) => handleNotificationPayload(alert.payload),
    );
  }

  /// Parses a notification tap payload (`fav_target:<EXCHANGE>:<SYMBOL>:<OB>`)
  /// and opens that stock's Details screen on the matching exchange.
  static bool handleNotificationPayload(String payload) {
    if (!payload.startsWith('fav_target:')) return false;
    final parts = payload.split(':');
    if (parts.length < 3) return false;

    final exchangeName = parts[1].trim().toUpperCase();
    final symbol = parts[2].trim();
    final rawOb = parts.length >= 4 ? parts.sublist(3).join(':').trim() : '';
    final orderBook = rawOb.isEmpty ? null : marketIdentifierFromJson(rawOb);

    if (symbol.isEmpty || exchangeName == 'TEST') return false;
    if (!Get.isRegistered<HomeController>()) return false;

    final homeCon = Get.find<HomeController>();
    final isCse = exchangeName == 'CSE';
    final List<MarketModel> pool;
    if (isCse && Get.isRegistered<CseMarketService>()) {
      pool = Get.find<CseMarketService>().quotes;
    } else {
      pool = homeCon.marketList;
    }

    MarketModel? match;
    if (orderBook != null) {
      for (final m in pool) {
        if (m.orderBook == orderBook) {
          match = m;
          break;
        }
      }
    }
    if (match == null) {
      final upper = symbol.toUpperCase();
      for (final m in pool) {
        final group = (m.group ?? '').trim().toUpperCase();
        if (group.isNotEmpty && group != 'PUBLIC' && group != 'SPUBLIC') {
          continue;
        }
        if ((m.shortName ?? '').trim().toUpperCase() == upper) {
          match = m;
          break;
        }
      }
    }
    if (match == null && orderBook != null) {
      for (final m in homeCon.favMarketParseList) {
        if (m.orderBook == orderBook) {
          match = m;
          break;
        }
      }
    }

    final resolvedOb = match?.orderBook ?? orderBook;
    if (resolvedOb == null) return false;

    if (Get.isRegistered<ExchangeService>()) {
      final targetExchange = isCse ? StockExchange.cse : StockExchange.dse;
      Get.find<ExchangeService>().select(
        targetExchange,
        scope: ExchangeScope.quoteTrade,
      );
    }

    homeCon.goBottomNabBarPage(
      1,
      resolvedOb,
      sourceScope: ExchangeScope.quoteTrade,
      selectedMarket: match,
    );
    homeCon.loadComanyDividentEPS(symbol);
    return true;
  }

  static Future<void> markAllRead() async {
    final list = _loadHistory();
    var changed = false;
    for (var i = 0; i < list.length; i++) {
      if (!list[i].read) {
        list[i] = list[i].copyWith(read: true);
        changed = true;
      }
    }
    unreadCount.value = 0;
    if (changed) {
      revision.value++;
      await _persistHistory(list);
    }
  }

  static Future<void> clearHistory() async {
    final list = _loadHistory();
    list.clear();
    unreadCount.value = 0;
    revision.value++;
    await _persistHistory(list);
  }

  /// Clears in-memory alert history and armed keys when a user logs out or
  /// switches accounts, then refreshes the badge for the active account.
  static void onSessionChanged() {
    _history = null;
    _loadedHistoryScope = null;
    _armedTriggeredKeys = null;
    _loadedArmedScope = null;
    _armedDateStamp = null;
    if (FavTargetNoteStore.activeUserScope().isEmpty) {
      unreadCount.value = 0;
    } else {
      _loadHistory();
      _loadArmedKeys();
    }
    revision.value++;
  }

  /// Drops in-memory caches while keeping persisted storage intact — useful for
  /// testing app-restart restoration.
  @visibleForTesting
  static void clearMemoryCacheForTesting() {
    _history = null;
    _loadedHistoryScope = null;
    _armedTriggeredKeys = null;
    _loadedArmedScope = null;
    _armedDateStamp = null;
    unreadCount.value = 0;
    revision.value = 0;
  }

  @visibleForTesting
  static void resetForTesting() {
    _history = null;
    _loadedHistoryScope = null;
    _armedTriggeredKeys = null;
    _loadedArmedScope = null;
    _armedDateStamp = null;
    _tapRegistered = false;
    unreadCount.value = 0;
    revision.value = 0;
    clock = DateTime.now;
    dispatcher = LocalNotificationService.showTargetAlertNotification;
    permissionChecker = LocalNotificationService.ensurePermissionGranted;
    statusChecker = LocalNotificationService.areNotificationsEnabled;
    inAppBannerHandler = _showDefaultInAppBanner;
  }
}
