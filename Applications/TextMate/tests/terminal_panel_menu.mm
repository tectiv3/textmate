#import <Cocoa/Cocoa.h>
#import <Preferences/Keys.h>
#import <Preferences/TerminalGroups.h>
#import "../src/TerminalPanelMenu.h"

// View → Terminal Panel ▸: below its fixed first item (and shortcut), Single
// Terminal, the groups with tabs with the default ticked, and Edit Groups…;
// refreshing replaces only the generated items.

static int Failures = 0;
#define CHECK(expr) do { if(!(expr)) { fprintf(stderr, "%s:%d: Assertion failed: %s\n", __FILE__, __LINE__, #expr); ++Failures; } } while(false)

// For this run only: the registration domain is never saved.
static void SetSetting (NSString* key, id value)
{
	[NSUserDefaults.standardUserDefaults removeObjectForKey:key];
	[NSUserDefaults.standardUserDefaults registerDefaults:@{ key: value }];
}

static NSArray<NSString*>* Titles (NSMenu* menu)
{
	NSMutableArray* titles = [NSMutableArray array];
	for(NSMenuItem* item in menu.itemArray)
		[titles addObject:item.isSeparatorItem ? @"-" : [NSString stringWithFormat:@"%@%@", item.title, item.state == NSControlStateValueOn ? @" ✓" : @""]];
	return titles;
}

int main (int argc, char const* argv[])
{
	@autoreleasepool
	{
		NSMenu* menu = [[NSMenu alloc] initWithTitle:@"Terminal Panel"];
		NSMenuItem* toggle = [menu addItemWithTitle:@"Show Terminal Panel" action:@selector(toggleTerminalPanel:) keyEquivalent:@"`"];
		toggle.keyEquivalentModifierMask = NSEventModifierFlagControl;
		menu.delegate = TerminalPanelMenu.sharedInstance;

		// No groups: a single terminal is the default.
		SetSetting(kUserDefaultsTerminalGroupsKey, @[ ]);
		SetSetting(kUserDefaultsTerminalDefaultGroupKey, @"");
		[menu.delegate menuNeedsUpdate:menu];
		CHECK([Titles(menu) isEqual:(@[ @"Show Terminal Panel", @"-", @"Single Terminal ✓", @"-", @"Edit Groups…" ])]);

		// Groups with tabs are listed, the default ticked; one without tabs is not.
		SetSetting(kUserDefaultsTerminalGroupsKey, @[
			@{ @"name": @"Web dev", @"tabs": @[ @{ @"title": @"Server", @"command": @"npm run dev" }, @{ @"title": @"Claude", @"command": @"tm-claude" } ] },
			@{ @"name": @"Empty", @"tabs": @[ ] },
			@{ @"name": @"Agents", @"tabs": @[ @{ @"title": @"", @"command": @"tm-codex" } ] },
		]);
		SetSetting(kUserDefaultsTerminalDefaultGroupKey, @"Web dev");
		[menu.delegate menuNeedsUpdate:menu];
		[menu.delegate menuNeedsUpdate:menu]; // refreshing twice changes nothing
		CHECK([Titles(menu) isEqual:(@[ @"Show Terminal Panel", @"-", @"Single Terminal", @"Web dev ✓", @"Agents", @"-", @"Edit Groups…" ])]);
		CHECK(menu.itemArray[0] == toggle && [toggle.keyEquivalent isEqualToString:@"`"] && toggle.keyEquivalentModifierMask == NSEventModifierFlagControl);
		CHECK(menu.itemArray[2].action == @selector(openSingleTerminal:));
		CHECK(menu.itemArray[3].action == @selector(openTerminalGroup:) && [menu.itemArray[3].representedObject isEqualToString:@"Web dev"]);
		CHECK([menu.itemArray[3].toolTip isEqualToString:@"Server, Claude"]);
		CHECK(menu.itemArray[6].action == @selector(editTerminalGroups:));

		// A default whose group is gone ticks Single Terminal.
		SetSetting(kUserDefaultsTerminalDefaultGroupKey, @"Gone");
		[menu.delegate menuNeedsUpdate:menu];
		CHECK([Titles(menu)[2] isEqualToString:@"Single Terminal ✓"]);

		if(Failures)
			fprintf(stderr, "terminal-panel-menu: %d assertion(s) failed\n", Failures);
		else
			fprintf(stdout, "terminal-panel-menu: all checks passed\n");
		return Failures ? 1 : 0;
	}
}
