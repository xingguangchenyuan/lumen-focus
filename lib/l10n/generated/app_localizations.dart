import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'Lumen Focus'**
  String get appName;

  /// No description provided for @tabFocus.
  ///
  /// In en, this message translates to:
  /// **'Focus'**
  String get tabFocus;

  /// No description provided for @tabTasks.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get tabTasks;

  /// No description provided for @tabStats.
  ///
  /// In en, this message translates to:
  /// **'Stats'**
  String get tabStats;

  /// No description provided for @tabSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get tabSettings;

  /// No description provided for @backgroundTimerTitle.
  ///
  /// In en, this message translates to:
  /// **'Your timer keeps running'**
  String get backgroundTimerTitle;

  /// No description provided for @backgroundTimerDescription.
  ///
  /// In en, this message translates to:
  /// **'You can leave the app. Lumen Focus keeps the remaining time and reminds you when the interval ends if notifications are enabled.'**
  String get backgroundTimerDescription;

  /// No description provided for @stayInApp.
  ///
  /// In en, this message translates to:
  /// **'Stay here'**
  String get stayInApp;

  /// No description provided for @leaveApp.
  ///
  /// In en, this message translates to:
  /// **'Go to background'**
  String get leaveApp;

  /// No description provided for @androidTimerDisplayTitle.
  ///
  /// In en, this message translates to:
  /// **'BACKGROUND TIMER'**
  String get androidTimerDisplayTitle;

  /// No description provided for @androidTimerDisplayOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get androidTimerDisplayOff;

  /// No description provided for @androidTimerDisplayFloating.
  ///
  /// In en, this message translates to:
  /// **'Floating window'**
  String get androidTimerDisplayFloating;

  /// No description provided for @androidTimerDisplayCapsule.
  ///
  /// In en, this message translates to:
  /// **'Top capsule'**
  String get androidTimerDisplayCapsule;

  /// No description provided for @androidTimerDisplayOffDescription.
  ///
  /// In en, this message translates to:
  /// **'Off by default. Choose a view to see your timer while using other apps.'**
  String get androidTimerDisplayOffDescription;

  /// No description provided for @androidTimerDisplayFloatingDescription.
  ///
  /// In en, this message translates to:
  /// **'A small timer you can drag to a comfortable position.'**
  String get androidTimerDisplayFloatingDescription;

  /// No description provided for @androidTimerDisplayCapsuleDescription.
  ///
  /// In en, this message translates to:
  /// **'A compact timer stays at the top, below the status bar.'**
  String get androidTimerDisplayCapsuleDescription;

  /// No description provided for @androidTimerDisplayOverlayPermission.
  ///
  /// In en, this message translates to:
  /// **'Display over other apps'**
  String get androidTimerDisplayOverlayPermission;

  /// No description provided for @androidTimerDisplayChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get androidTimerDisplayChecking;

  /// No description provided for @androidTimerDisplayAllowed.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get androidTimerDisplayAllowed;

  /// No description provided for @androidTimerDisplayPermissionNeeded.
  ///
  /// In en, this message translates to:
  /// **'Permission needed'**
  String get androidTimerDisplayPermissionNeeded;

  /// No description provided for @androidTimerDisplayUnknown.
  ///
  /// In en, this message translates to:
  /// **'Status unknown'**
  String get androidTimerDisplayUnknown;

  /// No description provided for @androidTimerDisplayGrantPermission.
  ///
  /// In en, this message translates to:
  /// **'Allow display over other apps'**
  String get androidTimerDisplayGrantPermission;

  /// No description provided for @androidTimerDisplayOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Overlay settings'**
  String get androidTimerDisplayOpenSettings;

  /// No description provided for @androidTimerDisplayPermissionHint.
  ///
  /// In en, this message translates to:
  /// **'Allow Lumen Focus to display over other apps in system settings. Your timer still works without this permission.'**
  String get androidTimerDisplayPermissionHint;

  /// No description provided for @androidTimerDisplayPermissionReadError.
  ///
  /// In en, this message translates to:
  /// **'Could not check the permission. Open overlay settings to review it.'**
  String get androidTimerDisplayPermissionReadError;

  /// No description provided for @androidTimerDisplaySettingsOpenError.
  ///
  /// In en, this message translates to:
  /// **'Could not open overlay settings. Find Lumen Focus in your device settings.'**
  String get androidTimerDisplaySettingsOpenError;

  /// No description provided for @startupTitle.
  ///
  /// In en, this message translates to:
  /// **'Lumen Focus could not start'**
  String get startupTitle;

  /// No description provided for @startupDescription.
  ///
  /// In en, this message translates to:
  /// **'Restart the app and check that your device has available storage.'**
  String get startupDescription;

  /// No description provided for @copy10dfedbde8.
  ///
  /// In en, this message translates to:
  /// **'The file is empty or exceeds 20 MB. Choose a smaller JSON backup.'**
  String get copy10dfedbde8;

  /// No description provided for @copy69cb9227b7.
  ///
  /// In en, this message translates to:
  /// **'This backup version is unsupported. Choose a supported Lumen Focus JSON backup.'**
  String get copy69cb9227b7;

  /// No description provided for @copy1f699820cf.
  ///
  /// In en, this message translates to:
  /// **'A wallpaper exceeds 5 MB. Resize it and export again.'**
  String get copy1f699820cf;

  /// No description provided for @copy24fa47cae3.
  ///
  /// In en, this message translates to:
  /// **'Wallpaper data is incomplete or unsafe. Your existing data has not changed.'**
  String get copy24fa47cae3;

  /// No description provided for @copy1aa10a636c.
  ///
  /// In en, this message translates to:
  /// **'The backup is invalid or contains broken references. Choose a complete Lumen Focus JSON backup.'**
  String get copy1aa10a636c;

  /// No description provided for @copye1ed1e9169.
  ///
  /// In en, this message translates to:
  /// **'Recovery was interrupted and some data may have changed. Keep your backup file and import it again.'**
  String get copye1ed1e9169;

  /// No description provided for @copybb77bc324b.
  ///
  /// In en, this message translates to:
  /// **'Could not complete the operation. Check file access and free space, then try again.'**
  String get copybb77bc324b;

  /// No description provided for @copy17eebc95e5.
  ///
  /// In en, this message translates to:
  /// **'Lumen Focus backup'**
  String get copy17eebc95e5;

  /// No description provided for @copyb2449f7b11.
  ///
  /// In en, this message translates to:
  /// **'Sharing cancelled.'**
  String get copyb2449f7b11;

  /// No description provided for @copye13237561c.
  ///
  /// In en, this message translates to:
  /// **'Your backup is ready in the system share sheet.'**
  String get copye13237561c;

  /// No description provided for @copy48f0596c0b.
  ///
  /// In en, this message translates to:
  /// **'Export backup'**
  String get copy48f0596c0b;

  /// No description provided for @copy66ac47bf99.
  ///
  /// In en, this message translates to:
  /// **'Export cancelled.'**
  String get copy66ac47bf99;

  /// No description provided for @copy8cfb66dbea.
  ///
  /// In en, this message translates to:
  /// **'Backup exported, including settings and current wallpapers.'**
  String get copy8cfb66dbea;

  /// No description provided for @copyc62824cfe3.
  ///
  /// In en, this message translates to:
  /// **'Choose a JSON backup'**
  String get copyc62824cfe3;

  /// No description provided for @copya54376ee37.
  ///
  /// In en, this message translates to:
  /// **'Backup imported. The current timer has been reset.'**
  String get copya54376ee37;

  /// No description provided for @copy5a40d51e65.
  ///
  /// In en, this message translates to:
  /// **'CLEAR DATA'**
  String get copy5a40d51e65;

  /// No description provided for @copya6ec18e391.
  ///
  /// In en, this message translates to:
  /// **'Data on this device has been cleared and settings reset.'**
  String get copya6ec18e391;

  /// No description provided for @copyf8574dcd1a.
  ///
  /// In en, this message translates to:
  /// **'Data & backup'**
  String get copyf8574dcd1a;

  /// No description provided for @copy965a990ca4.
  ///
  /// In en, this message translates to:
  /// **'The app stores tasks, sessions and settings on your device. Export a JSON backup before changing devices.'**
  String get copy965a990ca4;

  /// No description provided for @copy756c8536e5.
  ///
  /// In en, this message translates to:
  /// **'Backup checked'**
  String get copy756c8536e5;

  /// No description provided for @copy2afc48fea7.
  ///
  /// In en, this message translates to:
  /// **'This is a data-only backup. Your display and sound settings will be kept.'**
  String get copy2afc48fea7;

  /// No description provided for @copy059744f988.
  ///
  /// In en, this message translates to:
  /// **'Import replaces tasks, sessions, goals and presets on this device, and stops the current timer. Export your current data first if needed.'**
  String get copy059744f988;

  /// No description provided for @copya71d0f39c2.
  ///
  /// In en, this message translates to:
  /// **'Replace & import'**
  String get copya71d0f39c2;

  /// No description provided for @copyb0f25cbc8d.
  ///
  /// In en, this message translates to:
  /// **'Cancel import'**
  String get copyb0f25cbc8d;

  /// No description provided for @copy40503e1076.
  ///
  /// In en, this message translates to:
  /// **'Clear all data on this device'**
  String get copy40503e1076;

  /// No description provided for @copyd0bad83755.
  ///
  /// In en, this message translates to:
  /// **'Tasks, focus sessions, goals, badges, presets, imported wallpapers and settings will be removed. This cannot be undone. Save a backup first.'**
  String get copyd0bad83755;

  /// No description provided for @copy1f3c1e04da.
  ///
  /// In en, this message translates to:
  /// **'Permanently clear data'**
  String get copy1f3c1e04da;

  /// No description provided for @copy8253f925af.
  ///
  /// In en, this message translates to:
  /// **'Keep my data'**
  String get copy8253f925af;

  /// No description provided for @copy4fd6c9ba24.
  ///
  /// In en, this message translates to:
  /// **'Export JSON backup'**
  String get copy4fd6c9ba24;

  /// No description provided for @copy81185e4a64.
  ///
  /// In en, this message translates to:
  /// **'Save tasks, sessions, goals, settings and wallpapers'**
  String get copy81185e4a64;

  /// No description provided for @copy245fed3ecc.
  ///
  /// In en, this message translates to:
  /// **'Share backup'**
  String get copy245fed3ecc;

  /// No description provided for @copye3140e5153.
  ///
  /// In en, this message translates to:
  /// **'Send a JSON file to a destination you choose'**
  String get copye3140e5153;

  /// No description provided for @copy2c18f341b4.
  ///
  /// In en, this message translates to:
  /// **'Import JSON backup'**
  String get copy2c18f341b4;

  /// No description provided for @copy7a1eac1369.
  ///
  /// In en, this message translates to:
  /// **'Check the file before confirming replacement'**
  String get copy7a1eac1369;

  /// No description provided for @copy5e03588964.
  ///
  /// In en, this message translates to:
  /// **'Clear data'**
  String get copy5e03588964;

  /// No description provided for @copyfc7ea30a1b.
  ///
  /// In en, this message translates to:
  /// **'Requires a typed confirmation'**
  String get copyfc7ea30a1b;

  /// No description provided for @copy9730a72f4d.
  ///
  /// In en, this message translates to:
  /// **'Backups are limited to 20 MB, with up to 5 MB per wallpaper. Files contain your tasks and notes. Store them somewhere you trust.'**
  String get copy9730a72f4d;

  /// No description provided for @copy3dbf6536af.
  ///
  /// In en, this message translates to:
  /// **'Working. Please wait…'**
  String get copy3dbf6536af;

  /// No description provided for @copye51b5449e5.
  ///
  /// In en, this message translates to:
  /// **'Could not save the setting. Try again.'**
  String get copye51b5449e5;

  /// No description provided for @copy07b7d7a07a.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get copy07b7d7a07a;

  /// No description provided for @copya5cdd9b1f6.
  ///
  /// In en, this message translates to:
  /// **'Choose how your time appears.'**
  String get copya5cdd9b1f6;

  /// No description provided for @copyb17c71d5e1.
  ///
  /// In en, this message translates to:
  /// **'FOCUS · TYPE PREVIEW'**
  String get copyb17c71d5e1;

  /// No description provided for @copy28c51c9844.
  ///
  /// In en, this message translates to:
  /// **'TIMER TYPEFACE'**
  String get copy28c51c9844;

  /// No description provided for @copy5b103db0e0.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get copy5b103db0e0;

  /// No description provided for @copy713f4d9fa1.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get copy713f4d9fa1;

  /// No description provided for @copyfdf1e0b02b.
  ///
  /// In en, this message translates to:
  /// **'Mono'**
  String get copyfdf1e0b02b;

  /// No description provided for @copy0962f24fd7.
  ///
  /// In en, this message translates to:
  /// **'Serif'**
  String get copy0962f24fd7;

  /// No description provided for @copyc67e561fed.
  ///
  /// In en, this message translates to:
  /// **'TIMER STYLE'**
  String get copyc67e561fed;

  /// No description provided for @copyc7da8bd1b0.
  ///
  /// In en, this message translates to:
  /// **'Fine ring'**
  String get copyc7da8bd1b0;

  /// No description provided for @copy2a00ccc0d6.
  ///
  /// In en, this message translates to:
  /// **'Bold ring'**
  String get copy2a00ccc0d6;

  /// No description provided for @copy93225cb570.
  ///
  /// In en, this message translates to:
  /// **'Digits'**
  String get copy93225cb570;

  /// No description provided for @copya5efd0d8d0.
  ///
  /// In en, this message translates to:
  /// **'Flip clock'**
  String get copya5efd0d8d0;

  /// No description provided for @copy57cb6d1bf5.
  ///
  /// In en, this message translates to:
  /// **'Show seconds'**
  String get copy57cb6d1bf5;

  /// No description provided for @copy1e447cde37.
  ///
  /// In en, this message translates to:
  /// **'Keep screen awake in immersive mode'**
  String get copy1e447cde37;

  /// No description provided for @copy2595ead835.
  ///
  /// In en, this message translates to:
  /// **'Keep the timer visible while you focus.'**
  String get copy2595ead835;

  /// No description provided for @copyb8c8075270.
  ///
  /// In en, this message translates to:
  /// **'APPEARANCE'**
  String get copyb8c8075270;

  /// No description provided for @copy1f436457c6.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get copy1f436457c6;

  /// No description provided for @copyedd20386ac.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get copyedd20386ac;

  /// No description provided for @copy15d090811c.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get copy15d090811c;

  /// No description provided for @copy310f459270.
  ///
  /// In en, this message translates to:
  /// **'LANGUAGE'**
  String get copy310f459270;

  /// No description provided for @copy9d3b661e75.
  ///
  /// In en, this message translates to:
  /// **'Wallpaper & theme'**
  String get copy9d3b661e75;

  /// No description provided for @copya984101ca1.
  ///
  /// In en, this message translates to:
  /// **'A different view for focus and rest'**
  String get copya984101ca1;

  /// No description provided for @copy0ad5b990e9.
  ///
  /// In en, this message translates to:
  /// **'Timer settings'**
  String get copy0ad5b990e9;

  /// No description provided for @copyf480cc991d.
  ///
  /// In en, this message translates to:
  /// **'Sounds & notifications'**
  String get copyf480cc991d;

  /// No description provided for @copye25fe56724.
  ///
  /// In en, this message translates to:
  /// **'Alerts, ambient sound and permissions'**
  String get copye25fe56724;

  /// No description provided for @copy4488dd9124.
  ///
  /// In en, this message translates to:
  /// **'Timer type, ring, screen and language'**
  String get copy4488dd9124;

  /// No description provided for @copyad11be78e2.
  ///
  /// In en, this message translates to:
  /// **'Goals & schedules'**
  String get copyad11be78e2;

  /// No description provided for @copy19c73da161.
  ///
  /// In en, this message translates to:
  /// **'Set a goal you can return to'**
  String get copy19c73da161;

  /// No description provided for @copy4531d1f158.
  ///
  /// In en, this message translates to:
  /// **'Badge collection'**
  String get copy4531d1f158;

  /// No description provided for @copy20d365ea75.
  ///
  /// In en, this message translates to:
  /// **'Milestones from your focus journey'**
  String get copy20d365ea75;

  /// No description provided for @copya8575a6a6c.
  ///
  /// In en, this message translates to:
  /// **'Export, share, import and clear'**
  String get copya8575a6a6c;

  /// No description provided for @copye409350800.
  ///
  /// In en, this message translates to:
  /// **'About Lumen Focus'**
  String get copye409350800;

  /// No description provided for @copy5f8a5d2235.
  ///
  /// In en, this message translates to:
  /// **'Version 0.1.1 · Device storage'**
  String get copy5f8a5d2235;

  /// No description provided for @copy3bdcd439ff.
  ///
  /// In en, this message translates to:
  /// **'My space'**
  String get copy3bdcd439ff;

  /// No description provided for @copyf8df4b2c49.
  ///
  /// In en, this message translates to:
  /// **'Your rhythm, your view, your data'**
  String get copyf8df4b2c49;

  /// No description provided for @copy9037e357c0.
  ///
  /// In en, this message translates to:
  /// **'YOUR CURRENT RHYTHM'**
  String get copy9037e357c0;

  /// No description provided for @copy6518569046.
  ///
  /// In en, this message translates to:
  /// **'Make time. Leave space.'**
  String get copy6518569046;

  /// No description provided for @copyc22e87cd80.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get copyc22e87cd80;

  /// No description provided for @copyeaad381417.
  ///
  /// In en, this message translates to:
  /// **'Version 0.1.1'**
  String get copyeaad381417;

  /// No description provided for @copy00c616ca34.
  ///
  /// In en, this message translates to:
  /// **'FOCUS & REST'**
  String get copy00c616ca34;

  /// No description provided for @copy99b5f9c58b.
  ///
  /// In en, this message translates to:
  /// **'Do one thing at a time. Focus for 25 minutes, then rest for 5. After four rounds, take a longer break. Adjust the rhythm in Timer settings.'**
  String get copy99b5f9c58b;

  /// No description provided for @copy957f846b49.
  ///
  /// In en, this message translates to:
  /// **'YOUR DATA BELONGS TO YOU'**
  String get copy957f846b49;

  /// No description provided for @copy755ca9630a.
  ///
  /// In en, this message translates to:
  /// **'No account is required. App features use tasks, focus sessions and settings stored on your device. Android is configured to disable cloud backup and exclude app data from system backup and device transfer. Enforcement still depends on the Android version, device manufacturer and system settings, and must be checked on the target device. iOS system backup is managed by device and iCloud settings. JSON files you choose to export or share are handed to your selected destination; keep them safe. Save a JSON backup before uninstalling or changing devices.'**
  String get copy755ca9630a;

  /// No description provided for @copy62476e0304.
  ///
  /// In en, this message translates to:
  /// **'Open-source licenses'**
  String get copy62476e0304;

  /// No description provided for @copy9f8736ce7b.
  ///
  /// In en, this message translates to:
  /// **'License information could not be loaded.'**
  String get copy9f8736ce7b;

  /// No description provided for @copyafb24be9de.
  ///
  /// In en, this message translates to:
  /// **'Could not read permissions. Check system settings.'**
  String get copyafb24be9de;

  /// No description provided for @copy3c62e29800.
  ///
  /// In en, this message translates to:
  /// **'Could not request permission. Open system settings.'**
  String get copy3c62e29800;

  /// No description provided for @copy1b0a96d3d0.
  ///
  /// In en, this message translates to:
  /// **'Could not play the sound. Check your device volume.'**
  String get copy1b0a96d3d0;

  /// No description provided for @copy101fad399c.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get copy101fad399c;

  /// No description provided for @copy049b837b6b.
  ///
  /// In en, this message translates to:
  /// **'Unavailable here'**
  String get copy049b837b6b;

  /// No description provided for @permissionStatusUnknown.
  ///
  /// In en, this message translates to:
  /// **'Status unknown'**
  String get permissionStatusUnknown;

  /// No description provided for @copydc6b5060e8.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get copydc6b5060e8;

  /// No description provided for @copyd65f371dd2.
  ///
  /// In en, this message translates to:
  /// **'Not allowed'**
  String get copyd65f371dd2;

  /// No description provided for @copy836a2e3008.
  ///
  /// In en, this message translates to:
  /// **'Bell'**
  String get copy836a2e3008;

  /// No description provided for @copy7544e05d30.
  ///
  /// In en, this message translates to:
  /// **'Chime'**
  String get copy7544e05d30;

  /// No description provided for @copy660b629e13.
  ///
  /// In en, this message translates to:
  /// **'Singing bowl'**
  String get copy660b629e13;

  /// No description provided for @copy938b32d355.
  ///
  /// In en, this message translates to:
  /// **'A gentle cue when it is time to change pace.'**
  String get copy938b32d355;

  /// No description provided for @copy37429cd9f6.
  ///
  /// In en, this message translates to:
  /// **'END SOUND'**
  String get copy37429cd9f6;

  /// No description provided for @copyd9a31a45e0.
  ///
  /// In en, this message translates to:
  /// **'Default ambient volume'**
  String get copyd9a31a45e0;

  /// No description provided for @copy99fd45468a.
  ///
  /// In en, this message translates to:
  /// **'Open ambient mixer'**
  String get copy99fd45468a;

  /// No description provided for @copy43ff3c8c6c.
  ///
  /// In en, this message translates to:
  /// **'Haptic feedback'**
  String get copy43ff3c8c6c;

  /// No description provided for @copy6943971c22.
  ///
  /// In en, this message translates to:
  /// **'Ticking sound'**
  String get copy6943971c22;

  /// No description provided for @copyb4a4fc138e.
  ///
  /// In en, this message translates to:
  /// **'Plays while your focus timer is running.'**
  String get copyb4a4fc138e;

  /// No description provided for @copy91992f037f.
  ///
  /// In en, this message translates to:
  /// **'REMINDER PERMISSIONS'**
  String get copy91992f037f;

  /// No description provided for @copye0d1fbb42c.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get copye0d1fbb42c;

  /// No description provided for @copyf4d4b5f5a7.
  ///
  /// In en, this message translates to:
  /// **'Exact alarms'**
  String get copyf4d4b5f5a7;

  /// No description provided for @copy8d8f4e36ab.
  ///
  /// In en, this message translates to:
  /// **'Allow notifications for timer and schedule reminders while the screen is locked or the app is closed. You can change this in system settings.'**
  String get copy8d8f4e36ab;

  /// No description provided for @copy9016edf1e5.
  ///
  /// In en, this message translates to:
  /// **'Allow notifications'**
  String get copy9016edf1e5;

  /// No description provided for @copy6a0e19b7e1.
  ///
  /// In en, this message translates to:
  /// **'Allow exact alarms'**
  String get copy6a0e19b7e1;

  /// No description provided for @copybb29fcf4a1.
  ///
  /// In en, this message translates to:
  /// **'Find Lumen Focus in your device settings.'**
  String get copybb29fcf4a1;

  /// No description provided for @copy2d4e182e29.
  ///
  /// In en, this message translates to:
  /// **'System settings'**
  String get copy2d4e182e29;

  /// No description provided for @copy9509694696.
  ///
  /// In en, this message translates to:
  /// **'Could not save the preset. Try again.'**
  String get copy9509694696;

  /// No description provided for @copy414c2063d5.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get copy414c2063d5;

  /// No description provided for @copy58315e59ab.
  ///
  /// In en, this message translates to:
  /// **'Could not restore the preset. Try again.'**
  String get copy58315e59ab;

  /// No description provided for @copy2e1cf41c1c.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the preset. Try again.'**
  String get copy2e1cf41c1c;

  /// No description provided for @copy9ca27ae3f2.
  ///
  /// In en, this message translates to:
  /// **'Find your rhythm. Changes save automatically.'**
  String get copy9ca27ae3f2;

  /// No description provided for @copy708c99b3ef.
  ///
  /// In en, this message translates to:
  /// **'PRESETS · FOCUS / BREAK'**
  String get copy708c99b3ef;

  /// No description provided for @copy6cadcf1b63.
  ///
  /// In en, this message translates to:
  /// **'Focus duration'**
  String get copy6cadcf1b63;

  /// No description provided for @copya2de87bb3b.
  ///
  /// In en, this message translates to:
  /// **'Short break'**
  String get copya2de87bb3b;

  /// No description provided for @copyc8fd541c14.
  ///
  /// In en, this message translates to:
  /// **'Long break'**
  String get copyc8fd541c14;

  /// No description provided for @copy21c8e9a81c.
  ///
  /// In en, this message translates to:
  /// **'Long break after'**
  String get copy21c8e9a81c;

  /// No description provided for @copyb27e86fbb8.
  ///
  /// In en, this message translates to:
  /// **'MY PRESETS'**
  String get copyb27e86fbb8;

  /// No description provided for @copy2b6330939f.
  ///
  /// In en, this message translates to:
  /// **'Delete preset'**
  String get copy2b6330939f;

  /// No description provided for @copycf5204e80a.
  ///
  /// In en, this message translates to:
  /// **'Saved presets could not be loaded.'**
  String get copycf5204e80a;

  /// No description provided for @copyd220332704.
  ///
  /// In en, this message translates to:
  /// **'Preset name'**
  String get copyd220332704;

  /// No description provided for @copy6299928dd9.
  ///
  /// In en, this message translates to:
  /// **'For example: Reading'**
  String get copy6299928dd9;

  /// No description provided for @copyd94a8eaf28.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get copyd94a8eaf28;

  /// No description provided for @copy6ca89dcf76.
  ///
  /// In en, this message translates to:
  /// **'Save as a custom preset'**
  String get copy6ca89dcf76;

  /// No description provided for @copy3b97659d6d.
  ///
  /// In en, this message translates to:
  /// **'AUTOMATIC TRANSITIONS'**
  String get copy3b97659d6d;

  /// No description provided for @copy2ed325863d.
  ///
  /// In en, this message translates to:
  /// **'Start breaks automatically'**
  String get copy2ed325863d;

  /// No description provided for @copya94f6630ef.
  ///
  /// In en, this message translates to:
  /// **'Start the next focus automatically'**
  String get copya94f6630ef;

  /// No description provided for @copyf622a15fcb.
  ///
  /// In en, this message translates to:
  /// **'Strict mode'**
  String get copyf622a15fcb;

  /// No description provided for @copyadbafc5f8c.
  ///
  /// In en, this message translates to:
  /// **'Pause is disabled during focus. Hold Give up to stop.'**
  String get copyadbafc5f8c;

  /// No description provided for @copy4f210530eb.
  ///
  /// In en, this message translates to:
  /// **'MIN · FOCUS / BREAK'**
  String get copy4f210530eb;

  /// No description provided for @copyfbd8cee012.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get copyfbd8cee012;

  /// No description provided for @copy0c0fd32789.
  ///
  /// In en, this message translates to:
  /// **'Could not save. Try again or skip this step.'**
  String get copy0c0fd32789;

  /// No description provided for @copy310f51354e.
  ///
  /// In en, this message translates to:
  /// **'A reminder at the right time'**
  String get copy310f51354e;

  /// No description provided for @copy8096e2c1ae.
  ///
  /// In en, this message translates to:
  /// **'Choose after seeing what reminders are used for.'**
  String get copy8096e2c1ae;

  /// No description provided for @copy506149bf84.
  ///
  /// In en, this message translates to:
  /// **'Get a gentle cue when focus ends, and a reminder when a planned session starts. Reminders can arrive while your screen is locked or the app is closed.'**
  String get copy506149bf84;

  /// No description provided for @copyb73959e9ea.
  ///
  /// In en, this message translates to:
  /// **'Notifications are optional. Change your choice in system settings at any time.'**
  String get copyb73959e9ea;

  /// No description provided for @copy604a94ba20.
  ///
  /// In en, this message translates to:
  /// **'Continue to notification permission'**
  String get copy604a94ba20;

  /// No description provided for @copy6dc2fb6c11.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get copy6dc2fb6c11;

  /// No description provided for @copy25a2fa17c9.
  ///
  /// In en, this message translates to:
  /// **'Notifications are not enabled. You can still start and change this in settings later.'**
  String get copy25a2fa17c9;

  /// No description provided for @copyb326e56b27.
  ///
  /// In en, this message translates to:
  /// **'Focus for 25 minutes, then rest for 5 minutes'**
  String get copyb326e56b27;

  /// No description provided for @copy45002b7ca2.
  ///
  /// In en, this message translates to:
  /// **'ONE THING AT A TIME'**
  String get copy45002b7ca2;

  /// No description provided for @copyd4fb767418.
  ///
  /// In en, this message translates to:
  /// **'Time to focus.\nSpace to breathe.'**
  String get copyd4fb767418;

  /// No description provided for @copy936cbfb8b0.
  ///
  /// In en, this message translates to:
  /// **'Focus for 25 minutes, rest for 5.\nAfter four rounds, take a longer break.'**
  String get copy936cbfb8b0;

  /// No description provided for @copy971dbda3af.
  ///
  /// In en, this message translates to:
  /// **'Find your focus view'**
  String get copy971dbda3af;

  /// No description provided for @copy142b53f2d0.
  ///
  /// In en, this message translates to:
  /// **'A view for your focus and rest.\nAdd your own photo in settings later.'**
  String get copy142b53f2d0;

  /// No description provided for @copy3831feecfe.
  ///
  /// In en, this message translates to:
  /// **'Start with a small goal'**
  String get copy3831feecfe;

  /// No description provided for @copydb83291ce8.
  ///
  /// In en, this message translates to:
  /// **'Build a little focus each day. Change your goal at any time.'**
  String get copydb83291ce8;

  /// No description provided for @copy737860138c.
  ///
  /// In en, this message translates to:
  /// **'DAILY FOCUS ROUNDS'**
  String get copy737860138c;

  /// No description provided for @copydc69365215.
  ///
  /// In en, this message translates to:
  /// **'Decrease goal'**
  String get copydc69365215;

  /// No description provided for @copy3a6bfe32a7.
  ///
  /// In en, this message translates to:
  /// **'Increase goal'**
  String get copy3a6bfe32a7;

  /// No description provided for @copy5f5002b668.
  ///
  /// In en, this message translates to:
  /// **'Let a reminder keep the time'**
  String get copy5f5002b668;

  /// No description provided for @copyb27471058f.
  ///
  /// In en, this message translates to:
  /// **'Get a reminder when focus ends or a planned session starts, even with your screen locked. Notifications are optional.'**
  String get copyb27471058f;

  /// No description provided for @copy88a87b1828.
  ///
  /// In en, this message translates to:
  /// **'Notifications enabled'**
  String get copy88a87b1828;

  /// No description provided for @copy4ca735f883.
  ///
  /// In en, this message translates to:
  /// **'Requesting…'**
  String get copy4ca735f883;

  /// No description provided for @copyda2ee26a2f.
  ///
  /// In en, this message translates to:
  /// **'Learn about notifications'**
  String get copyda2ee26a2f;

  /// No description provided for @copy114a0e5d88.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get copy114a0e5d88;

  /// No description provided for @copy4c8592ba9a.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get copy4c8592ba9a;

  /// No description provided for @copy414cb1fe73.
  ///
  /// In en, this message translates to:
  /// **'Start focusing'**
  String get copy414cb1fe73;

  /// No description provided for @copya4bd825580.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get copya4bd825580;

  /// No description provided for @copy5bf6faaf7c.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get copy5bf6faaf7c;

  /// No description provided for @copy2638457f97.
  ///
  /// In en, this message translates to:
  /// **'Choose time'**
  String get copy2638457f97;

  /// No description provided for @copyd258904abf.
  ///
  /// In en, this message translates to:
  /// **'Set time'**
  String get copyd258904abf;

  /// No description provided for @copy9422756344.
  ///
  /// In en, this message translates to:
  /// **'Enter valid times and a focus duration.'**
  String get copy9422756344;

  /// No description provided for @copyf184dc45da.
  ///
  /// In en, this message translates to:
  /// **'Focus duration cannot exceed the time between start and end.'**
  String get copyf184dc45da;

  /// No description provided for @copy84df688dbc.
  ///
  /// In en, this message translates to:
  /// **'A focus record cannot end in the future.'**
  String get copy84df688dbc;

  /// No description provided for @copy873de788bb.
  ///
  /// In en, this message translates to:
  /// **'Could not save the record. Try again.'**
  String get copy873de788bb;

  /// No description provided for @copy705005f2d5.
  ///
  /// In en, this message translates to:
  /// **'Keep the time you put in.'**
  String get copy705005f2d5;

  /// No description provided for @copy4371da783e.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get copy4371da783e;

  /// No description provided for @copy6d5eacb5a4.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get copy6d5eacb5a4;

  /// No description provided for @copy053ac992d8.
  ///
  /// In en, this message translates to:
  /// **'Ends the next day'**
  String get copy053ac992d8;

  /// No description provided for @copyb9e60916cf.
  ///
  /// In en, this message translates to:
  /// **'Focused minutes'**
  String get copyb9e60916cf;

  /// No description provided for @copy764bc68491.
  ///
  /// In en, this message translates to:
  /// **'Exclude any time spent paused'**
  String get copy764bc68491;

  /// No description provided for @copyea28351f9d.
  ///
  /// In en, this message translates to:
  /// **'Task'**
  String get copyea28351f9d;

  /// No description provided for @copy7eb94f2df2.
  ///
  /// In en, this message translates to:
  /// **'Free focus'**
  String get copy7eb94f2df2;

  /// No description provided for @copyb1eff7f06e.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get copyb1eff7f06e;

  /// No description provided for @copy422046635c.
  ///
  /// In en, this message translates to:
  /// **'What did you work on?'**
  String get copy422046635c;

  /// No description provided for @copy9a62c6f9c2.
  ///
  /// In en, this message translates to:
  /// **'Focus rating'**
  String get copy9a62c6f9c2;

  /// No description provided for @copy9e4fa82b3d.
  ///
  /// In en, this message translates to:
  /// **'Count as a completed pomodoro'**
  String get copy9e4fa82b3d;

  /// No description provided for @copy72b4dcfce6.
  ///
  /// In en, this message translates to:
  /// **'Save record'**
  String get copy72b4dcfce6;

  /// No description provided for @copydc5fe6dde0.
  ///
  /// In en, this message translates to:
  /// **'YOUR RHYTHM'**
  String get copydc5fe6dde0;

  /// No description provided for @copy64ef9563ff.
  ///
  /// In en, this message translates to:
  /// **'Time, well spent.'**
  String get copy64ef9563ff;

  /// No description provided for @copy392837d566.
  ///
  /// In en, this message translates to:
  /// **'Goals and schedules'**
  String get copy392837d566;

  /// No description provided for @copy694eea04f8.
  ///
  /// In en, this message translates to:
  /// **'Could not load records'**
  String get copy694eea04f8;

  /// No description provided for @copy2cd6945de5.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get copy2cd6945de5;

  /// No description provided for @copyc4011a836e.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get copyc4011a836e;

  /// No description provided for @copy90075b23b2.
  ///
  /// In en, this message translates to:
  /// **'All time'**
  String get copy90075b23b2;

  /// No description provided for @copy9868208e88.
  ///
  /// In en, this message translates to:
  /// **'Previous period'**
  String get copy9868208e88;

  /// No description provided for @copy959d0e0f6d.
  ///
  /// In en, this message translates to:
  /// **'Next period'**
  String get copy959d0e0f6d;

  /// No description provided for @copyb1381ce48f.
  ///
  /// In en, this message translates to:
  /// **'Focus records'**
  String get copyb1381ce48f;

  /// No description provided for @copy723e7e56b1.
  ///
  /// In en, this message translates to:
  /// **'Add record'**
  String get copy723e7e56b1;

  /// No description provided for @copy6277d13dd0.
  ///
  /// In en, this message translates to:
  /// **'Make time for what matters'**
  String get copy6277d13dd0;

  /// No description provided for @copy5006b86cfb.
  ///
  /// In en, this message translates to:
  /// **'Complete a focus session, or add time you already spent.'**
  String get copy5006b86cfb;

  /// No description provided for @copy8b3d5bc2b6.
  ///
  /// In en, this message translates to:
  /// **'Add a focus record'**
  String get copy8b3d5bc2b6;

  /// No description provided for @copy84f0e93930.
  ///
  /// In en, this message translates to:
  /// **'Show more records'**
  String get copy84f0e93930;

  /// No description provided for @copy0dbef4ae65.
  ///
  /// In en, this message translates to:
  /// **'Today\'s focus'**
  String get copy0dbef4ae65;

  /// No description provided for @copy5062d0dde2.
  ///
  /// In en, this message translates to:
  /// **'minutes'**
  String get copy5062d0dde2;

  /// No description provided for @copy7b17fd9824.
  ///
  /// In en, this message translates to:
  /// **'Focus record deleted'**
  String get copy7b17fd9824;

  /// No description provided for @copy0135bb3755.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the record. Try again.'**
  String get copy0135bb3755;

  /// No description provided for @copycfd01bca13.
  ///
  /// In en, this message translates to:
  /// **'Could not restore the record. Try again.'**
  String get copycfd01bca13;

  /// No description provided for @copyed035142dc.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get copyed035142dc;

  /// No description provided for @copy6cba6a2c08.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get copy6cba6a2c08;

  /// No description provided for @copyeb2f42ff32.
  ///
  /// In en, this message translates to:
  /// **' +1 day'**
  String get copyeb2f42ff32;

  /// No description provided for @copybdc91e75e7.
  ///
  /// In en, this message translates to:
  /// **'Partial session'**
  String get copybdc91e75e7;

  /// No description provided for @copy76c71c02ea.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get copy76c71c02ea;

  /// No description provided for @copyf2a820f96a.
  ///
  /// In en, this message translates to:
  /// **'Add record'**
  String get copyf2a820f96a;

  /// No description provided for @copy4152ea98f9.
  ///
  /// In en, this message translates to:
  /// **'Could not load records. Retry'**
  String get copy4152ea98f9;

  /// No description provided for @copy744e9ac782.
  ///
  /// In en, this message translates to:
  /// **'No records in this period'**
  String get copy744e9ac782;

  /// No description provided for @copya9bf15a27b.
  ///
  /// In en, this message translates to:
  /// **'Focus duration chart. Tap a bar to view records.'**
  String get copya9bf15a27b;

  /// No description provided for @copyb1e6ac2ace.
  ///
  /// In en, this message translates to:
  /// **'Your focus hours'**
  String get copyb1e6ac2ace;

  /// No description provided for @copy33f1d3b2fe.
  ///
  /// In en, this message translates to:
  /// **'Finish a session to find your rhythm'**
  String get copy33f1d3b2fe;

  /// No description provided for @copy5acea48977.
  ///
  /// In en, this message translates to:
  /// **'Where your time goes'**
  String get copy5acea48977;

  /// No description provided for @copy9012e917a7.
  ///
  /// In en, this message translates to:
  /// **'Tap a list to filter records'**
  String get copy9012e917a7;

  /// No description provided for @copy86bd85a49b.
  ///
  /// In en, this message translates to:
  /// **'Your lists will appear after a focus session'**
  String get copy86bd85a49b;

  /// No description provided for @copyee26243ccb.
  ///
  /// In en, this message translates to:
  /// **'hours'**
  String get copyee26243ccb;

  /// No description provided for @copy279031b7ed.
  ///
  /// In en, this message translates to:
  /// **'Every day counts'**
  String get copy279031b7ed;

  /// No description provided for @copy635fda84e6.
  ///
  /// In en, this message translates to:
  /// **'Previous year'**
  String get copy635fda84e6;

  /// No description provided for @copy1211c97259.
  ///
  /// In en, this message translates to:
  /// **'Next year'**
  String get copy1211c97259;

  /// No description provided for @copye397a4bd6b.
  ///
  /// In en, this message translates to:
  /// **'M'**
  String get copye397a4bd6b;

  /// No description provided for @copy85dee2f1a9.
  ///
  /// In en, this message translates to:
  /// **'W'**
  String get copy85dee2f1a9;

  /// No description provided for @copya1e69d74b2.
  ///
  /// In en, this message translates to:
  /// **'F'**
  String get copya1e69d74b2;

  /// No description provided for @copy99e64e23d8.
  ///
  /// In en, this message translates to:
  /// **'Less'**
  String get copy99e64e23d8;

  /// No description provided for @copy641af594da.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get copy641af594da;

  /// No description provided for @copyfdd29e41eb.
  ///
  /// In en, this message translates to:
  /// **'First light'**
  String get copyfdd29e41eb;

  /// No description provided for @copy9a94715afb.
  ///
  /// In en, this message translates to:
  /// **'Kept a promise'**
  String get copy9a94715afb;

  /// No description provided for @copyef2e785735.
  ///
  /// In en, this message translates to:
  /// **'A deeper hour'**
  String get copyef2e785735;

  /// No description provided for @copy55089fb534.
  ///
  /// In en, this message translates to:
  /// **'Ten intentions'**
  String get copy55089fb534;

  /// No description provided for @copy0b5e2c8f28.
  ///
  /// In en, this message translates to:
  /// **'A seven-day rhythm'**
  String get copy0b5e2c8f28;

  /// No description provided for @copy143271fd8e.
  ///
  /// In en, this message translates to:
  /// **'A hundred moments'**
  String get copy143271fd8e;

  /// No description provided for @copy8edca1229c.
  ///
  /// In en, this message translates to:
  /// **'Early light'**
  String get copy8edca1229c;

  /// No description provided for @copy9ddcb5c6d8.
  ///
  /// In en, this message translates to:
  /// **'Quiet night'**
  String get copy9ddcb5c6d8;

  /// No description provided for @copy69b8e1cbc0.
  ///
  /// In en, this message translates to:
  /// **'Record your first focus session'**
  String get copy69b8e1cbc0;

  /// No description provided for @copy7f4001d282.
  ///
  /// In en, this message translates to:
  /// **'Reach all of your daily goals'**
  String get copy7f4001d282;

  /// No description provided for @copy4b6c3f88e6.
  ///
  /// In en, this message translates to:
  /// **'Focus for 60 minutes in a day'**
  String get copy4b6c3f88e6;

  /// No description provided for @copyd5a6787da8.
  ///
  /// In en, this message translates to:
  /// **'Complete 10 pomodoros'**
  String get copyd5a6787da8;

  /// No description provided for @copy245cbd4c08.
  ///
  /// In en, this message translates to:
  /// **'Reach your daily goals for 7 days'**
  String get copy245cbd4c08;

  /// No description provided for @copy3506eae67e.
  ///
  /// In en, this message translates to:
  /// **'Complete 100 pomodoros'**
  String get copy3506eae67e;

  /// No description provided for @copy8f39972987.
  ///
  /// In en, this message translates to:
  /// **'Start and finish a session begun from 05:00–08:00'**
  String get copy8f39972987;

  /// No description provided for @copyec74e9dc79.
  ///
  /// In en, this message translates to:
  /// **'Complete a session begun after 22:00'**
  String get copyec74e9dc79;

  /// No description provided for @copy886ecc6942.
  ///
  /// In en, this message translates to:
  /// **'Little proofs of intention.'**
  String get copy886ecc6942;

  /// No description provided for @copybea64a3bcb.
  ///
  /// In en, this message translates to:
  /// **'Earned'**
  String get copybea64a3bcb;

  /// No description provided for @copy04dd60ae0a.
  ///
  /// In en, this message translates to:
  /// **'Keep focusing to earn this badge'**
  String get copy04dd60ae0a;

  /// No description provided for @copy008f981397.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get copy008f981397;

  /// No description provided for @copy612859beb2.
  ///
  /// In en, this message translates to:
  /// **'Yet to shine'**
  String get copy612859beb2;

  /// No description provided for @copyc5b05d1dda.
  ///
  /// In en, this message translates to:
  /// **'Goal deleted'**
  String get copyc5b05d1dda;

  /// No description provided for @copy786e9ed1db.
  ///
  /// In en, this message translates to:
  /// **'Could not update. Try again.'**
  String get copy786e9ed1db;

  /// No description provided for @copy710ae08c1f.
  ///
  /// In en, this message translates to:
  /// **'Schedule deleted'**
  String get copy710ae08c1f;

  /// No description provided for @copyd40ff650a4.
  ///
  /// In en, this message translates to:
  /// **'A little direction, every day.'**
  String get copyd40ff650a4;

  /// No description provided for @copy5493876e6b.
  ///
  /// In en, this message translates to:
  /// **'Badges'**
  String get copy5493876e6b;

  /// No description provided for @copye280b3c238.
  ///
  /// In en, this message translates to:
  /// **'Goals'**
  String get copye280b3c238;

  /// No description provided for @copy3efc8ee7d7.
  ///
  /// In en, this message translates to:
  /// **'Schedules'**
  String get copy3efc8ee7d7;

  /// No description provided for @copyaacf717537.
  ///
  /// In en, this message translates to:
  /// **'Could not load. Retry'**
  String get copyaacf717537;

  /// No description provided for @copycc9a17fbe5.
  ///
  /// In en, this message translates to:
  /// **'Start with one small goal'**
  String get copycc9a17fbe5;

  /// No description provided for @copy97bae2d4b9.
  ///
  /// In en, this message translates to:
  /// **'A few pomodoros a day, or a few hours a week. You choose.'**
  String get copy97bae2d4b9;

  /// No description provided for @copybbd1c686e9.
  ///
  /// In en, this message translates to:
  /// **'Put focus on your calendar'**
  String get copybbd1c686e9;

  /// No description provided for @copy5c58a634e8.
  ///
  /// In en, this message translates to:
  /// **'Set a regular time for a gentle reminder.'**
  String get copy5c58a634e8;

  /// No description provided for @copy30dbdeeb99.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get copy30dbdeeb99;

  /// No description provided for @copyb21c857558.
  ///
  /// In en, this message translates to:
  /// **'Goal reached. Nicely done.'**
  String get copyb21c857558;

  /// No description provided for @copye28a448e3c.
  ///
  /// In en, this message translates to:
  /// **'At your own pace'**
  String get copye28a448e3c;

  /// No description provided for @copyc577c39bef.
  ///
  /// In en, this message translates to:
  /// **'Edit goal'**
  String get copyc577c39bef;

  /// No description provided for @copy0a158b068f.
  ///
  /// In en, this message translates to:
  /// **'Delete goal'**
  String get copy0a158b068f;

  /// No description provided for @copy06ab31f865.
  ///
  /// In en, this message translates to:
  /// **'Every day'**
  String get copy06ab31f865;

  /// No description provided for @copy93fe6b8483.
  ///
  /// In en, this message translates to:
  /// **'No days selected'**
  String get copy93fe6b8483;

  /// No description provided for @copy341d1cab2a.
  ///
  /// In en, this message translates to:
  /// **'Edit schedule'**
  String get copy341d1cab2a;

  /// No description provided for @copy46f924e682.
  ///
  /// In en, this message translates to:
  /// **'Delete schedule'**
  String get copy46f924e682;

  /// No description provided for @copy7bf433ccff.
  ///
  /// In en, this message translates to:
  /// **'Enter a target of 1–100 pomodoros or 1–10080 minutes.'**
  String get copy7bf433ccff;

  /// No description provided for @copyd82c9400d0.
  ///
  /// In en, this message translates to:
  /// **'Choose a list.'**
  String get copyd82c9400d0;

  /// No description provided for @copyf683661b87.
  ///
  /// In en, this message translates to:
  /// **'Could not save. Try again.'**
  String get copyf683661b87;

  /// No description provided for @copy73d1505ab3.
  ///
  /// In en, this message translates to:
  /// **'Choose a pace you can return to.'**
  String get copy73d1505ab3;

  /// No description provided for @copy5620083895.
  ///
  /// In en, this message translates to:
  /// **'Goal type'**
  String get copy5620083895;

  /// No description provided for @copy983da1874c.
  ///
  /// In en, this message translates to:
  /// **'Daily pomodoros'**
  String get copy983da1874c;

  /// No description provided for @copy3564d3dd46.
  ///
  /// In en, this message translates to:
  /// **'Daily focus minutes'**
  String get copy3564d3dd46;

  /// No description provided for @copy87be5e1325.
  ///
  /// In en, this message translates to:
  /// **'Weekly focus minutes'**
  String get copy87be5e1325;

  /// No description provided for @copy7a1f325345.
  ///
  /// In en, this message translates to:
  /// **'Weekly list goal'**
  String get copy7a1f325345;

  /// No description provided for @copyf9a7c7e952.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get copyf9a7c7e952;

  /// No description provided for @copy49059a3fa2.
  ///
  /// In en, this message translates to:
  /// **'Create a list on the Tasks page first.'**
  String get copy49059a3fa2;

  /// No description provided for @copy353baceb03.
  ///
  /// In en, this message translates to:
  /// **'Target'**
  String get copy353baceb03;

  /// No description provided for @copyc71285163b.
  ///
  /// In en, this message translates to:
  /// **'pomodoros'**
  String get copyc71285163b;

  /// No description provided for @copy7b3b996d11.
  ///
  /// In en, this message translates to:
  /// **'Enable goal'**
  String get copy7b3b996d11;

  /// No description provided for @copy6cdb720e47.
  ///
  /// In en, this message translates to:
  /// **'Choose at least one day, or disable this schedule.'**
  String get copy6cdb720e47;

  /// No description provided for @copy8e1c2e4dea.
  ///
  /// In en, this message translates to:
  /// **'Could not save the schedule. Try again.'**
  String get copy8e1c2e4dea;

  /// No description provided for @copy98946fe29b.
  ///
  /// In en, this message translates to:
  /// **'A gentle reminder. Tap it to open your focus session.'**
  String get copy98946fe29b;

  /// No description provided for @copy260ab59a90.
  ///
  /// In en, this message translates to:
  /// **'Repeat on'**
  String get copy260ab59a90;

  /// No description provided for @copyfa76475351.
  ///
  /// In en, this message translates to:
  /// **'Weekdays'**
  String get copyfa76475351;

  /// No description provided for @copy63c56a21d5.
  ///
  /// In en, this message translates to:
  /// **'Weekends'**
  String get copy63c56a21d5;

  /// No description provided for @copy1f179c3655.
  ///
  /// In en, this message translates to:
  /// **'Preselected task'**
  String get copy1f179c3655;

  /// No description provided for @copy41d48cad57.
  ///
  /// In en, this message translates to:
  /// **'Enable reminder'**
  String get copy41d48cad57;

  /// No description provided for @copyc3ea0ed2a7.
  ///
  /// In en, this message translates to:
  /// **'Reminders use this device’s local time. Check notification access in Sounds & notifications.'**
  String get copyc3ea0ed2a7;

  /// No description provided for @copyf37da3b6c3.
  ///
  /// In en, this message translates to:
  /// **'TODAY, WELL SPENT'**
  String get copyf37da3b6c3;

  /// No description provided for @copyc24523e9cb.
  ///
  /// In en, this message translates to:
  /// **'Today\'s goal,\nbeautifully done.'**
  String get copyc24523e9cb;

  /// No description provided for @copy84b2724753.
  ///
  /// In en, this message translates to:
  /// **'Take a moment to enjoy it'**
  String get copy84b2724753;

  /// No description provided for @copyab3fd12921.
  ///
  /// In en, this message translates to:
  /// **'Daily pomodoros'**
  String get copyab3fd12921;

  /// No description provided for @copyf951c3236e.
  ///
  /// In en, this message translates to:
  /// **'Daily focus'**
  String get copyf951c3236e;

  /// No description provided for @copy45decad7c6.
  ///
  /// In en, this message translates to:
  /// **'Weekly focus'**
  String get copy45decad7c6;

  /// No description provided for @copy4250212f74.
  ///
  /// In en, this message translates to:
  /// **'Give your focus a goal'**
  String get copy4250212f74;

  /// No description provided for @copya1c9b1fc44.
  ///
  /// In en, this message translates to:
  /// **'Set a goal and a focus reminder'**
  String get copya1c9b1fc44;

  /// No description provided for @copy4fbc442cfa.
  ///
  /// In en, this message translates to:
  /// **'My badges'**
  String get copy4fbc442cfa;

  /// No description provided for @copyc91ab97d98.
  ///
  /// In en, this message translates to:
  /// **'Room for sound'**
  String get copyc91ab97d98;

  /// No description provided for @copye3acd139ca.
  ///
  /// In en, this message translates to:
  /// **'Find a mix that feels like your pace'**
  String get copye3acd139ca;

  /// No description provided for @copy868dab5560.
  ///
  /// In en, this message translates to:
  /// **'Preparing your mix'**
  String get copy868dab5560;

  /// No description provided for @copy0d71142956.
  ///
  /// In en, this message translates to:
  /// **'Your mix is playing'**
  String get copy0d71142956;

  /// No description provided for @copyd65d2fcf09.
  ///
  /// In en, this message translates to:
  /// **'Quiet is good, too'**
  String get copyd65d2fcf09;

  /// No description provided for @copycbd9a0d2be.
  ///
  /// In en, this message translates to:
  /// **'Soundscapes'**
  String get copycbd9a0d2be;

  /// No description provided for @copy6e10536ea2.
  ///
  /// In en, this message translates to:
  /// **'Play your selected mix'**
  String get copy6e10536ea2;

  /// No description provided for @copy3d0a4c2039.
  ///
  /// In en, this message translates to:
  /// **'Master volume'**
  String get copy3d0a4c2039;

  /// No description provided for @copyad6c984911.
  ///
  /// In en, this message translates to:
  /// **'Pause during breaks'**
  String get copyad6c984911;

  /// No description provided for @copyaedaa152e2.
  ///
  /// In en, this message translates to:
  /// **'Audio is unavailable. Check device volume and try again.'**
  String get copyaedaa152e2;

  /// No description provided for @copy0d5cc9f847.
  ///
  /// In en, this message translates to:
  /// **'Session alert'**
  String get copy0d5cc9f847;

  /// No description provided for @copy5c6ec670d7.
  ///
  /// In en, this message translates to:
  /// **'Timer tick'**
  String get copy5c6ec670d7;

  /// No description provided for @copy0dce0741be.
  ///
  /// In en, this message translates to:
  /// **'A little room for focus'**
  String get copy0dce0741be;

  /// No description provided for @copyf0dd44a7c6.
  ///
  /// In en, this message translates to:
  /// **'Focus'**
  String get copyf0dd44a7c6;

  /// No description provided for @copyb859bed42d.
  ///
  /// In en, this message translates to:
  /// **'Rest'**
  String get copyb859bed42d;

  /// No description provided for @copy019ec6fffd.
  ///
  /// In en, this message translates to:
  /// **'Add photo'**
  String get copy019ec6fffd;

  /// No description provided for @copy7c31f714be.
  ///
  /// In en, this message translates to:
  /// **'Solid color'**
  String get copy7c31f714be;

  /// No description provided for @copye97470cfea.
  ///
  /// In en, this message translates to:
  /// **'Gradients'**
  String get copye97470cfea;

  /// No description provided for @copya98e24f8ca.
  ///
  /// In en, this message translates to:
  /// **'Blur'**
  String get copya98e24f8ca;

  /// No description provided for @copy901a1e954d.
  ///
  /// In en, this message translates to:
  /// **'Shade'**
  String get copy901a1e954d;

  /// No description provided for @copy306e173f22.
  ///
  /// In en, this message translates to:
  /// **'The overlay adjusts automatically to keep text readable.'**
  String get copy306e173f22;

  /// No description provided for @glassOpacityTitle.
  ///
  /// In en, this message translates to:
  /// **'Panel opacity'**
  String get glassOpacityTitle;

  /// No description provided for @glassOpacityHint.
  ///
  /// In en, this message translates to:
  /// **'Lower values reveal more wallpaper; 100% is solid. The preview matches the actual cards.'**
  String get glassOpacityHint;

  /// No description provided for @updateCheckRow.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get updateCheckRow;

  /// No description provided for @updateCheckRowSubtitle.
  ///
  /// In en, this message translates to:
  /// **'See whether a newer version is available'**
  String get updateCheckRowSubtitle;

  /// No description provided for @updateSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get updateSheetTitle;

  /// No description provided for @updateSheetSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Updating keeps your tasks, records and settings.'**
  String get updateSheetSubtitle;

  /// No description provided for @updateUpToDate.
  ///
  /// In en, this message translates to:
  /// **'You are on the latest version.'**
  String get updateUpToDate;

  /// No description provided for @updateVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'Version {version} is available'**
  String updateVersionLabel(String version);

  /// No description provided for @updateDownload.
  ///
  /// In en, this message translates to:
  /// **'Download update'**
  String get updateDownload;

  /// No description provided for @updateLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get updateLater;

  /// No description provided for @updateSkipVersion.
  ///
  /// In en, this message translates to:
  /// **'Skip this version'**
  String get updateSkipVersion;

  /// No description provided for @updateRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get updateRetry;

  /// No description provided for @updateMandatoryHint.
  ///
  /// In en, this message translates to:
  /// **'This version contains important fixes. Please update soon.'**
  String get updateMandatoryHint;

  /// No description provided for @updateInstall.
  ///
  /// In en, this message translates to:
  /// **'Install now'**
  String get updateInstall;

  /// No description provided for @updateInstallHint.
  ///
  /// In en, this message translates to:
  /// **'Android will ask for confirmation. Your data is kept.'**
  String get updateInstallHint;

  /// No description provided for @updateOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Allow installs'**
  String get updateOpenSettings;

  /// No description provided for @updateErrorNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'This build has no update channel configured.'**
  String get updateErrorNotConfigured;

  /// No description provided for @updateErrorTimeout.
  ///
  /// In en, this message translates to:
  /// **'The connection timed out. Check your network and retry.'**
  String get updateErrorTimeout;

  /// No description provided for @updateErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the update server. Try again later.'**
  String get updateErrorNetwork;

  /// No description provided for @updateErrorChecksum.
  ///
  /// In en, this message translates to:
  /// **'The package failed verification and was deleted. Download it again.'**
  String get updateErrorChecksum;

  /// No description provided for @updateErrorTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The package size looks wrong, so the download stopped.'**
  String get updateErrorTooLarge;

  /// No description provided for @updateErrorInstallPermission.
  ///
  /// In en, this message translates to:
  /// **'Allow Lumen Focus to install apps in system settings.'**
  String get updateErrorInstallPermission;

  /// No description provided for @updateErrorInstall.
  ///
  /// In en, this message translates to:
  /// **'Could not open the system installer. Try again.'**
  String get updateErrorInstall;

  /// No description provided for @updateErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Could not check for updates. Try again later.'**
  String get updateErrorGeneric;

  /// No description provided for @copy70eee7c7cf.
  ///
  /// In en, this message translates to:
  /// **'Match wallpaper colors'**
  String get copy70eee7c7cf;

  /// No description provided for @copy7cd824ffc2.
  ///
  /// In en, this message translates to:
  /// **'Accent color'**
  String get copy7cd824ffc2;

  /// No description provided for @copy0f2b6402a6.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get copy0f2b6402a6;

  /// No description provided for @copy29adadc267.
  ///
  /// In en, this message translates to:
  /// **'Apply wallpaper'**
  String get copy29adadc267;

  /// No description provided for @copy7279cc13aa.
  ///
  /// In en, this message translates to:
  /// **'Photos: Unsplash · Original gradients & soundscapes'**
  String get copy7279cc13aa;

  /// No description provided for @copy0fc55fd728.
  ///
  /// In en, this message translates to:
  /// **'Gradient'**
  String get copy0fc55fd728;

  /// No description provided for @copy9f351afcfa.
  ///
  /// In en, this message translates to:
  /// **'Crop photo'**
  String get copy9f351afcfa;

  /// No description provided for @copy6d8e64dfe5.
  ///
  /// In en, this message translates to:
  /// **'Could not open the photo. Check photo access and try again.'**
  String get copy6d8e64dfe5;

  /// No description provided for @copy6e9aaa3219.
  ///
  /// In en, this message translates to:
  /// **'Choose color'**
  String get copy6e9aaa3219;

  /// No description provided for @copy83899acc46.
  ///
  /// In en, this message translates to:
  /// **'Hue'**
  String get copy83899acc46;

  /// No description provided for @copyfc2f52fd8e.
  ///
  /// In en, this message translates to:
  /// **'Saturation'**
  String get copyfc2f52fd8e;

  /// No description provided for @copy921e925a5d.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get copy921e925a5d;

  /// No description provided for @copy54886888c3.
  ///
  /// In en, this message translates to:
  /// **'Use this color'**
  String get copy54886888c3;

  /// No description provided for @copy1abc21e047.
  ///
  /// In en, this message translates to:
  /// **'Wallpaper could not be saved. Please try again.'**
  String get copy1abc21e047;

  /// No description provided for @copyc79284c31d.
  ///
  /// In en, this message translates to:
  /// **'Live preview'**
  String get copyc79284c31d;

  /// No description provided for @copybafb97cd53.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get copybafb97cd53;

  /// No description provided for @copy9ff135c083.
  ///
  /// In en, this message translates to:
  /// **'Nature'**
  String get copy9ff135c083;

  /// No description provided for @copyeaf0395024.
  ///
  /// In en, this message translates to:
  /// **'City'**
  String get copyeaf0395024;

  /// No description provided for @copyb517f686b1.
  ///
  /// In en, this message translates to:
  /// **'Minimal'**
  String get copyb517f686b1;

  /// No description provided for @copyaa46ff04ec.
  ///
  /// In en, this message translates to:
  /// **'Task deleted'**
  String get copyaa46ff04ec;

  /// No description provided for @copy063e8aa922.
  ///
  /// In en, this message translates to:
  /// **'A timer is already active. Finish the current focus first.'**
  String get copy063e8aa922;

  /// No description provided for @copy1466170a64.
  ///
  /// In en, this message translates to:
  /// **'New task'**
  String get copy1466170a64;

  /// No description provided for @copy22f1f2f5fd.
  ///
  /// In en, this message translates to:
  /// **'TASK LEDGER'**
  String get copy22f1f2f5fd;

  /// No description provided for @copy9cfe556ec0.
  ///
  /// In en, this message translates to:
  /// **'Make room for what matters.'**
  String get copy9cfe556ec0;

  /// No description provided for @copy2add18dfdb.
  ///
  /// In en, this message translates to:
  /// **'Manage projects'**
  String get copy2add18dfdb;

  /// No description provided for @copyc2ae26e4bd.
  ///
  /// In en, this message translates to:
  /// **'All projects'**
  String get copyc2ae26e4bd;

  /// No description provided for @copy8da6f090ef.
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get copy8da6f090ef;

  /// No description provided for @copy366fee6657.
  ///
  /// In en, this message translates to:
  /// **'On the horizon'**
  String get copy366fee6657;

  /// No description provided for @copy58782c566c.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get copy58782c566c;

  /// No description provided for @copy1670bef3c2.
  ///
  /// In en, this message translates to:
  /// **'Swipe to act · hold to reorder'**
  String get copy1670bef3c2;

  /// No description provided for @copy9f89b87f97.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get copy9f89b87f97;

  /// No description provided for @copy23c91b78cd.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get copy23c91b78cd;

  /// No description provided for @copy7cfc7a384d.
  ///
  /// In en, this message translates to:
  /// **'Mark as open'**
  String get copy7cfc7a384d;

  /// No description provided for @copyfd4448459f.
  ///
  /// In en, this message translates to:
  /// **'Complete task'**
  String get copyfd4448459f;

  /// No description provided for @copy84ac0713a7.
  ///
  /// In en, this message translates to:
  /// **'Subtask ·'**
  String get copy84ac0713a7;

  /// No description provided for @copy04cbb1900b.
  ///
  /// In en, this message translates to:
  /// **'Start focus for this task'**
  String get copy04cbb1900b;

  /// No description provided for @copyc9eb16c472.
  ///
  /// In en, this message translates to:
  /// **'Add subtask'**
  String get copyc9eb16c472;

  /// No description provided for @copy1b86306cd9.
  ///
  /// In en, this message translates to:
  /// **'Nothing completed yet'**
  String get copy1b86306cd9;

  /// No description provided for @copyadaf825721.
  ///
  /// In en, this message translates to:
  /// **'A little breathing room.'**
  String get copyadaf825721;

  /// No description provided for @copy5e3acccbd3.
  ///
  /// In en, this message translates to:
  /// **'Finished tasks will be kept here.'**
  String get copy5e3acccbd3;

  /// No description provided for @copy8049e57edf.
  ///
  /// In en, this message translates to:
  /// **'Capture the next thing on your mind.'**
  String get copy8049e57edf;

  /// No description provided for @copy881ffbd73a.
  ///
  /// In en, this message translates to:
  /// **'Create your first task'**
  String get copy881ffbd73a;

  /// No description provided for @copy8ba0913b69.
  ///
  /// In en, this message translates to:
  /// **'Tasks could not be loaded'**
  String get copy8ba0913b69;

  /// No description provided for @copy053480f229.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get copy053480f229;

  /// No description provided for @copybf1ca1e28a.
  ///
  /// In en, this message translates to:
  /// **'New task'**
  String get copybf1ca1e28a;

  /// No description provided for @copy5795ac949d.
  ///
  /// In en, this message translates to:
  /// **'Add a subtask'**
  String get copy5795ac949d;

  /// No description provided for @copyac200d12cb.
  ///
  /// In en, this message translates to:
  /// **'Edit task'**
  String get copyac200d12cb;

  /// No description provided for @copyfd08df6fc3.
  ///
  /// In en, this message translates to:
  /// **'What needs doing?'**
  String get copyfd08df6fc3;

  /// No description provided for @copye7ded3bb51.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get copye7ded3bb51;

  /// No description provided for @copy2fd72ad93c.
  ///
  /// In en, this message translates to:
  /// **'Pomodoros'**
  String get copy2fd72ad93c;

  /// No description provided for @copy0f04f9395a.
  ///
  /// In en, this message translates to:
  /// **'Decrease'**
  String get copy0f04f9395a;

  /// No description provided for @copye2580a8b8f.
  ///
  /// In en, this message translates to:
  /// **'Increase'**
  String get copye2580a8b8f;

  /// No description provided for @copy307dd9cf0b.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get copy307dd9cf0b;

  /// No description provided for @copy7a05b0c011.
  ///
  /// In en, this message translates to:
  /// **'Organize'**
  String get copy7a05b0c011;

  /// No description provided for @copy5e3a0bf829.
  ///
  /// In en, this message translates to:
  /// **'Due date'**
  String get copy5e3a0bf829;

  /// No description provided for @copy05c588b193.
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get copy05c588b193;

  /// No description provided for @copy62c7e53ca7.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get copy62c7e53ca7;

  /// No description provided for @copy5b9cf6ea35.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get copy5b9cf6ea35;

  /// No description provided for @copy7e800b4b31.
  ///
  /// In en, this message translates to:
  /// **'Add a little context…'**
  String get copy7e800b4b31;

  /// No description provided for @copy4d5762632b.
  ///
  /// In en, this message translates to:
  /// **'Save task'**
  String get copy4d5762632b;

  /// No description provided for @copy38c60d2ee8.
  ///
  /// In en, this message translates to:
  /// **'Choose due date'**
  String get copy38c60d2ee8;

  /// No description provided for @copyec9ef27ba8.
  ///
  /// In en, this message translates to:
  /// **'Set a reminder'**
  String get copyec9ef27ba8;

  /// No description provided for @copy5f5e151063.
  ///
  /// In en, this message translates to:
  /// **'Reminder time'**
  String get copy5f5e151063;

  /// No description provided for @copy28ea0ff0e2.
  ///
  /// In en, this message translates to:
  /// **'Hour'**
  String get copy28ea0ff0e2;

  /// No description provided for @copy791c815fda.
  ///
  /// In en, this message translates to:
  /// **'Minute'**
  String get copy791c815fda;

  /// No description provided for @copyadeaf1752f.
  ///
  /// In en, this message translates to:
  /// **'Apply date'**
  String get copyadeaf1752f;

  /// No description provided for @copye06a979f8e.
  ///
  /// In en, this message translates to:
  /// **'Choose a project'**
  String get copye06a979f8e;

  /// No description provided for @copy94d124dce2.
  ///
  /// In en, this message translates to:
  /// **'No project'**
  String get copy94d124dce2;

  /// No description provided for @copy7164bdadb3.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get copy7164bdadb3;

  /// No description provided for @copy3cbc61cd2f.
  ///
  /// In en, this message translates to:
  /// **'Repeat on'**
  String get copy3cbc61cd2f;

  /// No description provided for @copy9d4c15d038.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get copy9d4c15d038;

  /// No description provided for @copy9b2d8be23b.
  ///
  /// In en, this message translates to:
  /// **'Repeat on which day?'**
  String get copy9b2d8be23b;

  /// No description provided for @copya54f77766f.
  ///
  /// In en, this message translates to:
  /// **'Day of month (1–31)'**
  String get copya54f77766f;

  /// No description provided for @copy891f3045c0.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get copy891f3045c0;

  /// No description provided for @copyc0ed8d2b6e.
  ///
  /// In en, this message translates to:
  /// **'Projects keep related tasks together.'**
  String get copyc0ed8d2b6e;

  /// No description provided for @copya70de34e4d.
  ///
  /// In en, this message translates to:
  /// **'Delete project'**
  String get copya70de34e4d;

  /// No description provided for @copy2308993571.
  ///
  /// In en, this message translates to:
  /// **'New project'**
  String get copy2308993571;

  /// No description provided for @copy84f28b852b.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get copy84f28b852b;

  /// No description provided for @copy64f9f5f785.
  ///
  /// In en, this message translates to:
  /// **'Create project'**
  String get copy64f9f5f785;

  /// No description provided for @copy66bb480038.
  ///
  /// In en, this message translates to:
  /// **'Project deleted'**
  String get copy66bb480038;

  /// No description provided for @copy15ea695c95.
  ///
  /// In en, this message translates to:
  /// **'No priority'**
  String get copy15ea695c95;

  /// No description provided for @copyf91dcfe05a.
  ///
  /// In en, this message translates to:
  /// **'Low priority'**
  String get copyf91dcfe05a;

  /// No description provided for @copy6257fd6f0f.
  ///
  /// In en, this message translates to:
  /// **'Medium priority'**
  String get copy6257fd6f0f;

  /// No description provided for @copyaea08b9581.
  ///
  /// In en, this message translates to:
  /// **'High priority'**
  String get copyaea08b9581;

  /// No description provided for @message184db490.
  ///
  /// In en, this message translates to:
  /// **'{value0} tasks · {value1} sessions · {value2} goals'**
  String message184db490(String value0, String value1, String value2);

  /// No description provided for @messagecd789900.
  ///
  /// In en, this message translates to:
  /// **'Type “{value0}” to confirm'**
  String messagecd789900(String value0);

  /// No description provided for @message6dbf3c6e.
  ///
  /// In en, this message translates to:
  /// **'{value0} min focus · {value1} min break'**
  String message6dbf3c6e(String value0, String value1);

  /// No description provided for @messagefdf42f3c.
  ///
  /// In en, this message translates to:
  /// **'Preview {value0}'**
  String messagefdf42f3c(String value0);

  /// No description provided for @message75e9afaa.
  ///
  /// In en, this message translates to:
  /// **'Deleted “{value0}”'**
  String message75e9afaa(String value0);

  /// No description provided for @messagea2451258.
  ///
  /// In en, this message translates to:
  /// **'{value0} min'**
  String messagea2451258(String value0);

  /// No description provided for @messageb73698fd.
  ///
  /// In en, this message translates to:
  /// **'{value0} rounds'**
  String messageb73698fd(String value0);

  /// No description provided for @messageb9bceb5b.
  ///
  /// In en, this message translates to:
  /// **'{value0} minutes focus, {value1} minutes break, long break after {value2} rounds'**
  String messageb9bceb5b(String value0, String value1, String value2);

  /// No description provided for @message478966a0.
  ///
  /// In en, this message translates to:
  /// **'A longer break after {value0} rounds'**
  String message478966a0(String value0);

  /// No description provided for @messageabfcd5c9.
  ///
  /// In en, this message translates to:
  /// **'{value0} focus rounds per day'**
  String messageabfcd5c9(String value0);

  /// No description provided for @messageddcf6470.
  ///
  /// In en, this message translates to:
  /// **'About {value0} minutes of focus'**
  String messageddcf6470(String value0);

  /// No description provided for @message93410f21.
  ///
  /// In en, this message translates to:
  /// **'Introduction, step {value0} of 3'**
  String message93410f21(String value0);

  /// No description provided for @messagee44fbca4.
  ///
  /// In en, this message translates to:
  /// **'{value0} hr'**
  String messagee44fbca4(String value0);

  /// No description provided for @message4bd64055.
  ///
  /// In en, this message translates to:
  /// **'{value0} hr {value1} min'**
  String message4bd64055(String value0, String value1);

  /// No description provided for @message73557fc5.
  ///
  /// In en, this message translates to:
  /// **'{value0} stars'**
  String message73557fc5(String value0);

  /// No description provided for @messagea39ec421.
  ///
  /// In en, this message translates to:
  /// **'{value0}/{value1}/{value2}'**
  String messagea39ec421(String value0, String value1, String value2);

  /// No description provided for @messagee17cf874.
  ///
  /// In en, this message translates to:
  /// **'{value0} / {value1}'**
  String messagee17cf874(String value0, String value1);

  /// No description provided for @messagec174239f.
  ///
  /// In en, this message translates to:
  /// **'{value0}'**
  String messagec174239f(String value0);

  /// No description provided for @message0fc646b1.
  ///
  /// In en, this message translates to:
  /// **'{value0} pomodoros'**
  String message0fc646b1(String value0);

  /// No description provided for @message1605cd86.
  ///
  /// In en, this message translates to:
  /// **'Focus · {value0}/{value1}'**
  String message1605cd86(String value0, String value1);

  /// No description provided for @messagef62f939d.
  ///
  /// In en, this message translates to:
  /// **'{value0} pomodoros. A little more intention.'**
  String messagef62f939d(String value0);

  /// No description provided for @message68609cc2.
  ///
  /// In en, this message translates to:
  /// **'{value0}/{value1}'**
  String message68609cc2(String value0, String value1);

  /// No description provided for @message34b0f793.
  ///
  /// In en, this message translates to:
  /// **'{value0}'**
  String message34b0f793(String value0);

  /// No description provided for @message310e6a7d.
  ///
  /// In en, this message translates to:
  /// **'Peak hour · {value0}:00'**
  String message310e6a7d(String value0);

  /// No description provided for @messagee544c588.
  ///
  /// In en, this message translates to:
  /// **'{value0} days of focus'**
  String messagee544c588(String value0);

  /// No description provided for @message1ac09f56.
  ///
  /// In en, this message translates to:
  /// **'Best {value0} / day'**
  String message1ac09f56(String value0);

  /// No description provided for @message90d63288.
  ///
  /// In en, this message translates to:
  /// **'{value0} of {value1} badges earned'**
  String message90d63288(String value0, String value1);

  /// No description provided for @message4a4809f3.
  ///
  /// In en, this message translates to:
  /// **'Earned {value0}/{value1}/{value2}'**
  String message4a4809f3(String value0, String value1, String value2);

  /// No description provided for @message69947c39.
  ///
  /// In en, this message translates to:
  /// **'{value0} day streak'**
  String message69947c39(String value0);

  /// No description provided for @messageaabde282.
  ///
  /// In en, this message translates to:
  /// **'{value0} minutes of intention.\nMake a little room to rest, too.'**
  String messageaabde282(String value0);

  /// No description provided for @messagec45282fd.
  ///
  /// In en, this message translates to:
  /// **'Badge earned · {value0}'**
  String messagec45282fd(String value0);

  /// No description provided for @message728c8d77.
  ///
  /// In en, this message translates to:
  /// **'{value1} · weekly'**
  String message728c8d77(String value0, String value1);

  /// No description provided for @message0b86177d.
  ///
  /// In en, this message translates to:
  /// **'{value0} / {value1}'**
  String message0b86177d(String value0, String value1);

  /// No description provided for @message197d9486.
  ///
  /// In en, this message translates to:
  /// **'{value0} / {value1} min'**
  String message197d9486(String value0, String value1);

  /// No description provided for @messageae8a057d.
  ///
  /// In en, this message translates to:
  /// **'Goal {value0}% complete'**
  String messageae8a057d(String value0);

  /// No description provided for @message1366d13f.
  ///
  /// In en, this message translates to:
  /// **'{value0} day streak'**
  String message1366d13f(String value0);

  /// No description provided for @copyfdb2098a12.
  ///
  /// In en, this message translates to:
  /// **'Focus cannot be paused in strict mode.'**
  String get copyfdb2098a12;

  /// No description provided for @copye5f2ae771e.
  ///
  /// In en, this message translates to:
  /// **'Could not start the timer. Please retry.'**
  String get copye5f2ae771e;

  /// No description provided for @copy72dc23f319.
  ///
  /// In en, this message translates to:
  /// **'What will you focus on?'**
  String get copy72dc23f319;

  /// No description provided for @copy799671ea63.
  ///
  /// In en, this message translates to:
  /// **'You can switch tasks after this interval.'**
  String get copy799671ea63;

  /// No description provided for @copy6e509e2eca.
  ///
  /// In en, this message translates to:
  /// **'A little space, without a task'**
  String get copy6e509e2eca;

  /// No description provided for @copydf8ae214ff.
  ///
  /// In en, this message translates to:
  /// **'Tasks could not load. Please try again.'**
  String get copydf8ae214ff;

  /// No description provided for @copy37951fea78.
  ///
  /// In en, this message translates to:
  /// **'Add something you want to finish in Tasks.'**
  String get copy37951fea78;

  /// No description provided for @copyc5b437fca0.
  ///
  /// In en, this message translates to:
  /// **'Immersion. Double tap the background to exit.'**
  String get copyc5b437fca0;

  /// No description provided for @copy94f8b248f3.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get copy94f8b248f3;

  /// No description provided for @copyf58ab13f88.
  ///
  /// In en, this message translates to:
  /// **'Soundscape'**
  String get copyf58ab13f88;

  /// No description provided for @copy5d6b3bf559.
  ///
  /// In en, this message translates to:
  /// **'Immersion'**
  String get copy5d6b3bf559;

  /// No description provided for @copy71fc12ed9f.
  ///
  /// In en, this message translates to:
  /// **'Your timer is still saved on this device, but the system reminder did not sync. Tap Retry to try again; the timer itself continues.'**
  String get copy71fc12ed9f;

  /// No description provided for @copy95d83892f4.
  ///
  /// In en, this message translates to:
  /// **'Review session'**
  String get copy95d83892f4;

  /// No description provided for @copyf55ca3af76.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get copyf55ca3af76;

  /// No description provided for @copyf176dbf414.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get copyf176dbf414;

  /// No description provided for @copy2a9831884b.
  ///
  /// In en, this message translates to:
  /// **'Start focus'**
  String get copy2a9831884b;

  /// No description provided for @copy22472c965a.
  ///
  /// In en, this message translates to:
  /// **'Start break'**
  String get copy22472c965a;

  /// No description provided for @copy6273bc500f.
  ///
  /// In en, this message translates to:
  /// **'Skip this interval'**
  String get copy6273bc500f;

  /// No description provided for @copy6fb15c0897.
  ///
  /// In en, this message translates to:
  /// **'Drag the dial to set time · Double tap to immerse'**
  String get copy6fb15c0897;

  /// No description provided for @copyfe1b91e1b6.
  ///
  /// In en, this message translates to:
  /// **'Hold to abandon · Double tap to immerse'**
  String get copyfe1b91e1b6;

  /// No description provided for @copy9b93121dbf.
  ///
  /// In en, this message translates to:
  /// **'Make room\nfor one good thing.'**
  String get copy9b93121dbf;

  /// No description provided for @copy12a0d407a8.
  ///
  /// In en, this message translates to:
  /// **'Your review was not saved. Please retry.'**
  String get copy12a0d407a8;

  /// No description provided for @copy8a77d9bbd1.
  ///
  /// In en, this message translates to:
  /// **'Could not start the timer. Please retry.'**
  String get copy8a77d9bbd1;

  /// No description provided for @copy5cb04c0c98.
  ///
  /// In en, this message translates to:
  /// **'A moment well spent'**
  String get copy5cb04c0c98;

  /// No description provided for @copyc4c2960985.
  ///
  /// In en, this message translates to:
  /// **'THIS SESSION / MIN'**
  String get copyc4c2960985;

  /// No description provided for @copy341c2f61b8.
  ///
  /// In en, this message translates to:
  /// **'TODAY / MIN'**
  String get copy341c2f61b8;

  /// No description provided for @copyca31fd77fc.
  ///
  /// In en, this message translates to:
  /// **'How focused did you feel?'**
  String get copyca31fd77fc;

  /// No description provided for @copy7189957a19.
  ///
  /// In en, this message translates to:
  /// **'Leave a note (optional)'**
  String get copy7189957a19;

  /// No description provided for @copyd5cf1a1d21.
  ///
  /// In en, this message translates to:
  /// **'What did you finish?'**
  String get copyd5cf1a1d21;

  /// No description provided for @copy72589def92.
  ///
  /// In en, this message translates to:
  /// **'Return to break'**
  String get copy72589def92;

  /// No description provided for @copy295eb78e4b.
  ///
  /// In en, this message translates to:
  /// **'Start a break'**
  String get copy295eb78e4b;

  /// No description provided for @copyabdae3c9ee.
  ///
  /// In en, this message translates to:
  /// **'One more focus'**
  String get copyabdae3c9ee;

  /// No description provided for @copy988a9a8a8f.
  ///
  /// In en, this message translates to:
  /// **'Hold for one second to abandon this interval'**
  String get copy988a9a8a8f;

  /// No description provided for @copyc5ac8e7481.
  ///
  /// In en, this message translates to:
  /// **'Hold for one second to abandon'**
  String get copyc5ac8e7481;

  /// No description provided for @copy99fddc203b.
  ///
  /// In en, this message translates to:
  /// **'Abandon'**
  String get copy99fddc203b;

  /// No description provided for @copy397372f84c.
  ///
  /// In en, this message translates to:
  /// **'remaining'**
  String get copy397372f84c;

  /// No description provided for @copyfe050e095d.
  ///
  /// In en, this message translates to:
  /// **'PAUSED'**
  String get copyfe050e095d;

  /// No description provided for @copy673b66adc4.
  ///
  /// In en, this message translates to:
  /// **'ONE THING AT A TIME'**
  String get copy673b66adc4;

  /// No description provided for @copycaf083fe67.
  ///
  /// In en, this message translates to:
  /// **'Release to set duration'**
  String get copycaf083fe67;

  /// No description provided for @messageac699eb3.
  ///
  /// In en, this message translates to:
  /// **'{value0} / {value1} pomodoros'**
  String messageac699eb3(String value0, String value1);

  /// No description provided for @message660c076a.
  ///
  /// In en, this message translates to:
  /// **'{value0} of {value1} pomodoros in this round'**
  String message660c076a(String value0, String value1);

  /// No description provided for @message446ea1de.
  ///
  /// In en, this message translates to:
  /// **'{value0} open · {value1} completed'**
  String message446ea1de(String value0, String value1);

  /// No description provided for @recoveryRequiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore your data first'**
  String get recoveryRequiredTitle;

  /// No description provided for @recoveryRequiredMessage.
  ///
  /// In en, this message translates to:
  /// **'The previous data replacement did not finish. Editing and timers are temporarily paused to protect your records. Retry recovery before continuing.'**
  String get recoveryRequiredMessage;

  /// No description provided for @recoveryRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry recovery'**
  String get recoveryRetry;

  /// No description provided for @recoveryRetryFailed.
  ///
  /// In en, this message translates to:
  /// **'Recovery could not finish. Check available device storage and try again, or reopen the app.'**
  String get recoveryRetryFailed;

  /// No description provided for @taskCompleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Complete this task?'**
  String get taskCompleteConfirmTitle;

  /// No description provided for @taskCompleteConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'“{title}” will move to Done, not be deleted. You can reopen it from Done or undo immediately after completing it.'**
  String taskCompleteConfirmMessage(String title);

  /// No description provided for @taskCompleteConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Mark complete'**
  String get taskCompleteConfirmAction;

  /// No description provided for @taskSearchAction.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get taskSearchAction;

  /// No description provided for @taskBulkAction.
  ///
  /// In en, this message translates to:
  /// **'Organize'**
  String get taskBulkAction;

  /// No description provided for @taskSelectResults.
  ///
  /// In en, this message translates to:
  /// **'Select results'**
  String get taskSelectResults;

  /// No description provided for @taskSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search task titles or notes'**
  String get taskSearchHint;

  /// No description provided for @taskClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get taskClearSearch;

  /// No description provided for @taskSearchScope.
  ///
  /// In en, this message translates to:
  /// **'Across all dates and completed tasks: {count} results; list filter still applies'**
  String taskSearchScope(int count);

  /// No description provided for @taskSearchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching tasks. Try another search or list.'**
  String get taskSearchEmpty;

  /// No description provided for @taskHistoryUnknown.
  ///
  /// In en, this message translates to:
  /// **'Completion date not recorded'**
  String get taskHistoryUnknown;

  /// No description provided for @taskLoadHistory.
  ///
  /// In en, this message translates to:
  /// **'Showing {shown}/{total}; load more'**
  String taskLoadHistory(int shown, int total);

  /// No description provided for @taskSelectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String taskSelectedCount(int count);

  /// No description provided for @taskMoveProject.
  ///
  /// In en, this message translates to:
  /// **'Move to list'**
  String get taskMoveProject;

  /// No description provided for @taskChangeDate.
  ///
  /// In en, this message translates to:
  /// **'Change date'**
  String get taskChangeDate;

  /// No description provided for @taskMoveProjectHelp.
  ///
  /// In en, this message translates to:
  /// **'Moves {count} tasks, including all descendants. An unselected parent may be detached when moving to a different list.'**
  String taskMoveProjectHelp(int count);

  /// No description provided for @taskNoProject.
  ///
  /// In en, this message translates to:
  /// **'No list'**
  String get taskNoProject;

  /// No description provided for @taskChangeDateHelp.
  ///
  /// In en, this message translates to:
  /// **'Only selected tasks change. Deadline times are preserved; existing reminders move by the same calendar days, keeping their times and advance notice. No reminder is added.'**
  String get taskChangeDateHelp;

  /// No description provided for @taskDateToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get taskDateToday;

  /// No description provided for @taskDateTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get taskDateTomorrow;

  /// No description provided for @taskDatePick.
  ///
  /// In en, this message translates to:
  /// **'Choose date…'**
  String get taskDatePick;

  /// No description provided for @taskDateClear.
  ///
  /// In en, this message translates to:
  /// **'Remove date and reminder'**
  String get taskDateClear;

  /// No description provided for @taskRecurringKeepDate.
  ///
  /// In en, this message translates to:
  /// **'Repeating tasks need an occurrence date. Edit their details individually.'**
  String get taskRecurringKeepDate;

  /// No description provided for @taskOrganizedCount.
  ///
  /// In en, this message translates to:
  /// **'Organized {count} tasks'**
  String taskOrganizedCount(int count);

  /// No description provided for @taskSelectTask.
  ///
  /// In en, this message translates to:
  /// **'Select task: {title}'**
  String taskSelectTask(String title);

  /// No description provided for @taskNextRuleDate.
  ///
  /// In en, this message translates to:
  /// **'Next: {date}'**
  String taskNextRuleDate(String date);

  /// No description provided for @licenseExplanation.
  ///
  /// In en, this message translates to:
  /// **'These notices come from application dependencies, indirect dependencies, and components such as the Flutter engine and fonts. One component can contain many different copyright notices. They are grouped here without removing the full text.'**
  String get licenseExplanation;

  /// No description provided for @licenseSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search components or license text'**
  String get licenseSearchHint;

  /// No description provided for @licenseSummary.
  ///
  /// In en, this message translates to:
  /// **'{components} components · {notices} distinct notices'**
  String licenseSummary(int components, int notices);

  /// No description provided for @licenseSearchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching license notices'**
  String get licenseSearchEmpty;

  /// No description provided for @licenseNoticeCount.
  ///
  /// In en, this message translates to:
  /// **'{count} license notices'**
  String licenseNoticeCount(int count);

  /// No description provided for @licenseNoticeTitle.
  ///
  /// In en, this message translates to:
  /// **'Notice {number}'**
  String licenseNoticeTitle(int number);

  /// No description provided for @taskSearchResults.
  ///
  /// In en, this message translates to:
  /// **'Search results'**
  String get taskSearchResults;

  /// No description provided for @taskSelectionHint.
  ///
  /// In en, this message translates to:
  /// **'Tap tasks to select'**
  String get taskSelectionHint;

  /// No description provided for @taskBrowseHint.
  ///
  /// In en, this message translates to:
  /// **'Swipe actions · Hold to select'**
  String get taskBrowseHint;

  /// No description provided for @taskReorderHint.
  ///
  /// In en, this message translates to:
  /// **'Swipe actions · Drag handles to reorder'**
  String get taskReorderHint;

  /// No description provided for @taskDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete task?'**
  String get taskDeleteConfirmTitle;

  /// No description provided for @taskDeleteConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'“{title}” will be removed from the task list. This is not marking it complete.'**
  String taskDeleteConfirmMessage(String title);

  /// No description provided for @taskDeleteDescendants.
  ///
  /// In en, this message translates to:
  /// **'All descendant tasks ({count}) will also be deleted, including tasks not currently shown.'**
  String taskDeleteDescendants(int count);

  /// No description provided for @taskDeleteRecurringWarning.
  ///
  /// In en, this message translates to:
  /// **'For repeating tasks, only these occurrences are deleted. This does not disable the repeat rule.'**
  String get taskDeleteRecurringWarning;

  /// No description provided for @taskDeleteHistoryAndUndo.
  ///
  /// In en, this message translates to:
  /// **'Existing focus records are kept. You can undo using the message shown after deletion.'**
  String get taskDeleteHistoryAndUndo;

  /// No description provided for @taskDeleteChanged.
  ///
  /// In en, this message translates to:
  /// **'Tasks changed. Please review and confirm deletion again.'**
  String get taskDeleteChanged;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
