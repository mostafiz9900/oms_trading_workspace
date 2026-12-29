import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/values/colors.dart';
import '../../../../data/models/response/market_model.dart';
import '../../../../data/services/exchange_service.dart';
import '../../../../global_widgets/visible_get_builder.dart';
import '../../../home/controllers/home_controller.dart';

import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_treemap/treemap.dart';
import 'package:getxify/getxify.dart';

import '../../../../global_widgets/loaders/market_map_loader.dart';

class MarketMapWidget extends StatefulWidget {
  const MarketMapWidget({super.key});

  @override
  State<MarketMapWidget> createState() => _MarketMapWidgetState();
}

class _MarketMapWidgetState extends State<MarketMapWidget> {
  static const Duration _recomputeInterval = Duration(seconds: 2);
  String? _selectedSector;
  List<MarketModel> _cachedAllSortedSource = const [];
  Object? _cachedFeedIdentity;
  DateTime? _lastSourceComputedAt;

  // =========================================================================
  // =========================================================================
  double _parseChgToDouble(dynamic raw) {
    try {
      if (raw == null) return 0.0;
      if (raw is num) return raw.toDouble();
      if (raw is String) {
        var s = raw.trim();
        if (s.isEmpty) return 0.0;
        if (s.endsWith('%')) s = s.substring(0, s.length - 1).trim();
        s = s.replaceAll('\u2212', '-');
        s = s.replaceAll(',', '');
        s = s.replaceAll('\u00A0', '').trim();
        if (s.isEmpty) return 0.0;
        final d = double.tryParse(s);
        if (d != null) return d;
        final cleaned = RegExp(r'[^0-9\.\-]')
            .allMatches(s)
            .map((m) => m.group(0))
            .join();
        final d2 = double.tryParse(cleaned);
        return d2 ?? 0.0;
      }
      return 0.0;
    } catch (e) {
      return 0.0;
    }
  }

  double getChgSafe(MarketModel m) {
    try {
      double parsedChg = _parseChgToDouble(m.chg);

      if (parsedChg == 0.0) {
        final double currentPrice = m.last ?? m.close ?? 0.0;
        final double refPrice = m.reference ?? 0.0;

        if (refPrice > 0 && currentPrice > 0) {
          parsedChg = ((currentPrice - refPrice) / refPrice) * 100;
        } else if (m.d != null && refPrice > 0) {
          parsedChg = (m.d! / refPrice) * 100;
        }
      }

      if (parsedChg.isNaN || parsedChg.isInfinite) return 0.0;
      return parsedChg;
    } catch (e) {
      return 0.0;
    }
  }

  List<MarketModel> _buildGroupedAndSortedSourceParsed(
    List<MarketModel> markets,
  ) {
    final Map<String, List<MarketModel>> groups = {};
    for (final m in markets) {
      final sec = (m.sector ?? 'Unknown').trim();
      groups.putIfAbsent(sec, () => []).add(m);
    }

    const double zeroTol = 1e-9;
    final List<MarketModel> flattened = [];

    for (final entry in groups.entries) {
      final items = List<MarketModel>.from(entry.value);
      final Map<MarketModel, int> origIdx = {};
      final Map<MarketModel, double> chgByModel = {};
      for (var i = 0; i < items.length; i++) {
        origIdx[items[i]] = i;
        chgByModel[items[i]] = getChgSafe(items[i]);
      }

      items.sort((a, b) {
        final double da = chgByModel[a] ?? 0.0;
        final double db = chgByModel[b] ?? 0.0;

        final bool aPos = da > zeroTol;
        final bool bPos = db > zeroTol;
        final bool aZero = da.abs() <= zeroTol;
        final bool bZero = db.abs() <= zeroTol;

        int classA = aPos ? 2 : (aZero ? 1 : 0);
        int classB = bPos ? 2 : (bZero ? 1 : 0);
        if (classA != classB) return classB - classA;

        if (classA == 2) return db.compareTo(da);
        if (classA == 1) return (origIdx[a] ?? 0).compareTo(origIdx[b] ?? 0);
        return da.compareTo(db);
      });

      flattened.addAll(items);
    }

    return flattened;
  }

  Color sectorTileColor(double? sectorValue) {
    final double rawValue = sectorValue ?? 0.0;
    final double c = rawValue.isFinite ? rawValue : 0.0;
    if (c > 0.005) {
      return ColorConstants.forestGreen;
    } else if (c < -0.005) {
      return ColorConstants.coralRed;
    } else {
      return ColorConstants.buttonColorLight.withAlpha(204);
    }
  }

  String formatChgText(double changeVal) {
    if (!changeVal.isFinite) changeVal = 0.0;
    if (changeVal.abs() < 0.005) {
      return '0.00%';
    }
    final String prefix = changeVal > 0 ? '+' : '';
    return '$prefix${changeVal.toStringAsFixed(2)}%';
  }

  // =========================================================================
  // 🚀 Perfect UI: Left-Center Aligned & Fully Responsive Texts
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final double screenWidth = MediaQuery.sizeOf(context).width;
    final double screenHeight = MediaQuery.sizeOf(context).height;
    final double responsiveHeight = screenHeight.isFinite
        ? (screenHeight * 0.65).clamp(400.0, 800.0).toDouble()
        : 400.0;

    return VisibleGetBuilder<HomeController>(
      id: 'marketList',
      builder: (homeController) {
        final feed = homeController.marketOverviewFeed;
        if (feed.quotes.length < 20) {
          _cachedAllSortedSource = const [];
          _lastSourceComputedAt = null;
          return MarketMapLoader(height: responsiveHeight);
        }
        final now = DateTime.now();
        final shouldRecompute =
            _cachedAllSortedSource.isEmpty ||
            !identical(_cachedFeedIdentity, feed) ||
            _lastSourceComputedAt == null ||
            now.difference(_lastSourceComputedAt!) >= _recomputeInterval;
        if (shouldRecompute) {
          final visibleList = feed.quotes
              .where((m) => m.group == "PUBLIC" && m.board == "Main Board")
              .toList();
          if (visibleList.isEmpty) {
            return MarketMapLoader(height: responsiveHeight);
          }
          _cachedAllSortedSource = _buildGroupedAndSortedSourceParsed(
            visibleList,
          );
          _cachedFeedIdentity = feed;
          _lastSourceComputedAt = now;
        }
        final List<MarketModel> allSortedSource = _cachedAllSortedSource;

        List<MarketModel> displayedSource = _selectedSector == null
            ? allSortedSource
            : allSortedSource
                  .where(
                    (m) => (m.sector ?? 'Unknown').trim() == _selectedSector,
                  )
                  .toList();

        // If the selected sector no longer exists in the active feed (e.g.
        // exchange switched), reset back to the main map instead of trapping
        // the user on an empty view with no Back button.
        if (_selectedSector != null && displayedSource.isEmpty) {
          _selectedSector = null;
          displayedSource = allSortedSource;
        }

        if (displayedSource.isEmpty) {
          return SizedBox(
            height: responsiveHeight,
            width: screenWidth,
            child: Center(
              child: Text(
                'No data available for this sector',
                style: TextStyle(
                  color: context.textColor.withAlpha(179),
                  fontSize: 14,
                ),
              ),
            ),
          );
        }

        final List<double> itemWeights = [];
        double maxTurnover = 0.0;

        for (final m in displayedSource) {
          double turnover = 1.0;
          if (m.val != null && m.val! > 0) {
            turnover = m.val!;
          } else if ((m.volume ?? 0) > 0) {
            final double price = m.close ?? m.last ?? m.reference ?? 0.0;
            if (price > 0) {
              turnover = m.volume!.toDouble() * price;
            }
          }
          if (turnover.isNaN || turnover.isInfinite || turnover <= 0.0) {
            turnover = 1.0;
          }
          if (turnover > 1e15) turnover = 1e15;

          itemWeights.add(turnover);
          if (turnover > maxTurnover) maxTurnover = turnover;
        }

        // Normalize the weights before passing them to Syncfusion. Its squarified
        // layout computes tile areas from their sum; very large market values can
        // otherwise overflow intermediate calculations and produce NaN geometry.
        final double safeMaxTurnover = maxTurnover.isFinite && maxTurnover > 0
            ? maxTurnover
            : 1.0;
        for (int i = 0; i < itemWeights.length; i++) {
          final double normalized = itemWeights[i] / safeMaxTurnover;
          itemWeights[i] = normalized.isFinite && normalized > 0
              ? normalized.clamp(0.01, 1.0).toDouble()
              : 0.01;
        }

        final bool isZoomed = _selectedSector != null;

        return RepaintBoundary(
          child: Container(
            constraints: BoxConstraints(
              minHeight: responsiveHeight,
              maxHeight: responsiveHeight,
              maxWidth: screenWidth,
            ),
            margin: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(0),
            ),
            child: Column(
              children: [
                // --- 1. Header Area ---
                SizedBox(
                  height: 38,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(color: context.tapBg),
                    child: Row(
                      children: [
                        if (isZoomed)
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _selectedSector = null;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Get.theme.scaffoldBackgroundColor,
                                border: Border.all(
                                  color: context.borderSideColor.withAlpha(128),
                                  width: 1.0,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.arrow_back_ios_new_rounded,
                                    color: context.textColor,
                                    size: 12,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Back',
                                    style: TextStyle(
                                      color: context.textColor,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (isZoomed) const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            isZoomed ? _selectedSector! : "Market Map Overview",
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: context.textColor,
                                ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!isZoomed)
                          Row(
                            children: [
                              Icon(
                                Icons.touch_app_rounded,
                                size: 12,
                                color: context.textColor.withAlpha(153),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                "Tap to zoom",
                                style: TextStyle(
                                  fontSize: 10,
                                  color: context.textColor.withAlpha(153),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),

                // --- 2. Treemap Area ---
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      if (!constraints.hasBoundedWidth ||
                          !constraints.hasBoundedHeight ||
                          constraints.maxWidth <= 0 ||
                          constraints.maxHeight <= 0) {
                        return const SizedBox.shrink();
                      }

                      return ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(6),
                        ),
                        child: SfTreemap(
                          key: ValueKey(_selectedSector ?? 'ALL'),
                          dataCount: displayedSource.length,
                          weightValueMapper: (int index) {
                            double w = itemWeights[index];
                            if (w.isNaN || w.isInfinite || w <= 0) return 1.0;
                            return w;
                          },
                          enableDrilldown: false,
                          levels: [
                            // 🚀 Level 0: Sector Titles
                            if (!isZoomed)
                              TreemapLevel(
                                groupMapper: (int index) =>
                                    (displayedSource[index].sector ??
                                    'Unknown'),
                                padding: EdgeInsets.zero,
                                color: const Color(
                                  0xFF141414,
                                ), // 🚀 অরিজিনাল ডার্ক কালার ফিরে এসেছে
                                labelBuilder:
                                    (BuildContext context, TreemapTile tile) {
                                      // Bound the label area so it cannot consume the
                                      // sector tile and leave no room for child tiles.
                                      return SizedBox(
                                        height: 12,
                                        child: IgnorePointer(
                                          child: Container(
                                            alignment: Alignment.centerLeft,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 2.0,
                                            ),
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                tile.group.toUpperCase(),
                                                maxLines: 1,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                              ),

                            // 🚀 Level 1: Child Tiles
                            TreemapLevel(
                              groupMapper: (int index) {
                                final m = displayedSource[index];
                                return (m.shortName?.isNotEmpty == true
                                    ? m.shortName
                                    : (m.ticker ?? 'N/A'))!;
                              },
                              padding: EdgeInsets.zero,
                              itemBuilder: (BuildContext context, TreemapTile tile) {
                                final idx = tile.indices[0];
                                final model = displayedSource[idx];
                                final Color tileBgColor = sectorTileColor(
                                  model.chg,
                                );

                                final String title =
                                    model.shortName?.isNotEmpty == true
                                    ? model.shortName!
                                    : (model.ticker ?? 'N/A');
                                final double changeVal = getChgSafe(model);
                                final String chgStr = formatChgText(changeVal);

                                return GestureDetector(
                                  onTap: () {
                                    if (!isZoomed) {
                                      setState(() {
                                        _selectedSector =
                                            (model.sector ?? 'Unknown').trim();
                                      });
                                    } else {
                                      setState(() {
                                        _selectedSector = null;
                                      });
                                      final orderBook = model.orderBook;
                                      if (orderBook != null) {
                                        homeController.goBottomNabBarPage(
                                          1,
                                          orderBook,
                                          sourceScope: ExchangeScope.market,
                                          selectedMarket: model,
                                        );
                                      }
                                      homeController.loadComanyDividentEPS(
                                        '${model.shortName}',
                                      );
                                    }
                                  },
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: tileBgColor,
                                      border: Border.all(
                                        color: Colors.black,
                                        width: 0.5,
                                      ), // Custom Border
                                    ),
                                    child: LayoutBuilder(
                                      builder: (context, tileConstraints) {
                                        if (tileConstraints.maxWidth < 15 ||
                                            tileConstraints.maxHeight < 15) {
                                          return const SizedBox.shrink();
                                        }

                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 2.0,
                                            vertical: 2.0,
                                          ),
                                          child: Align(
                                            alignment: Alignment.center,
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown, // 🚀 প্রতিটি টেক্সট সাইজের সাথে নিজে থেকেই ছোট হবে
                                              alignment: Alignment.center,
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    title,
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: isZoomed
                                                          ? 14
                                                          : (tileConstraints.maxWidth <
                                                                        55 ||
                                                                    tileConstraints
                                                                            .maxHeight <
                                                                        35
                                                                ? 8
                                                                : 11),
                                                    ),
                                                  ),
                                                  if (isZoomed ||
                                                      tileConstraints
                                                              .maxHeight >
                                                          25)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                            top: 2.0,
                                                          ),
                                                      child: Text(
                                                        chgStr,
                                                        style: TextStyle(
                                                          color: Colors.white
                                                              .withAlpha(242),
                                                          fontSize: isZoomed
                                                              ? 12
                                                              : 9.5,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                          tooltipSettings: const TreemapTooltipSettings(
                            color: Color(0xFF1E1E1E),
                          ),
                        ),
                      );
                    },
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
