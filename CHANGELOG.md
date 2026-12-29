# RateMe Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [2.0.4-1] - 2026-12-29

### Fixed

- **Lists:** An album added to a list that is open in another tab shows up there, and editing the list no longer drops it.
- **Apple Music Search:** The best match comes first instead of the newest album.
- **Pasted Tracks:** Titles that start with a number, like "15 Step", are no longer taken for a numbered list.

### Changed

- **Clearer Texts:** The descriptions say that Discogs links need your own keys and that scores go from 1 to 10, and Settings says that a restored backup replaces your ratings.

## [2.0.3-1] - 2026-12-29

### Changed

- **Android Version Numbers:** The internal number of each Android download follows the order F-Droid needs.

## [2.0.2-1] - 2026-12-29

### Changed

- **Smaller Android App:** Code the app never used, such as parts of Google Play, is no longer included.
- **Only Secure Connections:** The Android app no longer declares that it allows unencrypted traffic.

## [2.0.1-1] - 2026-12-28

### Added

- **Flatpak Updates:** The Flatpak can be installed with one command and gets new versions along with your other apps.

### Changed

- **Fewer Android Permissions:** The app no longer asks for access to photos, videos, music or storage; it only needs the internet.
- **Smaller Android App:** It uses the phone's own database library instead of bundling a downloaded one.

### Fixed

- **Complete Albums:** Apple Music and Spotify albums with more than 50 songs open with all of them, and the songs of albums with several discs are in order.
- **Same Number, Different Album:** An Apple Music, Deezer, Bandcamp or Discogs album is no longer taken for one of another service that has the same number, neither when opening or saving it nor when restoring a backup. Your saved albums stay as they are.
- **Links:** Apple Music links from any country work, a link that can't be opened says why instead of showing a made-up album, and a slow one no longer replaces what you type next.
- **Bandcamp:** Links to a single song open with that song, songs and dates are never made up when a page can't be read, and "Refresh album" works for Bandcamp albums.
- **Ratings Stay in Place:** Updating Bandcamp tracks never moves a rating to another song, refreshing an album doesn't duplicate its songs, and pasted double albums keep the ratings of both discs.
- **Service Keys:** New Discogs keys are used at once, Settings shows which services are connected, and Disconnect really removes the keys.
- **Links to Other Services:** Names in any alphabet are compared correctly, and looking for links without a connection keeps the ones you had.
- **Release Dates:** Discogs dates with only a year or a month are right, classic albums don't take the date of a reissue, Spotify dates without a day are kept, and "Check release date" only uses the same album.
- **Lists:** Albums taken off a list stay off, and a list from an old version can no longer hide the others.
- **Backups and Import:** The order of the albums is restored from 1.0 backups, a file that isn't an album says so, and exported albums always include their songs.
- **Colors:** Black works as the accent color, and the color chosen for a new album is kept.
- **Saving Images:** Works on every version of Android, in the folder you choose.
- **Flatpak:** It opens, reaches the music services and uses a supported runtime; before, files and permissions were missing.
- **Updates:** Small updates are announced, and the app says when it could not check.
- **Improve Covers:** Finds the blurry Deezer covers again.
- **Slow Connections:** The app stops waiting for a service that doesn't answer in 15 seconds.
- **Removing Albums:** The note, tracks and links of a removed album are deleted too.
- **Safer Data:** Reconnecting never deletes recent changes, a note or keys that could not be saved are reported, and the log hides private values.

## [2.0.0-1] - 2026-12-22

### Added

- **Fixed Menu:** Collection, Search and Lists are always one tap away, at the bottom on phones and at the left on computers, where it shrinks to icons in narrow windows.
- **Find and Sort Your Albums:** The collection can be searched by name or artist and sorted by your own order, rating, artist, release date or recently rated.
- **Undo:** Removing an album from a list can be undone.

### Changed

- **New Look:** Calmer neutral colors, larger covers and clearer text in light and dark. Every album page takes the true color of its cover, with dark text when that color is light, and shows the full release date and the links to listen next to the cover on wide windows.
- **Albums Save Themselves:** A new album joins the collection with its first rating, note or list; there is no save button.
- **Shorter Settings:** Only what is used often is on the first page; the repair tools moved to Advanced. The text color of buttons is now chosen automatically, and search remembers the last service used.
- **One Complete Backup:** Settings is now the only place to export and import the collection, and the backup also includes album notes and platform links. The list menu had a second, incomplete backup; it is now a direct "Share as Image" button. Older backup files still import.

### Fixed

- **Discogs Links:** Found also for artists who signed the album with another name.
- **Spotify Links:** A pasted album link works without keys or Premium: the same album is found on Apple Music or Deezer.
- **Shared Images:** They look the same from any screen size, carry the album color, show both decimals of the rating, and the Light option works while the app is dark.
- **Clear Search Errors:** When a service fails, the app says why instead of "Nothing found", and new Spotify and Discogs keys are only saved if they can really search.
- **Spotify Search:** Asks for 10 albums at a time, the most Spotify now allows.
- **Keys in Logs:** Service keys no longer appear in the app's log.
- **Safer Import:** An import either completes or changes nothing, keeps the original rating dates, and no longer reports success for files that aren't RateMe backups.

## [1.1.8-1] - 2026-10-19

### Changed

- **Release Validation:** The release workflow runs Flutter tests before builds and smoke-tests Android, Linux, Windows, and macOS apps before publication; Ubuntu runners are pinned to 24.04.

## [1.1.8-1] - 2026-10-18

### Added

- **RateYourMusic URL import:** Paste an album release URL to create an album entry, add its cover and release year, and import tracks.

## [1.1.7-1] - 2026-08-22

## [1.1.6-1] - 2026-05-31

### Added

- **Move Custom List to Position:** Each custom list now shows its position number, and tapping it (or the new move action) opens a dialog to type a target position. The list jumps there instantly without dragging across pages — practical for large collections. Drag-and-drop still works for fine adjustments.

### Fixed

- **Backup Preserves Colors & List Order:** Importing a backup on another machine now restores the per-album cover colors (they were dropped because the import never wrote the `dominant_color` column) and the custom-list ordering. The Export button now also writes a complete `custom_list_order`, which it previously omitted entirely — backups must be re-exported with this version for the order to carry over.
- **Clear Database Now a True Reset:** Clearing the database now also wipes settings/tracks/list-order, resets the accent color to the app default and refreshes it live, and runs `VACUUM` so the on-disk database size actually shrinks instead of staying the same.
- **Accent Color No Longer Turns Black:** Fixed `setPrimaryColor` reading color channels as 0–255 ints when the current Flutter API exposes them as 0.0–1.0 doubles, which collapsed every chosen color to near-black.

### Changed

- **Dependency & Tooling Update:** Bumped `file_picker` to 11 (migrated to its new static API) and migrated `ReorderableListView` to the non-deprecated `onReorderItem` callback. CI now builds with Flutter 3.44.0.
- **Self-Contained Arch Packaging:** The `PKGBUILD` now fetches and pins its own Flutter SDK instead of relying on a system install, and the stale duplicate Kotlin-DSL Gradle files were removed (the maintained Groovy files are authoritative), which also fixes the Android `versionCode` inconsistency that caused update collisions.

## [1.1.5-1] - 2025-11-14

### Added

- **Platform Button Visuals:** Improved platform button visuals for both light and dark themes. Selected buttons now use a high-contrast fill and dominant color for icons/borders, ensuring consistent, visually appealing, and accessible UI across themes.
- **Export Theme Selection:** Added a dark/light theme toggle to the export/share as image dialog. Users can now choose the appearance of exported album images for sharing or saving.
- **Export File Naming:** Exported album images now use the format `Artist_Album.png` for file names instead of a generic or timestamp-based name.
- **Deezer Cover Art Recovery System:** Added fallback system for Deezer album artwork that automatically tries Spotify and Apple Music when Deezer CDN fails, ensuring albums always have cover art available

### Fixed

- **Track List Text Styling:** Fixed overly bold font weights in track list headers and improved text rendering across all album pages
  - Changed header font weight from `bold` to `w600` (semi-bold) for cleaner appearance
  - Changed track data font weight from `bold` to `normal` for better readability
  - Reduced font size from 14px to 13px for more compact display
  - Fixed "Duration" column text wrapping by increasing width from 60px to 70px
  - Applied consistent styling across both details page and saved album page
- **Deezer Cover Art Refetch:** Fixed Deezer album cover art refetch functionality to properly update artwork in saved_ratings_page by prioritizing the `artwork_url` database column
- **Cover Art Refetch Button Positioning:** Moved the "Fix cover art" button to a more discrete location directly under the album artwork with smaller, grayed-out styling for better visual hierarchy
- **Deezer Artwork Fallback Logic:** Enhanced Deezer cover art fetching to first try the CDN, then automatically fall back to Spotify and Apple Music search if CDN fails, with comprehensive logging for troubleshooting
- **Release Date Consensus & Cross-Platform Fetching**: The release date refresh now fetches and compares dates from Spotify, Apple Music, and Deezer for every album, regardless of its original platform. This ensures the most accurate date is used and logged.
- **PlatformMatch Integration**: Uses URLs from platform_matches table for each platform, falling back to search if needed, for more reliable cross-platform album matching.
- **Consensus Logic**: The app now logs and compares all three dates, using the consensus if two or more platforms agree, or falling back to a preferred order (Spotify > Apple > Deezer).
- **Date Persistence**: When a new date is found via refresh, it is saved to the database and immediately updates the album in the UI.
- **Reload Option in Details Page**: Added a reload/refresh button to the album details page, allowing users to fetch and fix the release date before saving the album to their collection.
- **Share Widget GlobalKey:** Replaced deprecated or missing static/global share keys with local `GlobalKey<ShareWidgetState>()` instances for all share dialogs, fixing "undefined getter 'shareKey'" errors and improving widget state management.
- **Share API Update:** Updated file sharing logic to use `await SharePlus.instance.share(ShareParams(files: [XFile(path)]))` for compatibility with the latest `share_plus` API, replacing deprecated or incorrect usage.

### Changed

- **Improved Deezer Album Processing:** Enhanced Deezer middleware to skip HEAD request verification and immediately return constructed CDN URLs for faster artwork loading and better reliability
- **Typography Improvements:** Reduced font weights across the entire application for a lighter, more refined appearance
  - Changed all bold text to semi-bold (w500) or medium (w400) weights
  - Applied lighter font weights to album information displays and track lists
  - Improved readability while maintaining visual hierarchy
  - Consistent typography across all pages and components

## [1.1.4-1] - 2025-09-15

### Added

#### App Update Management
- **Automatic Update Checker**: Integrated GitHub releases API to check for new versions automatically on app start
- **Smart OS Detection**: Automatically detects user's operating system (Windows, macOS, Linux distributions, Android) for targeted download recommendations
- **Platform-Specific Downloads**: Recommends appropriate installation packages based on detected OS (DEB for Debian/Ubuntu, RPM for Fedora/openSUSE, AppImage for universal Linux, etc.)
- **Update Notification UI**: Clean update dialog showing version comparison, release notes preview, and direct download links
- **Manual Update Check**: Settings page button to manually check for updates with progress indication
- **Release Asset Management**: Displays available download formats with file sizes and platform-appropriate icons

### Fixed

#### Multi-Disc Album Track Sorting
- **Fixed multi-disc album track ordering across all platforms**: Resolved critical issue where multi-disc albums (2+ discs) displayed tracks in incorrect order (1,1,2,2,3,3 instead of proper 1,2,3,1,2,3 sequence)
- **Enhanced disc number preservation for all platforms**: Updated track extraction to properly preserve disc number metadata from Spotify (`disc_number`), iTunes (`discNumber`), Deezer (`disk_number`), and other platform APIs for accurate multi-disc sorting
- **Improved database track metadata storage**: Fixed track metadata persistence to ensure disc numbers are properly stored and retrieved from database across all music platforms
- **Added automatic disc number detection**: Implemented fallback logic to refetch fresh track data when saved tracks are missing disc number information for any platform
- **Standardized disc number field handling**: Enhanced sorting algorithm to handle multiple disc number field variants (`disc_number`, `discNumber`, `disk_number`, `disc`, `diskNumber`) across Spotify, iTunes, Deezer, and all supported platforms
- **Fixed saved album track loading**: Resolved issue where saved albums would lose proper disc-based sorting due to missing metadata in database regardless of original platform
- **Enhanced track extraction consistency**: Ensured both details page and saved album page use identical track processing logic for consistent disc number handling across all music services

#### Clipboard Detection & URL Processing
- Fixed Deezer album URL detection in clipboard for automatic album import
- Enhanced clipboard processing to properly handle Deezer album URLs with immediate recognition
- Improved Deezer URL pattern matching for more reliable automatic search triggering
- Fixed clipboard detector to correctly identify and process Deezer album links without manual intervention

#### UI Migration & Deprecated Components
- **Migrated from deprecated DataTable to modern ListView**: Replaced deprecated DataTable widgets with responsive ListView implementation for track listings
- Fixed deprecated widget warnings by implementing modern Flutter UI patterns for album track displays
- Enhanced track list responsiveness with proper constraints and responsive width handling
- Improved touch targets and visual hierarchy in track listing components
- **Fixed deprecated CheckboxListTile parameters**: Replaced deprecated `activeColor` with `activeThumbColor` in custom list dialogs
- **Migrated theme selector from deprecated Radio widgets**: Replaced deprecated Radio buttons with modern ListTile and Icon-based selection
- **Enhanced theme selector visual feedback**: Theme options now show primary color only when selected, with clean white/black icons for unselected options
- **Improved code quality**: Cleaned up static analysis warnings and removed redundant code patterns

#### Theme Color Persistence
- Fixed dominant color theme persistence across album dialogs and UI components
- Resolved missing selected color applications in SavedAlbumPage dialog elements
- Enhanced color inheritance in nested dialog components for consistent theming
- Fixed ShareWidget color parameter passing to ensure exported images use selected album colors

## [1.1.3-1] - 2025-07-26

### Added
#### Dynamic Theme & Color Features
- **Album Artwork Color Picker**: Extract and select dominant colors from album artwork to personalize the app theme
- Interactive color selection with visual preview of extracted palette colors
- Persistent color storage per album with automatic restoration when viewing saved albums
- Seamless theme integration that updates sliders, buttons, and UI elements with selected colors
- Collapsible color picker interface for clean, unobtrusive user experience
- Real-time theme updates without requiring app restart
- Persistent color selection saved per album in database
- Dynamic theme updates affecting buttons, sliders, and UI elements
- Available in both album details and saved album pages
#### Code Architecture & Data Management
- **Album Migration Utility**: New dedicated utility for converting albums from legacy format to new format with `format_version: 2`
- Automatic database schema migration with `format_version` column creation when needed
- Clean separation of concerns between debugging, migration, and JSON repair functionality
#### Album Artwork & Cover Management
- **Deezer High-Resolution Cover Fix**: Enhanced Deezer album artwork fetching to retrieve high-resolution covers
  - Prioritized cover_xl (1000x1000px) quality over lower resolutions for maximum image quality
  - Smart skipping logic to avoid re-fetching albums that already have cover_xl quality artwork
  - Optimized performance by reducing unnecessary API calls for high-quality albums
- Automatic upgrade from low-resolution placeholder covers to full-quality artwork during album loading
- Bulk cover fixing utility in settings for upgrading all existing Deezer albums to high-resolution covers
- Background processing to fetch missing or low-quality Deezer album artwork with progress tracking
- Improved artwork URL extraction from Deezer API with fallback mechanisms for maximum coverage
### Improved
#### Settings & Debug Tools
- **Cleaned Debug Utility**: Streamlined `DebugUtil` to focus solely on debugging and diagnostic reporting
- Removed migration logic from debug tools and moved to dedicated `AlbumMigrationUtility`
- Enhanced settings page organization with dedicated "Convert Albums to New Format" button
- **Simplified Database Operations**: Removed unused `JsonFixer` class that was causing confusion
#### Data Architecture
- Clear distinction between album format migration and database cleanup operations
- Enhanced album conversion process with proper metadata preservation and format validation
### Fixed
#### Share Widget & Rating Display
- Fixed ShareWidget to display all track ratings including zero ratings with proper app color theming
- Enhanced ShareWidget to use selected dominant colors from album details pages
- Fixed track rating metadata attachment to ensure proper rating display in share images
- Improved rating color consistency between main app and share widget display
- Fixed ShareWidget rating extraction to prioritize track metadata over ratings map
#### Custom Lists & UI
- Fixed custom lists page not refreshing after exiting full list reordering mode
- Improved UI refresh behavior when saving custom list order to ensure immediate visual feedback
- Enhanced reordering mode state management to properly reload lists after order changes
#### Theme System & Color Management
- Fixed primary color updates now propagate correctly across the entire application
- Resolved theme service synchronization issues preventing color changes from applying consistently
- Enhanced color notification system to ensure all UI components receive theme updates immediately
- Fixed color picker dialog properly updating all app screens when new colors are selected
- Improved theme state management to prevent color reversion during app navigation
#### Album Format Migration
- Fixed album migration to properly update both JSON `data` field and database column with `format_version: 2`
- Enhanced migration detection to check actual data format rather than just column values
- Fixed database constraints during migration by ensuring `format_version` column exists before updates

## [1.1.2-1] - 2025-05-12

### Added
- Implemented clean architecture project structure with clear separation of concerns
- Organized code into feature modules and layers for better maintainability
- Added comprehensive project structure diagram in documentation
- Restructured project with core, features, platforms, ui, database, and navigation layers
- Created export files for backward compatibility during transition
- Implemented album reordering feature in saved albums page with drag-and-drop functionality
- Added dedicated reordering mode with clear visual indicators and improved user feedback
- Enhanced UI with direct feedback during reordering operations
- Added ability to save custom album order to database with proper persistence

### Improved
- Better code organization with domain-driven structure
- Clearer separation between UI and business logic
- Enhanced module boundaries with feature-based organization
- Improved maintainability through standardized project structure
- Simplified navigation and dependency management
- Reduced coupling between modules through proper abstractions
- Better testability with cleaner component isolation
- Implemented responsive design with 95% width on mobile and 85% width on desktop
- Added horizontal scrolling for tracklists to improve usability on smaller screens
- Fixed search bar alignment and overflow issues across different device sizes
- Optimized layout for various screen sizes with consistent width constraints
- Enhanced platform icon display with improved overflow handling

### Fixed

#### Data Management & Import
- Fixed UNIQUE constraint violations when importing album-list relationships in backup files
- Enhanced import process to properly handle duplicate entries in custom lists
- Improved error handling during backup import to ensure all data is properly processed
- Added better logging for database constraints during import operations
- Fixed duplicate method definitions in DatabaseHelper
- Removed unused code in custom lists page

#### UI & Navigation
- Enhanced custom list and saved albums reordering with improved drag-and-drop handling and state persistence
- Enhanced drag handle positioning for better user experience
- Implemented consistent UI for reordering between custom lists and saved albums pages
- Enhanced color_reset_utility to properly update theme service
- Added better error handling and diagnostics
- Fixed search bar alignment and width issues on both mobile and desktop platforms
- Added responsive width handling across all app screens (95% on mobile, 85% on desktop)
- Implemented horizontal scrolling for tracklists to prevent overflow on narrow screens
- Optimized platform icon display with proper overflow handling

#### Theme System
- Ensured theme color and mode now update correctly when importing backups
- Fixed theme color updating properly when imported from backup
- Added updateThemeModeFromImport to ThemeService
- Ensured primary color correctly persists across app restarts
- Improved settings page UI updates for theme changes

#### Platform Integration
- Fixed platform match widget causing Bandcamp icons not to be properly highlighted when selected
- Fixed concurrent modification issues in platform match widget causing Discogs icons not to appear
- Fixed platform icon selection logic to properly handle Bandcamp URLs with different domain formats
- Improved platform matching with more reliable URL detection and platform identification
- Fixed missing platform icons by ensuring all standard platforms are always included in supported platforms list
- Enhanced platform URL detection and matching with consistent logging and error handling

## [1.1.1-1] - 2025-05-07

### Album Notes & Documentation
- Added album notes feature for saving personal reviews, thoughts, and observations
- Implemented notes display and editing on album details page
- Added copy functionality for easy sharing of album notes
- Positioned notes section below tracklist for better user experience
- Added tooltip support for notes with copy functionality
- Implemented consistent note display across saved albums and details pages
- Added delete functionality for album notes with confirmation dialog

### Album Date Management System
- Added comprehensive date fixing utility in settings with UI for batch fixing missing dates
- Fixed Deezer album date handling to prevent null dates and avoid placeholder fallbacks
- Enhanced date extraction and persistence across all supported music platforms
- Implemented unified album data format for consistent storage and retrieval
- Added direct API integration with improved error recovery for accurate release date retrieval
- Enhanced tooltip support throughout the app for better accessibility
- Fixed BuildContext handling across async gaps for improved app stability
- Fixed placeholder dates being displayed instead of "Unknown Date" when date information is missing
- Implemented proper detection of placeholder dates (Jan 1, 2000) to display as "Unknown Date"
- Added multi-level date extraction system that checks multiple sources for maximum reliability
- Implemented comprehensive logging for date parsing to improve troubleshooting
- Added better error recovery for various date formats across different music platforms
- Comprehensive Bandcamp date parsing for non-standard formats including "11 Oct 2024 00:00:00 GMT"
- Fixed runtime exceptions when parsing non-standard date formats
- Fixed year-only date handling for Discogs releases
- Fixed timezone issues in date parsing for consistent display across devices
- Enhanced date validation with appropriate fallbacks for missing or corrupted dates
- Fixed future release date handling with metadata preservation
- Fixed search results date sorting for Deezer albums with missing dates

### Custom List & UI Improvements
- Custom list order persistence across app restarts
- Improved list management with drag-to-reorder functionality
- Reduced verbose logging in dialog list rendering for better performance
- Changed custom list dialog to use ordered lists instead of alphabetical sorting
- Custom list ordering now properly saves and loads from database
- Lists now maintain the user-defined order consistently throughout the app
- Fixed list reordering persistence issue in custom album lists
- Implemented proper album order synchronization with database
- Fixed custom lists appearing in wrong order in "Save Album" dialogs
- Ensured consistent ordering across all list selection interfaces
- Custom lists reordering with drag handles at consistent leftmost position
- Common layout for album cards across the app for better visual consistency
- Fixed drag and drop functionality in custom lists and saved albums
- Removed duplicate drag handles to avoid UI clutter and overlap with icons
- Corrected drag handle positioning in list and album views
- Consistent 85% width design pattern across all UI components
- Consistent notification styling with 85% width to match app theme

### Album Data & Metadata Management
- Standardized album data format between different music platforms
- Enhanced album model to user data conversion for reliable storage
- Fixed album details page to properly save and retrieve complete album metadata
- Improved error recovery when processing album data with missing fields
- Enhanced metadata extraction with redundant storage for maximum reliability
- Multi-level metadata extraction from various album data sources for maximum reliability
- Fixed critical issue with album release dates not being preserved in database storage
- Improved Deezer album data handling with consistent fields
- Standardized artwork field naming for consistent display
- Fixed inconsistent release date display with proper formatting
- Fixed Bandcamp album metadata storage with proper track information preservation
- Fixed track persistence for albums from all supported platforms
- Improved track metadata persistence with consistent field naming
- Enhanced album artwork URL extraction with comprehensive logging

### Database & Data Persistence
- Fixed Linux window title bar not displaying on GTK-based systems
- Optimized database queries with better error handling
- Complete migration from SharedPreferences to SQLite database for all settings and user data
- New database architecture providing better performance, reliability and data integrity
- Backward compatibility with previous versions through guided migration process
- Extensive logging and error handling for diagnosing database issues
- Implementation of transaction support for data consistency
- Database maintenance tools including vacuum, integrity checks, and emergency reset
- Cross-platform data migration with progress tracking
- Recovery mechanisms for database connection issues
- New database helper methods for settings management
- Centralized version tracking with version_info.dart
- Automatic migration of remaining SharedPreferences data
- Final cleanup utility for SharedPreferences
- Database integrity verification and repair tools
- Enhanced album ID handling for cross-platform compatibility
- Improved error recovery for database operations
- Support for backup and restore of all settings
- Database migration utility with progress tracking
- Database integrity checking and vacuum optimization
- More reliable track ID handling with position-based fallbacks

### Platform Integration & Middleware
- Optimized platform match widget with progressive loading for immediate UI feedback
- Implemented memory caching system with 30-day TTL for faster repeat album views
- Added waterfall loading strategy (memory cache → database → API) for optimal performance
- Parallelized platform API requests for significantly faster matching
- Improved platform matching with immediate visual feedback using skeleton loading
- Added focused logging for platform match operations with key performance metrics
- Reduced redundant verification of previously validated platform matches
- Fixed platform match widget lifecycle issues to prevent setState after dispose
- Added proper component disposal handling to platform match queries
- Improved error resilience in platform match component with mounted state checks
- Fixed control flow issues in async operations for better stability
- Implemented middleware architecture for Deezer albums to efficiently fetch accurate release dates and track information
- New DeezerMiddleware class matching the pattern used for Discogs to enhance album data
- Fixed Deezer album date loading with efficient on-demand fetching strategy
- Improved Deezer search performance by fetching dates only when needed
- Fixed Deezer album integration with dedicated middleware for better performance and accuracy
- Solved performance issues in Deezer album date loading by using on-demand middleware approach
- Added 'useDeezerMiddleware' flag for identifying albums requiring date enhancement
- Improved Deezer date loading with proper error recovery mechanisms
- New platform match cleaner utility for fixing incorrect platform associations
- Improved URL matching between streaming platforms with unified matching algorithms
- Standardized matching thresholds across all music platforms (Spotify, Apple Music, Deezer, Discogs)
- Fixed platform match widget with improved stability and reliability
- Fixed unstable URL pasting, particularly for Discogs and Bandcamp URLs
- Normalized similarity thresholds across all platform services for consistent matching quality
- Enhanced platform-specific URL handling for Bandcamp and Discogs URLs
- Middleware architecture for platform-specific album enhancement
- Implemented consistent platform matching mechanisms across all music services
- Created dedicated platform_match_cleaner component for user-initiated match fixing

### Discogs Integration
- Comprehensive Discogs integration with middleware for advanced album processing
- Improved handling for both Discogs master and release album types
- Consistent metadata extraction across all Discogs API interactions
- Reliable credential management system for Discogs API with database storage
- Fixed Discogs track duration fetching with intelligent version selection
- Improved Discogs date parsing with background prefetching for search results
- Robust date parsing for Discogs releases with intelligent fallbacks
- Complete overhaul of Discogs integration with proper error handling
- Fixed Discogs URL detection for both master and release album types
- Fixed inconsistent metadata extraction between search and direct URL flows
- Improved credential management for Discogs API with database-first approach
- Fixed Discogs album URL detection and metadata extraction
- Improved Discogs version selection logic to find best release dates
- Fixed master/release relationship handling for Discogs albums
- Enhanced release date processing with multi-attempt parsing strategies
- Comprehensive track duration detection for Discogs albums across all available versions
- Smart version selection for Discogs albums based on format, country, and data quality
- Discogs integration with complete search and album details support
- Added consistent credential retrieval system with primary and fallback sources
- Implemented intelligent Discogs version scoring system based on release formats and countries
- Created multi-pass approach to finding accurate Discogs dates from related releases

### Theme & UI Improvements
- Complete overhaul of app theming with new ThemeService architecture
- Centralized theme management with reactive updates across the app
- Support for dynamic theme and color changes without app restart
- Fixed critical color corruption issues with proper color value handling
- Fixed hex color representation issues ensuring consistent RGB to hex conversion
- Fixed color picker issues with direct integer-based RGB handling
- Support for dark mode, light mode and system default with seamless transitions
- Fixed black color issue on Android devices with proper "safe black" implementation
- Eliminated flashing of default purple color during app startup with theme preloading
- Proper color persistence across app restarts
- Custom hex color input field in color picker for precise color selection
- Interactive color preview in settings for immediate feedback
- Critical issue with color picker not displaying correct hex values for selected colors
- Fixed RGB to hex conversion ensuring exact values are preserved across the application
- Fixed variable usage in color handling to prevent duplicate definitions
- Critical color handling issues with reliable RGB value storage and retrieval
- Theme consistency issues with proper state management and persistence
- Settings page color picker corruption with proper color value normalization
- Race condition in ThemeService preventing proper theme application
- Fixed notification issues with standardized 85% width for consistent UI
- Eliminated corrupted colors (particularly black and near-black colors) through proper value handling
- Fixed color selection in settings page to always use correct color channels
- SVG-based platform icons with proper theme support

### API & Search Features
- Secure user-provided API key support for Spotify and Discogs services
- Dedicated API key management section in the Settings page
- Automatic API key validation for Spotify credentials
- Detailed API setup instructions with step-by-step guidance
- Clear status indicators showing connected API services
- Helpful context for why certain services require API keys
- Direct links to developer portals for obtaining API credentials
- Fixed Spotify and Discogs search results showing only when API keys are provided
- Enhanced API key persistence using secure database storage
- Fixed platform-specific search behavior when API keys are missing
- Improved error handling for failed API authentication attempts
- Fixed user-facing API documentation links
- Implemented API key validation system with proper error handling
- Added conditional search behavior based on available credentials
- Implemented platform-specific configuration UI components
- Enhanced service factory to handle authentication failures gracefully

### Album Features & Cross-platform Compatibility
- Universal EP/Single handling across all platforms (iTunes/Apple Music, Spotify, Deezer, Discogs)
- Standardized album suffix normalization system for cross-platform compatibility
- Smart detection and cleanup of album name variations (EP, Single, etc.)
- Share functionality for album links on mobile platforms
- Clipboard integration for desktop platforms when sharing
- Enhanced album matching between platforms with improved similarity algorithms
- Special platform-specific matching for album variations
- Context menu for streaming buttons with copy, open, and share options
- Cross-platform streaming integration with buttons for Spotify, Apple Music and Deezer
- Integration with existing Bandcamp links to provide unified streaming experience
- Default search platform selection in settings
- Default search platform persistence across app restarts
- Multi-platform search capability (iTunes, Spotify, Deezer)
- Enhanced clipboard detection for URLs from all supported platforms
- Improved clipboard URL detection and handling across all supported platforms
- Better platform detection from pasted URLs with more accurate source identification
- Enhanced album metadata extraction from Bandcamp URLs
- Platform icons in search results for better visual identification
- Platform-specific search capabilities for more accurate results
- Global notifications system for real-time app state updates

### Brand & Application Assets
- Designed and implemented a new modern logo for better brand identity
- Created optimized logo assets for all supported platforms (Android, iOS, Windows, macOS, Linux)
- Implemented adaptive icon support for Android with proper foreground/background layers
- Added high-resolution icons for desktop platforms with proper scaling
- Updated app icon in package manifests for all platforms
- Ensured proper icon display in OS task managers and app launchers
- Optimized SVG source files for better scaling and rendering
- Created platform-specific variants to match OS design guidelines
- Improved support option in About dialog
- Enhanced footer with version information and sponsor links
- Refined database maintenance tools with appropriate icons
- Emergency reset option for critical database issues

### Performance & Logging Improvements
- Fixed overly verbose logging with cleaner, more organized log output
- Removed unnecessary background processing in middleware for improved performance
- Improved log management with reduced verbosity and better organization
- Fixed redundant artwork URL logging during album display
- Optimized logging for better debug experience and reduced noise
- Eliminated duplicate artwork URL lookups and logs
- Fixed performance issues related to excessive logging
- Streamlined logging for album loading to prevent redundant messages
- Fixed album conversion using appropriate JsonFixer implementation
- Fixed duplicate functionality for Bandcamp album updating and album format conversion
- Platform-specific path issues for data storage
- Proper disposal of resources to prevent memory leaks
- Improved state handling for asynchronous operations
- Added artwork URL caching during album processing for better performance
- Implemented efficient artwork URL extraction across multiple data source formats
- Added data summary logging for better troubleshooting
- Improved logging consistency with single-responsibility pattern
- Enhanced saved albums display with optimized artwork detection and handling
- Reduced debug log noise by eliminating redundant messages
- Added log summaries for batch operations to improve monitoring
- Implemented pre-processed data storage to avoid redundant lookups
- Added consistent notification formatting for better UX
- Improved SnackBar appearance with standardized width
- Enhanced sponsor integration for better project support options

### Code Quality & Architecture
- Enhanced logging organization with consistent message formats
- Reduced log verbosity by eliminating redundant messages
- Added log filtering to focus on important diagnostic information
- Standardized platform URL detection patterns for better URL handling
- Added requiresMiddlewareProcessing flag for advanced metadata extraction
- Created specialized date parsers for each music platform's unique format
- Enhanced date fallback mechanism with consistent default values
- Created utility functions for date normalization and standardization
- Enhanced DateFormat usage with explicit locale support
- Improved RegExp patterns for date extraction from complex strings
- Added manual date component parsing for maximum flexibility
- Added extensive validation and error recovery for date parsing operations
- Enhanced clipboard integration with improved URL format detection
- Improved album metadata extraction pipeline with better error handling
- Added comprehensive date format conversion utilities
- Implemented special case handling for problematic date formats
- Enhanced logging for date parsing to aid in debugging
- Implemented secure API key storage in SQLite database
- Created centralized ApiKeys and ApiKeyManager classes for better credential management
- Centralized album name normalization with regex-based suffix detection
- Standardized string comparison utilities for better text matching
- Platform-agnostic album title cleanup system
- Improved platform service factory with better error handling
- Improved BuildContext management with GlobalKey approach
- Added StreamController-based global notification system
- Enhanced error logging for platform-specific issues
- Better album matching algorithms for cross-platform compatibility
- Optimized search queries with improved platform handling
- Connected track ratings with SQLite database storage for persistent ratings
- Added position-based track ID matching for ratings when direct ID match fails
- Fixed recursive method calls causing stack overflow errors in rating display
- Implemented robust track metadata saving with ratings in database
- Added reliable fallback mechanisms when track data is incomplete
- Added extensive debug logging for rating matching and persistence

## [1.1.0-4] - 2025-04-02

### Added
- Deezer album URL detection in clipboard
- Multi-platform consistency for album ratings (iTunes, Bandcamp, Spotify, Deezer)
- Implemented SQLite database with migration from SharedPreferences
- Created unified data models for albums, tracks, ratings, lists
- Added database maintenance tools (vacuum, integrity check)
- Added schema detection and column mapping for backward compatibility
- Added transaction support for batch operations
- Improved error handling and debug logging for database operations
- Added database backup/restore functionality with enhanced format
- Support for Spotify URLs in clipboard detection
- Platform icons for better visual identification of music sources
- Standardized UI component sizes for rating boxes and list icons to 48x48px
- New skeleton loading screens for improved UX during content loading

### Fixed
- Fixed Deezer track handling, ratings persistence and album artwork display
- Fixed database timestamp constraints for ratings across all platforms
- Fixed track ID handling with multiple fallback mechanisms for consistent string IDs
- Fixed album deletion cascading to custom lists
- Fixed custom list content synchronization on album deletion
- Fixed ratings not being calculated correctly in some cases
- Fixed album artwork display inconsistencies across the app
- Fixed database schema migration and backward compatibility issues
- Fixed data integrity issues when accessing album artwork
- Fixed non-null constraint error on ratings timestamp
- Fixed album ratings persistence and display for all supported platforms (iTunes, Bandcamp, Spotify, Deezer)
- Improved track loading reliability across different music platforms
- Fixed issues with Spotify album tracks not displaying properly
- Fixed issues with Deezer track ratings not being saved correctly
- Fixed inconsistent handling of track IDs across different music platforms

### Changed
- Reorganized Settings page with grouped options for database management
- Enhanced custom lists management with SQLite backend
- UI/UX Improvement: Applied consistent 85% width layout to all screens
- Refactored entire app from BuildContext-based navigation to GlobalKey approach
- Added tooltips for track names that display full title on hover
- Improved responsive design for various screen sizes
- Improved dialog layout and sizing consistency across the app
- Added checkbox-based list selection for better list management UX
- Enhanced database schema validation
- Improved rating error handling with multiple fallback mechanisms

### Technical
- Reduced context-dependent code for better maintainability
- Implemented consistent navigation pattern using GlobalKeys
- Improved error logging throughout the application
- Optimized performance with const constructors where appropriate
- Better separation of UI and business logic
- Implemented proper transaction support for database operations
- Added database integrity checks and repair functionality
- Created migration utilities for safe data transition
- Optimized database queries with prepared statements

## [1.1.0-3] - 2025-03-30

### Added
- Deezer album URL detection in clipboard
- Multi-platform consistency for album ratings (iTunes, Bandcamp, Spotify, Deezer)
- Implemented SQLite database with migration from SharedPreferences
- Created unified data models for albums, tracks, ratings, lists
- Added database maintenance tools (vacuum, integrity check)
- Added schema detection and column mapping for backward compatibility
- Added transaction support for batch operations
- Improved error handling and debug logging for database operations
- Added database backup/restore functionality with enhanced format
- Support for Spotify URLs in clipboard detection
- Platform icons for better visual identification of music sources
- Standardized UI component sizes for rating boxes and list icons to 48x48px
- New skeleton loading screens for improved UX during content loading

### Fixed
- Fixed Deezer track handling, ratings persistence and album artwork display
- Fixed database timestamp constraints for ratings across all platforms
- Fixed track ID handling with multiple fallback mechanisms for consistent string IDs
- Fixed album deletion cascading to custom lists
- Fixed custom list content synchronization on album deletion
- Fixed ratings not being calculated correctly in some cases
- Fixed album artwork display inconsistencies across the app
- Fixed database schema migration and backward compatibility issues
- Fixed data integrity issues when accessing album artwork
- Fixed non-null constraint error on ratings timestamp
- Fixed album ratings persistence and display for all supported platforms (iTunes, Bandcamp, Spotify, Deezer)
- Improved track loading reliability across different music platforms
- Fixed issues with Spotify album tracks not displaying properly
- Fixed issues with Deezer track ratings not being saved correctly
- Fixed inconsistent handling of track IDs across different music platforms

### Changed
- Reorganized Settings page with grouped options for database management
- Enhanced custom lists management with SQLite backend
- UI/UX Improvement: Applied consistent 85% width layout to all screens
- Refactored entire app from BuildContext-based navigation to GlobalKey approach
- Added tooltips for track names that display full title on hover
- Improved responsive design for various screen sizes
- Improved dialog layout and sizing consistency across the app
- Added checkbox-based list selection for better list management UX
- Enhanced database schema validation
- Improved rating error handling with multiple fallback mechanisms

### Technical
- Reduced context-dependent code for better maintainability
- Implemented consistent navigation pattern using GlobalKeys
- Improved error logging throughout the application
- Optimized performance with const constructors where appropriate
- Better separation of UI and business logic
- Implemented proper transaction support for database operations
- Added database integrity checks and repair functionality
- Created migration utilities for safe data transition
- Optimized database queries with prepared statements

## [1.0.4-4] - 2025-03-07

### Changed
- Changed project license from GPL-3.0 to MIT
- Centralized version management in dedicated footer.dart file
- Updated Discord server link to official server
- Standardized application name to "Rate Me!" across all platforms
- Improved desktop integration for Linux packages
- Fixed icon issues in Arch Linux package
- Consistent icon naming across all Linux packages
- Improved album search results relevance
- Reduced album load time by optimizing database queries
- Updated footer with version links
- Updated documentation links for consistent file naming
- Improved Linux artifacts naming consistency
- Improved version management and documentation

### Added 
- Flatpak package support for Linux
- Full GTK theme support in all Linux packages
- Support for multiple languages with initial internationalization
- Spanish translations
- Improvements to the theme system
- Bandcamp album support
- User-adjustable primary color option in settings
- Full album export and import
- Enhanced album sharing functionality

### Fixed
- Fixed Android app not launching on some devices
- Fixed track filtering to exclude videos from iTunes results
- Fixed portable Windows package structure with data directory
- Fixed release workflow for proper version propagation
- Icon visibility in Arch Linux package
- GTK dependencies in Flatpak package
- Desktop entry consistency across all Linux distributions
- Missing exclamation mark in application name
- Issues with file picker on Linux
- Proper display of albums with special characters
- Better error handling in album searches
- Fixed album order persistence when manually reordering
- Fixed inconsistent dark mode text colors on buttons
- Fixed clipboard detection for URLs with query parameters
- Issues with Windows installer
- UI loading time
- Fixed track count inconsistency by properly filtering video tracks
- Corrected track saving in custom lists and saved albums
- Ensured consistent track filtering across all album views
- Fixed track data persistence when saving albums
- Updated documentation and downloads layout
- Simplified Linux artifacts (single tarball)

## [1.0.3-1] - 2025-02-28

### Added
- SQLite database migration for better performance
- Album import from JSON files
- Custom list management
- Centralized theme system for better consistency across the app
- Improved slider contrast in dark mode with purple background and white text

### Fixed
- Fixed duplicate albums in search results
- Fixed rating slider inconsistencies
- Fixed custom lists reordering persistence
- Updated URL launching implementation on Linux platforms to fix opening links
- Improved cross-platform compatibility for file operations

### Changed
- Improved album detail page layout
- Enhanced error handling and logging
- Translated remaining Spanish comments to English
- Cleaned up Android builds naming format
- Updated documentation and build workflows
- Improved performance of lists rendering
- Enhanced dark mode appearance
- Standardized options button icon from more_vert to settings across all screens
- Improved options dialog consistency by removing redundant settings option
- Enhanced visual consistency in options menus throughout the app

## [1.0.2-1] - 2025-02-26

### Added
- Dark mode support
- Album rating sharing via image export
- Pull-to-refresh in album lists
- Clickable version footer for better discoverability
- Improved version display in About dialog

### Fixed
- Fixed memory leak in album list view

### Changed
- Updated versionCode to 3 and versionName to 1.0.2
- Ensured smooth app updates on Android devices

## [1.0.0-1] - 2025-02-18

### Initial Stable Release

A comprehensive music rating app with multi-platform support and features:

#### Core Features
- Album search via iTunes API and Bandcamp integration
- Track-by-track rating system (0-10)
- Custom album collections and list management
- Light/Dark theme support
- Backup and restore functionality
- RateYourMusic integration

#### Platform Support
- Windows: Installer and portable versions
- macOS: DMG with Gatekeeper bypass support
- Linux: AppImage, DEB, RPM packages
- Android: Universal and architecture-specific APKs

#### UI/UX Improvements
- Optimized DataTable layout for track listings
- Responsive design for all screen sizes
- Improved rating slider interaction
- Consistent layout across platforms

#### Data Management
- JSON-based import/export system
- Individual album data sharing
- Collection backup functionality
- Custom lists with drag-and-drop support

#### Image Sharing
- High-quality album rating screenshots
- Collection sharing capabilities
- Proper MediaScanner integration on Android
- Save to Downloads or share directly

#### Technical Enhancements
- Efficient JSON-LD parsing for Bandcamp
- Improved data persistence layer
- Better error handling and logging
- Platform-specific optimizations

## [0.0.9-6] - 2024-09-01

### Added
- Android support
- Mobile-friendly UI adjustments
- Responsive design for different screen sizes
- Touch-optimized controls for rating
- Android-specific file storage implementation
- Permission handling for Android

### Fixed
- UI scaling issues on smaller screens
- Navigation issues on mobile devices
- Album artwork loading on Android

## [0.0.9-5] - 2024-06-16

### Added
- Bandcamp album support
- Web scraper for Bandcamp album data
- Track parsing from Bandcamp pages
- Improved album artwork resolution from Bandcamp

### Fixed
- Improved error handling for network requests
- Better handling of album data variations

## [0.0.9-4] - 2024-06-09

### Added
- Windows only for now
- Initial application structure
- Basic iTunes API integration
- Simple album search capability
- Minimal rating system
- Local storage of ratings
