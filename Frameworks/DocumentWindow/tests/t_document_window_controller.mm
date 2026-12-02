#import <Cocoa/Cocoa.h>
#import "../src/DocumentWindowController.h"
#import "../src/TerminalPanelViewController.h"
#include <sys/xattr.h>
#import <objc/message.h>
#import <document/OakDocumentController.h>

// Sets a setting for this run only: in the registration domain, which is never
// saved, after removing a saved value that would hide it. A test that aborts
// (an assertion on the main queue ends the process) leaves nothing behind.
static void SetTestSetting (NSString* key, id value)
{
	[NSUserDefaults.standardUserDefaults removeObjectForKey:key];
	[NSUserDefaults.standardUserDefaults registerDefaults:@{ key: value }];
}

// Settings → Terminal: one edge for every window, open or restored; the
// position older versions saved per window is ignored.
void test_terminal_panel_position_follows_the_setting ()
{
	NSUserDefaults* defaults = NSUserDefaults.standardUserDefaults;
	id previous = [defaults objectForKey:kUserDefaultsTerminalPanelPlacementKey];
	__block DocumentWindowController* open;
	dispatch_sync(dispatch_get_main_queue(), ^{
		[NSApplication sharedApplication];
		[DocumentWindowController disableSessionSave];
		[defaults setObject:@"bottom" forKey:kUserDefaultsTerminalPanelPlacementKey];
		open = [[DocumentWindowController alloc] init];
	});
	TerminalPanelViewController* panel = [open valueForKey:@"terminalPanelController"];

	[defaults setObject:@"left" forKey:kUserDefaultsTerminalPanelPlacementKey];
	__block NSString* position;
	for(int i = 0; i < 100; ++i) // windows hear of the change on the main queue
	{
		dispatch_sync(dispatch_get_main_queue(), ^{ position = panel.panelPosition; });
		if([position isEqualToString:@"left"])
			break;
		usleep(20000);
	}
	OAK_ASSERT([position isEqualToString:@"left"]);

	dispatch_sync(dispatch_get_main_queue(), ^{
		DocumentWindowController* restored = [[DocumentWindowController alloc] init];
		// Private: restoring a project as a saved session does.
		((void(*)(id, SEL, NSDictionary*, BOOL))objc_msgSend)(restored, @selector(setupControllerForProject:skipMissingFiles:), @{ @"terminalPanelPosition": @"right" }, YES);
		TerminalPanelViewController* restoredPanel = [restored valueForKey:@"terminalPanelController"];
		OAK_ASSERT([restoredPanel.panelPosition isEqualToString:@"left"]);
		NSDictionary* session = ((NSDictionary*(*)(id, SEL, BOOL))objc_msgSend)(restored, @selector(sessionInfoIncludingUntitledDocuments:), YES);
		OAK_ASSERT(session[@"terminalPanelPosition"] == nil);
		[restored close];
		[open close];
		if(previous)
				[defaults setObject:previous forKey:kUserDefaultsTerminalPanelPlacementKey];
		else	[defaults removeObjectForKey:kUserDefaultsTerminalPanelPlacementKey];
		[DocumentWindowController enableSessionSave];
	});
}

void test_window_without_documents_is_kept_for_file_browser_or_terminal ()
{
	dispatch_sync(dispatch_get_main_queue(), ^{
		@autoreleasepool
		{
			[NSApplication sharedApplication];
			[DocumentWindowController disableSessionSave];
			DocumentWindowController* controller = [[DocumentWindowController alloc] init];
			OAK_ASSERT(!controller.keepsWindowWithoutDocuments);

			controller.fileBrowserVisible = YES;
			OAK_ASSERT(controller.keepsWindowWithoutDocuments);
			// Enabling the file browser in a window that was never laid out aborted when the project layout was pinned to a frame.
			OAK_ASSERT(![[controller valueForKey:@"layoutView"] translatesAutoresizingMaskIntoConstraints]);
			controller.fileBrowserVisible = NO;
			OAK_ASSERT(!controller.keepsWindowWithoutDocuments);

			TerminalPanelViewController* panel = [controller valueForKey:@"terminalPanelController"];
			panel.terminalShellPath      = @"/bin/sh";
			panel.terminalShellArguments = @[ ];
			[panel startTerminal];
			if(panel.hasTerminal) // built without the Swift terminal component
			{
				OAK_ASSERT(controller.keepsWindowWithoutDocuments);
				[panel stopTerminal];
				OAK_ASSERT(!controller.keepsWindowWithoutDocuments);
			}
			[DocumentWindowController enableSessionSave];
		}
	});
}

// Settings → Terminal → Show when opening a project: a folder opens with the
// terminal panel when on, without it when off.
void test_new_project_shows_terminal_panel_when_set ()
{
	for(NSNumber* setting in @[ @YES, @NO ])
	{
		char pattern[] = "/tmp/textmate-new-project-XXXXXX";
		OAK_ASSERT(mkdtemp(pattern) != nullptr);
		NSString* folder = [@(pattern) stringByResolvingSymlinksInPath];
		dispatch_sync(dispatch_get_main_queue(), ^{
			[NSApplication sharedApplication];
			[DocumentWindowController disableSessionSave];
			SetTestSetting(kUserDefaultsTerminalPanelVisibleForNewProjectsKey, setting);
			[OakDocumentController.sharedInstance showFileBrowserAtPath:folder];
			DocumentWindowController* opened = nil;
			for(NSWindow* window in NSApp.windows)
			{
				DocumentWindowController* controller = (DocumentWindowController*)window.delegate;
				if([controller isKindOfClass:DocumentWindowController.class] && [controller.defaultProjectPath.lastPathComponent isEqualToString:folder.lastPathComponent]) // unique; /tmp is /private/tmp
					opened = controller;
			}
			OAK_ASSERT(opened != nil);
			TerminalPanelViewController* panel = [opened valueForKey:@"terminalPanelController"];
			OAK_ASSERT_EQ(panel.panelVisible, setting.boolValue);
			[panel stopTerminal];
			[opened close];
			[DocumentWindowController enableSessionSave];
		});
		[NSFileManager.defaultManager removeItemAtPath:folder error:nil];
	}
	dispatch_sync(dispatch_get_main_queue(), ^{ SetTestSetting(kUserDefaultsTerminalPanelVisibleForNewProjectsKey, @NO); });
}

// With the setting on, every opened project shows the panel, whatever its
// saved state. With it off, a project opened before keeps its own visibility
// (also when saved without documents), and a folder without saved state
// leaves a reused window's panel as it is.
void test_saved_project_state_decides_terminal_panel_visibility ()
{
	// On the main queue: other tests change these settings too, and tests run in parallel.
	dispatch_sync(dispatch_get_main_queue(), ^{
		NSDictionary* hidden    = @{ @"documents": @[ ], @"terminalPanelVisible": @NO };
		NSDictionary* showing   = @{ @"documents": @[ ], @"terminalPanelVisible": @YES };
		NSDictionary* withFiles = @{ @"documents": @[ @{ @"path": @"/tmp/x" } ], @"terminalPanelVisible": @NO };
		NSDictionary* older     = @{ @"documents": @[ ] }; // saved before the panel existed

		SetTestSetting(kUserDefaultsTerminalPanelVisibleForNewProjectsKey, @YES);
		for(NSDictionary* project in @[ hidden, showing, withFiles, older ])
			OAK_ASSERT([[DocumentWindowController terminalPanelVisibilityForProjectState:project] isEqual:@YES]);
		OAK_ASSERT([[DocumentWindowController terminalPanelVisibilityForProjectState:nil] isEqual:@YES]);

		SetTestSetting(kUserDefaultsTerminalPanelVisibleForNewProjectsKey, @NO);
		OAK_ASSERT([[DocumentWindowController terminalPanelVisibilityForProjectState:hidden] isEqual:@NO]);
		OAK_ASSERT([[DocumentWindowController terminalPanelVisibilityForProjectState:showing] isEqual:@YES]);
		OAK_ASSERT([[DocumentWindowController terminalPanelVisibilityForProjectState:withFiles] isEqual:@NO]);
		OAK_ASSERT([[DocumentWindowController terminalPanelVisibilityForProjectState:older] isEqual:@NO]);
		OAK_ASSERT([DocumentWindowController terminalPanelVisibilityForProjectState:nil] == nil);

		// A reused window whose panel shows hides it for a project saved hidden.
		[NSApplication sharedApplication];
		DocumentWindowController* reused = [[DocumentWindowController alloc] init];
		TerminalPanelViewController* panel = [reused valueForKey:@"terminalPanelController"];
		panel.panelVisible = YES;
		((void(*)(id, SEL, BOOL))objc_msgSend)(reused, @selector(setTerminalPanelVisibleForOpenedProject:), NO);
		OAK_ASSERT(!panel.panelVisible);
		[reused close];

	});
}

// Terminal groups: from the menu, a group's tabs open after any existing
// ones; on a first start, the default group opens instead of one shell, and a
// default whose group is gone falls back to one shell.
void test_terminal_groups_open_their_tabs ()
{
	dispatch_sync(dispatch_get_main_queue(), ^{ // as the other tests changing these settings
		SetTestSetting(kUserDefaultsTerminalGroupsKey, @[ @{ @"name": @"Dev", @"tabs": @[ @{ @"title": @"Server", @"command": @"sleep 30" }, @{ @"title": @"Shell", @"command": @"" } ] } ]);
		SetTestSetting(kUserDefaultsTerminalDefaultGroupKey, @"");
		[NSApplication sharedApplication];
		[DocumentWindowController disableSessionSave];
		auto makePanel = ^(DocumentWindowController* controller){
			TerminalPanelViewController* panel = [controller valueForKey:@"terminalPanelController"];
			panel.terminalShellPath      = @"/bin/sh";
			panel.terminalShellArguments = @[ ];
			return panel;
		};
		NSMenuItem* dev = [[NSMenuItem alloc] initWithTitle:@"Dev" action:@selector(openTerminalGroup:) keyEquivalent:@""];
		dev.representedObject = @"Dev";

		// From the menu, on a window without a terminal: just the group's tabs.
		DocumentWindowController* window = [[DocumentWindowController alloc] init];
		TerminalPanelViewController* panel = makePanel(window);
		[window performSelector:@selector(openTerminalGroup:) withObject:dev];
		if(panel.hasTerminal) // built with the Swift terminal component
		{
			OAK_ASSERT(panel.panelVisible);
			OAK_ASSERT_EQ(panel.terminalSessionIdentifiers.count, 2);
			[window performSelector:@selector(openTerminalGroup:) withObject:dev]; // after the existing ones
			OAK_ASSERT_EQ(panel.terminalSessionIdentifiers.count, 4);

			// The menu's actions go up the responder chain from the focus, often in the panel: nothing
			// there may answer them before the window (the panel controller once took openTerminalGroup:
			// with the menu item as a group, and crashed).
			NSView* focus = panel.view;
			while(focus.subviews.count)
				focus = focus.subviews.lastObject;
			for(NSResponder* responder = focus; responder && responder != window.window; responder = responder.nextResponder)
			{
				for(NSString* action in @[ @"openTerminalGroup:", @"openSingleTerminal:", @"editTerminalGroups:" ])
					OAK_ASSERT(![responder respondsToSelector:NSSelectorFromString(action)]);
			}
			OAK_ASSERT(![panel respondsToSelector:@selector(openTerminalGroup:)]);
			[panel stopTerminal];

			// View → Terminal Panel ▸ Single Terminal: one more shell each time.
			DocumentWindowController* single = [[DocumentWindowController alloc] init];
			TerminalPanelViewController* singlePanel = makePanel(single);
			[single performSelector:@selector(openSingleTerminal:) withObject:nil];
			OAK_ASSERT(singlePanel.panelVisible);
			OAK_ASSERT_EQ(singlePanel.terminalSessionIdentifiers.count, 1);
			[single performSelector:@selector(openSingleTerminal:) withObject:nil];
			OAK_ASSERT_EQ(singlePanel.terminalSessionIdentifiers.count, 2);
			[singlePanel stopTerminal];
			[single close];

			// A first start opens the default group; one that is gone, one shell.
			SetTestSetting(kUserDefaultsTerminalDefaultGroupKey, @"Dev");
			DocumentWindowController* withDefault = [[DocumentWindowController alloc] init];
			TerminalPanelViewController* defaultPanel = makePanel(withDefault);
			[defaultPanel startTerminal];
			OAK_ASSERT_EQ(defaultPanel.terminalSessionIdentifiers.count, 2);
			[defaultPanel stopTerminal];
			[withDefault close];

			SetTestSetting(kUserDefaultsTerminalDefaultGroupKey, @"Gone");
			DocumentWindowController* fallback = [[DocumentWindowController alloc] init];
			TerminalPanelViewController* fallbackPanel = makePanel(fallback);
			[fallbackPanel startTerminal];
			OAK_ASSERT_EQ(fallbackPanel.terminalSessionIdentifiers.count, 1);
			[fallbackPanel stopTerminal];
			[fallback close];
		}
		[window close];
		[DocumentWindowController enableSessionSave];
		SetTestSetting(kUserDefaultsTerminalGroupsKey, @[ ]); // no groups, no default: as other tests expect
		SetTestSetting(kUserDefaultsTerminalDefaultGroupKey, @"");
	});
}

void test_launch_restores_only_projects_with_unsaved_changes ()
{
	@autoreleasepool
	{
		NSString* folder = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
		[NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];

		NSString* backedUp = NSUUID.UUID.UUIDString;
		NSString* backup = [folder stringByAppendingPathComponent:@"untitled"];
		[@"unsaved text" writeToFile:backup atomically:NO encoding:NSUTF8StringEncoding error:nil];
		char const* value = backedUp.UTF8String;
		OAK_ASSERT_EQ(setxattr(backup.fileSystemRepresentation, "com.macromates.backup.identifier", value, strlen(value), 0, 0), 0);
		[@"no identifier" writeToFile:[folder stringByAppendingPathComponent:@"stray"] atomically:NO encoding:NSUTF8StringEncoding error:nil];

		NSDictionary* unsaved  = @{ @"projectPath": @"/unsaved", @"documents": @[ @{ @"path": @"/unsaved/a.txt" }, @{ @"identifier": backedUp.lowercaseString } ] };
		NSDictionary* empty    = @{ @"projectPath": @"/empty",   @"documents": @[ @{ @"identifier": NSUUID.UUID.UUIDString } ] };
		NSDictionary* saved    = @{ @"projectPath": @"/saved",   @"documents": @[ @{ @"path": @"/saved/b.txt" } ] };
		NSDictionary* nothing  = @{ @"projectPath": @"/nothing" };

		NSArray* restored = [DocumentWindowController sessionProjects:@[ empty, unsaved, saved, nothing ] withUnsavedChangesInFolder:folder];
		OAK_ASSERT([restored isEqual:@[ unsaved ]]);
		OAK_ASSERT_EQ([DocumentWindowController sessionProjects:@[ unsaved ] withUnsavedChangesInFolder:[folder stringByAppendingPathComponent:@"missing"]].count, 0);

		[NSFileManager.defaultManager removeItemAtPath:folder error:nil];
	}
}
