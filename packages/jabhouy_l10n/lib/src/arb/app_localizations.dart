import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_km.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'arb/app_localizations.dart';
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
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('km'),
  ];

  /// Headline text welcoming the user back on the sign-in page
  ///
  /// In en, this message translates to:
  /// **'Welcome Back'**
  String get welcomeBack;

  /// Subtitle text prompting the user to sign in
  ///
  /// In en, this message translates to:
  /// **'Sign in to continue'**
  String get signInToContinue;

  /// Hint text for the email input field
  ///
  /// In en, this message translates to:
  /// **'Enter your email'**
  String get enterYourEmail;

  /// Label for the email input field
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get email;

  /// Validation message when email is empty
  ///
  /// In en, this message translates to:
  /// **'Please enter your email'**
  String get pleaseEnterYourEmail;

  /// Validation message when email format is invalid
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid email'**
  String get pleaseEnterAValidEmail;

  /// Hint text for the password input field
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get enterYourPassword;

  /// Label for the password input field
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// Validation message when password is empty
  ///
  /// In en, this message translates to:
  /// **'Please enter your password'**
  String get pleaseEnterYourPassword;

  /// Validation message when password is too short
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 6 characters'**
  String get passwordMinLength;

  /// Text for the login button
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get login;

  /// Text for the sign-up button
  ///
  /// In en, this message translates to:
  /// **'Sign Up'**
  String get signUp;

  /// Success message after signing in
  ///
  /// In en, this message translates to:
  /// **'Signin successful'**
  String get signinSuccessful;

  /// Headline text for the sign-up page
  ///
  /// In en, this message translates to:
  /// **'Create Account'**
  String get createAccount;

  /// Subtitle text prompting the user to sign up
  ///
  /// In en, this message translates to:
  /// **'Sign up to get started'**
  String get signUpToGetStarted;

  /// Hint text for the name input field
  ///
  /// In en, this message translates to:
  /// **'Enter your name'**
  String get enterYourName;

  /// Label for the name input field
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get name;

  /// Validation message when name is empty
  ///
  /// In en, this message translates to:
  /// **'Please enter your name'**
  String get pleaseEnterYourName;

  /// Text for the sign-in button
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signIn;

  /// Success message after signing up, with user name
  ///
  /// In en, this message translates to:
  /// **'Welcome, {name}!'**
  String welcomeUser(String name);

  /// Default text displayed when user name is not available
  ///
  /// In en, this message translates to:
  /// **'No name'**
  String get noName;

  /// Label for the list view option in segmented button
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get list;

  /// Label for the grid view option in segmented button
  ///
  /// In en, this message translates to:
  /// **'Grid'**
  String get grid;

  /// Hint text for the search input field
  ///
  /// In en, this message translates to:
  /// **'Search items...'**
  String get searchItems;

  /// Text for sign-out action in dialog title and button
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get signOut;

  /// Confirmation message in the sign-out dialog
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to sign out?'**
  String get confirmSignOut;

  /// Text for the cancel button in dialogs
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Shown when the server rejects a saved session after the app opened on it
  ///
  /// In en, this message translates to:
  /// **'Your session has expired. Please sign in again.'**
  String get sessionExpired;

  /// Success message after signing out
  ///
  /// In en, this message translates to:
  /// **'Signout successful'**
  String get signoutSuccessful;

  /// Text displaying the number of items, with a count placeholder
  ///
  /// In en, this message translates to:
  /// **'Counts: {count}'**
  String itemCount(String count);

  /// Default text when a value (e.g., category) is not available
  ///
  /// In en, this message translates to:
  /// **'N/A'**
  String get na;

  /// Label for the customer price of an item
  ///
  /// In en, this message translates to:
  /// **'Customer Price'**
  String get customerPrice;

  /// Label for the seller price of an item
  ///
  /// In en, this message translates to:
  /// **'Seller Price'**
  String get sellerPrice;

  /// Title for the note section of an item
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get note;

  /// Label for the edit button
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// Label for the delete button and action in dialog
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// Title for the delete confirmation dialog
  ///
  /// In en, this message translates to:
  /// **'Confirm Delete'**
  String get confirmDelete;

  /// Confirmation message in the delete dialog, with item name
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete \"{name}\"?'**
  String confirmDeleteMessage(String name);

  /// Label for the settings button and sheet title
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// Label for runtime diagnostics
  ///
  /// In en, this message translates to:
  /// **'Diagnostics'**
  String get diagnostics;

  /// Section title for runtime diagnostics toggles
  ///
  /// In en, this message translates to:
  /// **'Runtime capture'**
  String get runtimeCapture;

  /// Label for app log capture
  ///
  /// In en, this message translates to:
  /// **'App logs'**
  String get appLogs;

  /// Subtitle when app log capture is enabled
  ///
  /// In en, this message translates to:
  /// **'Capturing logger, bloc, print, and error events'**
  String get appLogsEnabled;

  /// Subtitle when app log capture is disabled
  ///
  /// In en, this message translates to:
  /// **'App log capture is off'**
  String get appLogsDisabled;

  /// Label for network diagnostics
  ///
  /// In en, this message translates to:
  /// **'Network inspector'**
  String get networkInspector;

  /// Subtitle when network capture is enabled
  ///
  /// In en, this message translates to:
  /// **'Capturing API requests and responses'**
  String get networkLogsEnabled;

  /// Subtitle when network capture is disabled
  ///
  /// In en, this message translates to:
  /// **'Network capture is off'**
  String get networkLogsDisabled;

  /// Button label to open notification diagnostics
  ///
  /// In en, this message translates to:
  /// **'Notification diagnostics'**
  String get notificationDiagnostics;

  /// Button label for copying diagnostics logs
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copyLogs;

  /// Button label for clearing diagnostics logs
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearLogs;

  /// Snack bar shown after copying diagnostics
  ///
  /// In en, this message translates to:
  /// **'Diagnostics copied'**
  String get diagnosticsCopied;

  /// Empty state for app logs
  ///
  /// In en, this message translates to:
  /// **'No app logs captured yet.'**
  String get noAppLogs;

  /// Empty state for network logs
  ///
  /// In en, this message translates to:
  /// **'No network requests captured yet.'**
  String get noNetworkLogs;

  /// Label for diagnostics capture timestamp
  ///
  /// In en, this message translates to:
  /// **'Captured at'**
  String get capturedAtLabel;

  /// Label for network response status
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get statusLabel;

  /// Label for request duration
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get durationLabel;

  /// Label for a request URL
  ///
  /// In en, this message translates to:
  /// **'Request'**
  String get requestLabel;

  /// Label for request headers
  ///
  /// In en, this message translates to:
  /// **'Request headers'**
  String get requestHeadersLabel;

  /// Label for request body
  ///
  /// In en, this message translates to:
  /// **'Request body'**
  String get requestBodyLabel;

  /// Label for response headers
  ///
  /// In en, this message translates to:
  /// **'Response headers'**
  String get responseHeadersLabel;

  /// Label for response body
  ///
  /// In en, this message translates to:
  /// **'Response body'**
  String get responseBodyLabel;

  /// Label for a captured error
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get errorLabel;

  /// Label for the switch language option
  ///
  /// In en, this message translates to:
  /// **'Switch Language'**
  String get switchLanguage;

  /// Label for English language option
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// Label for Khmer language option
  ///
  /// In en, this message translates to:
  /// **'Khmer'**
  String get languageKhmer;

  /// Label for toggling dark theme
  ///
  /// In en, this message translates to:
  /// **'Dark Mode'**
  String get darkMode;

  /// Subtitle shown when dark theme is active
  ///
  /// In en, this message translates to:
  /// **'Dark theme enabled'**
  String get darkModeOn;

  /// Subtitle shown when light theme is active
  ///
  /// In en, this message translates to:
  /// **'Light theme enabled'**
  String get darkModeOff;

  /// AppBar title when editing an item
  ///
  /// In en, this message translates to:
  /// **'Edit Item'**
  String get editItem;

  /// AppBar title when adding a new item
  ///
  /// In en, this message translates to:
  /// **'Add New Item'**
  String get addNewItem;

  /// Validation message when name is empty
  ///
  /// In en, this message translates to:
  /// **'{name} is required'**
  String nameRequired(String name);

  /// Label for the default price input field
  ///
  /// In en, this message translates to:
  /// **'Cost Price'**
  String get defaultPrice;

  /// Validation message when default price is empty
  ///
  /// In en, this message translates to:
  /// **'Cost Price is required'**
  String get defaultPriceRequired;

  /// Label for switching to seller mode
  ///
  /// In en, this message translates to:
  /// **'Change to seller'**
  String get changeToSeller;

  /// Label for switching to distributor mode
  ///
  /// In en, this message translates to:
  /// **'Change to distributor'**
  String get changeToDistributor;

  /// Label for the category dropdown
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get category;

  /// Label for the profile
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// Label for the save
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// Label for the editProfile
  ///
  /// In en, this message translates to:
  /// **'Edit Profile'**
  String get editProfile;

  /// Label for the profileUpdated
  ///
  /// In en, this message translates to:
  /// **'Profile updated'**
  String get profileUpdated;

  /// Category option for electronics
  ///
  /// In en, this message translates to:
  /// **'Electronics'**
  String get electronics;

  /// Category option for accessories
  ///
  /// In en, this message translates to:
  /// **'Accessories'**
  String get accessories;

  /// Category option for beverages
  ///
  /// In en, this message translates to:
  /// **'Beverages'**
  String get beverages;

  /// Category option for other
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get other;

  /// Label for the image URL input field
  ///
  /// In en, this message translates to:
  /// **'Image URL (optional)'**
  String get imageUrl;

  /// Button text for saving changes in edit mode
  ///
  /// In en, this message translates to:
  /// **'Save Changes'**
  String get saveChanges;

  /// Button text for adding a new item
  ///
  /// In en, this message translates to:
  /// **'Add Item'**
  String get addItem;

  /// Title for the unsaved changes dialog
  ///
  /// In en, this message translates to:
  /// **'Unsaved Changes'**
  String get unsavedChanges;

  /// Content for the unsaved changes dialog
  ///
  /// In en, this message translates to:
  /// **'You have unsaved changes. Are you sure you want to discard them?'**
  String get confirmDiscardChanges;

  /// Text for the discard button in dialogs
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// Text for the addCategory button in dialogs
  ///
  /// In en, this message translates to:
  /// **'Add Category'**
  String get addCategory;

  /// Text for the editCategory button in dialogs
  ///
  /// In en, this message translates to:
  /// **'Edit Category'**
  String get editCategory;

  /// Text for the deleteCategory button in dialogs
  ///
  /// In en, this message translates to:
  /// **'Delete Category'**
  String get deleteCategory;

  /// Text for the add button in dialogs
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// Text for the image button in dialogs
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get image;

  /// Text for the selectImageSource button in dialogs
  ///
  /// In en, this message translates to:
  /// **'Select Image Source'**
  String get selectImageSource;

  /// Text for the uploadImage button in dialogs
  ///
  /// In en, this message translates to:
  /// **'Upload Image'**
  String get uploadImage;

  /// Text for the takePhoto button in dialogs
  ///
  /// In en, this message translates to:
  /// **'Take Photo'**
  String get takePhoto;

  /// Text for the chooseFromGallery button in dialogs
  ///
  /// In en, this message translates to:
  /// **'Choose from Gallery'**
  String get chooseFromGallery;

  /// Message displayed when the app is getting ready
  ///
  /// In en, this message translates to:
  /// **'Getting Ready'**
  String get gettingReady;

  /// Message displayed when the app is preparing the user experience
  ///
  /// In en, this message translates to:
  /// **'Preparing your experience...'**
  String get preparingExperience;

  /// Message displayed when the app is loading content
  ///
  /// In en, this message translates to:
  /// **'Loading your content...'**
  String get loadingContent;

  /// Message displayed when the app is almost ready
  ///
  /// In en, this message translates to:
  /// **'Almost there...'**
  String get almostThere;

  /// Message displayed when the app is almost ready
  ///
  /// In en, this message translates to:
  /// **'Image Uploaded Successfully'**
  String get imageUploadedSuccessfully;

  /// App version display
  ///
  /// In en, this message translates to:
  /// **'v{version}'**
  String appVersion(String version);

  /// Dialog title shown when a newer app release exists
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get updateAvailableTitle;

  /// Dialog body shown when an update is available
  ///
  /// In en, this message translates to:
  /// **'A newer version is available.\nCurrent: v{currentVersion}\nLatest: v{latestVersion}'**
  String updateAvailableMessage(String currentVersion, String latestVersion);

  /// Button label to dismiss the update prompt
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get updateLater;

  /// Day heading in the credit list for credits taken today
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get creditGroupToday;

  /// Day heading in the credit list for credits taken yesterday
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get creditGroupYesterday;

  /// Button label to open the latest release for updating
  ///
  /// In en, this message translates to:
  /// **'Update now'**
  String get updateNow;

  /// Label for the customers section or page
  ///
  /// In en, this message translates to:
  /// **'Customers'**
  String get customers;

  /// Label for editing a customer
  ///
  /// In en, this message translates to:
  /// **'Edit Customer'**
  String get editCustomer;

  /// Label for adding a new customer
  ///
  /// In en, this message translates to:
  /// **'Add Customer'**
  String get addCustomer;

  /// Label for the customer name input field
  ///
  /// In en, this message translates to:
  /// **'Customer Name'**
  String get customerName;

  /// Label for deleting a customer
  ///
  /// In en, this message translates to:
  /// **'Delete Customer'**
  String get deleteCustomer;

  /// Label for nickname
  ///
  /// In en, this message translates to:
  /// **'Display Name'**
  String get displayName;

  /// Title for the loaner filter sheet
  ///
  /// In en, this message translates to:
  /// **'Filter Loaners'**
  String get filterLoaners;

  /// Title for the loaner filter sheet
  ///
  /// In en, this message translates to:
  /// **'Filter Items'**
  String get filterItems;

  /// Label for the start date field in the filter
  ///
  /// In en, this message translates to:
  /// **'From Date'**
  String get fromDate;

  /// Label for the end date field in the filter
  ///
  /// In en, this message translates to:
  /// **'To Date'**
  String get toDate;

  /// Placeholder text when no date is selected
  ///
  /// In en, this message translates to:
  /// **'Not Set'**
  String get notSet;

  /// Text for the reset button in the filter sheet
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// Text for the apply button in the filter sheet
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// Title for the dialog when no categories are available
  ///
  /// In en, this message translates to:
  /// **'No Categories Available'**
  String get noCategoriesAvailable;

  /// Message in the dialog prompting the user to create a category
  ///
  /// In en, this message translates to:
  /// **'Please create a category first.'**
  String get pleaseCreateCategoryFirst;

  /// Text for the button to create a new category in the dialog
  ///
  /// In en, this message translates to:
  /// **'Create Category'**
  String get createCategory;

  /// Text for the button to create a new category in the dialog
  ///
  /// In en, this message translates to:
  /// **'No items found'**
  String get noItemFound;

  /// Text for the button to create a new category in the dialog
  ///
  /// In en, this message translates to:
  /// **'No Loaner found'**
  String get noLoanerFound;

  /// Title for the app bar when editing an existing loaner
  ///
  /// In en, this message translates to:
  /// **'Edit Loaner'**
  String get editLoaner;

  /// Title for the app bar when adding a new loaner
  ///
  /// In en, this message translates to:
  /// **'Add New Loaner'**
  String get addNewLoaner;

  /// Label for the amount field in the loaner form
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get amount;

  /// Label for choosing the type of a shop item
  ///
  /// In en, this message translates to:
  /// **'Item Type'**
  String get itemType;

  /// Label for a single-item shop type
  ///
  /// In en, this message translates to:
  /// **'Single'**
  String get singleItem;

  /// Label for a pack-item shop type
  ///
  /// In en, this message translates to:
  /// **'Pack'**
  String get packItem;

  /// Label for the quantity field of a pack item
  ///
  /// In en, this message translates to:
  /// **'Pack Size'**
  String get packSize;

  /// Helper text shown under the pack size field
  ///
  /// In en, this message translates to:
  /// **'Optional. If filled, the item will be saved as Name xQuantity.'**
  String get packSizeHint;

  /// Validation message for invalid pack size
  ///
  /// In en, this message translates to:
  /// **'Enter a pack size greater than 1'**
  String get packSizeValidation;

  /// Validation message when pack size is required
  ///
  /// In en, this message translates to:
  /// **'Enter the pack size'**
  String get packSizeRequired;

  /// Suffix used after a pack quantity count
  ///
  /// In en, this message translates to:
  /// **'items'**
  String get itemsSuffix;

  /// Label for the variants section in the shop item form
  ///
  /// In en, this message translates to:
  /// **'Variants'**
  String get variants;

  /// Label for a shop item variant name
  ///
  /// In en, this message translates to:
  /// **'Variant'**
  String get variantLabel;

  /// Button text for adding a custom variant row
  ///
  /// In en, this message translates to:
  /// **'Add Variant'**
  String get addVariant;

  /// Preset label for a small variant
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get smallVariant;

  /// Preset label for a big variant
  ///
  /// In en, this message translates to:
  /// **'Big'**
  String get bigVariant;

  /// Preset label for a can variant
  ///
  /// In en, this message translates to:
  /// **'Can'**
  String get canVariant;

  /// Preset label for a bottle variant
  ///
  /// In en, this message translates to:
  /// **'Bottle'**
  String get bottleVariant;

  /// Error shown when no item variant is selected
  ///
  /// In en, this message translates to:
  /// **'Select at least one variant'**
  String get selectVariantError;

  /// Text for the button to add multiple shop items
  ///
  /// In en, this message translates to:
  /// **'Add Items'**
  String get addItems;

  /// Text for the button to add a new loaner
  ///
  /// In en, this message translates to:
  /// **'Add Loaner'**
  String get addLoaner;

  /// Text for the button to add a new loaner
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loading;

  /// Label indicating a loan has been paid
  ///
  /// In en, this message translates to:
  /// **'PAID'**
  String get paid;

  /// Label indicating a loan has been paid
  ///
  /// In en, this message translates to:
  /// **'UNPAID'**
  String get unpaid;

  /// Label for the shop section or page
  ///
  /// In en, this message translates to:
  /// **'Shop'**
  String get shop;

  /// Label for the loaner section or page
  ///
  /// In en, this message translates to:
  /// **'Loaner'**
  String get loaner;

  /// Label for the all filter
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// Label for the income section
  ///
  /// In en, this message translates to:
  /// **'Income'**
  String get income;

  /// Label for the notifications view inside income
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// Hint text for searching tracked bank notifications
  ///
  /// In en, this message translates to:
  /// **'Search income notifications...'**
  String get searchIncome;

  /// Title for the income filter sheet
  ///
  /// In en, this message translates to:
  /// **'Filter Income'**
  String get filterIncome;

  /// Title for the bank notification tracking status card
  ///
  /// In en, this message translates to:
  /// **'Notification tracking'**
  String get notificationTracking;

  /// Message shown when notification tracking access is enabled
  ///
  /// In en, this message translates to:
  /// **'Bank notification tracking is active on this device.'**
  String get notificationTrackingEnabled;

  /// Message shown when notification tracking access is disabled
  ///
  /// In en, this message translates to:
  /// **'Enable notification access so this main device can capture ABA, Chip Mong, and ACLEDA notifications.'**
  String get notificationTrackingDisabled;

  /// Button label to open Android notification listener settings
  ///
  /// In en, this message translates to:
  /// **'Enable access'**
  String get enableNotificationAccess;

  /// Button label to refresh notification tracking status
  ///
  /// In en, this message translates to:
  /// **'Refresh status'**
  String get refreshStatus;

  /// Helper text describing the current tracking scope
  ///
  /// In en, this message translates to:
  /// **'Use this on the main Android phone. Sub-device sync can be added later on top of the same data model.'**
  String get mainDeviceTrackingHint;

  /// Message shown on unsupported platforms for notification capture
  ///
  /// In en, this message translates to:
  /// **'This device cannot capture bank notifications. Use Android for the main tracking phone.'**
  String get bankNotificationUnsupported;

  /// Title above the pie chart showing income grouped by bank
  ///
  /// In en, this message translates to:
  /// **'Income by bank'**
  String get incomeByBank;

  /// Empty state text for the income chart
  ///
  /// In en, this message translates to:
  /// **'No income data yet. Add demo data or enable tracking to see the chart.'**
  String get noIncomeChartData;

  /// Label for the total income summary card
  ///
  /// In en, this message translates to:
  /// **'Total income'**
  String get totalIncome;

  /// Label for the total expense summary card
  ///
  /// In en, this message translates to:
  /// **'Total expense'**
  String get totalExpense;

  /// Label for the total tracked notifications summary card
  ///
  /// In en, this message translates to:
  /// **'Tracked count'**
  String get trackedCount;

  /// Label for the notification filters
  ///
  /// In en, this message translates to:
  /// **'Tracked notifications'**
  String get trackedNotifications;

  /// Label for showing all tracked notification records
  ///
  /// In en, this message translates to:
  /// **'All records'**
  String get allRecords;

  /// Label for showing income notifications only
  ///
  /// In en, this message translates to:
  /// **'Income'**
  String get incomeOnly;

  /// Label for showing expense notifications only
  ///
  /// In en, this message translates to:
  /// **'Expense'**
  String get expenseOnly;

  /// Empty state message for the tracked notification list
  ///
  /// In en, this message translates to:
  /// **'No tracked bank notifications found'**
  String get noTrackedNotifications;

  /// Button label to inject demo bank notifications
  ///
  /// In en, this message translates to:
  /// **'Demo data'**
  String get addDemoData;

  /// Success message after adding demo tracked notifications
  ///
  /// In en, this message translates to:
  /// **'Demo bank notifications added'**
  String get demoDataAdded;

  /// Label for the bank filter section
  ///
  /// In en, this message translates to:
  /// **'Bank'**
  String get bankLabel;

  /// Label for showing the current device role
  ///
  /// In en, this message translates to:
  /// **'Device role'**
  String get deviceRole;

  /// Label for the main device role
  ///
  /// In en, this message translates to:
  /// **'Main device'**
  String get mainDeviceRole;

  /// Label for the sub device role
  ///
  /// In en, this message translates to:
  /// **'Sub device'**
  String get subDeviceRole;

  /// Subtitle for the main device role in settings
  ///
  /// In en, this message translates to:
  /// **'This device captures bank notifications.'**
  String get deviceRoleMainDescription;

  /// Subtitle for the sub device role in settings
  ///
  /// In en, this message translates to:
  /// **'This device is a sub device for viewing synced data later.'**
  String get deviceRoleSubDescription;

  /// Message shown on the income page when the device role is sub
  ///
  /// In en, this message translates to:
  /// **'Sub devices do not capture bank notifications in the current local-only setup.'**
  String get subDeviceTrackingDisabled;

  /// Helper text shown for sub devices on the income page
  ///
  /// In en, this message translates to:
  /// **'Set this device as main if you want it to capture ABA, Chip Mong, and ACLEDA notifications on this phone.'**
  String get subDeviceTrackingHint;

  /// Error message shown when a sub device tries to use main-device-only actions
  ///
  /// In en, this message translates to:
  /// **'Set this device as Main device before adding demo or tracked notifications.'**
  String get mainDeviceRoleRequired;

  /// Action label for claiming this device as the active main device
  ///
  /// In en, this message translates to:
  /// **'Set as main device'**
  String get setAsMainDevice;

  /// Action label for releasing the current main-device claim
  ///
  /// In en, this message translates to:
  /// **'Release main device'**
  String get releaseMainDevice;

  /// Short label shown for actions available only on the main device
  ///
  /// In en, this message translates to:
  /// **'Main only'**
  String get mainDeviceOnly;

  /// Hint explaining the single active main-device rule
  ///
  /// In en, this message translates to:
  /// **'Only one main device can be active for the same synced income scope at a time.'**
  String get singleMainDeviceHint;

  /// Shown when another device already owns the main-device claim
  ///
  /// In en, this message translates to:
  /// **'Another main device is already active for this income sync.'**
  String get anotherMainDeviceActive;

  /// Error when a price or amount field holds something other than a whole number
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number'**
  String get invalidPrice;

  /// Sync indicator while changes are being sent to the server
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get syncing;

  /// Sync indicator shown briefly after a sync finishes
  ///
  /// In en, this message translates to:
  /// **'Synced'**
  String get synced;

  /// Sync indicator while offline with unsent changes
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change waiting} other{{count} changes waiting}}'**
  String changesWaiting(int count);

  /// Sync indicator when the server refused or keeps failing changes; tap for details
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change failed} other{{count} changes failed}}'**
  String changesFailed(int count);

  /// Title of the sheet listing changes that failed to sync
  ///
  /// In en, this message translates to:
  /// **'Changes not saved to the server'**
  String get failedChangesTitle;

  /// Tooltip on a row saved on the phone but not yet on the server
  ///
  /// In en, this message translates to:
  /// **'Waiting to sync'**
  String get waitingToSync;

  /// Tooltip on a row the server refused or has not accepted yet
  ///
  /// In en, this message translates to:
  /// **'Not saved to the server'**
  String get syncFailed;

  /// Sign-out confirmation when changes are still waiting to sync; signing out deletes them
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change has not been sent yet. Signing out deletes it from this phone.} other{{count} changes have not been sent yet. Signing out deletes them from this phone.}}'**
  String signOutUnsentChanges(int count);

  /// Button on the sign-in and sign-up pages that signs in with a Google account
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get continueWithGoogle;

  /// Shown when Google sign-in fails on the phone, before reaching the server
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sign in with Google. Please try again.'**
  String get googleSignInFailed;

  /// Bottom tab for the credit list
  ///
  /// In en, this message translates to:
  /// **'Credit'**
  String get credit;

  /// Button and title to add an item
  ///
  /// In en, this message translates to:
  /// **'Add item'**
  String get itemAdd;

  /// Title of the edit item page
  ///
  /// In en, this message translates to:
  /// **'Edit item'**
  String get itemEdit;

  /// Label of the item name field
  ///
  /// In en, this message translates to:
  /// **'Item name'**
  String get itemName;

  /// Label of the item photo
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get itemPhoto;

  /// Section title above the price rows
  ///
  /// In en, this message translates to:
  /// **'Prices'**
  String get priceSection;

  /// Column label for the unit a price is for
  ///
  /// In en, this message translates to:
  /// **'Sold as'**
  String get priceUnit;

  /// Column label for how many units a pack holds
  ///
  /// In en, this message translates to:
  /// **'Count'**
  String get priceCount;

  /// Column label for the selling price
  ///
  /// In en, this message translates to:
  /// **'Selling price'**
  String get priceSelling;

  /// Label for the wholesale price
  ///
  /// In en, this message translates to:
  /// **'Wholesale price'**
  String get priceWholesale;

  /// Label for the cost price
  ///
  /// In en, this message translates to:
  /// **'Cost price'**
  String get priceCost;

  /// Button that adds a price row
  ///
  /// In en, this message translates to:
  /// **'Add item price'**
  String get priceAdd;

  /// Example after the add price button
  ///
  /// In en, this message translates to:
  /// **'e.g. case ×24, sack'**
  String get priceAddExample;

  /// Shown instead of a missing price, never 0
  ///
  /// In en, this message translates to:
  /// **'No price yet'**
  String get priceMissing;

  /// Hint beside the price list title in the item form
  ///
  /// In en, this message translates to:
  /// **'Tap a price to edit'**
  String get priceTapToEdit;

  /// Under the no-prices-yet card in the item form
  ///
  /// In en, this message translates to:
  /// **'You can save now and add prices later'**
  String get priceNoneYet;

  /// Title of the price sheet when adding a price
  ///
  /// In en, this message translates to:
  /// **'New price'**
  String get priceNew;

  /// Button that closes the price sheet after editing a price
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get priceDone;

  /// Primary button on the item details sheet
  ///
  /// In en, this message translates to:
  /// **'Edit price'**
  String get priceEdit;

  /// Suffix after the label of an optional field
  ///
  /// In en, this message translates to:
  /// **'(optional)'**
  String get optional;

  /// Title of the category picker
  ///
  /// In en, this message translates to:
  /// **'Choose category'**
  String get categoryChoose;

  /// Button at the bottom of the category picker
  ///
  /// In en, this message translates to:
  /// **'New category'**
  String get categoryNew;

  /// Hint under a category suggested from the item name
  ///
  /// In en, this message translates to:
  /// **'Suggested from the name · tap to change'**
  String get categorySuggested;

  /// Label of a note field
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get noteLabel;

  /// Hint in the item search field
  ///
  /// In en, this message translates to:
  /// **'Search items'**
  String get searchGoods;

  /// Hint in the customer search field
  ///
  /// In en, this message translates to:
  /// **'Search customers'**
  String get searchCustomers;

  /// Button and title to add a credit
  ///
  /// In en, this message translates to:
  /// **'Add credit'**
  String get creditAdd;

  /// Title of the edit credit page
  ///
  /// In en, this message translates to:
  /// **'Edit credit'**
  String get creditEdit;

  /// Label of the customer field on a credit
  ///
  /// In en, this message translates to:
  /// **'Customer'**
  String get creditCustomer;

  /// Button that opens the customer picker
  ///
  /// In en, this message translates to:
  /// **'Choose'**
  String get creditChoose;

  /// Section title for a credit's items
  ///
  /// In en, this message translates to:
  /// **'Items taken'**
  String get creditItems;

  /// Button that opens the item picker
  ///
  /// In en, this message translates to:
  /// **'Add from price list'**
  String get creditAddItems;

  /// Hint under an amount computed from a credit's items
  ///
  /// In en, this message translates to:
  /// **'Calculated from items'**
  String get creditAmountHint;

  /// Label of the credit's date and time field
  ///
  /// In en, this message translates to:
  /// **'Date and time taken'**
  String get creditTakenAt;

  /// Label of the optional due date
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get creditDueDate;

  /// Status of a credit not yet paid
  ///
  /// In en, this message translates to:
  /// **'Unpaid'**
  String get creditUnpaid;

  /// Status of a paid credit
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get creditPaid;

  /// Primary button on the credit details sheet
  ///
  /// In en, this message translates to:
  /// **'Mark as paid'**
  String get creditMarkPaid;

  /// Title of the summary card on the credit list
  ///
  /// In en, this message translates to:
  /// **'Total owed'**
  String get creditTotalOwed;

  /// Shown for a credit without an amount
  ///
  /// In en, this message translates to:
  /// **'No amount yet'**
  String get creditNoAmount;

  /// A customer's balance in the customer picker
  ///
  /// In en, this message translates to:
  /// **'Owes {amount}'**
  String creditOwes(Object amount);

  /// Button in the customer picker
  ///
  /// In en, this message translates to:
  /// **'Add new customer'**
  String get customerAddNew;

  /// Shown when deleting a customer who has credits
  ///
  /// In en, this message translates to:
  /// **'Can\'t delete: this customer still has credits'**
  String get customerHasCredits;

  /// Title of the item picker
  ///
  /// In en, this message translates to:
  /// **'Choose items'**
  String get pickerTitle;

  /// Footer button of the item picker
  ///
  /// In en, this message translates to:
  /// **'Add to credit'**
  String get pickerAddToCredit;

  /// Footer count in the item picker
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String pickerSelected(Object count);

  /// Empty time button of the date and time field
  ///
  /// In en, this message translates to:
  /// **'Add time'**
  String get timeAdd;

  /// Small line above the field name in the voice input sheet
  ///
  /// In en, this message translates to:
  /// **'Speaking into'**
  String get voiceSpeakingInto;

  /// Shown when voice input stopped listening; tapping starts again
  ///
  /// In en, this message translates to:
  /// **'Tap to listen again'**
  String get voiceRetry;

  /// Shown while voice input listens
  ///
  /// In en, this message translates to:
  /// **'Listening…'**
  String get voiceListening;

  /// Shown over the wave until the microphone hears
  ///
  /// In en, this message translates to:
  /// **'The microphone is starting. Wait…'**
  String get voiceStarting;

  /// Shown when the microphone is on but it has been quiet for seconds
  ///
  /// In en, this message translates to:
  /// **'I hear almost nothing. Talk closer to the phone.'**
  String get voiceTooQuiet;

  /// Shown while the words are written after stop
  ///
  /// In en, this message translates to:
  /// **'Writing…'**
  String get voiceWriting;

  /// Shown when the recording gave no words
  ///
  /// In en, this message translates to:
  /// **'No words found. Play it to check your microphone.'**
  String get voiceNoWords;

  /// Button: plays what the microphone recorded
  ///
  /// In en, this message translates to:
  /// **'Hear myself'**
  String get voiceHearMyself;

  /// Row in the settings, and the title of its sheet: the speech model on the phone
  ///
  /// In en, this message translates to:
  /// **'Khmer voice typing'**
  String get voiceModel;

  /// Asked at the first tap on a mic, and in the settings
  ///
  /// In en, this message translates to:
  /// **'Download it once, and the phone writes down Khmer speech without internet.'**
  String get voiceModelAbout;

  /// Shown when the phone has no speech engine or the microphone is refused
  ///
  /// In en, this message translates to:
  /// **'Voice input is not available on this phone'**
  String get voiceUnavailable;

  /// What was said was lost before it became words
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t turn that into words. Try again.'**
  String get voiceNotSent;

  /// Voice input sheet: the phone's speech engine has not got the picked language (often Khmer)
  ///
  /// In en, this message translates to:
  /// **'This phone can\'t listen in this language. Tap the other language.'**
  String get voiceLanguageMissing;

  /// Notebook tab's add button; opens the write page
  ///
  /// In en, this message translates to:
  /// **'Add note'**
  String get notebookAdd;

  /// Title of the full-screen page for writing a notebook note
  ///
  /// In en, this message translates to:
  /// **'Write a note'**
  String get notebookWriteTitle;

  /// Calculator button and sheet title (Add Debt amount, note page)
  ///
  /// In en, this message translates to:
  /// **'Calculator'**
  String get calculator;

  /// Calculator sheet: puts the result into the field
  ///
  /// In en, this message translates to:
  /// **'Use this number'**
  String get calculatorUse;

  /// Write page: button to pick the customer a note is about
  ///
  /// In en, this message translates to:
  /// **'Customer (optional)'**
  String get notebookCustomer;

  /// Confirms the voice transcript
  ///
  /// In en, this message translates to:
  /// **'Use this text'**
  String get voiceUse;

  /// Title of the shop settings page
  ///
  /// In en, this message translates to:
  /// **'Shop settings'**
  String get settingsTitle;

  /// Section title for which prices are on
  ///
  /// In en, this message translates to:
  /// **'Prices this shop uses'**
  String get settingsPricesUsed;

  /// Section title for currency settings
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get settingsCurrency;

  /// Label of the default currency control
  ///
  /// In en, this message translates to:
  /// **'Default currency'**
  String get settingsDefaultCurrency;

  /// Label of the exchange rate field
  ///
  /// In en, this message translates to:
  /// **'Exchange rate'**
  String get settingsRate;

  /// The exchange rate shown as dollars to riel
  ///
  /// In en, this message translates to:
  /// **'\$1 = {rate} ៛'**
  String settingsRateFormat(Object rate);

  /// Confirmation when changing the exchange rate
  ///
  /// In en, this message translates to:
  /// **'Old credits keep the rate they were made with.'**
  String get settingsRateConfirm;

  /// Tick box for showing converted prices
  ///
  /// In en, this message translates to:
  /// **'Show prices in both currencies'**
  String get settingsShowConverted;

  /// Link to manage categories and units
  ///
  /// In en, this message translates to:
  /// **'Categories and units'**
  String get settingsCategoriesUnits;

  /// Under the categories & units link
  ///
  /// In en, this message translates to:
  /// **'{count} categories'**
  String categoriesCount(Object count);

  /// Tag on a hidden category and its hide switch
  ///
  /// In en, this message translates to:
  /// **'Hidden'**
  String get categoryHidden;

  /// Units heading and add-unit chip in the category sheet
  ///
  /// In en, this message translates to:
  /// **'Units'**
  String get categoryUnits;

  /// Title of the barcode scanner and the scan buttons' tooltip
  ///
  /// In en, this message translates to:
  /// **'Scan barcode'**
  String get scanTitle;

  /// Scan result line when the barcode matches
  ///
  /// In en, this message translates to:
  /// **'Found · {code}'**
  String scanFound(Object code);

  /// Scan result line when no item has the barcode
  ///
  /// In en, this message translates to:
  /// **'Not found · {code}'**
  String scanNotFound(Object code);

  /// Under the price option the scanned barcode belongs to
  ///
  /// In en, this message translates to:
  /// **'This barcode'**
  String get scanThisBarcode;

  /// Scan result button opening the item details
  ///
  /// In en, this message translates to:
  /// **'View details'**
  String get scanDetails;

  /// Scan result button that scans again
  ///
  /// In en, this message translates to:
  /// **'Scan next'**
  String get scanNext;

  /// Scanner message when the camera is denied or fails
  ///
  /// In en, this message translates to:
  /// **'Could not open the camera'**
  String get scanCameraError;

  /// Link to invite and members
  ///
  /// In en, this message translates to:
  /// **'Members and roles'**
  String get settingsMembers;

  /// Who last changed an item or the rate
  ///
  /// In en, this message translates to:
  /// **'Last edited {date} by {name}'**
  String lastEditedBy(Object date, Object name);

  /// Name of the Cambodian riel
  ///
  /// In en, this message translates to:
  /// **'Riel'**
  String get currencyKhr;

  /// Name of the US dollar
  ///
  /// In en, this message translates to:
  /// **'Dollar'**
  String get currencyUsd;

  /// Sign-in headline
  ///
  /// In en, this message translates to:
  /// **'Welcome'**
  String get authWelcome;

  /// Sign-in subtitle
  ///
  /// In en, this message translates to:
  /// **'Sign in to see your shop\'s prices'**
  String get authWelcomeSub;

  /// Divider between Google and password sign-in
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get authOr;

  /// Label of the sign-in identifier field
  ///
  /// In en, this message translates to:
  /// **'Username or email'**
  String get authUserOrEmail;

  /// Sign-out button on the profile page
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get authSignOut;

  /// Shown when the server refuses a queued change
  ///
  /// In en, this message translates to:
  /// **'You no longer have permission to edit'**
  String get syncNoPermission;

  /// Greeting on the shop choice screen
  ///
  /// In en, this message translates to:
  /// **'Hello {name}'**
  String shopHello(Object name);

  /// Shop choice prompt
  ///
  /// In en, this message translates to:
  /// **'You\'re not in a shop yet. Choose one:'**
  String get shopNoShop;

  /// Shop choice card for family members
  ///
  /// In en, this message translates to:
  /// **'Join a shop'**
  String get shopJoin;

  /// Subtitle of the join card
  ///
  /// In en, this message translates to:
  /// **'For family members · scan a QR or type a code'**
  String get shopJoinSub;

  /// Shop choice card for owners
  ///
  /// In en, this message translates to:
  /// **'Create a new shop'**
  String get shopCreate;

  /// Subtitle of the create card
  ///
  /// In en, this message translates to:
  /// **'For shop owners'**
  String get shopCreateSub;

  /// Label of the shop name field
  ///
  /// In en, this message translates to:
  /// **'Shop name'**
  String get shopName;

  /// Label above the starter category chips
  ///
  /// In en, this message translates to:
  /// **'Starter categories'**
  String get shopStarterCats;

  /// Button that creates the shop
  ///
  /// In en, this message translates to:
  /// **'Create shop'**
  String get shopCreateBtn;

  /// Button that joins with a code
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get shopJoinBtn;

  /// Opens the shop switcher
  ///
  /// In en, this message translates to:
  /// **'Switch shop'**
  String get shopSwitch;

  /// Join screen camera hint
  ///
  /// In en, this message translates to:
  /// **'Scan the QR on the owner\'s phone'**
  String get joinScan;

  /// Label above the code boxes
  ///
  /// In en, this message translates to:
  /// **'Type the invite code'**
  String get joinCode;

  /// Join error
  ///
  /// In en, this message translates to:
  /// **'Invalid code'**
  String get joinInvalid;

  /// Join error
  ///
  /// In en, this message translates to:
  /// **'This code has expired'**
  String get joinExpired;

  /// Join error
  ///
  /// In en, this message translates to:
  /// **'This code was already used'**
  String get joinUsed;

  /// Title of the invite page
  ///
  /// In en, this message translates to:
  /// **'Invite a member'**
  String get inviteTitle;

  /// Label of the role control
  ///
  /// In en, this message translates to:
  /// **'Role for the new member'**
  String get inviteRole;

  /// Shown under the invite code
  ///
  /// In en, this message translates to:
  /// **'Expires in 24 hours'**
  String get inviteExpires;

  /// Button that opens the share sheet
  ///
  /// In en, this message translates to:
  /// **'Share code'**
  String get inviteShare;

  /// Viewer role
  ///
  /// In en, this message translates to:
  /// **'Can\'t edit prices'**
  String get roleViewer;

  /// Editor role
  ///
  /// In en, this message translates to:
  /// **'Can edit prices'**
  String get roleEditor;

  /// Owner role
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get roleOwner;

  /// Title of the members list
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get members;

  /// Label for an item's other names
  ///
  /// In en, this message translates to:
  /// **'Other names'**
  String get itemNicknames;

  /// Why other names are worth adding
  ///
  /// In en, this message translates to:
  /// **'Helps search find it'**
  String get itemNicknamesHint;

  /// Button that adds an other name
  ///
  /// In en, this message translates to:
  /// **'+ Other name'**
  String get itemAddNickname;

  /// Example after the add other name button
  ///
  /// In en, this message translates to:
  /// **'e.g. ទឹកធំ, Kulen'**
  String get itemAddNicknameExample;

  /// Error when saving an item without a name
  ///
  /// In en, this message translates to:
  /// **'Enter the item name'**
  String get itemNameMissing;

  /// Warning, not an error: saving again saves a new item
  ///
  /// In en, this message translates to:
  /// **'An item with this name already exists'**
  String get itemDuplicateName;

  /// Follows the duplicate name warning
  ///
  /// In en, this message translates to:
  /// **'or save as a new item'**
  String get itemSaveAsNew;

  /// Link that opens the other item
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get itemView;

  /// Error for a decimal in a riel price
  ///
  /// In en, this message translates to:
  /// **'Riel prices can\'t have decimals'**
  String get priceRielNoDecimals;

  /// Error for more than two decimals in a dollar price
  ///
  /// In en, this message translates to:
  /// **'Dollars take at most 2 decimals'**
  String get priceUsdTwoDecimals;

  /// Error for a price that is not a number
  ///
  /// In en, this message translates to:
  /// **'Enter a number'**
  String get priceNotNumber;

  /// Error for a pack count of 0
  ///
  /// In en, this message translates to:
  /// **'The count must be more than 0'**
  String get pricePackPositive;

  /// Error for a barcode another item in the shop uses
  ///
  /// In en, this message translates to:
  /// **'This barcode is already used by «{name}»'**
  String priceBarcodeUsed(Object name);

  /// Hint under the unit chips
  ///
  /// In en, this message translates to:
  /// **'Units for «{category}»'**
  String priceUnitsFor(Object category);

  /// Prefix inside the wholesale field of a price row
  ///
  /// In en, this message translates to:
  /// **'Wholesale'**
  String get priceWholesaleShort;

  /// Prefix inside the cost field of a price row
  ///
  /// In en, this message translates to:
  /// **'Cost'**
  String get priceCostShort;

  /// Accessible label of the remove price row button
  ///
  /// In en, this message translates to:
  /// **'Remove this price'**
  String get priceRemove;

  /// Header above the Home item list
  ///
  /// In en, this message translates to:
  /// **'{count} items'**
  String itemListHeader(Object count);

  /// Accessible label of the sort menu on Home
  ///
  /// In en, this message translates to:
  /// **'Sort items'**
  String get itemSortTooltip;

  /// Sort option and header label: by name
  ///
  /// In en, this message translates to:
  /// **'A–Z'**
  String get itemSortName;

  /// Sort option and header label: most recently added or edited first
  ///
  /// In en, this message translates to:
  /// **'Newest first'**
  String get itemSortRecent;

  /// Sort option label once A–Z is flipped: by name, last first
  ///
  /// In en, this message translates to:
  /// **'Z–A'**
  String get itemSortNameReversed;

  /// Sort option label once newest first is flipped: oldest first
  ///
  /// In en, this message translates to:
  /// **'Oldest first'**
  String get itemSortRecentReversed;

  /// Accessible label of the grid toggle
  ///
  /// In en, this message translates to:
  /// **'Show as grid'**
  String get itemListShowGrid;

  /// Accessible label of the list toggle
  ///
  /// In en, this message translates to:
  /// **'Show as list'**
  String get itemListShowList;

  /// Home list with no items
  ///
  /// In en, this message translates to:
  /// **'No items yet'**
  String get itemListEmpty;

  /// Hint in the Home search field
  ///
  /// In en, this message translates to:
  /// **'Search items'**
  String get itemSearchHint;

  /// Tooltip of the ៛ / $ toggle in a money field
  ///
  /// In en, this message translates to:
  /// **'Switch currency'**
  String get currencySwitch;

  /// Hint inside the unit field of a price row
  ///
  /// In en, this message translates to:
  /// **'e.g. bottle'**
  String get priceUnitHint;

  /// Item sheet footer line when the editor's name is unknown
  ///
  /// In en, this message translates to:
  /// **'Last edited {date}'**
  String lastEditedOn(Object date);

  /// Hint in the item name field
  ///
  /// In en, this message translates to:
  /// **'e.g. Jasmine rice'**
  String get itemNameHint;

  /// Hint in the item note field
  ///
  /// In en, this message translates to:
  /// **'Supplier, where it is kept…'**
  String get itemNoteHint;

  /// Helper text under the Item note, encouraging the seller to fill it
  ///
  /// In en, this message translates to:
  /// **'Write what only you remember, so others can serve customers too.'**
  String get itemNoteHelp;

  /// Hint in the selling price field
  ///
  /// In en, this message translates to:
  /// **'e.g. 3,000'**
  String get priceSellingHint;

  /// Hint in the narrow pack count field, after ×
  ///
  /// In en, this message translates to:
  /// **'1'**
  String get priceCountHint;

  /// Hint under the category chips in the item form
  ///
  /// In en, this message translates to:
  /// **'Pick a category to find it faster later'**
  String get categoryHint;

  /// Hint in the category picker's search field
  ///
  /// In en, this message translates to:
  /// **'Search categories'**
  String get categorySearch;

  /// Hint in the new category name field
  ///
  /// In en, this message translates to:
  /// **'e.g. Drinks'**
  String get categoryNameHint;

  /// Short wholesale label on the item details sheet
  ///
  /// In en, this message translates to:
  /// **'Wholesale'**
  String get priceWholesaleLabel;

  /// Title of the shop's price and currency settings
  ///
  /// In en, this message translates to:
  /// **'Prices & currency'**
  String get settingsPricesCurrency;

  /// Under the prices-used heading
  ///
  /// In en, this message translates to:
  /// **'Ticked prices show on every item'**
  String get settingsPricesUsedHint;

  /// Subtitle of the selling price row
  ///
  /// In en, this message translates to:
  /// **'Always on'**
  String get settingsAlwaysOn;

  /// Subtitle of the wholesale price row
  ///
  /// In en, this message translates to:
  /// **'For bulk buyers'**
  String get settingsWholesaleHint;

  /// After the rate's last-edited line
  ///
  /// In en, this message translates to:
  /// **'Old credits keep their rate'**
  String get settingsRateKeepsOld;

  /// Error for an empty or zero rate
  ///
  /// In en, this message translates to:
  /// **'The rate must be more than 0'**
  String get settingsRateInvalid;

  /// Note under shop settings for non-owners
  ///
  /// In en, this message translates to:
  /// **'Only the shop owner can change shop settings'**
  String get settingsOwnerOnly;

  /// Settings section for app options
  ///
  /// In en, this message translates to:
  /// **'App'**
  String get settingsAppSection;

  /// Settings row for light or dark mode
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// Settings row for the app language
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// After the first three prices on a Home card
  ///
  /// In en, this message translates to:
  /// **'+{count} more'**
  String itemMorePrices(Object count);

  /// Accessible label of the recently viewed pills
  ///
  /// In en, this message translates to:
  /// **'Recently viewed'**
  String get itemRecentLabel;

  /// Header above search results
  ///
  /// In en, this message translates to:
  /// **'Results {count}'**
  String itemSearchResults(Object count);

  /// Before the nickname a search matched
  ///
  /// In en, this message translates to:
  /// **'Also called:'**
  String get itemOtherName;

  /// Card under search results
  ///
  /// In en, this message translates to:
  /// **'Can\'t find the item?'**
  String get itemNotFound;

  /// Opens Add item with the searched name
  ///
  /// In en, this message translates to:
  /// **'Add “{name}”'**
  String itemAddNamed(Object name);

  /// Sign-in page title
  ///
  /// In en, this message translates to:
  /// **'Welcome'**
  String get signInWelcome;

  /// Sign-in page subtitle
  ///
  /// In en, this message translates to:
  /// **'Sign in to see your shop prices'**
  String get signInSubtitle;

  /// Label of the sign-in account field
  ///
  /// In en, this message translates to:
  /// **'Username or email'**
  String get signInUsernameOrEmail;

  /// Example in the sign-in account field
  ///
  /// In en, this message translates to:
  /// **'e.g. dara or dara@gmail.com'**
  String get signInUsernameOrEmailHint;

  /// Between the Google button and the password form
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get signInOr;

  /// Credit summary: people with an unpaid Credit
  ///
  /// In en, this message translates to:
  /// **'{count} unpaid'**
  String creditSummaryPeople(Object count);

  /// Credit summary: people whose unpaid Credit has no amount
  ///
  /// In en, this message translates to:
  /// **'{count} with no amount yet'**
  String creditSummaryUnknown(Object count);

  /// Empty Credit list
  ///
  /// In en, this message translates to:
  /// **'No credits yet'**
  String get creditListEmpty;

  /// Label of the amount box on the Credit details sheet
  ///
  /// In en, this message translates to:
  /// **'Amount due'**
  String get creditAmountDue;

  /// Edit button on the Credit details sheet
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get creditEditButton;

  /// Hint under the items heading on the Credit form
  ///
  /// In en, this message translates to:
  /// **'Pick from the price list to work out the amount automatically'**
  String get creditItemsHint;

  /// Empty due-date button on the Credit form
  ///
  /// In en, this message translates to:
  /// **'Pick a date'**
  String get creditPickDate;

  /// Placeholder of the Credit note
  ///
  /// In en, this message translates to:
  /// **'Place or other details'**
  String get creditNoteHint;

  /// Helper text under the Credit note, encouraging the seller to fill it
  ///
  /// In en, this message translates to:
  /// **'Write when they promised to pay, so you can remind them later.'**
  String get creditNoteHelp;

  /// Error when a Credit is saved without a customer
  ///
  /// In en, this message translates to:
  /// **'Choose a customer'**
  String get creditChooseCustomer;

  /// Button that makes an invite code for the chosen role
  ///
  /// In en, this message translates to:
  /// **'Make a code'**
  String get inviteGenerate;

  /// Text sent with the share sheet
  ///
  /// In en, this message translates to:
  /// **'Join my shop {shop} on Jabhouy with code {code}. It expires in 24 hours.'**
  String inviteShareText(Object shop, Object code);

  /// Snack bar after copying an invite code
  ///
  /// In en, this message translates to:
  /// **'Code copied'**
  String get inviteCopied;

  /// Hint under the invite code boxes
  ///
  /// In en, this message translates to:
  /// **'The owner finds it in Settings › Members & roles'**
  String get joinCodeHint;

  /// Join error: already a member
  ///
  /// In en, this message translates to:
  /// **'You\'re already in this shop'**
  String get joinAlreadyMember;

  /// Snack bar after joining a shop
  ///
  /// In en, this message translates to:
  /// **'You joined {shop}'**
  String joinSuccess(Object shop);

  /// Generic error on the join and members screens
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the server. Try again.'**
  String get membershipFailed;

  /// Snack bar when the phone learns the user was removed from a shop
  ///
  /// In en, this message translates to:
  /// **'You\'re no longer a member of that shop'**
  String get shopRemovedNotice;

  /// Label on the signed-in user's own row in the member list
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get memberYou;

  /// Member action: change role
  ///
  /// In en, this message translates to:
  /// **'Change to: {role}'**
  String memberSetRole(Object role);

  /// Member action: hand the shop over
  ///
  /// In en, this message translates to:
  /// **'Make owner'**
  String get memberTransfer;

  /// Confirm dialog before a transfer
  ///
  /// In en, this message translates to:
  /// **'Hand the shop to {name}? You become an editor and can no longer manage members or settings.'**
  String memberTransferConfirm(Object name);

  /// Member action: remove
  ///
  /// In en, this message translates to:
  /// **'Remove from shop'**
  String get memberRemove;

  /// Confirm dialog before removing a member
  ///
  /// In en, this message translates to:
  /// **'Remove {name}? This shop\'s data will be deleted from their phone.'**
  String memberRemoveConfirm(Object name);

  /// Notebook tab and title
  ///
  /// In en, this message translates to:
  /// **'Notebook'**
  String get notebook;

  /// Kind of a Notebook entry: a plain note
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get notebookKindNote;

  /// Kind of a Notebook entry: someone took goods on credit
  ///
  /// In en, this message translates to:
  /// **'Debt'**
  String get notebookKindDebt;

  /// Kind of a Notebook entry: a receipt or bill
  ///
  /// In en, this message translates to:
  /// **'Receipt'**
  String get notebookKindReceipt;

  /// Kind of a Notebook entry: about a supplier
  ///
  /// In en, this message translates to:
  /// **'Supplier'**
  String get notebookKindSupplier;

  /// Search box hint on the Notebook tab.
  ///
  /// In en, this message translates to:
  /// **'Search notes…'**
  String get notebookSearchHint;

  /// On the empty page when the search or a kind chip finds nothing.
  ///
  /// In en, this message translates to:
  /// **'No notes found'**
  String get notebookNoMatches;

  /// Hint in the Notebook write bar
  ///
  /// In en, this message translates to:
  /// **'Write a note…'**
  String get notebookWriteHint;

  /// Title of the sheet that saves a Notebook entry
  ///
  /// In en, this message translates to:
  /// **'Save entry'**
  String get notebookSaveTitle;

  /// Label above the kind chips in the save sheet
  ///
  /// In en, this message translates to:
  /// **'Kind'**
  String get notebookKind;

  /// Switch in the save sheet that pins the entry
  ///
  /// In en, this message translates to:
  /// **'Put on pinned pages'**
  String get notebookPinToggle;

  /// The entry time is now
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get notebookNow;

  /// Button to change the entry time
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get notebookChangeTime;

  /// Badge on a Debt entry that has no Credit yet
  ///
  /// In en, this message translates to:
  /// **'Not in Credit yet'**
  String get notebookNotTracked;

  /// Shown instead of the write bar to a viewer
  ///
  /// In en, this message translates to:
  /// **'Viewers can read the notebook but not write in it.'**
  String get notebookViewerReadOnly;

  /// Button to the older page
  ///
  /// In en, this message translates to:
  /// **'Previous page'**
  String get notebookPreviousPage;

  /// Button to the newer page
  ///
  /// In en, this message translates to:
  /// **'Next page'**
  String get notebookNextPage;

  /// Shown on the blank first page
  ///
  /// In en, this message translates to:
  /// **'Write your first note'**
  String get notebookEmpty;

  /// Page number at the top of a Notebook page
  ///
  /// In en, this message translates to:
  /// **'Page {number}'**
  String notebookPage(int number);

  /// Title of the dialog before a Notebook entry is deleted
  ///
  /// In en, this message translates to:
  /// **'Delete this note?'**
  String get notebookDeleteConfirm;

  /// Snack bar after a Notebook entry is deleted, with Undo
  ///
  /// In en, this message translates to:
  /// **'Note deleted'**
  String get notebookDeleted;

  /// Snack bar action that brings a deleted Notebook entry back
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get notebookUndo;

  /// Shown on the Notebook tab when its entries could not be read; tapping retries
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the notebook. Tap to try again.'**
  String get notebookLoadFailed;

  /// Under a note the shop has not accepted (refused or still failing).
  ///
  /// In en, this message translates to:
  /// **'Not saved yet'**
  String get notebookNotSaved;

  /// In a note's sheet when it is not saved.
  ///
  /// In en, this message translates to:
  /// **'The shop didn\'t take this note. Check you can still write here, then try again.'**
  String get notebookNotSavedHint;

  /// Button that sends a not-saved note again.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get notebookRetry;

  /// Who last changed a note someone else wrote.
  ///
  /// In en, this message translates to:
  /// **'Changed by {name}'**
  String notebookChangedBy(String name);

  /// Title of the window that changes a note's words.
  ///
  /// In en, this message translates to:
  /// **'Edit note'**
  String get notebookEditTitle;

  /// Name of the assistant: sheet title and the centre button's label for screen readers
  ///
  /// In en, this message translates to:
  /// **'Ask Jabhouy'**
  String get assistantTitle;

  /// Hint in the assistant's text field
  ///
  /// In en, this message translates to:
  /// **'Ask a price or who owes…'**
  String get assistantHint;

  /// Example chip in the assistant
  ///
  /// In en, this message translates to:
  /// **'How much is a case of water?'**
  String get assistantExamplePrice;

  /// Example chip in the assistant; Dara is a sample name
  ///
  /// In en, this message translates to:
  /// **'How much does Dara owe?'**
  String get assistantExampleOwes;

  /// Example chip in the assistant
  ///
  /// In en, this message translates to:
  /// **'Who still owes?'**
  String get assistantExampleUnpaid;

  /// Send button of the assistant
  ///
  /// In en, this message translates to:
  /// **'Ask'**
  String get assistantAsk;

  /// While the assistant works out an answer
  ///
  /// In en, this message translates to:
  /// **'Thinking…'**
  String get assistantThinking;

  /// Balance answer when nothing is unpaid
  ///
  /// In en, this message translates to:
  /// **'{name} owes nothing'**
  String assistantOwesNothing(Object name);

  /// Under a balance: the date of the oldest unpaid credit
  ///
  /// In en, this message translates to:
  /// **'Oldest unpaid: {date}'**
  String assistantOldest(Object date);

  /// Unpaid list answer when it is empty
  ///
  /// In en, this message translates to:
  /// **'Nobody owes anything'**
  String get assistantNobodyOwes;

  /// When two customers match the name said
  ///
  /// In en, this message translates to:
  /// **'Which {name}?'**
  String assistantWhichCustomer(Object name);

  /// When the item said is not in the price list
  ///
  /// In en, this message translates to:
  /// **'No item called {name}.'**
  String assistantNoItem(Object name);

  /// When the customer said is not in the list
  ///
  /// In en, this message translates to:
  /// **'No customer called {name}.'**
  String assistantNoCustomer(Object name);

  /// When the assistant's reply cannot be used
  ///
  /// In en, this message translates to:
  /// **'I didn\'t catch that. Try again.'**
  String get assistantDidntCatch;

  /// When the assistant server fails
  ///
  /// In en, this message translates to:
  /// **'Ask Jabhouy couldn\'t answer. Try again.'**
  String get assistantFailed;

  /// The assistant's computer did not answer
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach Ask Jabhouy. Check that the computer and Tailscale are on, then try again.'**
  String get assistantServerOff;

  /// The assistant refused an old sign-in
  ///
  /// In en, this message translates to:
  /// **'Sign in again, then ask.'**
  String get assistantSignInAgain;

  /// The assistant's question limit was reached
  ///
  /// In en, this message translates to:
  /// **'Too many questions. Wait a little, then ask again.'**
  String get assistantTooMany;

  /// The item is not sold in the unit asked for; its other units follow
  ///
  /// In en, this message translates to:
  /// **'No price for that unit. Its other prices:'**
  String get assistantNoUnit;

  /// Several items match
  ///
  /// In en, this message translates to:
  /// **'Which item?'**
  String get assistantWhichItem;

  /// The item has several units
  ///
  /// In en, this message translates to:
  /// **'Which unit of {name}?'**
  String assistantWhichUnit(String name);

  /// The customer has several unpaid credits
  ///
  /// In en, this message translates to:
  /// **'Which of {name}\'s credits?'**
  String assistantWhichCredit(String name);

  /// Chip that picks every credit
  ///
  /// In en, this message translates to:
  /// **'All of them'**
  String get assistantAllCredits;

  /// A note was asked for, but not its words
  ///
  /// In en, this message translates to:
  /// **'What should the note say?'**
  String get assistantMissingNote;

  /// Chip that picks the seller's own computer to write down speech, next to a chip called Google
  ///
  /// In en, this message translates to:
  /// **'My computer'**
  String get assistantMicComputer;

  /// How long the words took after stop
  ///
  /// In en, this message translates to:
  /// **'{seconds} s'**
  String assistantMicTook(String seconds);

  /// A speech model that works without internet has to be downloaded first
  ///
  /// In en, this message translates to:
  /// **'{name} is not on this phone yet.'**
  String assistantMicMissing(String name);

  /// No description provided for @assistantMicDownload.
  ///
  /// In en, this message translates to:
  /// **'Download {megabytes} MB'**
  String assistantMicDownload(int megabytes);

  /// It goes on where it stopped
  ///
  /// In en, this message translates to:
  /// **'The download stopped. Try again to go on.'**
  String get assistantMicDownloadFailed;

  /// Button, and the question before a downloaded speech model is deleted
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from this phone ({megabytes} MB)'**
  String assistantMicRemove(String name, int megabytes);

  /// The recording did not reach the seller's computer, or it could not write it down
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t turn that into words. Check that the computer and Tailscale are on, then try again.'**
  String get assistantMicComputerFailed;

  /// A price is needed to add or change an item
  ///
  /// In en, this message translates to:
  /// **'What price?'**
  String get assistantMissingPrice;

  /// A credit needs an amount or items
  ///
  /// In en, this message translates to:
  /// **'How much, or which items?'**
  String get assistantMissingAmount;

  /// The customer said is new
  ///
  /// In en, this message translates to:
  /// **'That customer isn\'t in your list yet. Add them in Credit first.'**
  String get assistantUnknownCustomer;

  /// The request is not offered, such as deleting
  ///
  /// In en, this message translates to:
  /// **'Ask Jabhouy can\'t do that. It can look up prices and who owes, and fill in a credit, a payment, a note, an item or a customer for you to check.'**
  String get assistantNotOffered;

  /// The question was about another shop
  ///
  /// In en, this message translates to:
  /// **'Ask Jabhouy only knows your own shop, so it can\'t answer about another one.'**
  String get assistantOtherShop;

  /// A viewer asked for a change
  ///
  /// In en, this message translates to:
  /// **'Your role can only look things up.'**
  String get assistantViewerOnly;

  /// Above a form the assistant filled in
  ///
  /// In en, this message translates to:
  /// **'Filled in by Ask Jabhouy. Check it before you save.'**
  String get assistantFilledIn;

  /// Items the assistant could not match
  ///
  /// In en, this message translates to:
  /// **'Not added, please choose: {items}'**
  String assistantNotAdded(String items);

  /// Above a credit form without a customer
  ///
  /// In en, this message translates to:
  /// **'{name} isn\'t in your customers. Choose or add them.'**
  String assistantChooseCustomer(String name);

  /// A price for a unit the item did not have
  ///
  /// In en, this message translates to:
  /// **'New unit: {unit}'**
  String assistantNewUnit(String unit);

  /// Opens the filled-in form
  ///
  /// In en, this message translates to:
  /// **'Check and save'**
  String get assistantOpenForm;

  /// An old price and the new one filled in
  ///
  /// In en, this message translates to:
  /// **'{what}: {before} → {after}'**
  String assistantPriceChange(String what, String before, String after);

  /// The form was closed without saving
  ///
  /// In en, this message translates to:
  /// **'Nothing was saved.'**
  String get assistantNothingSaved;

  /// After saving a filled-in form
  ///
  /// In en, this message translates to:
  /// **'Saved: {what}'**
  String assistantSaved(String what);

  /// The change was reversed
  ///
  /// In en, this message translates to:
  /// **'Undone.'**
  String get assistantUndone;

  /// Undo refused because the record changed since
  ///
  /// In en, this message translates to:
  /// **'This was changed again after you saved it, so Undo is too late.'**
  String get assistantUndoTooLate;

  /// Title of the sheet that confirms a payment
  ///
  /// In en, this message translates to:
  /// **'{name} paid these?'**
  String assistantMarkPaidTitle(String name);

  /// Sum of the credits in the payment sheet
  ///
  /// In en, this message translates to:
  /// **'Total: {amount}'**
  String assistantTotal(String amount);

  /// The proposed change is about a record the phone cannot find
  ///
  /// In en, this message translates to:
  /// **'This phone doesn\'t have that record yet, or it already changed. Refresh, then ask again.'**
  String get assistantNotOnPhone;

  /// Asks for the customer a request left out
  ///
  /// In en, this message translates to:
  /// **'Which customer?'**
  String get assistantMissingCustomer;

  /// Reply to a greeting
  ///
  /// In en, this message translates to:
  /// **'Hello! Ask me a price or who owes, or tell me what to add, change or delete.'**
  String get assistantGreeting;

  /// Reply to thanks
  ///
  /// In en, this message translates to:
  /// **'You\'re welcome.'**
  String get assistantThanks;

  /// Reply to goodbye
  ///
  /// In en, this message translates to:
  /// **'Goodbye!'**
  String get assistantBye;

  /// What the assistant can do
  ///
  /// In en, this message translates to:
  /// **'I can look up prices, who owes and your notes. I can also add, change or delete items, customers, credits and notes. You check everything before it is saved.'**
  String get assistantHelp;

  /// Opens the notes that were found
  ///
  /// In en, this message translates to:
  /// **'Show notes'**
  String get assistantShowNotes;

  /// Title when several notes fit
  ///
  /// In en, this message translates to:
  /// **'Which note?'**
  String get assistantWhichNote;

  /// No note fits what was said
  ///
  /// In en, this message translates to:
  /// **'No note about that on this phone.'**
  String get assistantNoNote;

  /// What was deleted after the seller confirmed
  ///
  /// In en, this message translates to:
  /// **'Deleted: {what}'**
  String assistantDeleted(String what);

  /// Title above the credits about to be deleted
  ///
  /// In en, this message translates to:
  /// **'Delete these credits of {name}?'**
  String assistantDeleteCreditsTitle(String name);

  /// A credit with items has no typed amount
  ///
  /// In en, this message translates to:
  /// **'You said {amount}, but this amount is the sum of its items. Change the items below.'**
  String assistantAmountFromItems(String amount);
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
      <String>['en', 'km'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'km':
      return AppLocalizationsKm();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
