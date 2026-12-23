import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder, CupertinoThemeData;
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import 'l10n.dart';

/// Design tokens (design/DIRECTION.md, "The calm look"): a quiet neutral page, white cards, and one
/// accent, paddy green. Green means "done" or "do this next"; clay is only for over the target.
class Daur {
  final Color ground, card, ink, ink2, outline, rule, faint;
  final Color accent, onAccent, accentSoft, alert, alertSoft;
  final Color sheet, sheetInk, sheetInk2, sheetRule;
  const Daur._({
    required this.ground,
    required this.card,
    required this.ink,
    required this.ink2,
    required this.outline,
    required this.rule,
    required this.faint,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.alert,
    required this.alertSoft,
    required this.sheet,
    required this.sheetInk,
    required this.sheetInk2,
    required this.sheetRule,
  });

  static const light = Daur._(
    ground: Color(0xFFF3F5F1),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF16211B),
    ink2: Color(0xFF5B6861),
    outline: Color(0xFFC3CCC6),
    rule: Color(0xFFE6EAE6),
    faint: Color(0xFFE3E9E4),
    accent: Color(0xFF1B7A4B),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFE2F2E8),
    alert: Color(0xFFB4472E),
    alertSoft: Color(0xFFFBE9E3),
    sheet: Color(0xFFFFFFFF),
    sheetInk: Color(0xFF16211B),
    sheetInk2: Color(0xFF5B6861),
    sheetRule: Color(0xFFE9EDE9),
  );
  static const dark = Daur._(
    ground: Color(0xFF0E1311),
    card: Color(0xFF19201C),
    ink: Color(0xFFEDF3EF),
    ink2: Color(0xFFA0ADA5),
    outline: Color(0xFF45514A),
    rule: Color(0xFF29322D),
    faint: Color(0xFF2B352F),
    accent: Color(0xFF5ED199),
    onAccent: Color(0xFF05281A),
    accentSoft: Color(0xFF1D3A2B),
    alert: Color(0xFFF09B82),
    alertSoft: Color(0xFF402319),
    sheet: Color(0xFF19201C),
    sheetInk: Color(0xFFEDF3EF),
    sheetInk2: Color(0xFFA0ADA5),
    sheetRule: Color(0xFF29322D),
  );

  /// Corner radii: cards, the smaller things inside them, sheets.
  static const rCard = 22.0, rInner = 14.0, rSheet = 28.0;

  bool get isDark => identical(this, dark);

  /// A card's lift: barely there by day, none at night (the lighter card is enough).
  List<BoxShadow> get lift => isDark
      ? const []
      : const [
          BoxShadow(
            color: Color(0x0D16211B),
            blurRadius: 18,
            offset: Offset(0, 4),
          ),
        ];

  static Daur of(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark ? dark : light;

  /// Display numerals (kcal, kg, litres) and titles: tight and bold, figures all one width.
  TextStyle x(
    double size, {
    Color? color,
    FontWeight weight = FontWeight.w700,
  }) => GoogleFonts.figtree(
    fontSize: size,
    fontWeight: weight,
    // Bangla hangs marks above and below the line, and its letters join: room for both
    height: bn ? 1.25 : 1.05,
    letterSpacing: bn ? 0 : -size * .022,
    color: color ?? ink,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  // Text steps: 26 title, 19 heading, 16 body, 14 secondary, 13 meta.
  TextStyle title([Color? c]) =>
      x(26, color: c ?? ink, weight: FontWeight.w800);
  TextStyle head([Color? c]) => x(19, color: c ?? ink);
  TextStyle body({Color? color, FontWeight weight = FontWeight.w600}) =>
      GoogleFonts.figtree(
        fontSize: 16,
        fontWeight: weight,
        color: color ?? ink,
        height: bn ? 1.4 : 1.3,
      );
  TextStyle sec([Color? c]) =>
      GoogleFonts.figtree(fontSize: 14, color: c ?? ink2, height: 1.35);
  TextStyle meta([Color? c]) => GoogleFonts.figtree(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: c ?? ink2,
    height: 1.3,
  );
}

/// Reads every weight of Figtree the app draws with from assets/fonts, so nothing is first shown in
/// the phone's own font.
Future<void> loadFonts() => GoogleFonts.pendingFonts([
  for (final w in const [
    FontWeight.w400,
    FontWeight.w500,
    FontWeight.w600,
    FontWeight.w700,
    FontWeight.w800,
    FontWeight.w900,
  ])
    GoogleFonts.figtree(fontWeight: w),
]);

ThemeData buildTheme(Brightness b) {
  final t = b == Brightness.dark ? Daur.dark : Daur.light;
  final base = ThemeData(brightness: b, useMaterial3: true);
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    scaffoldBackgroundColor: t.ground,
    textTheme: GoogleFonts.figtreeTextTheme(base.textTheme),
    colorScheme: ColorScheme.fromSeed(
      seedColor: t.accent,
      brightness: b,
      surface: t.sheet,
      onSurface: t.ink,
      onSurfaceVariant: t.ink2,
      primary: t.accent,
      onPrimary: t.onAccent,
      outline: t.outline,
      outlineVariant: t.rule,
    ),
    splashFactory: InkSparkle.splashFactory,
    // iPhone's own controls (action sheets, alerts, switches) take the green as their tint
    cupertinoOverrideTheme: CupertinoThemeData(primaryColor: t.accent),
    dividerTheme: DividerThemeData(color: t.rule),
    // green when on, quiet when off; no outline either way
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.onAccent : Colors.white,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.accent : t.outline,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      thumbIcon: const WidgetStatePropertyAll(Icon(null)),
    ),
    // ⋯ menus: a white card like everything else that floats
    popupMenuTheme: PopupMenuThemeData(
      color: t.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Daur.rCard)),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => GoogleFonts.figtree(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: s.contains(WidgetState.disabled) ? t.outline : t.ink,
        ),
      ),
    ),
    // toasts: dark on light and light on dark, so they stand clear of the white cards
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: t.ink,
      contentTextStyle: GoogleFonts.figtree(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: t.ground,
      ),
      actionTextColor: t.isDark ? Daur.light.accent : Daur.dark.accent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Daur.rCard)),
      elevation: 6,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: t.sheet,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: t.outline,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Daur.rSheet)),
      ),
    ),
    // Android's predictive back: the swipe previews the screen underneath; iOS keeps its own slide
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}
