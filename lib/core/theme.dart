import 'package:material_ui/material_ui.dart';

import '../appearance.dart';
import 'icons.dart';

/// Tinta de carimbo sobre papel branco. O violeta fica reservado para acções e
/// para o que está provado; o âmbar só aparece quando falta alguma coisa.
@immutable
class Tinta extends ThemeExtension<Tinta> {
  const Tinta({
    required this.paper,
    required this.sheet,
    required this.text,
    required this.muted,
    required this.line,
    required this.stamp,
    required this.missing,
  });

  /// [paper] é o fundo; [sheet] é a superfície de campos e talões.
  final Color paper, sheet, text, muted, line, stamp, missing;

  /// Cores para um brilho e as escolhas do utilizador.
  static Tinta resolve(Brightness b, Appearance a) => b == Brightness.light
      ? Tinta(
          paper: const Color(0xFFFFFFFF),
          sheet: const Color(0xFFF4F4F9),
          text: const Color(0xFF17182B),
          muted: const Color(0xFF62657C),
          line: const Color(0xFFE7E8F0),
          stamp: a.accent.light,
          missing: const Color(0xFF9A4B00),
        )
      : Tinta(
          paper: a.black ? const Color(0xFF000000) : const Color(0xFF121320),
          sheet: a.black ? const Color(0xFF15161F) : const Color(0xFF1D1F31),
          text: const Color(0xFFEEEFF8),
          muted: const Color(0xFFA3A6C0),
          line: a.black ? const Color(0xFF262838) : const Color(0xFF2A2D44),
          stamp: a.accent.dark,
          missing: const Color(0xFFF2AD62),
        );

  bool get isDark => paper.computeLuminance() < .5;

  Color get wash => stamp.withValues(alpha: .10);

  static Tinta of(BuildContext c) => Theme.of(c).extension<Tinta>()!;

  @override
  Tinta copyWith() => this;
  @override
  Tinta lerp(Tinta? o, double t) {
    if (o == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return Tinta(
      paper: mix(paper, o.paper),
      sheet: mix(sheet, o.sheet),
      text: mix(text, o.text),
      muted: mix(muted, o.muted),
      line: mix(line, o.line),
      stamp: mix(stamp, o.stamp),
      missing: mix(missing, o.missing),
    );
  }
}

const narrow = 'ArchivoNarrow';
const tabular = [FontFeature.tabularFigures()];

ThemeData buildTheme(Brightness b, [Appearance look = const Appearance()]) {
  final ink = Tinta.resolve(b, look);
  final onStamp = b == Brightness.light ? Colors.white : ink.paper;
  final scheme = ColorScheme.fromSeed(seedColor: ink.stamp, brightness: b)
      .copyWith(
        primary: ink.stamp,
        onPrimary: onStamp,
        surface: ink.paper,
        onSurface: ink.text,
        onSurfaceVariant: ink.muted,
        outline: ink.muted,
        outlineVariant: ink.line,
        error: ink.missing,
        secondaryContainer: ink.wash,
        onSecondaryContainer: ink.stamp,
        surfaceContainer: ink.paper,
        surfaceContainerLow: ink.paper,
        surfaceContainerHigh: ink.paper,
        surfaceContainerHighest: ink.sheet,
      );
  final base = ThemeData(
    colorScheme: scheme,
    fontFamily: 'Archivo',
    extensions: [ink],
    scaffoldBackgroundColor: ink.paper,
    splashFactory: InkSparkle.splashFactory,
  );
  TextStyle t(double size, FontWeight w, double h, [double spacing = 0]) =>
      TextStyle(
        fontFamily: 'Archivo',
        fontSize: size,
        fontWeight: w,
        height: h,
        color: ink.text,
        letterSpacing: spacing,
      );
  const button = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(12)),
  );
  // Sublinhado com cantos: mantém a etiqueta dentro do campo preenchido.
  UnderlineInputBorder field(Color c, [double w = 2]) => UnderlineInputBorder(
    borderRadius: const BorderRadius.all(Radius.circular(12)),
    borderSide: w == 0 ? BorderSide.none : BorderSide(color: c, width: w),
  );
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      displaySmall: t(32, FontWeight.w600, 1.12, -.8),
      headlineMedium: t(26, FontWeight.w600, 1.18, -.5),
      titleLarge: t(18, FontWeight.w600, 1.3, -.2),
      titleMedium: t(16, FontWeight.w500, 1.35),
      bodyLarge: t(16, FontWeight.w400, 1.45),
      bodyMedium: t(15, FontWeight.w400, 1.4),
      bodySmall: t(13.5, FontWeight.w400, 1.4).copyWith(color: ink.muted),
      labelLarge: t(16, FontWeight.w600, 1.3),
    ),
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(Ph.back),
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: ink.paper,
      foregroundColor: ink.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: t(16, FontWeight.w600, 1.3),
    ),
    dividerTheme: DividerThemeData(color: ink.line, space: 1, thickness: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 56),
        shape: button,
        elevation: 0,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: button,
        textStyle: t(15, FontWeight.w600, 1.3),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: ink.stamp,
      foregroundColor: onStamp,
      elevation: 0,
      focusElevation: 0,
      highlightElevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: ink.sheet,
      labelStyle: TextStyle(color: ink.muted),
      hintStyle: TextStyle(color: ink.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      enabledBorder: field(Colors.transparent, 0),
      focusedBorder: field(ink.stamp),
      errorBorder: field(ink.missing),
      focusedErrorBorder: field(ink.missing, 2),
      border: field(Colors.transparent, 0),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(64, 48),
        backgroundColor: ink.sheet,
        foregroundColor: ink.muted,
        selectedBackgroundColor: ink.stamp,
        selectedForegroundColor: onStamp,
        side: BorderSide(color: ink.sheet, width: 3),
        shape: button,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: ink.paper,
      indicatorColor: Colors.transparent,
      elevation: 0,
      height: 64,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => t(12, FontWeight.w600, 1.2).copyWith(
          color: s.contains(WidgetState.selected) ? ink.stamp : ink.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          size: 24,
          color: s.contains(WidgetState.selected) ? ink.stamp : ink.muted,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: ink.paper,
      indicatorColor: ink.wash,
      minWidth: 88,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: ink.paper,
      showDragHandle: true,
      dragHandleColor: ink.line,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: ink.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
      ),
      titleTextStyle: t(20, FontWeight.w600, 1.25, -.3),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: t(16, FontWeight.w400, 1.35),
      subtitleTextStyle: t(
        13.5,
        FontWeight.w400,
        1.4,
      ).copyWith(color: ink.muted),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
