// =======
// = API =
// =======

void RegisterDefaults ();

// =========
// = Files =
// =========

extern NSString* const kUserDefaultsDisableSessionRestoreKey;
extern NSString* const kUserDefaultsDisableNewDocumentAtStartupKey;
extern NSString* const kUserDefaultsDisableNewDocumentAtReactivationKey;
extern NSString* const kUserDefaultsShowFavoritesInsteadOfUntitledKey;

// ============
// = Projects =
// ============

extern NSString* const kUserDefaultsFoldersOnTopKey;
extern NSString* const kUserDefaultsShowFileExtensionsKey;
extern NSString* const kUserDefaultsInitialFileBrowserURLKey;
extern NSString* const kUserDefaultsFileBrowserPlacementKey;
extern NSString* const kUserDefaultsFileBrowserSingleClickToOpenKey;
extern NSString* const kUserDefaultsFileBrowserOpenAnimationDisabled;
extern NSString* const kUserDefaultsFileBrowserStyleKey;
extern NSString* const kUserDefaultsHTMLOutputPlacementKey;
extern NSString* const kUserDefaultsDisableFileBrowserWindowResizeKey;
extern NSString* const kUserDefaultsAutoRevealFileKey;
extern NSString* const kUserDefaultsAllowExpandingLinksKey;
extern NSString* const kUserDefaultsAllowExpandingPackagesKey;
extern NSString* const kUserDefaultsDisableTabReorderingKey;
extern NSString* const kUserDefaultsDisableTabAutoCloseKey;
extern NSString* const kUserDefaultsDisableTabBarCollapsingKey;

// ===========
// = Bundles =
// ===========

extern NSString* const kUserDefaultsShowContextualBundleMenusKey; // Promote bundles matching the current project/file to the main menu bar

// =============
// = Variables =
// =============

extern NSString* const kUserDefaultsEnvironmentVariablesKey;

// ============
// = Terminal =
// ============

// The edge of every window the terminal panel docks to: left, right, or bottom (default).
extern NSString* const kUserDefaultsTerminalPanelPlacementKey;
// Opening a project folder shows the terminal panel, whatever its saved state (default NO).
extern NSString* const kUserDefaultsTerminalPanelVisibleForNewProjectsKey;
// Terminal groups (see TerminalGroups.h) and the name of the one an empty
// panel opens with; empty or unknown for a single terminal.
extern NSString* const kUserDefaultsTerminalGroupsKey;
extern NSString* const kUserDefaultsTerminalDefaultGroupKey;

// ================
// = Command Line =
// ================

extern NSString* const kUserDefaultsMateInstallPathKey;
extern NSString* const kUserDefaultsMateInstallVersionKey;

extern NSString* const kUserDefaultsDisableRMateServerKey;
extern NSString* const kUserDefaultsRMateServerListenKey;
extern NSString* const kUserDefaultsRMateServerPortKey;

extern NSString* const kRMateServerListenLocalhost;
extern NSString* const kRMateServerListenRemote;

// ================
// = Registration =
// ================

extern NSString* const kUserDefaultsLicenseOwnerKey;

// ==============
// = Appearance =
// ==============

extern NSString* const kUserDefaultsDisableAntiAliasKey;
extern NSString* const kUserDefaultsLineNumbersKey;
extern NSString* const kUserDefaultsLineNumberScaleFactorKey;
extern NSString* const kUserDefaultsLineNumberFontNameKey;

// =======
// = LSP =
// =======

extern NSString* const kUserDefaultsLSPShowInlineDiagnosticsKey;

// ==============
// = Formatters =
// ==============

extern NSString* const kUserDefaultsFormatterConfigurationsKey;

// =========
// = Other =
// =========

extern NSString* const kUserDefaultsFolderSearchFollowLinksKey;

// ============
// = Advanced =
// ============

// Editor
extern NSString* const kUserDefaultsDisableTypingPairsKey;
extern NSString* const kUserDefaultsFontSmoothingKey;
extern NSString* const kUserDefaultsHideStatusBarKey;

// Tabs
extern NSString* const kUserDefaultsTabItemMinWidthKey;
extern NSString* const kUserDefaultsTabItemMaxWidthKey;

// Find
extern NSString* const kUserDefaultsKeepSearchResultsOnDoubleClick;
extern NSString* const kUserDefaultsAlwaysFindInDocument;

// File Browser
extern NSString* const kUserDefaultsDisableFolderStateRestore;

// Bundles
extern NSString* const kUserDefaultsDisableBundleSuggestionsKey;
extern NSString* const kUserDefaultsGrammarsToNeverSuggestKey;
