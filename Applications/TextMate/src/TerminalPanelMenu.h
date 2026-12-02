#import <Cocoa/Cocoa.h>

// Fills View → Terminal Panel ▸ below its fixed first item, Show/Hide
// Terminal Panel (⌃`, which opens the default): Single Terminal, the terminal
// groups that have tabs (the default ticked), and Edit Groups…. The first
// item is built with the menu, so its shortcut works before the submenu is
// ever opened. Items act on the main window through the responder chain.
@interface TerminalPanelMenu : NSObject <NSMenuDelegate>
@property (class, readonly) TerminalPanelMenu* sharedInstance;
@end
