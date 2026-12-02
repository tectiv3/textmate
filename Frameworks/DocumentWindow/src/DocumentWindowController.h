#import <bundles/item.h>

// Posted (object = controller) when the selected document, its file type, or the
// window’s scope attributes (SCM, project type) may have changed.
extern NSNotificationName const DocumentWindowControllerScopeContextDidChangeNotification;

@class OakDocument;
@class OakTextView;

@interface DocumentWindowController : NSResponder
@property (nonatomic) NSWindow*                                  window;

@property (nonatomic) NSUUID*                                    identifier;
@property (nonatomic) NSString*                                  defaultProjectPath;
@property (nonatomic, readonly) NSString*                        projectPath; // effectiveProjectPath
@property (nonatomic, readonly) NSString*                        untitledSavePath;

@property (nonatomic, readonly) NSArray<OakDocument*>*           documents;
@property (nonatomic, readonly) OakDocument*                     selectedDocument;
@property (nonatomic, readonly) OakTextView*                      textView;
@property (nonatomic, readonly) NSString*                        projectScopeAttributes; // Project-level subset of scopeAttributes: attr.scm.git, attr.project.cargo, project settings, …
@property (nonatomic, readonly) BOOL                             scopeAttributesPending; // YES while project attributes (attr.project.*) are being rescanned
@property (nonatomic) NSUInteger                                 selectedTabIndex;

@property (nonatomic) BOOL                                       fileBrowserVisible;
@property (nonatomic, readonly) BOOL                             keepsWindowWithoutDocuments; // file browser or terminal sessions still make the window useful
@property (nonatomic) id                                         fileBrowserHistory;
@property (nonatomic) CGFloat                                    fileBrowserWidth;

@property (nonatomic) BOOL                                       htmlOutputVisible;
@property (nonatomic) NSSize                                     htmlOutputSize;

+ (BOOL)restoreSession;
// Restores only the windows holding a document with unsaved changes (one
// with a backup), so launching without arguments loses no work.
+ (BOOL)restoreSessionWithUnsavedChangesOnly:(BOOL)unsavedOnly;
// The session projects restored by the above: those with a document backed up in sessionFolder.
+ (NSArray<NSDictionary*>*)sessionProjects:(NSArray<NSDictionary*>*)projects withUnsavedChangesInFolder:(NSString*)sessionFolder;
// Whether opening a project folder shows (@YES) or hides (@NO) the terminal
// panel. With Settings → Terminal → Show when opening a project on, it is
// shown for every project. Otherwise the project's saved state decides (also
// when it has no documents), and a folder without one leaves it as it is
// (nil): a reused window keeps its terminal. Session restore at launch does
// not use this: windows come back as they were.
+ (NSNumber*)terminalPanelVisibilityForProjectState:(NSDictionary*)project;
+ (void)disableSessionSave;
+ (void)enableSessionSave;
+ (BOOL)saveSessionIncludingUntitledDocuments:(BOOL)includeUntitled;
+ (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication*)sender;

- (void)showWindow:(id)sender;
- (void)close;

- (IBAction)newFolder:(id)sender;
- (IBAction)newDocumentInTab:(id)sender;
- (IBAction)newDocumentInDirectory:(id)sender;
- (IBAction)moveDocumentToNewWindow:(id)sender; // TODO Move to AppController
- (IBAction)mergeAllWindows:(id)sender;         // TODO Move to AppController

- (IBAction)goToRelatedFile:(id)sender;
- (IBAction)selectNextTab:(id)sender;
- (IBAction)selectPreviousTab:(id)sender;
- (IBAction)takeSelectedTabIndexFrom:(id)sender;
- (IBAction)toggleSticky:(id)sender;

- (NSPoint)positionForWindowUnderCaret;
- (void)performBundleItem:(bundles::item_ptr)anItem;
- (IBAction)toggleHTMLOutput:(id)sender;

- (IBAction)moveFocus:(id)sender;

- (IBAction)performCloseTab:(id)sender;
- (IBAction)performCloseSplit:(id)sender;
- (IBAction)performCloseWindow:(id)sender;
- (IBAction)performCloseAllTabs:(id)sender;
- (IBAction)performCloseOtherTabsXYZ:(id)sender;
- (IBAction)performCloseTabsToTheRight:(id)sender;
- (IBAction)performCloseTabsToTheLeft:(id)sender;

- (IBAction)saveDocument:(id)sender;
- (IBAction)saveDocumentAs:(id)sender;
- (IBAction)saveAllDocuments:(id)sender;
// - (IBAction)revertDocumentToSaved:(id)sender;

// =============================
// = Opening Auxiliary Windows =
// =============================

- (IBAction)orderFrontFindPanel:(id)sender;
- (IBAction)orderFrontRunCommandWindow:(id)sender;
- (IBAction)goToFile:(id)sender;

// ==================
// = OakFileBrowser =
// ==================

- (IBAction)toggleFileBrowser:(id)sender;
- (IBAction)revealFileInProject:(id)sender;
- (IBAction)goToProjectFolder:(id)sender;

- (IBAction)goBack:(id)sender;
- (IBAction)goForward:(id)sender;
- (IBAction)goToParentFolder:(id)sender;
- (IBAction)goToComputer:(id)sender;
- (IBAction)goToHome:(id)sender;
- (IBAction)goToDesktop:(id)sender;
- (IBAction)goToFavorites:(id)sender;
- (IBAction)goToSCMDataSource:(id)sender;
- (IBAction)orderFrontGoToFolder:(id)sender;

// Used by AppController
+ (instancetype)controllerForDocument:(OakDocument*)aDocument;
@end
