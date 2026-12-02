#import "TerminalPanelPreferences.h"
#import "Keys.h"
#import <OakAppKit/OakUIConstructionFunctions.h>
#import <OakFoundation/OakStringListTransformer.h>
#import <MenuBuilder/MenuBuilder.h>

@implementation TerminalPanelPreferences
- (id)init
{
	if(self = [super initWithNibName:nil label:@"Terminal" image:PreferencesToolbarImage(@"terminal", @"Terminal", nil)])
	{
		[OakStringListTransformer createTransformerWithName:@"OakTerminalPanelPlacementSettingsTransformer" andObjectsArray:@[ @"left", @"right", @"bottom" ]];
		self.defaultsProperties = @{
			@"terminalPanelPlacement":           kUserDefaultsTerminalPanelPlacementKey,
			@"terminalPanelVisibleForNewProjects": kUserDefaultsTerminalPanelVisibleForNewProjectsKey,
		};
	}
	return self;
}

- (void)loadView
{
	NSPopUpButton* placementPopUp = OakCreatePopUpButton();
	MBMenu const placementMenuItems = {
		{ @"Left side",  .tag = 0 },
		{ @"Right side", .tag = 1 },
		{ @"Bottom",     .tag = 2 },
	};
	MBCreateMenu(placementMenuItems, placementPopUp.menu);

	NSButton* newProjectsCheckBox = OakCreateCheckBox(@"Show when opening a project");

	NSGridView* gridView = [NSGridView gridViewWithViews:@[
		@[ OakCreateLabel(@"Show terminal panel on:"), placementPopUp      ],
		@[ NSGridCell.emptyContentView,                newProjectsCheckBox ],
	]];
	self.view = OakSetupGridViewWithSeparators(gridView);

	[newProjectsCheckBox bind:NSValueBinding toObject:self withKeyPath:@"terminalPanelVisibleForNewProjects" options:nil];
	[placementPopUp bind:NSSelectedTagBinding toObject:self withKeyPath:@"terminalPanelPlacement" options:@{ NSValueTransformerNameBindingOption: @"OakTerminalPanelPlacementSettingsTransformer" }];
}
@end
