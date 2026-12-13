import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppTheme {
  static const workspaceStart = Color(0xFF101E2D);
  static const workspaceEnd = Color(0xFF142536);
  static const loginBackground = Color(0xFF091E30);
  static const loginGoogle = Color(0xFFFFEBD0);
  static const primary = Color(0xFF0F766E);
  static const accent = Color(0xFF5EEAD4);
  static const ink = Color(0xFF0F172A);
  static const muted = Color(0xFF475569);
  static const canvas = Color(0xFFF1F5F9);
  static const surface = Colors.white;
  static const line = Color(0xFFE2E8F0);
  static const outline = Color(0xFF64748B);
  static const selection = Color(0xFFF0FDFA);
  static const mint = Color(0xFFCCFBF1);
  static const info = Color(0xFF1E40AF);
  static const infoSurface = Color(0xFFDBEAFE);
  static const success = Color(0xFF166534);
  static const successSurface = Color(0xFFDCFCE7);
  static const warning = Color(0xFF92400E);
  static const warningSurface = Color(0xFFFFFBEB);
  static const danger = Color(0xFFB91C1C);

  static const teal = primary;
  static const navy = ink;
  static const border = line;

  static const cardRadius = 14.0;
  static const controlRadius = 10.0;
  static const cardShadow = Color(0x160F172A);

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      primary: primary,
      onPrimary: surface,
      primaryContainer: mint,
      onPrimaryContainer: ink,
      secondary: primary,
      onSecondary: surface,
      secondaryContainer: selection,
      onSecondaryContainer: ink,
      surface: surface,
      onSurface: ink,
      onSurfaceVariant: muted,
      surfaceContainerLow: canvas,
      surfaceContainer: canvas,
      surfaceContainerHigh: line,
      outline: outline,
      outlineVariant: line,
      error: danger,
    );

    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    final text = base.textTheme;
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(controlRadius),
      borderSide: const BorderSide(color: outline),
    );
    final roundedButton = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(controlRadius),
    );
    final primaryButton = FilledButton.styleFrom(
      minimumSize: const Size(64, 48),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      shape: roundedButton,
      backgroundColor: primary,
      foregroundColor: surface,
      textStyle: const TextStyle(fontWeight: FontWeight.w700),
    );

    return base.copyWith(
      textTheme: text.copyWith(
        headlineMedium: text.headlineMedium?.copyWith(
          fontSize: 28,
          fontWeight: FontWeight.w800,
          letterSpacing: -.6,
          height: 1.16,
        ),
        headlineSmall: text.headlineSmall?.copyWith(
          fontSize: 23,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
        titleLarge: text.titleLarge?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          height: 1.24,
        ),
        titleMedium: text.titleMedium?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          height: 1.3,
        ),
        bodyMedium: text.bodyMedium?.copyWith(fontSize: 14, height: 1.4),
        bodySmall: text.bodySmall?.copyWith(fontSize: 12, height: 1.35),
      ),
      scaffoldBackgroundColor: canvas,
      dividerColor: line,
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        shape: Border(bottom: BorderSide(color: line)),
        titleTextStyle: TextStyle(
          color: ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: cardShadow,
        elevation: 1,
        margin: const EdgeInsets.only(bottom: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: const BorderSide(color: line),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: primary,
        textColor: ink,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        titleTextStyle: TextStyle(
          color: ink,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
        subtitleTextStyle: TextStyle(color: muted, fontSize: 13, height: 1.4),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        prefixIconColor: muted,
        suffixIconColor: muted,
        hintStyle: const TextStyle(color: muted),
        labelStyle: const TextStyle(color: ink),
        floatingLabelStyle: const TextStyle(color: primary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
        enabledBorder: fieldBorder,
        border: fieldBorder,
        focusedBorder: fieldBorder.copyWith(
          borderSide: const BorderSide(color: primary, width: 2),
        ),
        errorBorder: fieldBorder.copyWith(
          borderSide: const BorderSide(color: danger),
        ),
        focusedErrorBorder: fieldBorder.copyWith(
          borderSide: const BorderSide(color: danger, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: primaryButton),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: roundedButton,
          backgroundColor: primary,
          foregroundColor: surface,
          elevation: 0,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: roundedButton,
          foregroundColor: primary,
          side: const BorderSide(color: outline),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: line),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: outline,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: workspaceEnd,
        contentTextStyle: TextStyle(color: surface),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: workspaceEnd,
        surfaceTintColor: Colors.transparent,
        indicatorColor: const Color(0xFF19464B),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? accent
                : const Color(0xFFCBD5E1),
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>(
          (states) => TextStyle(
            color: states.contains(WidgetState.selected)
                ? accent
                : const Color(0xFFCBD5E1),
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
      ),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          ...base.pageTransitionsTheme.builders,
          TargetPlatform.android: const LidiaPageTransitionsBuilder(),
          TargetPlatform.windows: const LidiaPageTransitionsBuilder(),
          TargetPlatform.linux: const LidiaPageTransitionsBuilder(),
        },
      ),
    );
  }
}

class LidiaPageTransitionsBuilder extends PageTransitionsBuilder {
  const LidiaPageTransitionsBuilder();
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final curve = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: curve.drive(
          Tween(begin: const Offset(.025, 0), end: Offset.zero),
        ),
        child: child,
      ),
    );
  }
}
