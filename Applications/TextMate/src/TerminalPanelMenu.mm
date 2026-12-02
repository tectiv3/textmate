#import "TerminalPanelMenu.h"
#import <Preferences/TerminalGroups.h>

@implementation TerminalPanelMenu
+ (TerminalPanelMenu*)sharedInstance
{
	static TerminalPanelMenu* sharedInstance = [self new];
	return sharedInstance;
}

- (void)menuNeedsUpdate:(NSMenu*)menu
{
	while(menu.numberOfItems > 1) // keep Show/Hide Terminal Panel
		[menu removeItemAtIndex:1];

	NSDictionary* defaultGroup = TerminalDefaultGroup();
	[menu addItem:NSMenuItem.separatorItem];
	[menu addItemWithTitle:@"Single Terminal" action:@selector(openSingleTerminal:) keyEquivalent:@""].state = defaultGroup ? NSControlStateValueOff : NSControlStateValueOn;
	for(NSDictionary* group in TerminalGroups())
	{
		if(![group[kTerminalGroupTabsKey] count])
			continue;
		NSMenuItem* item = [menu addItemWithTitle:group[kTerminalGroupNameKey] action:@selector(openTerminalGroup:) keyEquivalent:@""];
		item.representedObject = group[kTerminalGroupNameKey];
		item.toolTip = [[group[kTerminalGroupTabsKey] valueForKey:kTerminalGroupTabTitleKey] componentsJoinedByString:@", "];
		if([group[kTerminalGroupNameKey] isEqualToString:defaultGroup[kTerminalGroupNameKey]])
			item.state = NSControlStateValueOn;
	}
	[menu addItem:NSMenuItem.separatorItem];
	[menu addItemWithTitle:@"Edit Groups…" action:@selector(editTerminalGroups:) keyEquivalent:@""];
}
@end
