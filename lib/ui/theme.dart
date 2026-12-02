import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  static const green = Color(0xFF32783D);
  static const greenLight = Color(0xFFE9F4E8);
  static const background = Color(0xFFF5F7F5);
  static const ink = Color(0xFF202824);
  static const muted = Color(0xFF68736C);
  static const line = Color(0xFFDEE5DF);
  static const blush = Color(0xFFFCE7EE);
  static const amber = Color(0xFFA76713);
  static const amberLight = Color(0xFFFFF1DD);
  static const red = Color(0xFFB92B40);
  static const purple = Color(0xFF6544A0);
  static const purpleLight = Color(0xFFEEE7FA);
}

ThemeData buildAppTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.green,
      primary: AppColors.green,
      onPrimary: Colors.white,
      primaryContainer: AppColors.greenLight,
      surface: Colors.white,
      onSurface: AppColors.ink,
      error: AppColors.red,
    ),
    scaffoldBackgroundColor: AppColors.background,
    fontFamily: 'NotoSans',
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: AppColors.line),
  );
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineMedium: const TextStyle(
        fontFamily: 'NotoSans',
        fontSize: 28,
        height: 1.25,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
      headlineSmall: const TextStyle(
        fontFamily: 'NotoSans',
        fontSize: 23,
        height: 1.3,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
      titleLarge: const TextStyle(
        fontFamily: 'NotoSans',
        fontSize: 19,
        height: 1.35,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
      titleMedium: const TextStyle(
        fontFamily: 'NotoSans',
        fontSize: 15,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: AppColors.ink,
      ),
      bodyMedium: const TextStyle(
        fontFamily: 'NotoSans',
        fontSize: 14,
        height: 1.5,
        color: AppColors.ink,
      ),
      bodySmall: const TextStyle(
        fontFamily: 'NotoSans',
        fontSize: 12,
        height: 1.4,
        color: AppColors.muted,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'NotoSans',
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: AppColors.green, width: 1.5),
      ),
      labelStyle: const TextStyle(
        fontFamily: 'NotoSans',
        color: AppColors.muted,
        fontSize: 14,
      ),
      hintStyle: const TextStyle(
        fontFamily: 'NotoSans',
        color: AppColors.muted,
        fontSize: 13,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        textStyle: const TextStyle(
          fontFamily: 'NotoSans',
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        side: const BorderSide(color: AppColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        textStyle: const TextStyle(
          fontFamily: 'NotoSans',
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: const TextStyle(
          fontFamily: 'NotoSans',
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.line,
      thickness: 1,
      space: 1,
    ),
    dataTableTheme: const DataTableThemeData(
      headingRowColor: WidgetStatePropertyAll(Color(0xFFF8FAF7)),
      headingTextStyle: TextStyle(
        fontFamily: 'NotoSans',
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: AppColors.muted,
      ),
      dataTextStyle: TextStyle(
        fontFamily: 'NotoSans',
        fontSize: 13,
        color: AppColors.ink,
      ),
      dividerThickness: 0.6,
      horizontalMargin: 20,
      columnSpacing: 24,
      headingRowHeight: 44,
      dataRowMinHeight: 60,
      dataRowMaxHeight: 72,
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: AppColors.greenLight,
      height: 72,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: 'NotoSans',
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    tooltipTheme: const TooltipThemeData(
      waitDuration: Duration(milliseconds: 400),
    ),
  );
}

String formatNumber(num value) {
  final isInteger = value == value.roundToDouble();
  final parts =
      (isInteger
              ? value.toInt().toString()
              : value
                    .toStringAsFixed(2)
                    .replaceFirst(RegExp(r'0+$'), '')
                    .replaceFirst(RegExp(r'\.$'), ''))
          .split('.');
  final digits = parts.first.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (match) => '${match[1]}.',
  );
  return parts.length == 1 ? digits : '$digits,${parts[1]}';
}

String money(num? value) =>
    value == null ? 'Chưa xác định' : '${formatNumber(value)} đ';
String shortDate(DateTime? date, {bool time = false}) {
  if (date == null) return 'Chưa đồng bộ';
  final d = date.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year}${time ? ' · ${two(d.hour)}:${two(d.minute)}' : ''}';
}

String uiUnitStatusLabel(String status) =>
    const {
      'available': 'Trong kho',
      'reserved': 'Đang cắm hoa',
      'assembled': 'Thuộc thành phẩm',
      'sold': 'Đã bán',
      'damaged': 'Hư hỏng',
      'disposed': 'Đã thanh lý',
    }[status] ??
    status;

String assemblyStatusLabel(String status) =>
    const {
      'draft': 'Bản nháp',
      'active': 'Đang cắm hoa',
      'completed': 'Đã hoàn thành',
      'dismantled': 'Đã tháo bình',
    }[status] ??
    status;
