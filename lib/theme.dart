// Giao diện "vở luyện IELTS": giấy trắng, dòng kẻ xanh, lề đỏ, bút đỏ đánh dấu lỗi.
import 'package:flutter/material.dart';

@immutable
class Nb extends ThemeExtension<Nb> {
  final Color bg, paper, ink, muted, rule, red, redBg, blue, blueBg, line, ok, okBg;
  final Color mapWater, mapForest, mapLand, mapBuilding, mapRoad, mapService, mapChair;
  const Nb({
    required this.bg,
    required this.paper,
    required this.ink,
    required this.muted,
    required this.rule,
    required this.red,
    required this.redBg,
    required this.blue,
    required this.blueBg,
    required this.line,
    required this.ok,
    required this.okBg,
    required this.mapWater,
    required this.mapForest,
    required this.mapLand,
    required this.mapBuilding,
    required this.mapRoad,
    required this.mapService,
    required this.mapChair,
  });

  static const light = Nb(
    bg: Color(0xFFF6F4EE),
    paper: Color(0xFFFFFFFF),
    ink: Color(0xFF1B1E33),
    muted: Color(0xFF5C6078),
    rule: Color(0xFFDBE5F6),
    red: Color(0xFFD1303C),
    redBg: Color(0xFFFDECEC),
    blue: Color(0xFF2B56C9),
    blueBg: Color(0xFFE9EFFC),
    line: Color(0xFFE3E0D6),
    ok: Color(0xFF18794E),
    okBg: Color(0xFFE6F6EE),
    mapWater: Color(0xFFA9D1F3),
    mapForest: Color(0xFFA6D6AB),
    mapLand: Color(0xFFF1E6B0),
    mapBuilding: Color(0xFFCFD0DA),
    mapRoad: Color(0xFFC9C1AE),
    mapService: Color(0xFFF4C7D0),
    mapChair: Color(0xFF6C7087),
  );

  static const dark = Nb(
    bg: Color(0xFF121426),
    paper: Color(0xFF1A1D33),
    ink: Color(0xFFECEBF4),
    muted: Color(0xFFA6A9C0),
    rule: Color(0xFF262A46),
    red: Color(0xFFFF7079),
    redBg: Color(0xFF3A1F2A),
    blue: Color(0xFF91A9FF),
    blueBg: Color(0xFF1F2747),
    line: Color(0xFF2C3050),
    ok: Color(0xFF5FD39A),
    okBg: Color(0xFF173528),
    mapWater: Color(0xFF2C5A86),
    mapForest: Color(0xFF2F6141),
    mapLand: Color(0xFF5F5532),
    mapBuilding: Color(0xFF4C5068),
    mapRoad: Color(0xFF6B634F),
    mapService: Color(0xFF6A3A4A),
    mapChair: Color(0xFF9EA2BB),
  );

  static Nb of(BuildContext context) => Theme.of(context).extension<Nb>()!;

  /// Màu cho các chuỗi số liệu trong biểu đồ.
  List<Color> get series => [blue, red, const Color(0xFF8A63D2), const Color(0xFF159A85), const Color(0xFFC27A0E), const Color(0xFF7D8594)];

  @override
  Nb copyWith() => this;

  @override
  Nb lerp(ThemeExtension<Nb>? other, double t) => (other is Nb && t > .5) ? other : this;
}

ThemeData buildTheme(Brightness b) {
  final nb = b == Brightness.light ? Nb.light : Nb.dark;
  final scheme = ColorScheme.fromSeed(seedColor: nb.red, brightness: b).copyWith(
    primary: nb.red,
    onPrimary: Colors.white,
    secondary: nb.blue,
    onSecondary: b == Brightness.light ? Colors.white : nb.bg,
    surface: nb.paper,
    onSurface: nb.ink,
    error: nb.red,
    outline: nb.line,
    outlineVariant: nb.line,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b);
  return base.copyWith(
    scaffoldBackgroundColor: nb.bg,
    extensions: [nb],
    appBarTheme: AppBarTheme(backgroundColor: nb.paper, foregroundColor: nb.ink, elevation: 0, scrolledUnderElevation: 0, surfaceTintColor: Colors.transparent),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: nb.paper,
      indicatorColor: nb.redBg,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: nb.ink)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: nb.paper,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: nb.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: nb.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: nb.blue, width: 2)),
    ),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(44, 46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), textStyle: const TextStyle(fontWeight: FontWeight.w600))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            minimumSize: const Size(44, 46),
            foregroundColor: nb.ink,
            side: BorderSide(color: nb.line),
            backgroundColor: nb.paper,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            textStyle: const TextStyle(fontWeight: FontWeight.w600))),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    dividerColor: nb.line,
  );
}

/// Nền giấy kẻ dòng, có thể kèm đường lề đỏ.
class RuledPaperPainter extends CustomPainter {
  final Color rule, margin;
  final double? marginX;
  final double gap;
  const RuledPaperPainter({required this.rule, required this.margin, this.marginX, this.gap = 32});

  @override
  void paint(Canvas canvas, Size size) {
    final pr = Paint()
      ..color = rule
      ..strokeWidth = 1;
    for (double y = gap; y < size.height; y += gap) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), pr);
    }
    if (marginX != null) {
      final pm = Paint()
        ..color = margin
        ..strokeWidth = 1.5;
      canvas.drawLine(Offset(marginX!, 0), Offset(marginX!, size.height), pm);
    }
  }

  @override
  bool shouldRepaint(covariant RuledPaperPainter old) => old.rule != rule || old.margin != margin || old.marginX != marginX;
}
