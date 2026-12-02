#import <Cocoa/Cocoa.h>
#import "../src/DocumentWindowController.h"
#import "../src/TerminalPanelViewController.h"
#include <sys/xattr.h>
#import <objc/message.h>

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
