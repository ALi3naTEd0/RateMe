import 'dart:io';
import 'package:flutter/material.dart';
import '../../database/database_helper.dart';
import 'logging.dart';
import '../../features/settings/settings_service.dart'; // Add this import
import '../utils/color_utility.dart';
import 'dart:io' show Platform;

/// A clean, straightforward service to manage application themes
class ThemeService extends ChangeNotifier {
  static final ThemeService _instance = ThemeService._();

  // Constructor
  ThemeService._();

  // Singleton
  static ThemeService get instance => _instance;

  // Store the current theme mode and primary color
  static ThemeMode _themeMode = ThemeMode.system;
  static Color _primaryColor = const Color(0xFF536DFE); // Use indigo as default
  static bool _useDarkButtonText =
      false; // Add this line to store the preference

  // Preload tracking
  static bool _preloadComplete = false;

  // Store listeners that will be notified when the theme changes
  static final List<Function(ThemeMode, Color)> _listeners = [];

  // Access the current theme mode
  static ThemeMode get themeMode => _themeMode;

  // Access the current primary color
  static Color get primaryColor => _primaryColor;

  // Access the dark button text preference
  static bool get useDarkButtonText => _useDarkButtonText; // Add this getter

  // Standard content max width factor - 85% of screen width (matching AppDimensions)
  static const double contentMaxWidthFactor = 0.85;

  // Define this as a static method that takes context
  static double getContentMaxWidthFactor(BuildContext context) {
    // Use 95% width on mobile platforms, 85% on larger screens
    return Platform.isAndroid ||
            Platform.isIOS ||
            MediaQuery.of(context).size.width < 600
        ? 0.95
        : 0.85;
  }

  // For backward compatibility, provide a property that uses a default width factor
  // Rename this to avoid duplicate definition
  static double get defaultContentMaxWidthFactor {
    // For cases where we don't have a context, use the platform size
    return Platform.isAndroid || Platform.isIOS ? 0.95 : 0.85;
  }

  // Override getter methods to track when theme is requested
  static ThemeData get lightTheme {
    // Remove noisy logging here
    return _buildThemeData(Brightness.light, _primaryColor);
  }

  static ThemeData get darkTheme {
    // Remove noisy logging here
    return _buildThemeData(Brightness.dark, _primaryColor);
  }

  /// Initialize the theme service by loading saved settings
  static Future<void> initialize() async {
    // Keep only this critical initialization log
    Logging.severe('ThemeService: Initializing...');

    // Initialize with app's default color (used only if no user preference exists)
    _primaryColor = ColorUtility.defaultColor;

    // Set up listener to SettingsService color changes
    SettingsService.addPrimaryColorListener(_handleColorChange);

    await loadThemeSettings();

    // Safety check for black color - only in extreme cases
    if (_primaryColor.r == 0 && _primaryColor.g == 0 && _primaryColor.b == 0) {
      Logging.severe('ThemeService: Detected black color, using app default');
      _primaryColor = ColorUtility.defaultColor;
      await _savePrimaryColorToDatabase(_primaryColor);
    }
    instance.notifyListeners();
  }

  /// Preload essential theme settings before UI rendering
  /// This is key to preventing the "flash of default color" issue
  static Future<void> preloadEssentialSettings() async {
    if (_preloadComplete) return;

    Logging.severe('ThemeService: Preloading essential settings');

    try {
      // Load primary color directly from database
      final colorString =
          await DatabaseHelper.instance.getSetting('primaryColor');

      if (colorString != null && colorString.isNotEmpty) {
        try {
          if (colorString.startsWith('#')) {
            String hexColor = colorString.substring(1);

            // Ensure we have an 8-digit ARGB hex
            if (hexColor.length == 6) {
              hexColor = 'FF$hexColor';
            } else if (hexColor.length == 8) {
              // Force full opacity
              hexColor = 'FF${hexColor.substring(2)}';
            }

            final colorValue = int.parse(hexColor, radix: 16);
            _primaryColor = Color(colorValue);
            Logging.severe(
                'ThemeService: Preloaded primary color: $colorString');
          }
        } catch (e) {
          Logging.severe('ThemeService: Error parsing preloaded color: $e');
          _primaryColor = ColorUtility.defaultColor;
        }
      }

      // Load theme mode
      final themeStr = await DatabaseHelper.instance.getSetting('themeMode');
      ThemeMode mode = ThemeMode.system;

      if (themeStr != null && themeStr.isNotEmpty) {
        if (themeStr == 'ThemeMode.dark' ||
            themeStr == '2' ||
            themeStr == 'dark') {
          mode = ThemeMode.dark;
        } else if (themeStr == 'ThemeMode.light' ||
            themeStr == '1' ||
            themeStr == 'light') {
          mode = ThemeMode.light;
        }
      }

      _themeMode = mode;

      // Load dark button text setting
      final darkButtonText =
          await DatabaseHelper.instance.getSetting('useDarkButtonText');
      _useDarkButtonText = darkButtonText == 'true';

      _preloadComplete = true;
      Logging.severe('ThemeService: Preload complete');
    } catch (e) {
      Logging.severe('ThemeService: Error during preload: $e');
      // Use defaults if preload fails
    }
  }

  /// Check if preload is complete
  static bool isPreloadComplete() {
    return _preloadComplete;
  }

  /// Handle color changes from SettingsService
  static void _handleColorChange(Color color) {
    // Almost completely eliminate logging from this method
    // It's called frequently and generates a lot of noise

    // CRITICAL BUGFIX: Double-check if this is a reset operation that should be using purple
    bool isResetOperation = false;

    try {
      StackTrace currentStack = StackTrace.current;
      String stackString = currentStack.toString();

      // Check if this call is part of a reset operation
      if (stackString.contains('_resetColorsToDefault') ||
          stackString.contains('resetColors') ||
          stackString.contains('restore')) {
        isResetOperation = true;
        // Only log truly critical operations
        Logging.severe('ThemeService: Detected color reset operation');
      }
    } catch (e) {
      // No logging for minor errors
    }

    // CRITICAL BUGFIX: If it's a reset operation and the color is black,
    // use default color instead as black is likely unintended
    if (isResetOperation && color.r == 0 && color.g == 0 && color.b == 0) {
      Logging.severe(
          'ThemeService: Avoiding black color during reset, using default color');
      _primaryColor = ColorUtility.defaultColor;
      _notifyListeners();
      return;
    }

    // The rest of the method with no logging
    if (color.r == 0 && color.g == 0 && color.b == 0) {
      bool isFromButtonTextChange = false;

      try {
        StackTrace currentStack = StackTrace.current;
        String stackString = currentStack.toString();

        if (stackString.contains('notifyButtonTextColorChanged') ||
            stackString.contains('setUseDarkButtonText')) {
          isFromButtonTextChange = true;
        }
      } catch (e) {
        // No logging
      }

      if (isFromButtonTextChange) {
        DatabaseHelper.instance.getSetting('primaryColor').then((colorStr) {
          if (colorStr != null &&
              colorStr != '#FF000000' &&
              colorStr.isNotEmpty) {
            // Only log when we're actually preventing an issue
            Logging.severe(
                'ThemeService: Prevented unintended black override!');

            try {
              // Parse the color from the database
              String hexColor = colorStr.substring(1); // Remove the # prefix
              if (hexColor.length == 8) {
                // Force alpha to FF for full opacity
                hexColor = 'FF${hexColor.substring(2)}';
              } else if (hexColor.length == 6) {
                hexColor = 'FF$hexColor';
              }

              final colorValue = int.parse(hexColor, radix: 16);
              final safeColor = Color(colorValue);

              // Update to the correct color
              _primaryColor = safeColor;
              _notifyListeners();
            } catch (e) {
              // Only log actual errors
              Logging.severe(
                  'ThemeService: Error parsing color from database: $e');
              _primaryColor = ColorUtility.defaultColor;
              _notifyListeners();
            }
          } else {
            _primaryColor = color;
            _notifyListeners();
          }
        });
      } else {
        _primaryColor = color;
        _notifyListeners();
      }
    } else {
      _primaryColor = color;
      _notifyListeners();
    }
  }

  /// Load theme settings from the database
  static Future<void> loadThemeSettings() async {
    try {
      // Load theme mode from database
      final themeStr = await DatabaseHelper.instance.getSetting('themeMode');
      ThemeMode mode = ThemeMode.system;

      // Enhanced theme mode parsing to better handle all possible value formats
      if (themeStr != null && themeStr.isNotEmpty) {
        if (themeStr == 'ThemeMode.dark' ||
            themeStr == '2' ||
            themeStr == 'dark') {
          mode = ThemeMode.dark;
        } else if (themeStr == 'ThemeMode.light' ||
            themeStr == '1' ||
            themeStr == 'light') {
          mode = ThemeMode.light;
        }
        // Minimal log - only the final theme mode
        Logging.severe('ThemeService: Using theme mode: $mode');
      }

      // Load primary color directly from database without modifications
      final colorStr = await DatabaseHelper.instance.getSetting('primaryColor');
      Color color =
          ColorUtility.defaultColor; // Default only if no setting exists

      if (colorStr != null && colorStr.isNotEmpty) {
        try {
          // Use our fixed hexToColor method to parse the color string exactly as stored
          color = ColorUtility.hexToColor(colorStr);
        } catch (e) {
          // Only log the error but keep using the user's chosen color if possible
          Logging.severe('ThemeService: Error parsing color string: $e');
        }
      } else {
        await DatabaseHelper.instance
            .saveSetting('primaryColor', ColorUtility.defaultColorHex);
      }

      // Update the theme with the loaded/default settings
      _themeMode = mode;
      _primaryColor = color;

      // Load dark button text preference from database
      final darkButtonText =
          await DatabaseHelper.instance.getSetting('useDarkButtonText');
      if (darkButtonText != null) {
        _useDarkButtonText = darkButtonText == 'true';
      }

      // Single log at completion
    } catch (e, stack) {
      // Only log errors
      Logging.severe('ThemeService: Error loading theme settings', e, stack);
    }
  }

  // Helper method to save the primary color to database with proper formatting
  static Future<void> _savePrimaryColorToDatabase(Color color) async {
    final hexString = ColorUtility.colorToHex(color);
    await DatabaseHelper.instance.saveSetting('primaryColor', hexString);
    // No logging for routine database operations
  }

  /// Update the theme mode and save to database
  static Future<void> setThemeMode(ThemeMode mode) async {
    try {
      final db = DatabaseHelper.instance;
      // Store as a plain string without the 'ThemeMode.' prefix
      String modeStr;
      switch (mode) {
        case ThemeMode.system:
          modeStr = 'system';
          break;
        case ThemeMode.light:
          modeStr = 'light';
          break;
        case ThemeMode.dark:
          modeStr = 'dark';
          break;
      }
      await db.saveSetting('themeMode', modeStr);
      _themeMode = mode;

      // Notify listeners
      instance.notifyListeners();

      Logging.severe('Theme mode set to $modeStr');
    } catch (e, stack) {
      Logging.severe('Error setting theme mode', e, stack);
    }
  }

  /// Update the primary color and save to database
  static Future<void> setPrimaryColor(Color color) async {
    // Color channels (.r/.g/.b) are 0.0–1.0 doubles in the current Flutter
    // API, so they must be scaled by 255 to get integer RGB values. Using
    // .round() directly (without *255) collapsed every color to near-black.
    final int r = (color.r * 255).round();
    final int g = (color.g * 255).round();
    final int b = (color.b * 255).round();

    // Create a clean color with exact integer RGB values
    Color safeColor = Color.fromARGB(255, r, g, b);

    // Prevent saving pure black on Android (it makes the UI unusable)
    if (Platform.isAndroid && r == 0 && g == 0 && b == 0) {
      Logging.severe(
          'ThemeService: Preventing pure black on Android, using safe black instead');
      safeColor = ColorUtility.safeBlack;
    }

    // Important: Update our local copy first
    _primaryColor = safeColor;

    // Create a hex string for storage (with FF for alpha)
    final hexString = ColorUtility.colorToHex(safeColor);

    // Save to database
    await DatabaseHelper.instance.saveSetting('primaryColor', hexString);

    // Notify listeners about the change
    _notifyListeners();

    // Also notify SettingsService about the change to keep them in sync
    SettingsService.notifyColorChangeOnly(safeColor);
  }

  /// Update the primary color directly without complex checks
  /// This is used only when we're 100% sure we want to set this exact color
  static void setPrimaryColorDirectly(Color color) {
    // CRITICAL: Add black color rejection
    bool isBlack = color.r == 0 && color.g == 0 && color.b == 0;

    if (isBlack) {
      Logging.severe(
          'CRITICAL ERROR: Attempt to set BLACK color directly. Backtrace:');
      Logging.severe(StackTrace.current.toString());

      // Reject black color for primary color
      // Check the database for the current value
      DatabaseHelper.instance.getSetting('primaryColor').then((colorStr) {
        if (colorStr != null &&
            colorStr != '#FF000000' &&
            colorStr.isNotEmpty) {
          Logging.severe(
              'Avoiding black color by using database value: $colorStr');
          try {
            // Try to use the database value instead
            final dbColor = ColorUtility.hexToColor(colorStr);
            _primaryColor = dbColor;
            _notifyListeners();
          } catch (e) {
            // Fall back to default color
            Logging.severe(
                'Error parsing database color, using default purple');
            _primaryColor = ColorUtility.defaultColor;
            _notifyListeners();
          }
        } else {
          // No valid color in database, use default purple
          Logging.severe('No valid color in database, using default purple');
          _primaryColor = ColorUtility.defaultColor;
          _notifyListeners();
        }
      });
      return;
    }

    // Update the internal value with the non-black color
    _primaryColor = color;
    _notifyListeners();
  }

  /// Set whether to use dark text on buttons
  static Future<void> setUseDarkButtonText(bool useDark,
      {bool notifyListeners = true}) async {
    // Update the local value
    _useDarkButtonText = useDark;

    // Save to database
    await DatabaseHelper.instance
        .saveSetting('useDarkButtonText', useDark.toString());

    // Only log user preference changes, not internal state updates

    // Only notify listeners if the flag is set to true
    if (notifyListeners) {
      _notifyListeners();
    }
  }

  /// Update the primary color from an imported value
  static Future<void> updatePrimaryColorFromImport(String colorValue) async {
    try {
      Logging.severe(
          'ThemeService: Updating primary color from import: $colorValue');

      // Parse the color string to a Color object
      Color? parsedColor;

      if (colorValue.startsWith('#')) {
        // Handle hex format like #RRGGBB or #AARRGGBB
        String hexColor = colorValue.replaceFirst('#', '');

        if (hexColor.length == 6) {
          hexColor = 'FF$hexColor'; // Add alpha if not present
        }

        if (hexColor.length == 8) {
          parsedColor = Color(int.parse('0x$hexColor'));
        }
      }

      // If we couldn't parse it or it's not valid, just return
      if (parsedColor == null) {
        Logging.severe(
            'ThemeService: Could not parse color value: $colorValue');
        return;
      }

      // Update the database directly
      final db = DatabaseHelper.instance;
      await db.saveSetting('primaryColor', colorValue);

      // Update the in-memory color right away
      _primaryColor = parsedColor;

      // Notify global listeners (which notify _MyAppState)
      for (final listener in _listeners) {
        listener(_themeMode, _primaryColor);
      }

      // Also notify instance listeners for AnimatedBuilder
      instance.notifyListeners();

      // Also notify ChangeNotifier listeners on the instance
      instance._updateState();

      // Add additional notification to ensure Settings page updates
      notifyGlobalListeners();

      Logging.severe(
          'ThemeService: Primary color updated to $colorValue and applied immediately');
    } catch (e, stack) {
      Logging.severe(
          'ThemeService: Error updating primary color from import', e, stack);
    }
  }

  /// Additional method to ensure all global listeners are notified
  static void notifyGlobalListeners() {
    // This ensures that _themeListener in _MyAppState gets called
    for (final listener in _listeners) {
      listener(_themeMode, _primaryColor);
    }

    // This ensures that AnimatedBuilder widgets get rebuilt
    instance.notifyListeners();
  }

  // Make sure the instance._updateState method exists and works properly
  void _updateState() {
    // This method should trigger a rebuild of any widgets using this as a ChangeNotifier
    notifyListeners();
    // Explicitly log this to trace the notification flow
    Logging.severe('ThemeService instance notified listeners of state change');
  }

  /// Update the theme mode from an imported value
  static Future<void> updateThemeModeFromImport(String modeValue) async {
    try {
      Logging.severe(
          'ThemeService: Updating theme mode from import: $modeValue');

      // Parse the theme mode string
      ThemeMode parsedMode = ThemeMode.system;

      // Handle the value with or without the ThemeMode. prefix
      String normalizedValue =
          modeValue.replaceAll('ThemeMode.', '').toLowerCase();

      switch (normalizedValue) {
        case 'dark':
          parsedMode = ThemeMode.dark;
          break;
        case 'light':
          parsedMode = ThemeMode.light;
          break;
        case 'system':
          parsedMode = ThemeMode.system;
          break;
        default:
          Logging.severe(
              'ThemeService: Unknown theme mode value: $modeValue, using system');
          parsedMode = ThemeMode.system;
      }

      // Update the database
      final db = DatabaseHelper.instance;
      await db.saveSetting('themeMode', 'ThemeMode.$normalizedValue');

      // Update in-memory value
      _themeMode = parsedMode;

      // Notify listeners
      if (_listeners.isNotEmpty) {
        for (final listener in _listeners) {
          listener(_themeMode, _primaryColor);
        }
        Logging.severe(
            'ThemeService: Notified ${_listeners.length} listeners of theme mode change');
      }

      // Also notify instance listeners to trigger UI rebuilds
      instance.notifyListeners();

      Logging.severe(
          'ThemeService: Theme mode updated to $parsedMode and applied immediately');
    } catch (e, stack) {
      Logging.severe(
          'ThemeService: Error updating theme mode from import', e, stack);
    }
  }

  // Make sure this method is properly implemented to load themes from the database
  static Future<void> loadSettings() async {
    try {
      final db = DatabaseHelper.instance;

      // Load theme mode with better parsing
      final themeModeValue = await db.getSetting('themeMode');
      if (themeModeValue != null) {
        // Support both formats: with or without 'ThemeMode.' prefix
        final modeStr =
            themeModeValue.replaceAll('ThemeMode.', '').toLowerCase();
        switch (modeStr) {
          case 'dark':
            _themeMode = ThemeMode.dark;
            break;
          case 'light':
            _themeMode = ThemeMode.light;
            break;
          default:
            _themeMode = ThemeMode.system;
            break;
        }
        Logging.severe('Loaded theme mode: $_themeMode');
      }

      // Load primary color
      final primaryColorValue = await db.getSetting('primaryColor');
      if (primaryColorValue != null && primaryColorValue.startsWith('#')) {
        final parsedColor = ColorUtility.hexToColor(primaryColorValue);
        _primaryColor = parsedColor;
        Logging.severe('Loaded primary color: $primaryColorValue');
      }

      // Load dark button text flag
      final useDarkButtonTextValue = await db.getSetting('useDarkButtonText');
      if (useDarkButtonTextValue != null) {
        _useDarkButtonText = useDarkButtonTextValue.toLowerCase() == 'true';
        Logging.severe('Loaded use dark button text: $_useDarkButtonText');
      }

      // Notify listeners that settings have been loaded
      instance.notifyListeners();
    } catch (e, stack) {
      Logging.severe('Error loading theme settings', e, stack);
    }
  }

  // Change the name of the duplicate initialize method to avoid conflict
  // New name: initializeSettings() instead of initialize()
  static Future<void> initializeSettings() async {
    try {
      await loadSettings();
      Logging.severe(
          'ThemeService initialized with primaryColor: ${_primaryColor.toString()}');
    } catch (e, stack) {
      Logging.severe('Error initializing ThemeService', e, stack);
    }
  }

  /// Add a theme listener to the theme change events
  static void addThemeListener(VoidCallback listener) {
    // If _listeners is static final, we need to initialize it differently
    // Assuming _listeners is declared as: static final List<Function(ThemeMode, Color)> _listeners = [];

    // Convert VoidCallback to Function(ThemeMode, Color) with a wrapper
    // No null check needed if _listeners is a non-nullable final field
    _listeners.add((mode, color) => listener());
  }

  /// Remove a theme listener from the theme change events
  static void removeThemeListener(VoidCallback listener) {
    // No null check needed if _listeners is a non-nullable final field
    // Instead, we can just directly access the list methods
    _listeners.removeWhere((fn) => fn.toString() == listener.toString());
  }

  // Static convenience wrapper methods for adding/removing listeners - renamed to avoid conflict
  static void addGlobalListener(VoidCallback listener) {
    instance.addListener(listener);
  }

  static void removeGlobalListener(VoidCallback listener) {
    instance.removeListener(listener);
  }

  /// Notify all listeners of theme changes
  static void _notifyListeners() {
    // No logging for this very frequent operation
    for (var listener in _listeners) {
      listener(_themeMode, _primaryColor);
    }
    instance.notifyListeners();
  }

  /// Build the theme data based on brightness and primary color.
  ///
  /// The app itself stays neutral so the album covers provide the colour. The
  /// user's primary colour is only an accent for buttons and switches.
  static ThemeData _buildThemeData(Brightness brightness, Color primaryColor) {
    final isDark = brightness == Brightness.dark;

    final background = Color(isDark ? 0xFF131315 : 0xFFF7F7F6);
    final ink = Color(isDark ? 0xFFF3F3F1 : 0xFF17171A);
    final muted = Color(isDark ? 0xFFA6A6AE : 0xFF5D5D66);
    final line = Color(isDark ? 0xFF2D2D32 : 0xFFE0E0DE);
    final fill = Color(isDark ? 0xFF232327 : 0xFFE9E9E7);
    final onPrimary = _useDarkButtonText
        ? Colors.black
        : ColorUtility.getContrastingColor(primaryColor);

    TextStyle text(double size, FontWeight weight, double height,
            [double spacing = 0, Color? color]) =>
        TextStyle(
          fontSize: size,
          fontWeight: weight,
          height: height / size,
          letterSpacing: spacing * size,
          color: color ?? ink,
          fontFeatures: const [FontFeature.tabularFigures()],
        );

    final textTheme = TextTheme(
      displayLarge: text(72, FontWeight.w700, 72, -0.05),
      displayMedium: text(46, FontWeight.w700, 46, -0.04),
      displaySmall: text(40, FontWeight.w700, 46, -0.03),
      headlineLarge: text(34, FontWeight.w700, 40, -0.03),
      headlineMedium: text(28, FontWeight.w700, 34, -0.02),
      headlineSmall: text(22, FontWeight.w700, 28, -0.02),
      titleLarge: text(20, FontWeight.w700, 26, -0.01),
      titleMedium: text(16, FontWeight.w600, 22),
      titleSmall: text(15, FontWeight.w600, 21),
      bodyLarge: text(16, FontWeight.w400, 24),
      bodyMedium: text(14, FontWeight.w400, 20),
      bodySmall: text(13, FontWeight.w400, 18, 0, muted),
      labelLarge: text(15, FontWeight.w600, 20),
      labelMedium: text(13, FontWeight.w500, 18),
      labelSmall: text(13, FontWeight.w500, 18, 0, muted),
    );

    final controlShape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
    final buttonStyle = FilledButton.styleFrom(
      elevation: 0,
      minimumSize: const Size(44, 44),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      shape: controlShape,
      textStyle: textTheme.labelLarge,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      primaryColor: primaryColor,
      textTheme: textTheme,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: primaryColor,
        onPrimary: onPrimary,
        secondary: primaryColor,
        onSecondary: onPrimary,
        secondaryContainer: fill,
        onSecondaryContainer: ink,
        error: Color(isDark ? 0xFFFF8A80 : 0xFFB3261E),
        onError: isDark ? Colors.black : Colors.white,
        surface: background,
        onSurface: ink,
        onSurfaceVariant: muted,
        surfaceContainerLowest: background,
        surfaceContainerLow: background,
        surfaceContainer: background,
        surfaceContainerHigh: isDark ? const Color(0xFF1C1C1F) : Colors.white,
        surfaceContainerHighest: fill,
        outline: muted,
        outlineVariant: line,
        surfaceTint: Colors.transparent,
      ),
      scaffoldBackgroundColor: background,
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: ink,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: muted,
        titleTextStyle: textTheme.titleSmall,
        subtitleTextStyle: textTheme.bodyMedium?.copyWith(color: muted),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: background,
        indicatorColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              color: states.contains(WidgetState.selected) ? ink : muted,
            )),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelMedium?.copyWith(
            color: selected ? ink : muted,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: fill,
        hintStyle: textTheme.bodyLarge?.copyWith(color: muted),
        labelStyle: textTheme.bodyLarge?.copyWith(color: muted),
        prefixIconColor: muted,
        suffixIconColor: muted,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: ink, width: 2),
        ),
      ),
      dialogTheme: DialogThemeData(
        elevation: 0,
        backgroundColor: isDark ? const Color(0xFF1C1C1F) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      popupMenuTheme: PopupMenuThemeData(
        elevation: 3,
        color: isDark ? const Color(0xFF1C1C1F) : Colors.white,
        shape: controlShape,
        textStyle: textTheme.bodyLarge,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: background),
        actionTextColor: background,
        shape: controlShape,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primaryColor,
        foregroundColor: onPrimary,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: buttonStyle.copyWith(
          backgroundColor: WidgetStatePropertyAll(primaryColor),
          foregroundColor: WidgetStatePropertyAll(onPrimary),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: BorderSide(color: line),
          minimumSize: const Size(44, 44),
          shape: controlShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ink,
          minimumSize: const Size(44, 44),
          shape: controlShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primaryColor,
        inactiveTrackColor: fill,
        thumbColor: primaryColor,
        overlayColor: primaryColor.withAlpha(38),
        valueIndicatorColor: primaryColor,
        valueIndicatorTextStyle: TextStyle(color: onPrimary),
      ),
    );
  }
}
