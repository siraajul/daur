import 'dart:ui' show ImageFilter;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'theme.dart';

/// One look (one green, white cards, display numerals), two sets of controls: on iPhone the
/// parts follow Apple's design (action sheets, sliding segments, wheel date picker, chevron back,
/// a floating glass tab bar); on Android, Material's. Screens ask for the part, not the platform.
bool isIOS(BuildContext context) =>
    Theme.of(context).platform == TargetPlatform.iOS;

/// One entry in a ⋯ menu; [onTap] null = shown disabled; [destructive] = red on iPhone.
class MenuItem {
  const MenuItem(this.label, this.onTap, {this.destructive = false});
  final String label;
  final VoidCallback? onTap;
  final bool destructive;
}

/// The ⋯ button. Android: ⋮ with a Material menu. iPhone: an ellipsis circle that opens an
/// action sheet from the bottom, with Cancel.
class MoreButton extends StatelessWidget {
  const MoreButton(this.items, {super.key, this.tooltip = 'More'});
  final List<MenuItem> items;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    if (!isIOS(context)) {
      return PopupMenuButton<int>(
        tooltip: tr(tooltip),
        icon: Icon(Icons.more_vert, color: t.ink),
        onSelected: (i) => items[i].onTap?.call(),
        itemBuilder: (_) => [
          for (final (i, item) in items.indexed)
            PopupMenuItem(
              value: i,
              enabled: item.onTap != null,
              child: Text(item.label),
            ),
        ],
      );
    }
    return IconButton(
      tooltip: tr(tooltip),
      icon: Icon(CupertinoIcons.ellipsis_circle, color: t.ink),
      onPressed: () => showCupertinoModalPopup<void>(
        context: context,
        builder: (ctx) => CupertinoActionSheet(
          actions: [
            for (final item in items)
              if (item.onTap != null)
                CupertinoActionSheetAction(
                  isDestructiveAction: item.destructive,
                  onPressed: () {
                    Navigator.pop(ctx);
                    item.onTap!();
                  },
                  child: Text(item.label),
                ),
          ],
          cancelButton: CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancel')),
          ),
        ),
      ),
    );
  }
}

/// A row of choices. Android: Material segmented buttons. iPhone: the sliding segmented control.
/// Both: the chosen one in green. [onSheet] = drawn on the a sheet instead of the page.
class Segments<T extends Object> extends StatelessWidget {
  const Segments({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
    this.onSheet = false,
  });
  final List<(T, String, IconData?)> items;
  final T value;
  final ValueChanged<T> onChanged;
  final bool onSheet;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final ink = onSheet ? t.sheetInk : t.ink;
    void pick(T v) {
      HapticFeedback.selectionClick();
      onChanged(v);
    }

    if (isIOS(context)) {
      return SizedBox(
        width: double.infinity,
        child: CupertinoSlidingSegmentedControl<T>(
          groupValue: value,
          thumbColor: t.accent,
          backgroundColor: onSheet ? t.sheetRule : t.card,
          onValueChanged: (v) => v == null ? null : pick(v),
          children: {
            for (final (v, label, icon) in items)
              v: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(
                        icon,
                        size: 16,
                        color: v == value ? t.onAccent : ink,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: v == value ? t.onAccent : ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          },
        ),
      );
    }
    // a white thumb slides under the chosen one
    final at = items.indexWhere((e) => e.$1 == value);
    final n = items.length;
    return Container(
      height: 48,
      width: double.infinity,
      decoration: BoxDecoration(
        color: t.faint,
        borderRadius: BorderRadius.circular(Daur.rInner),
      ),
      child: Stack(
        children: [
          if (at >= 0)
            Padding(
              padding: const EdgeInsets.all(4),
              child: AnimatedAlign(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                alignment: Alignment(n == 1 ? 0 : -1 + 2 * at / (n - 1), 0),
                child: FractionallySizedBox(
                  widthFactor: 1 / n,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: t.isDark ? t.accentSoft : t.card,
                      borderRadius: BorderRadius.circular(Daur.rInner - 4),
                      boxShadow: t.lift,
                    ),
                  ),
                ),
              ),
            ),
          // the full height takes the tap
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (v, label, icon) in items)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: v == value,
                    inMutuallyExclusiveGroup: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(Daur.rInner - 4),
                      onTap: v == value ? null : () => pick(v),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              children: [
                                if (icon != null) ...[
                                  Icon(
                                    icon,
                                    size: 18,
                                    color: v == value ? t.accent : t.ink2,
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Text(
                                  label,
                                  style: t.x(
                                    15,
                                    weight: FontWeight.w600,
                                    color: v == value ? t.accent : t.ink2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Picks a day. Android: the Material calendar. iPhone: the wheel picker in a bottom panel with Done.
Future<DateTime?> pickDate(
  BuildContext context, {
  required DateTime initial,
  required DateTime first,
  required DateTime last,
  required String help,
}) async {
  if (!isIOS(context)) {
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: help,
    );
  }
  var picked = initial;
  final ok = await showCupertinoModalPopup<bool>(
    context: context,
    builder: (ctx) {
      final t = Daur.of(ctx);
      return Container(
        height: 320,
        color: t.sheet,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 20),
                    child: Text(
                      help,
                      style: TextStyle(fontSize: 15, color: t.sheetInk2),
                    ),
                  ),
                  const Spacer(),
                  CupertinoButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(
                      tr('Done'),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: t.accent,
                      ),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.date,
                  initialDateTime: initial,
                  minimumDate: first,
                  maximumDate: last,
                  onDateTimeChanged: (d) => picked = d,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
  return ok == true ? picked : null;
}

/// The back (or close) icon: Android's arrow, iPhone's chevron.
IconData backIcon(BuildContext context, {bool close = false}) => isIOS(context)
    ? (close ? CupertinoIcons.chevron_down : CupertinoIcons.back)
    : (close ? Icons.keyboard_arrow_down_rounded : Icons.arrow_back);

/// The bottom bar: two tabs, the + that logs anything, two tabs. On iPhone it floats as glass.
class Tabs extends StatelessWidget {
  const Tabs({
    super.key,
    required this.index,
    required this.onTap,
    required this.onAdd,
    required this.items,
  });
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onAdd;
  final List<(IconData, IconData, String)> items; // icon, selected icon, label

  Widget _tab(Daur t, int i) {
    final (icon, sel, label) = items[i];
    final on = i == index;
    return Expanded(
      child: Semantics(
        selected: on,
        button: true,
        label: label,
        excludeSemantics: true,
        child: InkResponse(
          radius: 40,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap(i);
          },
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: on ? t.accentSoft : t.accentSoft.withValues(alpha: 0),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Icon(
                  on ? sel : icon,
                  size: 23,
                  color: on ? t.accent : t.ink2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                textScaler: TextScaler.noScaling, // the bar keeps its height
                style: t
                    .meta(on ? t.accent : t.ink2)
                    .copyWith(
                      fontSize: 12,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), half = items.length ~/ 2;
    final row = SizedBox(
      height: 66,
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          children: [
            for (var i = 0; i < half; i++) _tab(t, i),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: IconButton(
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  onAdd();
                },
                tooltip: tr('Log something'),
                icon: const Icon(Icons.add_rounded, size: 30),
                style: IconButton.styleFrom(
                  backgroundColor: t.ink,
                  foregroundColor: t.card,
                  fixedSize: const Size.square(54),
                ),
              ),
            ),
            for (var i = half; i < items.length; i++) _tab(t, i),
          ],
        ),
      ),
    );
    if (!isIOS(context)) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: t.card,
          border: Border(top: BorderSide(color: t.rule)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: row,
          ),
        ),
      );
    }
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(34),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: t.card.withValues(alpha: .82),
                borderRadius: BorderRadius.circular(34),
                border: Border.all(color: t.ink.withValues(alpha: .08)),
              ),
              child: row,
            ),
          ),
        ),
      ),
    );
  }
}
