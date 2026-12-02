#import "../src/TerminalGroups.h"
#import "../src/Keys.h"

void test_terminal_groups_keep_only_valid_entries ()
{
	OAK_ASSERT_EQ(TerminalGroupsFromValue(nil).count, 0);
	OAK_ASSERT_EQ(TerminalGroupsFromValue(@"not a list").count, 0);
	NSArray* groups = TerminalGroupsFromValue(@[
		@{ @"name": @"  Web dev ", @"tabs": @[ @{ @"title": @"Server", @"command": @"npm run dev" }, @{ @"command": @"tm-claude" }, @"junk", @{ @"title": @3 } ] },
		@{ @"name": @"Web dev", @"tabs": @[ ] },  // the name is taken
		@{ @"name": @"   ", @"tabs": @[ ] },       // no name
		@{ @"tabs": @[ ] },
		@"junk",
		@{ @"name": @"Empty" },                    // no tabs yet
	]);
	OAK_ASSERT_EQ(groups.count, 2);
	OAK_ASSERT([groups[0] isEqual:(@{ @"name": @"Web dev", @"tabs": @[
		@{ @"title": @"Server", @"command": @"npm run dev" },
		@{ @"title": @"", @"command": @"tm-claude" },
		@{ @"title": @"", @"command": @"" },
	] })]);
	OAK_ASSERT([groups[1] isEqual:(@{ @"name": @"Empty", @"tabs": @[ ] })]);
	OAK_ASSERT(TerminalGroupNamed(groups, @"Web dev") == groups[0]);
	OAK_ASSERT(TerminalGroupNamed(groups, @"Missing") == nil);
}

void test_terminal_default_group_falls_back_to_a_single_terminal ()
{
	// On the main queue: other tests change these settings too, and tests run in parallel.
	dispatch_sync(dispatch_get_main_queue(), ^{
		NSUserDefaults* defaults = NSUserDefaults.standardUserDefaults;
		id previousGroups  = [defaults objectForKey:kUserDefaultsTerminalGroupsKey];
		id previousDefault = [defaults objectForKey:kUserDefaultsTerminalDefaultGroupKey];
		[defaults setObject:@[ @{ @"name": @"Web dev", @"tabs": @[ @{ @"title": @"Server", @"command": @"npm run dev" } ] }, @{ @"name": @"Empty", @"tabs": @[ ] } ] forKey:kUserDefaultsTerminalGroupsKey];

		[defaults setObject:@"Web dev" forKey:kUserDefaultsTerminalDefaultGroupKey];
		OAK_ASSERT([TerminalDefaultGroup()[@"name"] isEqualToString:@"Web dev"]);
		[defaults setObject:@"Gone" forKey:kUserDefaultsTerminalDefaultGroupKey];
		OAK_ASSERT(TerminalDefaultGroup() == nil);
		[defaults setObject:@"Empty" forKey:kUserDefaultsTerminalDefaultGroupKey]; // nothing to open
		OAK_ASSERT(TerminalDefaultGroup() == nil);
		[defaults removeObjectForKey:kUserDefaultsTerminalDefaultGroupKey];
		OAK_ASSERT(TerminalDefaultGroup() == nil);

		for(NSArray* pair in @[ @[ kUserDefaultsTerminalGroupsKey, previousGroups ?: NSNull.null ], @[ kUserDefaultsTerminalDefaultGroupKey, previousDefault ?: NSNull.null ] ])
		{
			if(pair[1] == NSNull.null)
					[defaults removeObjectForKey:pair[0]];
			else	[defaults setObject:pair[1] forKey:pair[0]];
		}
	});
}

// The Settings editor, as its buttons and table cells drive it: groups and
// their tabs are saved as they change, and the default follows a renamed
// group and falls back to a single terminal when its group is removed.
void test_terminal_groups_editor_saves_and_keeps_the_default ()
{
	dispatch_sync(dispatch_get_main_queue(), ^{ // as the other tests changing these settings
		NSUserDefaults* defaults = NSUserDefaults.standardUserDefaults;
		id previousGroups  = [defaults objectForKey:kUserDefaultsTerminalGroupsKey];
		id previousDefault = [defaults objectForKey:kUserDefaultsTerminalDefaultGroupKey];
		[defaults removeObjectForKey:kUserDefaultsTerminalGroupsKey];
		[defaults removeObjectForKey:kUserDefaultsTerminalDefaultGroupKey];
		[NSApplication sharedApplication];
		id pane = [[NSClassFromString(@"TerminalPanelPreferences") alloc] init];
		(void)[pane view];
		NSTableView* groupsTable = [pane valueForKey:@"groupsTableView"];
		NSTableView* tabsTable   = [pane valueForKey:@"tabsTableView"];
		id<NSTableViewDataSource> source = pane;
		NSTableColumn* nameColumn    = groupsTable.tableColumns[0];
		NSTableColumn* titleColumn   = tabsTable.tableColumns[0];
		NSTableColumn* commandColumn = tabsTable.tableColumns[1];

		[pane performSelector:@selector(addGroup:) withObject:nil];
		[pane performSelector:@selector(addGroup:) withObject:nil];
		OAK_ASSERT([[TerminalGroups() valueForKey:@"name"] isEqual:(@[ @"New Group", @"New Group 2" ])]);
		[groupsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
		[source tableView:groupsTable setObjectValue:@"  Web dev " forTableColumn:nameColumn row:0];
		[source tableView:groupsTable setObjectValue:@"Web dev" forTableColumn:nameColumn row:1]; // taken
		[source tableView:groupsTable setObjectValue:@"   " forTableColumn:nameColumn row:1];     // blank
		OAK_ASSERT([[TerminalGroups() valueForKey:@"name"] isEqual:(@[ @"Web dev", @"New Group 2" ])]);

		// A new group has one shell tab; set its command and add a second.
		[source tableView:tabsTable setObjectValue:@"Server" forTableColumn:titleColumn row:0];
		[source tableView:tabsTable setObjectValue:@"npm run dev" forTableColumn:commandColumn row:0];
		[tabsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
		[pane performSelector:@selector(addTab:) withObject:nil];
		[source tableView:tabsTable setObjectValue:@"tm-claude" forTableColumn:commandColumn row:1];
		OAK_ASSERT([TerminalGroupNamed(TerminalGroups(), @"Web dev")[@"tabs"] isEqual:(@[
			@{ @"title": @"Server", @"command": @"npm run dev" },
			@{ @"title": @"", @"command": @"tm-claude" },
		])]);

		// The default follows a rename and is cleared with its group.
		[defaults setObject:@"Web dev" forKey:kUserDefaultsTerminalDefaultGroupKey];
		[source tableView:groupsTable setObjectValue:@"Frontend" forTableColumn:nameColumn row:0];
		OAK_ASSERT([[defaults stringForKey:kUserDefaultsTerminalDefaultGroupKey] isEqualToString:@"Frontend"]);
		OAK_ASSERT([TerminalDefaultGroup()[@"name"] isEqualToString:@"Frontend"]);
		[groupsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
		[pane performSelector:@selector(removeGroup:) withObject:nil];
		OAK_ASSERT([defaults stringForKey:kUserDefaultsTerminalDefaultGroupKey] == nil);
		OAK_ASSERT([[TerminalGroups() valueForKey:@"name"] isEqual:(@[ @"New Group 2" ])]);

		for(NSArray* pair in @[ @[ kUserDefaultsTerminalGroupsKey, previousGroups ?: NSNull.null ], @[ kUserDefaultsTerminalDefaultGroupKey, previousDefault ?: NSNull.null ] ])
		{
			if(pair[1] == NSNull.null)
					[defaults removeObjectForKey:pair[0]];
			else	[defaults setObject:pair[1] forKey:pair[0]];
		}
	});
}
