import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/values/colors.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';
import 'trade_guide_content.dart';

/// "How to trade": the Trade page user manual, one step per page with
/// Back / Next, in English or Bangla. Help only: it changes no order data.
class TradeGuideSheet extends StatefulWidget {
  const TradeGuideSheet({super.key, this.start = TradeGuideTopic.pickShare});

  /// Step shown first (an info icon opens the guide at its own step).
  final TradeGuideTopic start;

  /// Keys for tests.
  static const nextKey = Key('trade_guide_next');
  static const backKey = Key('trade_guide_back');
  static const languageKey = Key('trade_guide_language');

  static Future<void> open({
    TradeGuideTopic start = TradeGuideTopic.pickShare,
  }) {
    FocusManager.instance.primaryFocus?.unfocus();
    return Get.bottomSheet<void>(
      TradeGuideSheet(start: start),
      isScrollControlled: true,
      ignoreSafeArea: false,
    );
  }

  /// Short tip for one topic (the info icons): its step, with a button to
  /// the full guide at that step.
  static Future<void> openTip(TradeGuideTopic topic) {
    FocusManager.instance.primaryFocus?.unfocus();
    return Get.bottomSheet<void>(
      _TipSheet(topic: topic),
      isScrollControlled: true,
      ignoreSafeArea: false,
    );
  }

  /// Key of the tip's "full guide" button, for tests.
  static const fullGuideKey = Key('trade_guide_full');

  @override
  State<TradeGuideSheet> createState() => _TradeGuideSheetState();
}

class _TradeGuideSheetState extends State<TradeGuideSheet> {
  late final PageController _pages;
  late int _index;

  static final _steps = TradeGuideContent.steps;

  @override
  void initState() {
    super.initState();
    _index = TradeGuideContent.indexOf(widget.start)
        .clamp(0, _steps.length - 1);
    _pages = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int index) => _pages.animateToPage(
    index,
    duration: const Duration(milliseconds: 260),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final accent = ColorConstants.secondaryColorLight;
    final textTheme = Theme.of(context).textTheme;
    final media = MediaQuery.of(context);
    final isLast = _index == _steps.length - 1;

    return ValueListenableBuilder<bool>(
      valueListenable: TradeGuideContent.bangla,
      builder: (context, bangla, _) => Material(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: media.size.height * 0.86),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: context.borderColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Title, language, close
                  Row(
                    children: [
                      Icon(Icons.menu_book_rounded, color: accent, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          bangla ? 'কীভাবে ট্রেড করবেন' : 'How to trade',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: context.textColor,
                          ),
                        ),
                      ),
                      _LanguageSwitch(bangla: bangla),
                      IconButton(
                        tooltip: 'Close',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: Icon(
                          Icons.close_rounded,
                          color: context.textColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  // Progress
                  Row(
                    children: [
                      Text(
                        bangla
                            ? 'ধাপ ${TradeGuideContent.number(_index + 1, true)} / '
                                  '${TradeGuideContent.number(_steps.length, true)}'
                            : 'Step ${_index + 1} of ${_steps.length}',
                        style: textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: QuoteUIHelper.labelColor(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: (_index + 1) / _steps.length,
                            minHeight: 5,
                            color: accent,
                            backgroundColor: context.tapBg,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Flexible(
                    child: PageView.builder(
                      controller: _pages,
                      itemCount: _steps.length,
                      onPageChanged: (i) => setState(() => _index = i),
                      itemBuilder: (context, i) => SingleChildScrollView(
                        child: _StepCard(
                          number: i + 1,
                          step: _steps[i],
                          bangla: bangla,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Back / Next
                  Row(
                    spacing: 10,
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: TradeGuideSheet.backKey,
                          onPressed: _index == 0 ? null : () => _go(_index - 1),
                          icon: const Icon(Icons.arrow_back_rounded, size: 18),
                          label: Text(bangla ? 'আগের ধাপ' : 'Back'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: context.textColor,
                            minimumSize: const Size.fromHeight(44),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: FilledButton(
                          key: TradeGuideSheet.nextKey,
                          onPressed: isLast
                              ? () => Navigator.of(context).maybePop()
                              : () => _go(_index + 1),
                          style: FilledButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(44),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Text(
                            isLast
                                ? (bangla ? 'বুঝেছি' : 'Got it')
                                : (bangla ? 'পরের ধাপ' : 'Next'),
                            style: textTheme.labelLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// EN | বাংলা; the choice is kept while the app runs.
class _LanguageSwitch extends StatelessWidget {
  const _LanguageSwitch({required this.bangla});

  final bool bangla;

  @override
  Widget build(BuildContext context) {
    final accent = ColorConstants.secondaryColorLight;
    Widget option(String label, bool selected, bool value) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => TradeGuideContent.bangla.value = value,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : context.textColor,
          ),
        ),
      ),
    );

    return Semantics(
      label: 'Guide language',
      child: Container(
        key: TradeGuideSheet.languageKey,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: context.tapBg,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            option('EN', !bangla, false),
            option('বাংলা', bangla, true),
          ],
        ),
      ),
    );
  }
}

/// One step: number + icon, title, points and an optional tip.
class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.number,
    required this.step,
    required this.bangla,
  });

  final int number;
  final TradeGuideStep step;
  final bool bangla;

  @override
  Widget build(BuildContext context) {
    final accent = ColorConstants.secondaryColorLight;
    final textTheme = Theme.of(context).textTheme;
    final tip = step.tip(bangla);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(step.icon, color: accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bangla
                          ? 'ধাপ ${TradeGuideContent.number(number, true)}'
                          : 'STEP $number',
                      style: textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: accent,
                      ),
                    ),
                    Text(
                      step.title(bangla),
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: context.textColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final point in step.points(bangla))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _GuidePoint(text: point),
            ),
          if (tip != null) ...[const SizedBox(height: 4), _GuideTip(text: tip)],
        ],
      ),
    );
  }
}

/// A point of a guide step.
class _GuidePoint extends StatelessWidget {
  const _GuidePoint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Icon(
            Icons.check_circle_rounded,
            size: 15,
            color: ColorConstants.secondaryColorLight,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(height: 1.4, color: context.textColor),
          ),
        ),
      ],
    );
  }
}

/// The light-bulb tip of a guide step.
class _GuideTip extends StatelessWidget {
  const _GuideTip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    const amber = Color(0xFFD97706);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: amber.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lightbulb_outline_rounded, size: 17, color: amber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(height: 1.4, color: context.textColor),
            ),
          ),
        ],
      ),
    );
  }
}

/// Info-icon tip: one step of the guide and a link to the full guide.
class _TipSheet extends StatelessWidget {
  const _TipSheet({required this.topic});

  final TradeGuideTopic topic;

  @override
  Widget build(BuildContext context) {
    final step = TradeGuideContent.of(topic);
    final media = MediaQuery.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: TradeGuideContent.bangla,
      builder: (context, bangla, _) => Material(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: media.size.height * 0.8),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Spacer(),
                      _LanguageSwitch(bangla: bangla),
                      IconButton(
                        tooltip: 'Close',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: Icon(
                          Icons.close_rounded,
                          color: context.textColor,
                        ),
                      ),
                    ],
                  ),
                  _StepCard(
                    number: TradeGuideContent.indexOf(topic) + 1,
                    step: step,
                    bangla: bangla,
                  ),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    key: TradeGuideSheet.fullGuideKey,
                    onPressed: () {
                      Navigator.of(context).maybePop();
                      TradeGuideSheet.open(start: topic);
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: ColorConstants.secondaryColorLight,
                      minimumSize: const Size.fromHeight(42),
                    ),
                    icon: const Icon(Icons.menu_book_rounded, size: 18),
                    label: Text(
                      bangla
                          ? 'পুরো গাইড দেখুন (ধাপে ধাপে)'
                          : 'See the full step-by-step guide',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
