#import "TerminalPanelPreferences.h"
#import "Keys.h"
#import "TerminalGroups.h"
#import <OakAppKit/OakUIConstructionFunctions.h>
#import <OakFoundation/OakStringListTransformer.h>
#import <MenuBuilder/MenuBuilder.h>

@interface TerminalPanelPreferences () <NSTableViewDelegate, NSTableViewDataSource>
{
	NSPopUpButton* _defaultGroupPopUp;
	NSMutableArray<NSMutableDictionary*>* _groups; // as stored: name and tabs
}
@property (nonatomic, readwrite) NSTableView* groupsTableView;
@property (nonatomic, readwrite) NSTableView* tabsTableView;
@property (nonatomic) BOOL canRemoveGroup;
@property (nonatomic) BOOL canEditTabs;
@property (nonatomic) BOOL canRemoveTab;
@end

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
		_groups = [NSMutableArray array];
		for(NSDictionary* group in TerminalGroups())
			[_groups addObject:[@{ kTerminalGroupNameKey: group[kTerminalGroupNameKey], kTerminalGroupTabsKey: [group[kTerminalGroupTabsKey] mutableCopy] } mutableCopy]];
	}
	return self;
}

static NSTableView* CreateTableView (NSArray<NSArray<NSString*>*>* columns, id owner)
{
	NSTableView* tableView = [[NSTableView alloc] initWithFrame:NSZeroRect];
	tableView.allowsColumnReordering  = NO;
	tableView.columnAutoresizingStyle = NSTableViewLastColumnOnlyAutoresizingStyle;
	tableView.delegate                = owner;
	tableView.dataSource              = owner;
	for(NSArray<NSString*>* column in columns) // identifier, title, width
	{
		NSTableColumn* tableColumn = [[NSTableColumn alloc] initWithIdentifier:column[0]];
		tableColumn.title = column[1];
		tableColumn.width = column[2].doubleValue;
		tableColumn.editable = YES;
		[tableView addTableColumn:tableColumn];
	}
	return tableView;
}

// A table with + and − below it.
static NSView* CreateTableEditor (NSTableView* tableView, NSButton* addButton, NSButton* removeButton, CGFloat width)
{
	NSScrollView* scrollView = [[NSScrollView alloc] initWithFrame:NSZeroRect];
	scrollView.hasVerticalScroller = YES;
	scrollView.autohidesScrollers  = YES;
	scrollView.borderType          = NSBezelBorder;
	scrollView.documentView        = tableView;
	for(NSButton* button in @[ addButton, removeButton ])
		button.bezelStyle = NSBezelStyleSmallSquare;

	NSView* view = [[NSView alloc] initWithFrame:NSZeroRect];
	NSDictionary* views = @{ @"scrollView": scrollView, @"add": addButton, @"remove": removeButton };
	OakAddAutoLayoutViewsToSuperview(views.allValues, view);
	[view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|[scrollView(==width)]|" options:0 metrics:@{ @"width": @(width) } views:views]];
	[view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|[add(==20)]-(-1)-[remove(==add)]-(>=0)-|" options:NSLayoutFormatAlignAllTop|NSLayoutFormatAlignAllBottom metrics:nil views:views]];
	[view addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"V:|[scrollView(==160)]-8-[add(==19)]|" options:0 metrics:nil views:views]];
	return view;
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
	_defaultGroupPopUp = OakCreatePopUpButton();
	_defaultGroupPopUp.target = self;
	_defaultGroupPopUp.action = @selector(takeDefaultGroupFrom:);

	// Both fit the settings grid's 400 pt column.
	self.groupsTableView = CreateTableView(@[ @[ kTerminalGroupNameKey, @"Group", @"110" ] ], self);
	self.tabsTableView   = CreateTableView(@[ @[ kTerminalGroupTabTitleKey, @"Tab Title", @"90" ], @[ kTerminalGroupTabCommandKey, @"Command", @"160" ] ], self);
	self.tabsTableView.tableColumns[1].headerToolTip = @"Runs through your login shell; the tab closes when it exits. Leave it empty for a plain shell.";

	NSButton* addGroup  = [NSButton buttonWithImage:[NSImage imageNamed:NSImageNameAddTemplate] target:self action:@selector(addGroup:)];
	NSButton* removeGroup = [NSButton buttonWithImage:[NSImage imageNamed:NSImageNameRemoveTemplate] target:self action:@selector(removeGroup:)];
	NSButton* addTab    = [NSButton buttonWithImage:[NSImage imageNamed:NSImageNameAddTemplate] target:self action:@selector(addTab:)];
	NSButton* removeTab = [NSButton buttonWithImage:[NSImage imageNamed:NSImageNameRemoveTemplate] target:self action:@selector(removeTab:)];

	NSStackView* editors = [NSStackView stackViewWithViews:@[
		CreateTableEditor(self.groupsTableView, addGroup, removeGroup, 120),
		CreateTableEditor(self.tabsTableView, addTab, removeTab, 268),
	]];
	editors.alignment = NSLayoutAttributeTop;
	editors.spacing   = 12;

	NSGridView* gridView = [NSGridView gridViewWithViews:@[
		@[ OakCreateLabel(@"Show terminal panel on:"), placementPopUp      ],
		@[ NSGridCell.emptyContentView,                newProjectsCheckBox ],
		@[ ],
		@[ OakCreateLabel(@"Open panel with:"),        _defaultGroupPopUp  ],
		@[ OakCreateLabel(@"Terminal groups:"),        editors             ],
	]];
	[_defaultGroupPopUp.widthAnchor constraintEqualToAnchor:placementPopUp.widthAnchor].active = YES;
	self.view = OakSetupGridViewWithSeparators(gridView, { 2 });

	[newProjectsCheckBox bind:NSValueBinding toObject:self withKeyPath:@"terminalPanelVisibleForNewProjects" options:nil];
	[placementPopUp bind:NSSelectedTagBinding toObject:self withKeyPath:@"terminalPanelPlacement" options:@{ NSValueTransformerNameBindingOption: @"OakTerminalPanelPlacementSettingsTransformer" }];
	[removeGroup bind:NSEnabledBinding toObject:self withKeyPath:@"canRemoveGroup" options:nil];
	[addTab bind:NSEnabledBinding toObject:self withKeyPath:@"canEditTabs" options:nil];
	[removeTab bind:NSEnabledBinding toObject:self withKeyPath:@"canRemoveTab" options:nil];

	[self updateDefaultGroupPopUp];
	[self updateButtons];
}

// ==========
// = Saving =
// ==========

- (NSString*)defaultGroupName
{
	return [NSUserDefaults.standardUserDefaults stringForKey:kUserDefaultsTerminalDefaultGroupKey];
}

- (void)setDefaultGroupName:(NSString*)name
{
	if(name.length)
			[NSUserDefaults.standardUserDefaults setObject:name forKey:kUserDefaultsTerminalDefaultGroupKey];
	else	[NSUserDefaults.standardUserDefaults removeObjectForKey:kUserDefaultsTerminalDefaultGroupKey];
}

- (void)saveGroups
{
	[NSUserDefaults.standardUserDefaults setObject:_groups forKey:kUserDefaultsTerminalGroupsKey];
	[self updateDefaultGroupPopUp];
}

- (void)updateDefaultGroupPopUp
{
	[_defaultGroupPopUp removeAllItems];
	[_defaultGroupPopUp addItemWithTitle:@"Single terminal"];
	[_defaultGroupPopUp.menu addItem:NSMenuItem.separatorItem];
	for(NSDictionary* group in _groups)
	{
		[_defaultGroupPopUp addItemWithTitle:group[kTerminalGroupNameKey]];
		_defaultGroupPopUp.lastItem.representedObject = group[kTerminalGroupNameKey];
	}
	if(_defaultGroupPopUp.numberOfItems == 2)
		[_defaultGroupPopUp removeItemAtIndex:1]; // no separator without groups
	NSInteger index = self.defaultGroupName ? [_defaultGroupPopUp indexOfItemWithRepresentedObject:self.defaultGroupName] : -1;
	[_defaultGroupPopUp selectItemAtIndex:MAX(index, 0)];
}

- (IBAction)takeDefaultGroupFrom:(NSPopUpButton*)sender
{
	self.defaultGroupName = sender.selectedItem.representedObject;
}

- (void)updateButtons
{
	NSInteger group = self.groupsTableView.selectedRow;
	self.canRemoveGroup = group != -1;
	self.canEditTabs    = group != -1;
	self.canRemoveTab   = group != -1 && self.tabsTableView.selectedRow != -1;
}

- (NSMutableArray<NSDictionary*>*)selectedTabs
{
	NSInteger group = self.groupsTableView.selectedRow;
	return group != -1 && group < (NSInteger)_groups.count ? _groups[group][kTerminalGroupTabsKey] : nil;
}

// ===========
// = Editing =
// ===========

- (NSString*)unusedGroupName
{
	NSString* name = @"New Group";
	for(NSUInteger i = 2; TerminalGroupNamed(_groups, name); ++i)
		name = [NSString stringWithFormat:@"New Group %lu", i];
	return name;
}

- (IBAction)addGroup:(id)sender
{
	[self.view.window makeFirstResponder:nil]; // ends an edit in progress
	[_groups addObject:[@{ kTerminalGroupNameKey: self.unusedGroupName, kTerminalGroupTabsKey: [@[ @{ kTerminalGroupTabTitleKey: @"Shell", kTerminalGroupTabCommandKey: @"" } ] mutableCopy] } mutableCopy]];
	[self saveGroups];
	[self.groupsTableView reloadData];
	[self.groupsTableView selectRowIndexes:[NSIndexSet indexSetWithIndex:_groups.count - 1] byExtendingSelection:NO];
	if(self.groupsTableView.window)
		[self.groupsTableView editColumn:0 row:_groups.count - 1 withEvent:nil select:YES];
}

- (IBAction)removeGroup:(id)sender
{
	NSInteger row = self.groupsTableView.selectedRow;
	if(row == -1)
		return;
	[self.groupsTableView abortEditing];
	if([_groups[row][kTerminalGroupNameKey] isEqualToString:self.defaultGroupName])
		self.defaultGroupName = nil; // back to a single terminal
	[_groups removeObjectAtIndex:row];
	[self saveGroups];
	[self.groupsTableView reloadData];
	[self.tabsTableView reloadData];
	[self updateButtons];
}

- (IBAction)addTab:(id)sender
{
	NSMutableArray* tabs = self.selectedTabs;
	if(!tabs)
		return;
	[self.view.window makeFirstResponder:nil];
	NSInteger row = self.tabsTableView.selectedRow != -1 ? self.tabsTableView.selectedRow + 1 : tabs.count;
	[tabs insertObject:@{ kTerminalGroupTabTitleKey: @"", kTerminalGroupTabCommandKey: @"" } atIndex:row];
	[self saveGroups];
	[self.tabsTableView reloadData];
	[self.tabsTableView selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
	if(self.tabsTableView.window)
		[self.tabsTableView editColumn:0 row:row withEvent:nil select:YES];
}

- (IBAction)removeTab:(id)sender
{
	NSMutableArray* tabs = self.selectedTabs;
	NSInteger row = self.tabsTableView.selectedRow;
	if(!tabs || row == -1)
		return;
	[self.tabsTableView abortEditing];
	[tabs removeObjectAtIndex:row];
	[self saveGroups];
	[self.tabsTableView reloadData];
	[self updateButtons];
}

// ========================
// = NSTableView Delegate =
// ========================

- (void)tableViewSelectionDidChange:(NSNotification*)aNotification
{
	if(aNotification.object == self.groupsTableView)
		[self.tabsTableView reloadData];
	[self updateButtons];
}

// ==========================
// = NSTableView DataSource =
// ==========================

- (NSInteger)numberOfRowsInTableView:(NSTableView*)aTableView
{
	return aTableView == self.groupsTableView ? _groups.count : self.selectedTabs.count;
}

- (id)tableView:(NSTableView*)aTableView objectValueForTableColumn:(NSTableColumn*)aTableColumn row:(NSInteger)rowIndex
{
	NSArray* rows = aTableView == self.groupsTableView ? _groups : self.selectedTabs;
	return rowIndex < (NSInteger)rows.count ? rows[rowIndex][aTableColumn.identifier] : nil;
}

- (void)tableView:(NSTableView*)aTableView setObjectValue:(id)anObject forTableColumn:(NSTableColumn*)aTableColumn row:(NSInteger)rowIndex
{
	NSString* value = [anObject isKindOfClass:NSString.class] ? anObject : @"";
	if(aTableView == self.groupsTableView)
	{
		// A group's name is its key (for the default and the menus): not blank, not taken.
		NSString* name = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
		NSString* old  = _groups[rowIndex][kTerminalGroupNameKey];
		if(!name.length || [name isEqualToString:old] || TerminalGroupNamed(_groups, name))
			return NSBeep();
		_groups[rowIndex][kTerminalGroupNameKey] = name;
		if([old isEqualToString:self.defaultGroupName])
			self.defaultGroupName = name;
	}
	else
	{
		NSMutableArray* tabs = self.selectedTabs;
		if(rowIndex >= (NSInteger)tabs.count)
			return;
		NSMutableDictionary* tab = [tabs[rowIndex] mutableCopy];
		tab[aTableColumn.identifier] = value;
		tabs[rowIndex] = tab;
	}
	[self saveGroups];
}
@end
