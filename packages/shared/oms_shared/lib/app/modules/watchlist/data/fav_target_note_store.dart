import 'package:flutter/foundation.dart';

import '../../../core/values/storage.dart';
import '../../../data/models/response/market_model.dart';
import '../../../data/services/storage_service.dart';

/// Local, device-only personal trading plan for a favourite instrument:
/// optional Buy Zone (`<=`), Target Sell (`>=`), and short personal note.
class FavTargetNote {
  const FavTargetNote({this.buyBelow, this.sellAbove, this.note = ''});

  final double? buyBelow;
  final double? sellAbove;
  final String note;

  bool get hasBuyBelow => buyBelow != null && buyBelow! > 0;
  bool get hasSellAbove => sellAbove != null && sellAbove! > 0;
  bool get hasNote => note.trim().isNotEmpty;
  bool get isEmpty => !hasBuyBelow && !hasSellAbove && !hasNote;

  bool isBuyZoneHit(double ltp) =>
      hasBuyBelow && ltp > 0 && ltp <= buyBelow!;

  bool isSellTargetHit(double ltp) =>
      hasSellAbove && ltp > 0 && ltp >= sellAbove!;

  bool isAnyHit(double ltp) => isBuyZoneHit(ltp) || isSellTargetHit(ltp);

  Map<String, dynamic> toJson() => {
    if (hasBuyBelow) 'buyBelow': buyBelow,
    if (hasSellAbove) 'sellAbove': sellAbove,
    if (hasNote) 'note': note.trim(),
  };

  factory FavTargetNote.fromJson(Map<dynamic, dynamic> json) {
    double? asPositiveDouble(dynamic raw) {
      if (raw == null) return null;
      final parsed = raw is num
          ? raw.toDouble()
          : double.tryParse(raw.toString().trim());
      if (parsed == null || !parsed.isFinite || parsed <= 0) return null;
      return parsed;
    }

    return FavTargetNote(
      buyBelow: asPositiveDouble(json['buyBelow']),
      sellAbove: asPositiveDouble(json['sellAbove']),
      note: (json['note']?.toString() ?? '').trim(),
    );
  }
}

/// Fast in-memory + GetStorage persistence for per-stock favourite targets and
/// notes. Keyed by normalized ISIN (so a target set on DSE also works on CSE),
/// falling back to uppercase symbol when ISIN is absent.
abstract final class FavTargetNoteStore {
  static const String _storageKey = 'fav_target_notes_v1';

  static Map<String, FavTargetNote>? _cache;
  static String? _loadedScope;

  /// Stable, sanitized account scope for the currently logged-in user (or
  /// empty string for guest / unauthenticated sessions) so personal targets &
  /// notes never bleed across accounts on a shared phone.
  static String activeUserScope() {
    final info = StorageService.getMap(StorageConstants.userInfo);
    if (info == null) return '';
    final detail = info['user_detail'];
    final candidates = <dynamic>[
      if (detail is Map) detail['investor_code'],
      if (detail is Map) detail['bo_id'],
      info['id'],
      info['username'],
    ];
    for (final raw in candidates) {
      final cleaned = (raw?.toString() ?? '')
          .trim()
          .toUpperCase()
          .replaceAll(RegExp(r'[^A-Z0-9_-]'), '');
      if (cleaned.isNotEmpty) return cleaned;
    }
    return '';
  }

  static String _scopedStorageKey([String? scope]) {
    final s = scope ?? activeUserScope();
    return s.isEmpty ? _storageKey : '${_storageKey}_$s';
  }

  static String? keyFor(MarketModel market) {
    final isin = (market.isinCode ?? '')
        .trim()
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (isin.isNotEmpty) return 'ISIN:$isin';
    final symbol = (market.shortName ?? market.ticker ?? '')
        .trim()
        .toUpperCase();
    if (symbol.isNotEmpty) return 'SYM:$symbol';
    return null;
  }

  static Map<String, FavTargetNote> _loadAll() {
    final scope = activeUserScope();
    final existing = _cache;
    if (existing != null && _loadedScope == scope) return existing;

    final raw = StorageService.getMap(_scopedStorageKey(scope));
    final loaded = <String, FavTargetNote>{};
    if (raw != null) {
      for (final entry in raw.entries) {
        if (entry.value is Map) {
          final parsed = FavTargetNote.fromJson(entry.value as Map);
          if (!parsed.isEmpty) {
            loaded[entry.key] = parsed;
          }
        }
      }
    }
    _loadedScope = scope;
    _cache = loaded;
    return loaded;
  }

  static FavTargetNote? forMarket(MarketModel market) {
    final key = keyFor(market);
    if (key == null) return null;
    return _loadAll()[key];
  }

  /// Fast O(1) check used by live tick flushes to skip alert evaluation when
  /// the user has not set any personal targets.
  static bool get hasAnyTargets {
    final all = _loadAll();
    if (all.isEmpty) return false;
    for (final note in all.values) {
      if (note.hasBuyBelow || note.hasSellAbove) return true;
    }
    return false;
  }

  /// Snapshot of all saved target/note entries (keyed by ISIN or symbol key).
  static Map<String, FavTargetNote> allEntries() =>
      Map<String, FavTargetNote>.unmodifiable(_loadAll());

  static Future<void> save(MarketModel market, FavTargetNote note) async {
    final key = keyFor(market);
    if (key == null) return;
    final all = _loadAll();
    if (note.isEmpty) {
      all.remove(key);
    } else {
      all[key] = note;
    }
    await _persist(all);
  }

  static Future<void> remove(MarketModel market) async {
    final key = keyFor(market);
    if (key == null) return;
    final all = _loadAll();
    if (all.remove(key) != null) {
      await _persist(all);
    }
  }

  static Future<void> _persist(Map<String, FavTargetNote> all) async {
    await StorageService.saveMap(_scopedStorageKey(), {
      for (final entry in all.entries) entry.key: entry.value.toJson(),
    });
  }

  /// Drops the in-memory cache when switching sessions (logout / login) so the
  /// next read loads the active account's own targets.
  static void onSessionChanged() {
    _cache = null;
    _loadedScope = null;
  }

  @visibleForTesting
  static void resetCache() {
    _cache = null;
    _loadedScope = null;
  }
}
