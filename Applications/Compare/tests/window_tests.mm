#import <Cocoa/Cocoa.h>
#include <dlfcn.h>
#import <Preferences/Keys.h>
#import <OakTabBarView/OakTabBarView.h>
#import "../src/CompareWindowController.h"
#import "../src/compare_tree.h"
#import "../src/compare_colors.h"
#import "../src/CompareDiffView.h"
#import "compare_fixture.h"
#import "syntax_fixture.h"
#import "../src/compare_menu.h"
#import "../src/CompareSettings.h"
#import "../src/CompareChooser.h"
#import "../src/CompareLanguage.h"

// Drives the real CompareWindowController over the shared fixture. Failures
// print `file:line: Assertion failed: …` and make the process exit non-zero.
// Set COMPARE_SNAPSHOT_DIR to also write light and dark PNG snapshots.

@interface CompareTreeStrip : NSView
- (BOOL)hasArrowForRow:(NSInteger)row toRight:(BOOL)toRight;
- (void)clickRow:(NSInteger)row toRight:(BOOL)toRight;
- (BOOL)clickAtPoint:(NSPoint)point;
- (NSRect)arrowRectForRow:(NSInteger)row toRight:(BOOL)toRight;
- (NSRect)rowsArea;
@end

@interface CompareWindowController (Testing)
- (NSOutlineView*)outlineViewForLeftSide:(BOOL)left;
- (void)setFilter:(NSInteger)filter;
- (IBAction)expandAllFolders:(id)sender;
- (IBAction)editInTextMate:(id)sender;
- (void)menuNeedsUpdate:(NSMenu*)menu;
- (IBAction)collapseAllFolders:(id)sender;
- (void)takeDisplayModeFrom:(NSMenuItem*)sender;
- (void)toggleIgnoredFilesFromMenu:(id)sender;
- (CompareDiffView*)selectedDiffView;
- (NSUInteger)tabCount;
- (NSUInteger)selectedTabIndex;
- (void)selectTabAtIndex:(NSUInteger)index;
- (void)closeTabAtIndex:(NSUInteger)index;
- (void)openSelectedFiles:(id)sender;
- (void)closeTab:(id)sender;
- (NSString*)tabBarView:(id)tabBar titleForIndex:(NSUInteger)index;
- (BOOL)tabBarView:(id)tabBar isClosableAtIndex:(NSUInteger)index;
- (void)trashClickedEntries:(NSMenuItem*)sender;
- (void)searchChanged:(NSSearchField*)sender;
- (IBAction)swapSides:(id)sender;
- (BOOL)isShowingLoading;
- (IBAction)findPreviousInComparison:(id)sender;
- (void)updateLoadingProgress;
- (BOOL)tabBarView:(id)tabBar isEditedAtIndex:(NSUInteger)index;
@end

static int Failures = 0;
#define CHECK(expr) do { if(!(expr)) { fprintf(stderr, "%s:%d: Assertion failed: %s\n", __FILE__, __LINE__, #expr); ++Failures; } } while(false)

static BOOL WaitUntil (BOOL (^condition)())
{
	NSDate* deadline = [NSDate dateWithTimeIntervalSinceNow:30];
	while(!condition() && deadline.timeIntervalSinceNow > 0)
		[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
	return condition();
}

static BOOL Loaded (CompareWindowController* controller)
{
	NSTextField* summary = [controller valueForKey:@"_summaryLabel"];
	return [controller valueForKey:@"_root"] && ![summary.stringValue isEqualToString:@"Comparing…"];
}

static CompareWindowController* Open (compare_fixture_t const& fixture, NSString* focus)
{
	CompareWindowController* controller = [[CompareWindowController alloc] initWithLeftPath:fixture.left rightPath:fixture.right focus:focus];
	[controller.window setFrame:NSMakeRect(100, 100, 900, 320) display:NO];
	[controller showWindow:nil];
	CHECK(WaitUntil(^{ return Loaded(controller); }));
	[controller.window layoutIfNeeded];
	return controller;
}

static NSInteger RowFor (NSOutlineView* outlineView, NSString* relativePath)
{
	for(NSInteger row = 0; row < outlineView.numberOfRows; ++row)
	{
		if([((CompareNode*)[outlineView itemAtRow:row]).relativePath isEqualToString:relativePath])
			return row;
	}
	return -1;
}

static NSArray<NSString*>* TopLevelNames (NSOutlineView* outlineView)
{
	NSMutableArray* names = [NSMutableArray array];
	for(NSInteger row = 0; row < outlineView.numberOfRows; ++row)
	{
		if([outlineView levelForRow:row] == 0)
			[names addObject:((CompareNode*)[outlineView itemAtRow:row]).name];
	}
	return names;
}

static NSColor* TintAt (NSOutlineView* outlineView, NSString* relativePath)
{
	NSInteger row = RowFor(outlineView, relativePath);
	return row == -1 ? nil : [[outlineView rowViewAtRow:row makeIfNecessary:YES] valueForKey:@"tintColor"];
}

static NSColor* TextColorAt (NSOutlineView* outlineView, NSString* relativePath)
{
	NSInteger row = RowFor(outlineView, relativePath);
	return row == -1 ? nil : ((NSTableCellView*)[outlineView viewAtColumn:0 row:row makeIfNecessary:YES]).textField.textColor;
}

static BOOL Aligned (CompareWindowController* controller)
{
	NSOutlineView* left  = [controller outlineViewForLeftSide:YES];
	NSOutlineView* right = [controller outlineViewForLeftSide:NO];
	if(left.numberOfRows != right.numberOfRows)
		return NO;
	for(NSInteger row = 0; row < left.numberOfRows; ++row)
	{
		if([left itemAtRow:row] != [right itemAtRow:row])
			return NO;
	}
	return YES;
}

static void SelectFilter (CompareWindowController* controller, NSInteger filter)
{
	[controller setFilter:filter];
	[controller.window layoutIfNeeded];
}

// Draws the content view into a PNG for looking at by hand. The rendering
// checks below use real window pixels instead.
static void Snapshot (NSWindowController* controller, NSString* name)
{
	NSString* directory = NSProcessInfo.processInfo.environment[@"COMPARE_SNAPSHOT_DIR"];
	if(!directory.length)
		return;
	for(NSAppearanceName appearance in @[ NSAppearanceNameAqua, NSAppearanceNameDarkAqua ])
	{
		controller.window.appearance = [NSAppearance appearanceNamed:appearance];
		NSView* view = controller.window.contentView;
		[view layoutSubtreeIfNeeded];
		[view displayIfNeeded];
		NSBitmapImageRep* bitmap = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
		// The window background is not part of the content view's drawing.
		[NSGraphicsContext saveGraphicsState];
		NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
		[controller.window.effectiveAppearance performAsCurrentDrawingAppearance:^{
			[NSColor.windowBackgroundColor setFill];
			NSRectFill(view.bounds);
		}];
		[NSGraphicsContext restoreGraphicsState];
		[view cacheDisplayInRect:view.bounds toBitmapImageRep:bitmap];
		NSString* file = [NSString stringWithFormat:@"%@-%@.png", name, appearance == NSAppearanceNameAqua ? @"light" : @"dark"];
		[[bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{ }] writeToFile:[directory stringByAppendingPathComponent:file] atomically:YES];
	}
	controller.window.appearance = nil;
}

// ==================
// = Rendered pixels =
// ==================

// The window as the window server shows it. Snapshots of the view hierarchy
// miss what covers it (a view drawing outside its bounds once blanked most of
// the window), so these checks read real pixels. An app may capture its own
// windows; CGWindowListCreateImage is looked up at run time because newer SDKs
// mark it unavailable. Returns nil when capturing is not possible.
static NSBitmapImageRep* RenderedWindow (NSWindow* window)
{
	typedef CGImageRef (*capture_t)(CGRect, uint32_t, uint32_t, uint32_t);
	static capture_t capture = (capture_t)dlsym(RTLD_DEFAULT, "CGWindowListCreateImage");
	if(!capture)
		return nil;
	[window orderFrontRegardless];
	[window displayIfNeeded];
	for(NSDate* until = [NSDate dateWithTimeIntervalSinceNow:0.5]; until.timeIntervalSinceNow > 0; )
		[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
	CGImageRef image = capture(CGRectNull, 1 << 3 /* this window */, (uint32_t)window.windowNumber, 1 << 0 /* without the shadow */);
	if(!image)
		return nil;
	NSBitmapImageRep* rep = [[NSBitmapImageRep alloc] initWithCGImage:image];
	CGImageRelease(image);
	return rep;
}

// The colour at the centre of `rect` (in `view`'s coordinates), in the captured window.
static NSColor* PixelAt (NSBitmapImageRep* rendered, NSView* view, NSRect rect)
{
	NSWindow* window = view.window;
	NSPoint center = [view convertPoint:NSMakePoint(NSMidX(rect), NSMidY(rect)) toView:nil];
	CGFloat scale = rendered.pixelsWide / NSWidth(window.frame);
	NSInteger x = (NSInteger)(center.x * scale);
	NSInteger y = (NSInteger)((NSHeight(window.frame) - center.y) * scale); // image rows start at the top
	return [[rendered colorAtX:x y:y] colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
}

static BOOL SameColor (NSColor* lhs, NSColor* rhs)
{
	return lhs && rhs && fabs(lhs.redComponent - rhs.redComponent) < 0.03 && fabs(lhs.greenComponent - rhs.greenComponent) < 0.03 && fabs(lhs.blueComponent - rhs.blueComponent) < 0.03;
}

static BOOL White (NSColor* color)
{
	return color && color.redComponent > 0.97 && color.greenComponent > 0.97 && color.blueComponent > 0.97;
}

static void TestChangedFilter (compare_fixture_t const& fixture)
{
	CompareWindowController* controller = Open(fixture, nil);
	NSOutlineView* left  = [controller outlineViewForLeftSide:YES];
	NSOutlineView* right = [controller outlineViewForLeftSide:NO];

	NSTextField* summary = [controller valueForKey:@"_summaryLabel"];
	CHECK([summary.stringValue isEqualToString:@"5 modified · 2 only on the left · 1 only on the right · 1 changed type"]);
	CHECK([controller.window.title isEqualToString:@"main ⇄ feature"]);

	NSArray* names = TopLevelNames(left);
	CHECK([names isEqual:(@[ @"deep", @"kind", @"newdir", @"gone.txt", @"grown.txt", @"left-only.txt", @"link", @"multi.txt", @"same-size.txt" ])]);
	CHECK(Aligned(controller));

	// A new comparison opens the folders above changed files, on both sides;
	// folders that are differences themselves stay collapsed.
	CHECK(RowFor(left, @"deep/a/b.txt") != -1 && RowFor(right, @"deep/a/b.txt") != -1);
	CHECK(RowFor(left, @"deep/a/b.txt") == RowFor(right, @"deep/a/b.txt"));
	CHECK(RowFor(left, @"newdir") != -1 && RowFor(left, @"newdir/x.txt") == -1); // only on the right
	CHECK(RowFor(left, @"kind") != -1 && RowFor(left, @"kind/inner.txt") == -1);  // a file on the left
	[left collapseItem:nil collapseChildren:YES];

	// Expanding on one side expands the other.
	[left expandItem:[left itemAtRow:RowFor(left, @"deep")] expandChildren:YES];
	CHECK([right isItemExpanded:[right itemAtRow:RowFor(right, @"deep/a")]]);
	CHECK(Aligned(controller));
	CHECK(RowFor(left, @"deep/a/b.txt") != -1);
	CHECK(RowFor(left, @"deep/a/c.txt") == -1); // identical, hidden
	[right expandItem:[right itemAtRow:RowFor(right, @"kind")]];
	[right expandItem:[right itemAtRow:RowFor(right, @"newdir")]];
	CHECK([left isItemExpanded:[left itemAtRow:RowFor(left, @"newdir")]]);
	CHECK(Aligned(controller));

	// Background tints per side.
	CHECK(TintAt(left, @"grown.txt") == compare::modified_color());
	CHECK(TintAt(right, @"grown.txt") == compare::modified_color());
	// A folder on both sides is not itself a difference: default background,
	// with a dot because something inside it differs.
	CHECK(TintAt(left, @"deep") == nil && TintAt(right, @"deep") == nil);
	CHECK([[[left rowViewAtRow:RowFor(left, @"deep") makeIfNecessary:YES] valueForKey:@"marker"] boolValue]);
	CHECK(![[[left rowViewAtRow:RowFor(left, @"grown.txt") makeIfNecessary:YES] valueForKey:@"marker"] boolValue]);
	CHECK(![[[left rowViewAtRow:RowFor(left, @"newdir") makeIfNecessary:YES] valueForKey:@"marker"] boolValue]); // one-sided: tinted instead
	CHECK(TintAt(left, @"left-only.txt") == compare::added_color());
	CHECK(TintAt(right, @"left-only.txt") == compare::placeholder_color());
	CHECK(TintAt(left, @"newdir/x.txt") == compare::placeholder_color());
	CHECK(TintAt(right, @"newdir/x.txt") == compare::added_color());
	CHECK(TintAt(left, @"kind") == compare::type_changed_color());
	CHECK(TintAt(right, @"kind") == compare::type_changed_color());

	// Placeholders are dimmed; present entries are not.
	CHECK([TextColorAt(right, @"left-only.txt") isEqual:NSColor.tertiaryLabelColor]);
	CHECK([TextColorAt(left, @"left-only.txt") isEqual:NSColor.labelColor]);
	CHECK([TextColorAt(left, @"newdir") isEqual:NSColor.tertiaryLabelColor]);

	// Selection and scrolling follow the other side.
	NSInteger row = RowFor(right, @"grown.txt");
	[right selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
	CHECK(left.selectedRow == row);
	NSClipView* leftClip  = left.enclosingScrollView.contentView;
	NSClipView* rightClip = right.enclosingScrollView.contentView;
	[leftClip scrollToPoint:NSMakePoint(0, 30)];
	CHECK(leftClip.bounds.origin.y > 0);
	CHECK(rightClip.bounds.origin.y == leftClip.bounds.origin.y);

	Snapshot(controller, @"changed");

	// Collapsing follows too.
	[left collapseItem:[left itemAtRow:RowFor(left, @"deep")]];
	CHECK(![right isItemExpanded:[right itemAtRow:RowFor(right, @"deep")]]);
	CHECK(Aligned(controller));

	// All shows identical entries without a tint; expansion is kept.
	SelectFilter(controller, 3);
	CHECK(RowFor(left, @"same.txt") != -1);
	CHECK(TintAt(left, @"same.txt") == nil);
	CHECK(TintAt(right, @"é.txt") == nil);
	CHECK([left isItemExpanded:[left itemAtRow:RowFor(left, @"newdir")]]);
	CHECK(Aligned(controller));
	Snapshot(controller, @"all");

	// Left Only keeps only entries missing on the right, and what contains them.
	SelectFilter(controller, 1);
	CHECK([TopLevelNames(left) isEqual:(@[ @"gone.txt", @"left-only.txt" ])]);
	CHECK(Aligned(controller));

	SelectFilter(controller, 2);
	CHECK([TopLevelNames(left) isEqual:(@[ @"kind", @"newdir" ])]);
	CHECK(Aligned(controller));

	// The View menu chooses the display mode, with the current one checked.
	NSMenuItem* modes[4];
	for(NSInteger mode = 0; mode < 4; ++mode)
	{
		modes[mode] = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(takeDisplayModeFrom:) keyEquivalent:@""];
		modes[mode].tag = mode;
	}
	[controller takeDisplayModeFrom:modes[3]];
	CHECK(RowFor(left, @"same.txt") != -1); // identical files are shown
	for(NSInteger mode = 0; mode < 4; ++mode)
	{
		[controller validateMenuItem:modes[mode]];
		CHECK(modes[mode].state == (mode == 3 ? NSControlStateValueOn : NSControlStateValueOff));
	}
	[controller takeDisplayModeFrom:modes[0]];
	CHECK(RowFor(left, @"same.txt") == -1);
	[controller validateMenuItem:modes[0]];
	CHECK(modes[0].state == NSControlStateValueOn);
	// The window has no display-mode or ignored-files controls of its own.
	for(NSView* view in [[controller valueForKey:@"_summaryLabel"] superview].subviews)
	{
		CHECK(![view isKindOfClass:NSSegmentedControl.class]);
		CHECK(!([view isKindOfClass:NSButton.class] && [[(NSButton*)view title] isEqualToString:@"Ignored Files"]));
	}
	SelectFilter(controller, 2);

	[controller close];
}

// Selects `relativePath` in the left tree, opens it as a tab (the double-click
// action) and waits for the contents to load.
static CompareDiffView* Show (CompareWindowController* controller, NSString* relativePath)
{
	NSOutlineView* left = [controller outlineViewForLeftSide:YES];
	NSInteger row = RowFor(left, relativePath);
	CHECK(row != -1);
	[left selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
	[controller selectTabAtIndex:0];
	[NSApp sendAction:left.doubleAction to:left.target from:left];
	CompareDiffView* diffView = controller.selectedDiffView;
	CHECK(diffView != nil);
	CHECK(WaitUntil(^{ return (BOOL)!diffView.loading; }));
	[controller.window layoutIfNeeded];
	return diffView;
}

static id AttributeAt (NSTextView* textView, NSAttributedStringKey name, NSUInteger index)
{
	NSTextStorage* storage = textView.textStorage;
	return index < storage.length ? [storage attribute:name atIndex:index effectiveRange:nullptr] : nil;
}

static void TestFileTabs (compare_fixture_t const& fixture)
{
	CompareWindowController* controller = Open(fixture, nil);
	[controller.window setFrame:NSMakeRect(100, 100, 1000, 700) display:NO];
	[controller.window layoutIfNeeded];
	NSOutlineView* left = [controller outlineViewForLeftSide:YES];

	// Both trees are on screen, also after showing a file tab: the same
	// modified row has the same tint on both sides.
	controller.window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
	if(NSBitmapImageRep* rendered = RenderedWindow(controller.window))
	{
		NSOutlineView* right = [controller outlineViewForLeftSide:NO];
		NSInteger row = RowFor(left, @"grown.txt");
		NSRect leftRow = [left rectOfRow:row], rightRow = [right rectOfRow:row];
		leftRow.size.width = rightRow.size.width = 8; // the row's leading edge, away from text
		NSColor* leftColor  = PixelAt(rendered, left, leftRow);
		NSColor* rightColor = PixelAt(rendered, right, rightRow);
		CHECK(SameColor(leftColor, rightColor));
		CHECK(!White(leftColor));

		// A placeholder (left-only.txt has no file on the right) is hatched:
		// along the row there are stripe pixels and pixels between stripes.
		NSRect placeholder = [right rectOfRow:RowFor(right, @"left-only.txt")];
		NSColor* first = PixelAt(rendered, right, NSMakeRect(NSMinX(placeholder) + 2, NSMidY(placeholder), 0, 0));
		BOOL varies = NO;
		for(CGFloat x = NSMinX(placeholder) + 3; x < NSMinX(placeholder) + 20 && !varies; x += 1)
			varies = !SameColor(first, PixelAt(rendered, right, NSMakeRect(x, NSMidY(placeholder), 0, 0)));
		CHECK(varies);
		// A modified row is a flat tint.
		NSColor* flat = PixelAt(rendered, left, NSMakeRect(NSMinX(leftRow) + 2, NSMidY(leftRow), 0, 0));
		BOOL uniform = YES;
		for(CGFloat x = NSMinX(leftRow) + 3; x < NSMinX(leftRow) + 20 && uniform; x += 1)
			uniform = SameColor(flat, PixelAt(rendered, left, NSMakeRect(x, NSMidY(leftRow), 0, 0)));
		CHECK(uniform);
	}
	else
	{
		fprintf(stderr, "compare-window: window capture unavailable, rendering checks skipped\n");
	}

	// Only the tree tab to begin with; it shows the trees.
	CHECK(controller.tabCount == 1);
	CHECK(controller.selectedDiffView == nil);
	CHECK([[controller tabBarView:nil titleForIndex:0] isEqualToString:@"Files"]);
	CHECK(left.window == controller.window);

	// Opening a modified file adds and selects its tab.
	CompareDiffView* diff = Show(controller, @"grown.txt");
	CHECK(controller.tabCount == 2 && controller.selectedTabIndex == 1);
	CHECK([[controller tabBarView:nil titleForIndex:1] isEqualToString:@"grown.txt"]);
	CHECK(left.window == nil); // the trees are not shown behind the file tab
	CHECK(diff.message == nil);
	CHECK([diff.leftTextView.string isEqualToString:@"short\n"]);
	CHECK([diff.rightTextView.string isEqualToString:@"much longer contents\n"]);
	CHECK(AttributeAt(diff.leftTextView, CompareLineTintAttributeName, 0) == compare::modified_color());
	CHECK(AttributeAt(diff.rightTextView, CompareLineTintAttributeName, 0) == compare::modified_color());
	CHECK(diff.changeCount == 1 && diff.currentChange == 0);
	CHECK([diff.statusText hasPrefix:@"1 change · 1 line modified"]);
	if(NSBitmapImageRep* rendered = RenderedWindow(controller.window))
	{
		// The changed line's tint, past the end of the text on both sides.
		NSRect leftLine  = NSMakeRect(NSMaxX(diff.leftTextView.visibleRect) - 20, 4, 4, 4);
		NSRect rightLine = NSMakeRect(NSMaxX(diff.rightTextView.visibleRect) - 20, 4, 4, 4);
		NSColor* leftColor  = PixelAt(rendered, diff.leftTextView, leftLine);
		NSColor* rightColor = PixelAt(rendered, diff.rightTextView, rightLine);
		CHECK(!White(leftColor) && SameColor(leftColor, rightColor));
		// Back on the Files tab, the trees are drawn again.
		[controller selectTabAtIndex:0];
		if(NSBitmapImageRep* trees = RenderedWindow(controller.window))
		{
			NSRect row = [left rectOfRow:RowFor(left, @"grown.txt")];
			row.size.width = 8;
			CHECK(!White(PixelAt(trees, left, row)));
		}
		[controller selectTabAtIndex:1];
	}

	// Opening it again selects the existing tab.
	CHECK(Show(controller, @"grown.txt") == diff);
	CHECK(controller.tabCount == 2);

	// The differing part of a changed line gets a stronger tint.
	diff = Show(controller, @"same-size.txt");
	CHECK(controller.tabCount == 3);
	CHECK(AttributeAt(diff.leftTextView, NSBackgroundColorAttributeName, 0) == compare::changed_text_color());
	CHECK(AttributeAt(diff.leftTextView, NSBackgroundColorAttributeName, 4) == nil); // the newline

	// Two separate changes: navigation moves between them.
	diff = Show(controller, @"multi.txt");
	CHECK(diff.changeCount == 2);
	CHECK(diff.currentChange == 0);
	CHECK([diff.leftTextView.string componentsSeparatedByString:@"\n"].count == 21);
	CHECK(AttributeAt(diff.leftTextView, CompareLineTintAttributeName, 0) == nil);
	// The line-number gutter carries the row tints too: line 3 changed, line 1 not.
	if(NSBitmapImageRep* rendered = RenderedWindow(controller.window))
	{
		NSTextView* text = diff.leftTextView;
		NSView* ruler = text.enclosingScrollView.verticalRulerView;
		auto gutterPixel = ^NSColor*(NSInteger row){
			NSPoint inText = NSMakePoint(0, text.textContainerOrigin.y + (row + 0.5) * diff.rowHeight);
			NSPoint inRuler = [ruler convertPoint:inText fromView:text];
			return PixelAt(rendered, ruler, NSMakeRect(3, inRuler.y, 0, 0));
		};
		NSColor* unchanged = gutterPixel(0);
		NSColor* changed   = gutterPixel(2);
		CHECK(!SameColor(unchanged, changed));
		CHECK(SameColor(unchanged, gutterPixel(1)));
	}
	NSMenuItem* next = [[NSMenuItem alloc] initWithTitle:@"Next" action:@selector(nextChange:) keyEquivalent:@""];
	NSMenuItem* previous = [[NSMenuItem alloc] initWithTitle:@"Previous" action:@selector(previousChange:) keyEquivalent:@""];
	CHECK([controller validateMenuItem:next] && ![controller validateMenuItem:previous]);
	[NSApp sendAction:@selector(nextChange:) to:controller from:nil];
	CHECK(diff.currentChange == 1);
	CHECK(![controller validateMenuItem:next] && [controller validateMenuItem:previous]);
	[NSApp sendAction:@selector(previousChange:) to:controller from:nil];
	CHECK(diff.currentChange == 0);

	// A file only on one side: gaps on the other side.
	[controller selectTabAtIndex:0];
	[left expandItem:[left itemAtRow:RowFor(left, @"newdir")]];
	diff = Show(controller, @"newdir/x.txt");
	CHECK([diff.leftTextView.string isEqualToString:@"\n"]);
	CHECK([diff.rightTextView.string isEqualToString:@"new on the right\n"]);
	CHECK(AttributeAt(diff.leftTextView, CompareLineTintAttributeName, 0) == compare::placeholder_color());
	CHECK(AttributeAt(diff.rightTextView, CompareLineTintAttributeName, 0) == compare::added_color());

	// Entries without text explain why.
	diff = Show(controller, @"link");
	CHECK([diff.message isEqualToString:@"The symbolic link points to “same.txt” on the left and “grown.txt” on the right."]);
	CHECK(controller.tabCount == 6);

	// Double-clicking a folder expands or collapses it instead of opening a tab.
	[controller selectTabAtIndex:0];
	NSInteger deep = RowFor(left, @"deep");
	[left selectRowIndexes:[NSIndexSet indexSetWithIndex:deep] byExtendingSelection:NO];
	BOOL expanded = [left isItemExpanded:[left itemAtRow:deep]];
	[NSApp sendAction:left.doubleAction to:left.target from:left];
	CHECK([left isItemExpanded:[left itemAtRow:deep]] != expanded);
	CHECK(controller.tabCount == 6 && controller.selectedTabIndex == 0);

	// Several selected files open together; the last one is selected.
	SelectFilter(controller, 3);
	NSMutableIndexSet* rows = [NSMutableIndexSet indexSetWithIndex:RowFor(left, @"same.txt")];
	[rows addIndex:RowFor(left, @".gitignore")];
	[left selectRowIndexes:rows byExtendingSelection:NO];
	[NSApp sendAction:left.doubleAction to:left.target from:left];
	CHECK(controller.tabCount == 8 && controller.selectedTabIndex == 7);
	CHECK(WaitUntil(^{ return (BOOL)!controller.selectedDiffView.loading; }));
	CHECK([controller.selectedDiffView.statusText isEqualToString:@"No differences"]);
	Snapshot(controller, @"file");

	// A new comparison refreshes open tabs.
	NSUInteger grown = NSNotFound;
	for(NSUInteger i = 1; i < controller.tabCount; ++i)
	{
		if([[controller tabBarView:nil titleForIndex:i] isEqualToString:@"grown.txt"])
			grown = i;
	}
	CHECK(grown == 1);
	[NSFileManager.defaultManager removeItemAtPath:[fixture.right stringByAppendingPathComponent:@"newdir/x.txt"] error:nil];
	[controller refresh:nil];
	CHECK(WaitUntil(^{ return Loaded(controller); }));
	[controller selectTabAtIndex:grown];
	CHECK(WaitUntil(^{ return (BOOL)!controller.selectedDiffView.loading; }));
	CHECK([controller.selectedDiffView.rightTextView.string isEqualToString:@"much longer contents\n"]);
	[controller selectTabAtIndex:4];
	CHECK([controller.selectedDiffView.message isEqualToString:@"This file is no longer in either folder."]);
	[@"new on the right\n" writeToFile:[fixture.right stringByAppendingPathComponent:@"newdir/x.txt"] atomically:NO encoding:NSUTF8StringEncoding error:nil];

	// The Files tab has no close button; file tabs do.
	CHECK(![controller tabBarView:nil isClosableAtIndex:0] && [controller tabBarView:nil isClosableAtIndex:1]);
	{
		NSView* tabBar = [controller valueForKey:@"_tabBar"];
		[tabBar layoutSubtreeIfNeeded];
		int checked = 0;
		for(NSView* tabView in tabBar.subviews)
		{
			if(![NSStringFromClass(tabView.class) isEqualToString:@"OakTabView"] || ![tabView valueForKey:@"tabItem"])
				continue;
			[tabView setValue:@YES forKey:@"mouseInside"]; // as when the pointer is over the tab
			BOOL files = [[tabView valueForKeyPath:@"tabItem.title"] isEqualToString:@"Files"];
			NSView* closeButton = [tabView valueForKey:@"closeButton"];
			CHECK(files ? closeButton.alphaValue == 0 : closeButton.alphaValue == 1);
			[tabView setValue:@NO forKey:@"mouseInside"];
			++checked;
		}
		CHECK(checked >= 2);
	}

	// Closing tabs: the tree tab cannot be closed; Close Tab on it closes nothing else.
	[controller closeTabAtIndex:0];
	CHECK(controller.tabCount == 8);
	[controller selectTabAtIndex:3];
	[controller closeTab:nil];
	CHECK(controller.tabCount == 7 && controller.selectedTabIndex == 3);
	[controller closeTabAtIndex:1];
	CHECK(controller.tabCount == 6 && controller.selectedTabIndex == 2);
	NSMenuItem* close = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(closeTab:) keyEquivalent:@""];
	[controller validateMenuItem:close];
	CHECK([close.title isEqualToString:@"Close Tab"]);
	[controller selectTabAtIndex:0];
	[controller validateMenuItem:close];
	CHECK([close.title isEqualToString:@"Close Window"]);

	SelectFilter(controller, 0);
	[controller close];
}

static NSString* Contents (NSString* root, NSString* relativePath)
{
	return [NSString stringWithContentsOfFile:[root stringByAppendingPathComponent:relativePath] encoding:NSUTF8StringEncoding error:nil];
}

static void SelectRow (NSOutlineView* outlineView, NSString* relativePath)
{
	NSInteger row = RowFor(outlineView, relativePath);
	CHECK(row != -1);
	if(row != -1)
		[outlineView selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
}

static void TestTransfers (compare_fixture_t const& fixture)
{
	CompareWindowController* controller = Open(fixture, nil);
	[controller.window setFrame:NSMakeRect(100, 100, 1000, 700) display:NO];
	[controller.window layoutIfNeeded];
	NSOutlineView* left = [controller outlineViewForLeftSide:YES];
	NSUndoManager* undo = controller.window.undoManager;
	NSTextField* summary = [controller valueForKey:@"_summaryLabel"];

	// A modified file, left to right; undo and redo.
	SelectRow(left, @"grown.txt");
	NSMenuItem* toRight = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(copyToRight:) keyEquivalent:@""];
	CHECK([controller validateMenuItem:toRight]);
	CHECK([toRight.title isEqualToString:@"Copy to the Right"]);
	[controller copyToRight:nil];
	CHECK(controller.lastProblem == nil);
	CHECK([Contents(fixture.right, @"grown.txt") isEqualToString:@"short\n"]);
	CHECK(RowFor(left, @"grown.txt") == -1); // identical now, hidden by the Changed filter
	CHECK([summary.stringValue hasPrefix:@"4 modified"]);
	CHECK(undo.canUndo && [undo.undoActionName isEqualToString:@"Copy to the Right"]);
	[undo undo];
	CHECK([Contents(fixture.right, @"grown.txt") isEqualToString:@"much longer contents\n"]);
	CHECK(RowFor(left, @"grown.txt") != -1);
	CHECK([summary.stringValue hasPrefix:@"5 modified"]);
	CHECK(undo.canRedo);
	[undo redo];
	CHECK([Contents(fixture.right, @"grown.txt") isEqualToString:@"short\n"]);
	[undo undo];
	CHECK([Contents(fixture.right, @"grown.txt") isEqualToString:@"much longer contents\n"]);

	// Right to left.
	SelectRow(left, @"grown.txt");
	[controller copyToLeft:nil];
	CHECK([Contents(fixture.left, @"grown.txt") isEqualToString:@"much longer contents\n"]);
	[undo undo];
	CHECK([Contents(fixture.left, @"grown.txt") isEqualToString:@"short\n"]);

	// A file only on the left, and a folder only on the right.
	SelectRow(left, @"left-only.txt");
	[controller copyToRight:nil];
	CHECK([Contents(fixture.right, @"left-only.txt") isEqualToString:@"untracked on the left\n"]);
	SelectRow(left, @"newdir");
	NSMenuItem* toLeft = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(copyToLeft:) keyEquivalent:@""];
	CHECK([controller validateMenuItem:toLeft] && ![controller validateMenuItem:toRight]);
	[controller copyToLeft:nil];
	CHECK([Contents(fixture.left, @"newdir/x.txt") isEqualToString:@"new on the right\n"]);
	CHECK(RowFor(left, @"newdir") == -1);
	[undo undo];
	CHECK(!CompareStampAtPath([fixture.left stringByAppendingPathComponent:@"newdir"]).exists);
	CHECK(RowFor(left, @"newdir") != -1);
	[undo undo];
	CHECK(!CompareStampAtPath([fixture.right stringByAppendingPathComponent:@"left-only.txt"]).exists);

	// Move to Trash (the left's gone.txt is the only copy), then undo.
	NSMenuItem* trash = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(trashClickedEntries:) keyEquivalent:@""];
	trash.representedObject = @{ @"left": @YES, @"paths": @[ @"gone.txt" ] };
	[controller trashClickedEntries:trash];
	CHECK(controller.lastProblem == nil);
	CHECK(RowFor(left, @"gone.txt") == -1);
	CHECK(!CompareStampAtPath([fixture.left stringByAppendingPathComponent:@"gone.txt"]).exists);
	[undo undo];
	CHECK([Contents(fixture.left, @"gone.txt") isEqualToString:@"tracked\n"]);
	CHECK(RowFor(left, @"gone.txt") != -1);

	// A file changed since it was compared is not overwritten.
	[@"edited elsewhere\n" writeToFile:[fixture.right stringByAppendingPathComponent:@"same-size.txt"] atomically:NO encoding:NSUTF8StringEncoding error:nil];
	SelectRow(left, @"same-size.txt");
	[controller copyToRight:nil];
	CHECK([controller.lastProblem containsString:@"changed on the right"]);
	CHECK([Contents(fixture.right, @"same-size.txt") isEqualToString:@"edited elsewhere\n"]);
	[controller refresh:nil];
	CHECK(WaitUntil(^{ return Loaded(controller); }));

	// Copying single changes from a file tab: shown, not written, until saved.
	CompareDiffView* diff = Show(controller, @"multi.txt");
	NSString* multiLeft  = Contents(fixture.left, @"multi.txt");
	NSString* multiRight = Contents(fixture.right, @"multi.txt");
	CHECK(diff.changeCount == 2 && diff.currentChange == 0);
	Snapshot(controller, @"changes");
	CHECK([controller validateMenuItem:toRight]);
	CHECK([toRight.title isEqualToString:@"Copy Change to the Right"]);
	NSMenuItem* save = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(saveDocument:) keyEquivalent:@""];
	CHECK(![controller validateMenuItem:save]);
	[controller copyToRight:nil]; // line 3, left to right
	CHECK(controller.lastProblem == nil);
	CHECK([Contents(fixture.right, @"multi.txt") isEqualToString:multiRight]); // nothing written
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }));
	CHECK(diff.changeCount == 1 && diff.currentChange == 0);
	CHECK([diff.rightTextView.string hasPrefix:@"line 1\nline 2\nline 3\nline 4\n"]);
	CHECK(diff.edited && [diff isEditedOnLeft:NO] && ![diff isEditedOnLeft:YES]);
	CHECK(controller.window.documentEdited && [controller validateMenuItem:save]);
	CHECK([controller tabBarView:nil isEditedAtIndex:1] && ![controller tabBarView:nil isEditedAtIndex:0]);

	// Undo and redo take back one unsaved copy at a time.
	CHECK([undo.undoActionName isEqualToString:@"Copy Change to the Right"]);
	[undo undo];
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }));
	CHECK(diff.changeCount == 2 && !diff.edited && !controller.window.documentEdited);
	[undo redo];
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }));
	CHECK(diff.changeCount == 1 && diff.edited);

	// The arrows between the sides: line 16, right to left.
	diff.changeHandler(diff, 0, NO);
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }));
	CHECK([Contents(fixture.left, @"multi.txt") isEqualToString:multiLeft]);
	CHECK(diff.changeCount == 0);
	CHECK([diff.statusText isEqualToString:@"No differences"]);
	[controller selectTabAtIndex:0];
	CHECK(RowFor(left, @"multi.txt") != -1); // the Files tab shows the files on disk
	[controller selectTabAtIndex:1];

	// Save writes both edited sides as one change; undo restores the files.
	[controller saveDocument:nil];
	CHECK(controller.lastProblem == nil);
	CHECK([Contents(fixture.right, @"multi.txt") hasPrefix:@"line 1\nline 2\nline 3\nline 4\n"]);
	CHECK([Contents(fixture.left, @"multi.txt") containsString:@"line 16 changed\n"]);
	CHECK(!diff.edited && !controller.window.documentEdited);
	CHECK([undo.undoActionName isEqualToString:@"Save"]);
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }));
	CHECK(diff.changeCount == 0);
	[controller selectTabAtIndex:0];
	// A comparison the earlier writes started may finish after the save; the
	// save's own file events compare again.
	CHECK(WaitUntil(^{ return (BOOL)(Loaded(controller) && RowFor(left, @"multi.txt") == -1); }));
	[undo undo];
	CHECK([Contents(fixture.left, @"multi.txt") isEqualToString:multiLeft] && [Contents(fixture.right, @"multi.txt") isEqualToString:multiRight]);
	CHECK(![undo.undoActionName hasPrefix:@"Copy Change"]); // the copies ended with the save
	[controller selectTabAtIndex:1];
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }));
	CHECK(diff.changeCount == 2);

	// The arrows between the trees: only where there is something to copy that way.
	[controller selectTabAtIndex:0];
	SelectFilter(controller, 3);
	CompareTreeStrip* strip = [controller valueForKey:@"_treeStrip"];
	CHECK([strip hasArrowForRow:RowFor(left, @"grown.txt") toRight:YES] && [strip hasArrowForRow:RowFor(left, @"grown.txt") toRight:NO]);
	CHECK([strip hasArrowForRow:RowFor(left, @"left-only.txt") toRight:YES] && ![strip hasArrowForRow:RowFor(left, @"left-only.txt") toRight:NO]);
	CHECK(![strip hasArrowForRow:RowFor(left, @"newdir") toRight:YES] && [strip hasArrowForRow:RowFor(left, @"newdir") toRight:NO]);
	// A folder on both sides only contains differences: no arrows (it looks
	// identical), though Copy to the Right still copies what differs inside it.
	CHECK(![strip hasArrowForRow:RowFor(left, @"deep") toRight:YES] && ![strip hasArrowForRow:RowFor(left, @"deep") toRight:NO]);
	SelectRow(left, @"deep");
	CHECK([controller validateMenuItem:toRight]);
	CHECK(![strip hasArrowForRow:RowFor(left, @"same.txt") toRight:YES] && ![strip hasArrowForRow:RowFor(left, @"same.txt") toRight:NO]);
	[controller.window layoutIfNeeded];
	NSOutlineView* right = [controller outlineViewForLeftSide:NO];
	NSRect leftPane  = [left.enclosingScrollView convertRect:left.enclosingScrollView.bounds toView:nil];
	NSRect rightPane = [right.enclosingScrollView convertRect:right.enclosingScrollView.bounds toView:nil];
	NSRect stripRect = [strip convertRect:strip.bounds toView:nil];
	CHECK(NSWidth(leftPane) > 400 && NSWidth(leftPane) == NSWidth(rightPane));
	CHECK(NSWidth(stripRect) == 34 && NSMinX(stripRect) == NSMaxX(leftPane) && NSMaxX(stripRect) == NSMinX(rightPane));
	CHECK(NSMinY(stripRect) <= NSMinY(leftPane) && NSMaxY(stripRect) >= NSMaxY(leftPane));
	NSRect grownRow = [left convertRect:[left rectOfRow:RowFor(left, @"grown.txt")] toView:nil];
	CHECK(NSIntersectsRect(grownRow, leftPane)); // visible, so its arrows are drawn
	CHECK(left.window == controller.window && strip.window == controller.window);
	Snapshot(controller, @"arrows");
	CHECK(!NSIsEmptyRect(strip.rowsArea));
	CHECK(NSIntersectsRect([strip arrowRectForRow:RowFor(left, @"grown.txt") toRight:YES], strip.rowsArea));
	// Clicking where nothing can be copied does nothing.
	NSRect sameArrow = [strip arrowRectForRow:RowFor(left, @"same.txt") toRight:YES];
	CHECK(![strip clickAtPoint:NSMakePoint(NSMidX(sameArrow), NSMidY(sameArrow))]);
	// Clicking the → beside grown.txt, as a mouse click would.
	NSRect arrow = [strip arrowRectForRow:RowFor(left, @"grown.txt") toRight:YES];
	CHECK([strip clickAtPoint:NSMakePoint(NSMidX(arrow), NSMidY(arrow))]);
	CHECK([Contents(fixture.right, @"grown.txt") isEqualToString:@"short\n"]);
	CHECK(![strip hasArrowForRow:RowFor(left, @"grown.txt") toRight:YES]);
	[undo undo];
	CHECK([Contents(fixture.right, @"grown.txt") isEqualToString:@"much longer contents\n"]);
	SelectFilter(controller, 0);
	[controller selectTabAtIndex:1];

	// Redo replays a copy only over the state Undo restored: an edit made
	// after the undo is not overwritten, even once Compare has refreshed.
	[controller selectTabAtIndex:0];
	SelectFilter(controller, 3);
	SelectRow(left, @"same-size.txt");
	[controller refresh:nil];
	CHECK(WaitUntil(^{ return Loaded(controller); }));
	SelectRow(left, @"same-size.txt");
	NSString* sameSize = [fixture.right stringByAppendingPathComponent:@"same-size.txt"];
	NSString* beforeCopy = Contents(fixture.right, @"same-size.txt");
	[controller copyToRight:nil];
	CHECK(controller.lastProblem == nil);
	[undo undo];
	CHECK([Contents(fixture.right, @"same-size.txt") isEqualToString:beforeCopy]);
	[@"edited after the undo\n" writeToFile:sameSize atomically:NO encoding:NSUTF8StringEncoding error:nil];
	[controller refresh:nil];
	CHECK(WaitUntil(^{ return Loaded(controller); }));
	CHECK(undo.canRedo);
	[undo redo];
	CHECK([controller.lastProblem containsString:@"has changed since the undo"]);
	CHECK([Contents(fixture.right, @"same-size.txt") isEqualToString:@"edited after the undo\n"]);
	// Untouched, redo still works.
	SelectRow(left, @"grown.txt");
	[controller copyToRight:nil];
	[undo undo];
	[undo redo];
	CHECK(controller.lastProblem == nil);
	CHECK([Contents(fixture.right, @"grown.txt") isEqualToString:@"short\n"]);
	[undo undo];
	SelectFilter(controller, 0);
	[controller selectTabAtIndex:1];

	// After a new comparison, an unchanged tab still copies to the right
	// place: a change into a file that exists only on the left.
	{
		CompareDiffView* onlyLeft = Show(controller, @"left-only.txt");
		[controller refresh:nil];
		CHECK(WaitUntil(^{ return Loaded(controller); }));
		CHECK(onlyLeft.changeCount == 1);
		[controller copyToRight:nil];
		CHECK(controller.lastProblem == nil);
		CHECK(!CompareStampAtPath([fixture.right stringByAppendingPathComponent:@"left-only.txt"]).exists);
		CHECK(WaitUntil(^{ return (BOOL)!onlyLeft.loading; }));
		[controller saveDocument:nil]; // creates the file
		CHECK([Contents(fixture.right, @"left-only.txt") isEqualToString:@"untracked on the left\n"]);
		[undo undo];
		CHECK(!CompareStampAtPath([fixture.right stringByAppendingPathComponent:@"left-only.txt"]).exists);
		[controller closeTab:nil];
		[controller selectTabAtIndex:1];
	}

	// A newer comparison keeps unsaved copies; saving over a file changed on
	// disk since it was compared asks first.
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }));
	[controller copyToRight:nil];
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }) && diff.edited);
	[[Contents(fixture.right, @"multi.txt") stringByAppendingString:@"appended\n"] writeToFile:[fixture.right stringByAppendingPathComponent:@"multi.txt"] atomically:NO encoding:NSUTF8StringEncoding error:nil];
	[controller refresh:nil];
	CHECK(WaitUntil(^{ return (BOOL)(Loaded(controller) && !diff.loading); }));
	CHECK(diff.edited && ![diff.rightTextView.string hasSuffix:@"appended\n"]);
	__block NSString* asked = nil;
	__block NSString* answer = @"Cancel";
	CompareWindowController.alertHandler = ^NSInteger(NSString* message, NSArray<NSString*>* buttons){
		asked = message;
		return [buttons indexOfObject:answer];
	};
	[controller saveDocument:nil];
	CHECK([asked isEqualToString:@"“multi.txt” has changed on disk since it was compared."]);
	CHECK([Contents(fixture.right, @"multi.txt") hasSuffix:@"appended\n"] && diff.edited);
	answer = @"Overwrite";
	[controller saveDocument:nil];
	CHECK(![Contents(fixture.right, @"multi.txt") hasSuffix:@"appended\n"] && !diff.edited);
	[undo undo];
	CHECK([Contents(fixture.right, @"multi.txt") hasSuffix:@"appended\n"]);
	CompareWindowController.alertHandler = nil;

	SelectFilter(controller, 0);
	[controller close];
}

static void Spin (NSTimeInterval seconds)
{
	NSDate* until = [NSDate dateWithTimeIntervalSinceNow:seconds];
	while(until.timeIntervalSinceNow > 0)
		[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
}

// After a change that must not compare again: waits for the window to receive
// its file system event (which can take seconds), then long enough for a
// comparison it would start, and says whether none did.
static BOOL IgnoresChange (CompareWindowController* controller, void (^change)())
{
	NSUInteger events = controller.fileEventCount;
	NSUInteger count  = controller.comparisonCount;
	change();
	if(!WaitUntil(^{ return (BOOL)(controller.fileEventCount > events); }))
		return NO;
	Spin(1.5);
	return controller.comparisonCount == count && Loaded(controller);
}

static void Search (CompareWindowController* controller, NSString* text)
{
	NSSearchField* field = [controller valueForKey:@"_searchField"];
	field.stringValue = text;
	[controller searchChanged:field];
	[controller.window layoutIfNeeded];
}

static void TestLiveRefreshAndSearch (compare_fixture_t const& fixture)
{
	CompareWindowController* controller = Open(fixture, nil);
	[controller.window setFrame:NSMakeRect(100, 100, 1000, 700) display:NO];
	NSOutlineView* left = [controller outlineViewForLeftSide:YES];

	// An edit to a compared file compares again.
	NSUInteger count = controller.comparisonCount;
	[@"now different\n" writeToFile:[fixture.right stringByAppendingPathComponent:@"same.txt"] atomically:NO encoding:NSUTF8StringEncoding error:nil];
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > count && Loaded(controller)); }));
	CHECK(RowFor(left, @"same.txt") != -1);

	// Ignored build output does not.
	CHECK(IgnoresChange(controller, ^{
		[@"object\n" writeToFile:[fixture.left stringByAppendingPathComponent:@"build/new.o"] atomically:NO encoding:NSUTF8StringEncoding error:nil];
	}));

	// A new file that is not ignored appears.
	[@"hello\n" writeToFile:[fixture.right stringByAppendingPathComponent:@"brand-new.txt"] atomically:NO encoding:NSUTF8StringEncoding error:nil];
	CHECK(WaitUntil(^{ return (BOOL)(RowFor(left, @"brand-new.txt") != -1); }));

	// An open tab keeps its place when its file changes elsewhere.
	CompareDiffView* diff = Show(controller, @"multi.txt");
	[NSApp sendAction:@selector(nextChange:) to:controller from:nil];
	CHECK(diff.currentChange == 1);
	count = controller.comparisonCount;
	NSString* multi = [fixture.right stringByAppendingPathComponent:@"multi.txt"];
	[[[NSString stringWithContentsOfFile:multi encoding:NSUTF8StringEncoding error:nil] stringByAppendingString:@"extra\n"] writeToFile:multi atomically:NO encoding:NSUTF8StringEncoding error:nil];
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > count && !diff.loading && diff.changeCount == 3); }));
	CHECK(diff.currentChange == 1);
	[controller selectTabAtIndex:0];

	// View → Show Ignored Files, also from a file tab; the menu item is checked.
	[controller selectTabAtIndex:1];
	NSMenuItem* showIgnored = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(toggleIgnoredFilesFromMenu:) keyEquivalent:@""];
	count = controller.comparisonCount;
	[controller toggleIgnoredFilesFromMenu:showIgnored];
	CHECK(controller.selectedTabIndex == 0);
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > count && Loaded(controller)); }));
	CHECK(RowFor(left, @"build") != -1);
	[controller validateMenuItem:showIgnored];
	CHECK(showIgnored.state == NSControlStateValueOn);
	count = controller.comparisonCount;
	[controller toggleIgnoredFilesFromMenu:showIgnored];
	[controller validateMenuItem:showIgnored];
	CHECK(showIgnored.state == NSControlStateValueOff);
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > count && Loaded(controller)); }));
	CHECK(RowFor(left, @"build") == -1);

	// Searching by name expands to the matches; clearing restores the expansion.
	[left collapseItem:nil collapseChildren:YES];
	[left expandItem:[left itemAtRow:RowFor(left, @"newdir")]];
	Search(controller, @"B.TXT");
	CHECK([TopLevelNames(left) isEqual:(@[ @"deep" ])]);
	CHECK(RowFor(left, @"deep/a/b.txt") != -1);
	CHECK(Aligned(controller));
	Search(controller, @"deep"); // a matching folder shows what is inside it
	CHECK(RowFor(left, @"deep/a/b.txt") != -1);
	CHECK(RowFor(left, @"grown.txt") == -1);
	Search(controller, @"");
	CHECK(RowFor(left, @"grown.txt") != -1);
	CHECK(RowFor(left, @"deep/a") == -1); // collapsed again
	CHECK(RowFor(left, @"newdir/x.txt") != -1);

	// Expanded folders are remembered for this pair; folders above changed
	// files open again even if they were collapsed.
	[controller close];
	CompareWindowController* reopened = Open(fixture, nil);
	CHECK(RowFor([reopened outlineViewForLeftSide:YES], @"newdir/x.txt") != -1);
	CHECK(RowFor([reopened outlineViewForLeftSide:YES], @"deep/a/b.txt") != -1);
	CHECK(RowFor([reopened outlineViewForLeftSide:YES], @"kind/inner.txt") == -1);
	[reopened close];
}

// File tabs use TextMate's syntax highlighting, theme and font for the file.
static void TestSyntaxHighlighting ()
{
	compare_fixture_t folders;
	NSString* base = [NSTemporaryDirectory() stringByAppendingPathComponent:[@"compare-syntax-window-" stringByAppendingString:NSUUID.UUID.UUIDString]];
	folders.left  = [base stringByAppendingPathComponent:@"left"];
	folders.right = [base stringByAppendingPathComponent:@"right"];
	CHECK(compare_fixture::write(folders.left,  @"code.cmpt", @"// note\nkeyword one\n") == nil);
	CHECK(compare_fixture::write(folders.right, @"code.cmpt", @"// note\nkeyword two\nextra\n") == nil);

	CompareWindowController* controller = Open(folders, nil);
	controller.window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
	[controller.window setFrame:NSMakeRect(100, 100, 1000, 600) display:NO];
	CompareDiffView* diff = Show(controller, @"code.cmpt");
	NSTextView* right = diff.rightTextView;
	CHECK([syntax_fixture::hex(right.backgroundColor) isEqualToString:@"#FAFAFA"]);
	CHECK([syntax_fixture::hex(AttributeAt(right, NSForegroundColorAttributeName, 0)) isEqualToString:@"#FF0000"]);   // comment
	NSUInteger keyword = [right.string rangeOfString:@"keyword"].location;
	CHECK([syntax_fixture::hex(AttributeAt(right, NSForegroundColorAttributeName, keyword)) isEqualToString:@"#0000FF"]);
	NSFont* font = AttributeAt(right, NSFontAttributeName, keyword);
	CHECK(font && (CTFontGetSymbolicTraits((__bridge CTFontRef)font) & kCTFontBoldTrait));
	CHECK([syntax_fixture::hex(AttributeAt(right, NSForegroundColorAttributeName, keyword + 8)) isEqualToString:@"#111111"]); // plain text
	// The tints still mark differences on top of the theme.
	CHECK(AttributeAt(right, CompareLineTintAttributeName, keyword) == compare::modified_color());
	CHECK(diff.rowHeight > 0);

	// In dark appearance the dark theme is used, and the tints follow it.
	[controller closeTabAtIndex:1];
	controller.window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
	diff = Show(controller, @"code.cmpt");
	CHECK([syntax_fixture::hex(diff.rightTextView.backgroundColor) isEqualToString:@"#101010"]);
	CHECK([diff.rightTextView.enclosingScrollView.appearance.name isEqualToString:NSAppearanceNameDarkAqua]);
	Snapshot(controller, @"syntax");
	[controller close];
}

// A View menu choice applies to every open window; new windows in the tests
// start in the default mode because the defaults are pinned in the argument
// domain (so tests cannot leak a mode into one another).
static void TestDisplayModeAcrossWindows (compare_fixture_t const& fixture)
{
	CompareWindowController* first  = Open(fixture, nil);
	CompareWindowController* second = Open(fixture, nil);
	NSMenuItem* all = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(takeDisplayModeFrom:) keyEquivalent:@""];
	all.tag = 3;
	[first takeDisplayModeFrom:all];
	[second.window layoutIfNeeded];
	CHECK(RowFor([second outlineViewForLeftSide:YES], @"same.txt") != -1);
	[second validateMenuItem:all];
	CHECK(all.state == NSControlStateValueOn);

	CompareWindowController* third = Open(fixture, nil);
	NSMenuItem* changed = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(takeDisplayModeFrom:) keyEquivalent:@""];
	changed.tag = 0;
	[third validateMenuItem:changed];
	CHECK(changed.state == NSControlStateValueOn);
	CHECK(RowFor([third outlineViewForLeftSide:YES], @"same.txt") == -1);

	all.tag = 0;
	[first takeDisplayModeFrom:all]; // back to the default for later tests
	[first close];
	[second close];
	[third close];
}

// Records which View menu action AppKit sent for a key equivalent.
@interface MenuActionRecorder : NSObject
@property (nonatomic) SEL action;
@property (nonatomic) NSInteger tag;
@end

@implementation MenuActionRecorder
- (void)takeDisplayModeFrom:(NSMenuItem*)sender  { _action = _cmd; _tag = sender.tag; }
- (void)toggleIgnoredFilesFromMenu:(id)sender    { _action = _cmd; }
@end

// The View menu's shortcuts, matched by AppKit as for a real key press.
static void TestViewMenuShortcuts ()
{
	NSMenu* menu = compare::view_menu();
	MenuActionRecorder* recorder = [MenuActionRecorder new];
	for(NSMenuItem* item in menu.itemArray)
		item.target = recorder;
	NSWindow* window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 100, 100) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
	auto press = ^BOOL(NSString* characters, NSString* ignoringModifiers, unsigned short keyCode, NSEventModifierFlags flags){
		recorder.action = NULL;
		NSEvent* event = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:flags timestamp:0 windowNumber:window.windowNumber context:nil characters:characters charactersIgnoringModifiers:ignoringModifiers isARepeat:NO keyCode:keyCode];
		return [menu performKeyEquivalent:event];
	};
	// ⇧⌘. on a US layout: Shift turns “.” into “>”.
	CHECK(press(@">", @">", 47, NSEventModifierFlagCommand|NSEventModifierFlagShift));
	CHECK(recorder.action == @selector(toggleIgnoredFilesFromMenu:));
	// Expand All and Collapse All are there, without shortcuts.
	CHECK([menu indexOfItemWithTitle:@"Expand All"] != -1 && [menu itemWithTitle:@"Expand All"].keyEquivalent.length == 0);
	CHECK([menu itemWithTitle:@"Collapse All"].action == @selector(collapseAllFolders:));
	// ⌘4: All Files.
	CHECK(press(@"4", @"4", 21, NSEventModifierFlagCommand));
	CHECK(recorder.action == @selector(takeDisplayModeFrom:) && recorder.tag == 3);
	// The ignored-files item explains itself.
	CHECK([[menu itemWithTitle:@"Show Ignored Files"].toolTip containsString:@".gitignore"]);
}

// Settings → Ignore folders and files: node_modules is hidden by default, on
// both sides and from live refresh; changing the setting in the Settings
// window compares every open window again.
static void TestIgnoreSetting (compare_fixture_t const& fixture)
{
	CHECK([CompareSettings.excludedNames isEqualToString:@"node_modules"]);
	for(NSString* root in @[ fixture.left, fixture.right ]) // untracked and not gitignored: Git lists it
		CHECK(compare_fixture::write(root, @"node_modules/pkg/index.js", [root isEqualToString:fixture.left] ? @"v1\n" : @"v2\n") == nil);
	CHECK(compare_fixture::write(fixture.left, @"app/node_modules/only-left.js", @"x\n") == nil);

	CompareWindowController* controller = Open(fixture, nil);
	CompareWindowController* other      = Open(fixture, nil);
	NSOutlineView* left  = [controller outlineViewForLeftSide:YES];
	NSOutlineView* right = [controller outlineViewForLeftSide:NO];
	SelectFilter(controller, 3); // All Files: even identical entries would show
	CHECK(RowFor(left, @"same.txt") != -1);
	CHECK(RowFor(left, @"node_modules") == -1 && RowFor(right, @"node_modules") == -1);
	CHECK(RowFor(left, @"app") == -1); // nothing else inside it

	// Changes inside node_modules (npm install) do not compare again.
	CHECK(IgnoresChange(controller, ^{ compare_fixture::write(fixture.right, @"node_modules/pkg/new.js", @"new\n"); }));
	NSUInteger count;

	// The Settings window: a standard one, showing the current list.
	CompareSettingsWindowController* settings = CompareSettingsWindowController.sharedController;
	[settings showWindow:nil];
	CHECK(settings.window.isVisible);
	CHECK(settings.window.toolbarStyle == NSWindowToolbarStylePreference);
	CHECK([settings.window.title isEqualToString:@"General"]);
	CHECK([settings.window.toolbar.selectedItemIdentifier isEqualToString:@"general"]);
	CHECK([settings.excludedNamesField.stringValue isEqualToString:@"node_modules"]);
	Snapshot(settings, @"settings");

	// Clearing it shows node_modules in every open window.
	count = controller.comparisonCount;
	NSUInteger otherCount = other.comparisonCount;
	settings.excludedNamesField.stringValue = @"";
	[settings commitEditing];
	CHECK([CompareSettings.excludedNames isEqualToString:@""]);
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > count && Loaded(controller) && other.comparisonCount > otherCount && Loaded(other)); }));
	[controller.window layoutIfNeeded];
	CHECK(RowFor(left, @"node_modules") != -1);
	CHECK(RowFor([other outlineViewForLeftSide:YES], @"node_modules") != -1);
	[left expandItem:[left itemAtRow:RowFor(left, @"node_modules")] expandChildren:YES];
	CHECK(RowFor(left, @"node_modules/pkg/index.js") != -1);

	// Patterns: wildcards and paths from the top.
	count = controller.comparisonCount;
	settings.excludedNamesField.stringValue = @"node_*, multi.*";
	[settings commitEditing];
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > count && Loaded(controller)); }));
	CHECK(RowFor(left, @"node_modules") == -1 && RowFor(left, @"multi.txt") == -1);
	CHECK(RowFor(left, @"same.txt") != -1);

	// Unchanged text does not compare again; closing the window saves edits.
	count = controller.comparisonCount;
	[settings commitEditing];
	Spin(0.5);
	CHECK(controller.comparisonCount == count);
	settings.excludedNamesField.stringValue = @"node_modules";
	[settings.window close];
	CHECK([CompareSettings.excludedNames isEqualToString:@"node_modules"]);
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > count && Loaded(controller)); }));
	CHECK(RowFor(left, @"node_modules") == -1 && RowFor(left, @"multi.txt") != -1);

	SelectFilter(controller, 0);
	[controller close];
	[other close];
}

// View → Expand All and Collapse All, on both sides, within the display mode.
static void TestExpandAndCollapseAll (compare_fixture_t const& fixture)
{
	CompareWindowController* controller = Open(fixture, nil);
	NSOutlineView* left  = [controller outlineViewForLeftSide:YES];
	NSOutlineView* right = [controller outlineViewForLeftSide:NO];
	CHECK(RowFor(left, @"deep/a/b.txt") != -1); // opened above changed files

	// Also from a file tab, which switches to Files.
	Show(controller, @"multi.txt");
	CHECK(controller.selectedTabIndex == 1);
	NSMenuItem* collapse = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(collapseAllFolders:) keyEquivalent:@""];
	CHECK([controller validateMenuItem:collapse]);
	[controller collapseAllFolders:nil];
	CHECK(controller.selectedTabIndex == 0);
	CHECK(left.numberOfRows == (NSInteger)TopLevelNames(left).count);
	CHECK(right.numberOfRows == left.numberOfRows);
	CHECK(RowFor(left, @"deep/a") == -1);

	[controller expandAllFolders:nil];
	for(NSString* path in @[ @"deep/a/b.txt", @"kind/inner.txt", @"newdir/x.txt" ])
		CHECK(RowFor(left, path) != -1 && RowFor(left, path) == RowFor(right, path));
	CHECK(RowFor(left, @"deep/a/c.txt") == -1); // identical: not in Changed Files
	CHECK(Aligned(controller));

	// In All Files, identical entries inside folders show too.
	SelectFilter(controller, 3);
	[controller expandAllFolders:nil];
	CHECK(RowFor(left, @"deep/a/c.txt") != -1);
	CHECK(Aligned(controller));
	[controller collapseAllFolders:nil];
	CHECK(RowFor(left, @"deep/a/c.txt") == -1 && RowFor(left, @"deep/a") == -1);

	SelectFilter(controller, 0);
	[controller close];
}

// The file a txmt://open URL names, and its line (0 without one).
static NSString* EditedPath (NSURL* url, NSInteger* line = nullptr)
{
	NSMutableDictionary* parameters = [NSMutableDictionary dictionary];
	for(NSString* part in [url.query componentsSeparatedByString:@"&"])
	{
		NSArray* keyValue = [part componentsSeparatedByString:@"="];
		if(keyValue.count == 2)
			parameters[keyValue[0]] = [keyValue[1] stringByRemovingPercentEncoding];
	}
	if(line)
		*line = [parameters[@"line"] integerValue];
	return [parameters[@"url"] hasPrefix:@"file://"] ? [parameters[@"url"] substringFromIndex:7] : nil;
}

// File → Edit in TextMate (⌘E) and the trees' context menus open files in
// TextMate: the focused side's, at the current change in a file tab.
static void TestEditInTextMate (compare_fixture_t const& fixture)
{
	NSMutableArray<NSURL*>* opened = [NSMutableArray array];
	CompareWindowController.editHandler = ^(NSArray<NSURL*>* urls){ [opened addObjectsFromArray:urls]; };
	CompareWindowController* controller = Open(fixture, nil);
	[controller.window makeKeyAndOrderFront:nil];
	NSOutlineView* left  = [controller outlineViewForLeftSide:YES];
	NSOutlineView* right = [controller outlineViewForLeftSide:NO];
	NSMenuItem* edit = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(editInTextMate:) keyEquivalent:@""];

	// The selected file, on the left by default.
	SelectRow(left, @"grown.txt");
	CHECK([controller validateMenuItem:edit] && [edit.title isEqualToString:@"Edit in TextMate"]);
	[controller editInTextMate:nil];
	CHECK(opened.count == 1 && [EditedPath(opened.lastObject) isEqualToString:[fixture.left stringByAppendingPathComponent:@"grown.txt"]]);

	// The focused tree's side.
	[controller.window makeFirstResponder:right];
	[opened removeAllObjects];
	[controller editInTextMate:nil];
	CHECK(opened.count == 1 && [EditedPath(opened.lastObject) isEqualToString:[fixture.right stringByAppendingPathComponent:@"grown.txt"]]);

	// Nothing to edit: a file missing on that side, or a folder.
	SelectRow(left, @"gone.txt"); // only on the left
	CHECK(![controller validateMenuItem:edit]);
	[controller.window makeFirstResponder:left];
	CHECK([controller validateMenuItem:edit]);
	SelectRow(left, @"deep");
	CHECK(![controller validateMenuItem:edit]);

	// Several files at once, and the context menu of the clicked side.
	NSMutableIndexSet* rows = [NSMutableIndexSet indexSetWithIndex:RowFor(left, @"grown.txt")];
	[rows addIndex:RowFor(left, @"multi.txt")];
	[left selectRowIndexes:rows byExtendingSelection:NO];
	[controller menuNeedsUpdate:right.menu];
	NSMenuItem* contextEdit = [right.menu itemWithTitle:@"Edit in TextMate"];
	CHECK(contextEdit.action != NULL);
	[opened removeAllObjects];
	[NSApp sendAction:contextEdit.action to:contextEdit.target from:contextEdit];
	CHECK(opened.count == 2 && [EditedPath(opened.firstObject) hasPrefix:fixture.right] && [EditedPath(opened.lastObject) hasSuffix:@"/multi.txt"]);

	// A file tab opens at the current change's line (lines 3 and 16 differ).
	CompareDiffView* diff = Show(controller, @"multi.txt");
	CHECK(WaitUntil(^{ return (BOOL)(!diff.loading && diff.changeCount == 2); }));

	// Its headers show each side's file, branch and path, as the trees' do.
	NSString* leftHeader  = [NSString stringWithFormat:@"multi.txt|main|%@", [fixture.left stringByAppendingPathComponent:@"multi.txt"].stringByAbbreviatingWithTildeInPath];
	NSString* rightHeader = [NSString stringWithFormat:@"multi.txt|feature|%@", [fixture.right stringByAppendingPathComponent:@"multi.txt"].stringByAbbreviatingWithTildeInPath];
	CHECK([[diff sideHeaderTextOnLeft:YES] isEqualToString:leftHeader]);
	CHECK([[diff sideHeaderTextOnLeft:NO] isEqualToString:rightHeader]);
	[controller.window makeFirstResponder:diff.leftTextView];
	CHECK([controller validateMenuItem:edit] && [edit.title isEqualToString:@"Edit Left in TextMate"]);
	[opened removeAllObjects];
	[controller editInTextMate:nil];
	NSInteger line = 0;
	CHECK(opened.count == 1 && [EditedPath(opened.lastObject, &line) isEqualToString:[fixture.left stringByAppendingPathComponent:@"multi.txt"]] && line == 3);
	[NSApp sendAction:@selector(nextChange:) to:controller from:nil];
	[controller.window makeFirstResponder:diff.rightTextView];
	CHECK([controller validateMenuItem:edit] && [edit.title isEqualToString:@"Edit Right in TextMate"]);
	[opened removeAllObjects];
	[controller editInTextMate:nil];
	CHECK(opened.count == 1 && [EditedPath(opened.lastObject, &line) isEqualToString:[fixture.right stringByAppendingPathComponent:@"multi.txt"]] && line == 16);

	CompareWindowController.editHandler = nil;
	[controller close];
}

// Closing a tab or the window, Swap, and a copy in the Files tab ask before
// unsaved copies are lost; nothing is written unless Save is chosen.
static void TestUnsavedCopies (compare_fixture_t const& fixture)
{
	CompareWindowController* controller = Open(fixture, nil);
	NSUndoManager* undo = controller.window.undoManager;
	NSMutableArray<NSString*>* asked = [NSMutableArray array];
	__block NSString* answer = @"Cancel";
	CompareWindowController.alertHandler = ^NSInteger(NSString* message, NSArray<NSString*>* buttons){
		[asked addObject:message];
		return [buttons indexOfObject:answer];
	};
	NSString* original = Contents(fixture.right, @"multi.txt");
	CompareDiffView* diff = Show(controller, @"multi.txt");
	[controller copyToRight:nil];
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }) && diff.edited);

	// Closing the tab: Cancel keeps it, Don't Save drops the copy.
	[controller closeTab:nil];
	CHECK(asked.count == 1 && [asked.firstObject isEqualToString:@"Do you want to save the changes to “multi.txt”?"]);
	CHECK(controller.tabCount == 2 && diff.edited);
	answer = @"Don’t Save";
	[controller closeTab:nil];
	CHECK(controller.tabCount == 1 && !controller.window.documentEdited);
	CHECK([Contents(fixture.right, @"multi.txt") isEqualToString:original]);
	CHECK(![undo.undoActionName hasPrefix:@"Copy Change"]);

	// Swap and closing the window ask; Cancel leaves everything as it was.
	diff = Show(controller, @"multi.txt");
	[controller copyToRight:nil];
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }) && diff.edited);
	answer = @"Cancel";
	[asked removeAllObjects];
	[controller swapSides:nil];
	CHECK(asked.count == 1 && [controller.leftPath isEqualToString:fixture.left]);
	CHECK(![controller windowShouldClose:controller.window]);
	CHECK(asked.count == 2 && diff.edited);

	// The Files tab asks before writing over a file with unsaved copies.
	[controller selectTabAtIndex:0];
	SelectRow([controller outlineViewForLeftSide:YES], @"multi.txt");
	[asked removeAllObjects];
	[controller copyToRight:nil];
	CHECK(asked.count == 1 && [asked.firstObject isEqualToString:@"Discard the unsaved changes to “multi.txt”?"]);
	CHECK(diff.edited && [Contents(fixture.right, @"multi.txt") isEqualToString:original]);

	// Save from the window's question writes the copy.
	answer = @"Save";
	CHECK([controller windowShouldClose:controller.window]);
	CHECK(![Contents(fixture.right, @"multi.txt") isEqualToString:original] && !diff.edited);
	[undo undo];
	CHECK([Contents(fixture.right, @"multi.txt") isEqualToString:original]);

	// Both sides edited; while the right's overwrite question is open, the
	// left (already checked) changes on disk: nothing is written.
	[controller selectTabAtIndex:1];
	CHECK(WaitUntil(^{ return (BOOL)(!diff.loading && diff.changeCount == 2); }));
	NSString* originalLeft = Contents(fixture.left, @"multi.txt");
	[controller copyToRight:nil];
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }));
	diff.changeHandler(diff, 0, NO);
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }) && [diff isEditedOnLeft:YES] && [diff isEditedOnLeft:NO]);
	NSString* rightOnDisk = [original stringByAppendingString:@"appended\n"];
	[rightOnDisk writeToFile:[fixture.right stringByAppendingPathComponent:@"multi.txt"] atomically:NO encoding:NSUTF8StringEncoding error:nil];
	NSString* leftOnDisk = [originalLeft stringByAppendingString:@"edited during the question\n"];
	CompareWindowController.alertHandler = ^NSInteger(NSString* message, NSArray<NSString*>* buttons){
		[leftOnDisk writeToFile:[fixture.left stringByAppendingPathComponent:@"multi.txt"] atomically:NO encoding:NSUTF8StringEncoding error:nil];
		return [buttons indexOfObject:@"Overwrite"];
	};
	[controller saveDocument:nil];
	CHECK([controller.lastProblem containsString:@"changed on disk while saving"]);
	CHECK([Contents(fixture.left, @"multi.txt") isEqualToString:leftOnDisk] && [Contents(fixture.right, @"multi.txt") isEqualToString:rightOnDisk]);
	CHECK(diff.edited);
	answer = @"Don’t Save";
	CompareWindowController.alertHandler = ^NSInteger(NSString* message, NSArray<NSString*>* buttons){ return [buttons indexOfObject:answer]; };
	[controller closeTab:nil];

	// A tab keeps its unsaved copies when its entry leaves the tree: copy a
	// file only on the left into the right, then delete the left one.
	CompareDiffView* onlyLeft = Show(controller, @"left-only.txt");
	CHECK(WaitUntil(^{ return (BOOL)!onlyLeft.loading; }));
	[controller copyToRight:nil];
	CHECK(WaitUntil(^{ return (BOOL)!onlyLeft.loading; }) && onlyLeft.edited);
	NSString* rightCopy = [fixture.right stringByAppendingPathComponent:@"left-only.txt"];
	[NSFileManager.defaultManager removeItemAtPath:[fixture.left stringByAppendingPathComponent:@"left-only.txt"] error:nil];
	[controller refresh:nil];
	CHECK(WaitUntil(^{ return Loaded(controller); }));
	Spin(0.5);
	CHECK(onlyLeft.edited && onlyLeft.message == nil && [onlyLeft.rightTextView.string isEqualToString:@"untracked on the left\n"]);
	[controller saveDocument:nil];
	CHECK([Contents(fixture.right, @"left-only.txt") isEqualToString:@"untracked on the left\n"] && !onlyLeft.edited);
	[NSFileManager.defaultManager removeItemAtPath:rightCopy error:nil];

	// The entry becoming a folder on disk does not drop unsaved copies, even
	// when a change of appearance compares them again.
	CompareDiffView* grown = Show(controller, @"grown.txt");
	CHECK(WaitUntil(^{ return (BOOL)!grown.loading; }));
	[controller copyToRight:nil];
	CHECK(WaitUntil(^{ return (BOOL)!grown.loading; }) && grown.edited);
	NSString* grownLeft = [fixture.left stringByAppendingPathComponent:@"grown.txt"];
	[NSFileManager.defaultManager removeItemAtPath:grownLeft error:nil];
	[NSFileManager.defaultManager createDirectoryAtPath:grownLeft withIntermediateDirectories:NO attributes:nil error:nil];
	[controller refresh:nil];
	CHECK(WaitUntil(^{ return Loaded(controller); }));
	CHECK(grown.edited && grown.message == nil);
	BOOL dark = [[controller.window.effectiveAppearance bestMatchFromAppearancesWithNames:@[ NSAppearanceNameAqua, NSAppearanceNameDarkAqua ]] isEqualToString:NSAppearanceNameDarkAqua];
	controller.window.appearance = [NSAppearance appearanceNamed:dark ? NSAppearanceNameAqua : NSAppearanceNameDarkAqua];
	[grown viewDidChangeEffectiveAppearance]; // as AppKit does once it redraws
	CHECK(WaitUntil(^{ return (BOOL)!grown.loading; }));
	CHECK(grown.edited && grown.message == nil && [grown.rightTextView.string isEqualToString:@"short\n"]);
	controller.window.appearance = nil;
	[controller closeTab:nil]; // Don't Save

	CompareWindowController.alertHandler = nil;
	[controller close];
}

// Started on two files (named differently): just their comparison, which
// copies changes, undoes them and follows edits to those two files only.
static void TestFilePair ()
{
	NSString* base = [NSTemporaryDirectory() stringByAppendingPathComponent:[@"compare-files-" stringByAppendingString:NSUUID.UUID.UUIDString]];
	NSString* leftFolder  = [base stringByAppendingPathComponent:@"left"];
	NSString* rightFolder = [base stringByAppendingPathComponent:@"right"];
	for(NSString* folder in @[ leftFolder, rightFolder ])
		[NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
	NSString* left  = [leftFolder stringByAppendingPathComponent:@"old.txt"];
	NSString* right = [rightFolder stringByAppendingPathComponent:@"new.txt"];
	[@"one\ntwo\nthree\n" writeToFile:left atomically:NO encoding:NSUTF8StringEncoding error:nil];
	[@"one\n2\nthree\n" writeToFile:right atomically:NO encoding:NSUTF8StringEncoding error:nil];

	CompareWindowController* controller = [[CompareWindowController alloc] initWithLeftPath:left rightPath:right focus:nil];
	[controller.window setFrame:NSMakeRect(100, 100, 900, 320) display:NO];
	[controller showWindow:nil];
	CompareDiffView* diff = controller.selectedDiffView;
	CHECK(controller.isFileComparison);
	CHECK(diff.node == nil && controller.comparisonCount == 0); // not read on the main thread
	CHECK(diff.isShowingLoading && [diff.loadingText hasPrefix:@"Comparing the files…|"]);
	CHECK(controller.tabCount == 1 && diff != nil);
	CHECK([controller.window.title isEqualToString:@"old.txt ⇄ new.txt"]);
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > 0 && !diff.loading && diff.changeCount == 1); }));
	CHECK(controller.window.firstResponder == diff.leftTextView);
	CHECK([[diff sideHeaderTextOnLeft:YES] isEqualToString:[@"old.txt||" stringByAppendingString:left.stringByAbbreviatingWithTildeInPath]]);
	CHECK([[diff sideHeaderTextOnLeft:NO] isEqualToString:[@"new.txt||" stringByAppendingString:right.stringByAbbreviatingWithTildeInPath]]);

	// No trees: their menu items are off.
	NSMenuItem* mode = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(takeDisplayModeFrom:) keyEquivalent:@""];
	NSMenuItem* expand = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(expandAllFolders:) keyEquivalent:@""];
	CHECK(![controller validateMenuItem:mode] && ![controller validateMenuItem:expand]);

	// Copying the change shows it; Save writes the right file; undo puts it back.
	[NSApp sendAction:@selector(nextChange:) to:controller from:nil];
	[controller copyToRight:nil];
	CHECK(controller.lastProblem == nil);
	CHECK(WaitUntil(^{ return (BOOL)(!diff.loading && diff.changeCount == 0); }));
	CHECK([[NSString stringWithContentsOfFile:right encoding:NSUTF8StringEncoding error:nil] isEqualToString:@"one\n2\nthree\n"]);
	[controller saveDocument:nil];
	CHECK([[NSString stringWithContentsOfFile:right encoding:NSUTF8StringEncoding error:nil] isEqualToString:@"one\ntwo\nthree\n"]);
	[controller.window.undoManager undo];
	CHECK([[NSString stringWithContentsOfFile:right encoding:NSUTF8StringEncoding error:nil] isEqualToString:@"one\n2\nthree\n"]);
	CHECK(WaitUntil(^{ return (BOOL)(!diff.loading && diff.changeCount == 1); }));

	// Edited elsewhere: compared again. Other files beside them do not count.
	NSUInteger count = controller.comparisonCount;
	[@"one\n2\nthree\nfour\n" writeToFile:right atomically:YES encoding:NSUTF8StringEncoding error:nil];
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > count && !diff.loading && diff.changeCount == 2); }));
	Spin(1.5); // an atomic save's later events
	NSUInteger events = controller.fileEventCount;
	count = controller.comparisonCount;
	[@"x\n" writeToFile:[leftFolder stringByAppendingPathComponent:@"other.txt"] atomically:NO encoding:NSUTF8StringEncoding error:nil];
	CHECK(WaitUntil(^{ return (BOOL)(controller.fileEventCount > events); }));
	Spin(1.5);
	CHECK(controller.comparisonCount == count);

	// Swapping puts the right file on the left.
	count = controller.comparisonCount;
	[controller swapSides:nil];
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > count && !diff.loading && diff.changeCount == 2); }));
	CHECK([controller.window.title isEqualToString:@"new.txt ⇄ old.txt"]);
	CHECK([[diff sideHeaderTextOnLeft:YES] hasPrefix:@"new.txt||"]);
	CHECK([diff.leftTextView.string isEqualToString:@"one\n2\nthree\nfour\n"]);

	[controller close];
	[NSFileManager.defaultManager removeItemAtPath:base error:nil];
}

// Two files in Git worktrees: each side's header shows its branch.
static void TestFilePairBranches (compare_fixture_t const& fixture)
{
	NSString* left  = [fixture.left stringByAppendingPathComponent:@"multi.txt"];
	NSString* right = [fixture.right stringByAppendingPathComponent:@"multi.txt"];
	CompareWindowController* controller = [[CompareWindowController alloc] initWithLeftPath:left rightPath:right focus:nil];
	[controller showWindow:nil];
	CompareDiffView* diff = controller.selectedDiffView;
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > 0 && !diff.loading); }));
	CHECK([[diff sideHeaderTextOnLeft:YES] isEqualToString:[@"multi.txt|main|" stringByAppendingString:left.stringByAbbreviatingWithTildeInPath]]);
	CHECK([[diff sideHeaderTextOnLeft:NO] isEqualToString:[@"multi.txt|feature|" stringByAppendingString:right.stringByAbbreviatingWithTildeInPath]]);
	[controller close];
}

static CompareNode* RootOf (CompareWindowController* controller)
{
	return [controller valueForKey:@"_root"];
}

// View → Swap Left and Right mirrors the comparison and keeps the window's
// state: open file tabs, expanded folders and the selection.
static void TestSwapSides (compare_fixture_t const& fixture)
{
	CompareWindowController* controller = Open(fixture, nil);
	NSOutlineView* left = [controller outlineViewForLeftSide:YES];
	CompareDiffView* diff = Show(controller, @"multi.txt");
	CHECK(WaitUntil(^{ return (BOOL)(!diff.loading && diff.changeCount == 2); }));
	[controller selectTabAtIndex:0];
	[controller expandAllFolders:nil]; // earlier tests saved this pair collapsed
	SelectRow(left, @"deep/a/b.txt");
	CHECK([RootOf(controller) nodeAtRelativePath:@"gone.txt"].status == CompareStatusLeftOnly);

	NSMenuItem* swap = [compare::view_menu() itemWithTitle:@"Swap Left and Right"];
	CHECK(swap.action == @selector(swapSides:) && [controller validateMenuItem:swap]);
	NSUInteger count = controller.comparisonCount;
	[NSApp sendAction:swap.action to:controller from:swap];
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > count && Loaded(controller)); }));
	[controller.window layoutIfNeeded];

	CHECK([controller.leftPath isEqualToString:fixture.right] && [controller.rightPath isEqualToString:fixture.left]);
	CHECK([RootOf(controller) nodeAtRelativePath:@"gone.txt"].status == CompareStatusRightOnly);
	CHECK([controller.window.title isEqualToString:@"feature ⇄ main"]);
	CHECK(RowFor(left, @"deep/a/b.txt") != -1 && left.selectedRow == RowFor(left, @"deep/a/b.txt")); // still expanded and selected
	CHECK(Aligned(controller));
	CHECK(controller.tabCount == 2);
	CHECK(WaitUntil(^{ return (BOOL)(!diff.loading && diff.changeCount == 2); }));
	CHECK([[diff sideHeaderTextOnLeft:YES] hasPrefix:@"multi.txt|feature|"]);
	CHECK([[diff leftTextView].string isEqualToString:Contents(fixture.right, @"multi.txt")]);

	// And back.
	count = controller.comparisonCount;
	[controller swapSides:nil];
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > count && Loaded(controller)); }));
	CHECK([controller.leftPath isEqualToString:fixture.left]);
	CHECK([RootOf(controller) nodeAtRelativePath:@"gone.txt"].status == CompareStatusLeftOnly);
	[controller close];
}

// A copy redone after swapping still goes into the folder it went into.
static void TestRedoAfterSwap (compare_fixture_t const& fixture)
{
	CompareWindowController* controller = Open(fixture, nil);
	NSString* leftContents = Contents(fixture.left, @"grown.txt");
	NSString* rightContents = Contents(fixture.right, @"grown.txt");
	SelectRow([controller outlineViewForLeftSide:YES], @"grown.txt");
	[controller copyToRight:nil];
	CHECK([Contents(fixture.right, @"grown.txt") isEqualToString:leftContents]);
	[controller.window.undoManager undo];
	CHECK([Contents(fixture.right, @"grown.txt") isEqualToString:rightContents]);

	NSUInteger count = controller.comparisonCount;
	[controller swapSides:nil];
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > count && Loaded(controller)); }));
	[controller.window.undoManager redo];
	CHECK(controller.lastProblem == nil);
	CHECK([Contents(fixture.right, @"grown.txt") isEqualToString:leftContents]); // not the other way
	CHECK([Contents(fixture.left, @"grown.txt") isEqualToString:leftContents]);
	[controller close];
}

// File → New Comparison… (and Compare started without anything to compare):
// Compare is enabled only for two folders or two files, not the same twice.
static void TestChooser (compare_fixture_t const& fixture)
{
	CompareChooserWindowController* chooser = [CompareChooserWindowController new];
	__block NSArray* compared = nil;
	chooser.compareHandler = ^(NSString* left, NSString* right){ compared = @[ left, right ]; };
	[chooser showWindow:nil];
	CHECK(chooser.window.isVisible && [chooser.window.title isEqualToString:@"New Comparison"]);

	// Nothing chosen yet.
	CHECK(chooser.problem != nil && !chooser.compareButton.enabled);
	Snapshot(chooser, @"chooser-empty");
	[chooser compare:nil];
	CHECK(compared == nil && chooser.window.isVisible);

	// A folder and a file.
	chooser.leftPath  = fixture.left;
	chooser.rightPath = [fixture.right stringByAppendingPathComponent:@"multi.txt"];
	CHECK([chooser.problem containsString:@"is a folder"] && !chooser.compareButton.enabled);
	Snapshot(chooser, @"chooser-problem");

	// The same folder twice.
	chooser.rightPath = fixture.left;
	CHECK([chooser.problem containsString:@"Both sides"] && !chooser.compareButton.enabled);

	// Two files.
	chooser.leftPath  = [fixture.left stringByAppendingPathComponent:@"multi.txt"];
	chooser.rightPath = [fixture.right stringByAppendingPathComponent:@"multi.txt"];
	CHECK(chooser.problem == nil && chooser.compareButton.enabled);

	// Two folders: Compare hands them over and closes the window.
	chooser.leftPath  = fixture.left;
	chooser.rightPath = fixture.right;
	CHECK(chooser.problem == nil && chooser.compareButton.enabled);
	Snapshot(chooser, @"chooser");

	// ⇄ swaps them.
	[NSApp sendAction:@selector(swapSides:) to:chooser from:nil];
	CHECK([chooser.leftPath isEqualToString:fixture.right] && [chooser.rightPath isEqualToString:fixture.left]);
	[NSApp sendAction:@selector(swapSides:) to:chooser from:nil];

	[chooser.compareButton performClick:nil];
	CHECK([compared isEqual:(@[ fixture.left, fixture.right ])]);
	CHECK(!chooser.window.isVisible);
}

// The strip between the sides follows each row of a change: orange where a
// line changed on both sides, neutral where only one side has lines (as
// beside unchanged rows).
static void TestStripFollowsRows ()
{
	NSString* base = [NSTemporaryDirectory() stringByAppendingPathComponent:[@"compare-strip-" stringByAppendingString:NSUUID.UUID.UUIDString]];
	[NSFileManager.defaultManager createDirectoryAtPath:base withIntermediateDirectories:YES attributes:nil error:nil];
	NSString* left  = [base stringByAppendingPathComponent:@"left.txt"];
	NSString* right = [base stringByAppendingPathComponent:@"right.txt"];
	[@"a\nb\nc\n" writeToFile:left atomically:NO encoding:NSUTF8StringEncoding error:nil];
	[@"a\nB\nx1\nx2\nx3\nc\n" writeToFile:right atomically:NO encoding:NSUTF8StringEncoding error:nil];

	CompareWindowController* controller = [[CompareWindowController alloc] initWithLeftPath:left rightPath:right focus:nil];
	[controller.window setFrame:NSMakeRect(100, 100, 900, 320) display:NO];
	[controller showWindow:nil];
	CompareDiffView* diff = controller.selectedDiffView;
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > 0 && !diff.loading && diff.changeCount == 1); }));
	CHECK([diff stripTintForRow:0] == nil);                       // a
	CHECK([diff stripTintForRow:1] == compare::modified_color()); // b → B
	for(long row = 2; row <= 4; ++row)                           // x1 … x3, only on the right
		CHECK([diff stripTintForRow:row] == nil);
	CHECK([diff stripTintForRow:5] == nil);                       // c
	Snapshot(controller, @"strip");

	[controller close];
	[NSFileManager.defaultManager removeItemAtPath:base error:nil];
}

// While there is no tree yet, a spinner and how far the comparison has got
// cover the empty trees; refreshing a tree that is shown keeps the trees.
static void TestLoadingIndicator (compare_fixture_t const& fixture)
{
	CompareWindowController* controller = [[CompareWindowController alloc] initWithLeftPath:fixture.left rightPath:fixture.right focus:nil];
	[controller.window setFrame:NSMakeRect(100, 100, 900, 320) display:NO];
	NSTextField* detail = [controller valueForKey:@"_loadingDetail"];
	CHECK(controller.isShowingLoading && controller.comparisonCount == 0);
	CHECK(detail.stringValue.length > 0);
	Snapshot(controller, @"loading");
	[controller showWindow:nil];
	CHECK(WaitUntil(^{ return Loaded(controller); }));
	CHECK(!controller.isShowingLoading);

	// It counted the files as it compared them.
	[controller updateLoadingProgress];
	NSArray* words = [detail.stringValue componentsSeparatedByString:@" "];
	CHECK(words.count == 5 && [words[0] isEqualToString:words[2]] && [detail.stringValue hasSuffix:@"files compared"] && [words[0] integerValue] > 0);

	// A refresh keeps the tree in view.
	NSUInteger count = controller.comparisonCount;
	[controller refresh:nil];
	CHECK(!controller.isShowingLoading);
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > count && Loaded(controller)); }));

	// Swapping has no tree to show until it is compared again.
	count = controller.comparisonCount;
	[controller swapSides:nil];
	CHECK(controller.isShowingLoading);
	Snapshot(controller, @"loading-shown");
	// Over the trees only: the bar (summary, search, refresh) stays usable.
	NSView* overlay = [controller valueForKey:@"_loadingView"];
	NSView* summary = [controller valueForKey:@"_summaryLabel"];
	CHECK(NSMaxY([overlay convertRect:overlay.bounds toView:nil]) <= NSMinY([summary convertRect:summary.bounds toView:nil]));
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > count && Loaded(controller)); }));
	CHECK(!controller.isShowingLoading);
	[controller close];
}

// Opening a file: a spinner, its name and size, and the step, over the empty
// text until it is shown; reloading a file that is shown keeps the text.
static void TestFileLoadingIndicator (compare_fixture_t const& fixture)
{
	CompareWindowController* controller = Open(fixture, nil);
	NSOutlineView* left = [controller outlineViewForLeftSide:YES];
	[controller expandAllFolders:nil];
	SelectRow(left, @"multi.txt");
	[NSApp sendAction:left.doubleAction to:left.target from:left];
	CompareDiffView* diff = controller.selectedDiffView;
	CHECK(diff.loading && diff.isShowingLoading && diff.message == nil);
	CHECK([diff.loadingText hasPrefix:@"Opening “multi.txt”…|"] && [diff.loadingText containsString:@"bytes · "]);
	Snapshot(controller, @"file-loading");
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }));
	CHECK(!diff.isShowingLoading && diff.changeCount == 2);

	[diff showNode:diff.node keepingChange:YES];
	CHECK(diff.loading && !diff.isShowingLoading); // the text stays while it reloads
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }));
	CHECK(!diff.isShowingLoading && diff.changeCount == 2);
	[controller close];

	// A large file in a language with a grammar: the lines are counted as
	// they are highlighted.
	NSString* base = [NSTemporaryDirectory() stringByAppendingPathComponent:[@"compare-large-" stringByAppendingString:NSUUID.UUID.UUIDString]];
	[NSFileManager.defaultManager createDirectoryAtPath:base withIntermediateDirectories:YES attributes:nil error:nil];
	NSMutableString* text = [NSMutableString string];
	for(int i = 0; i < 20000; ++i)
		[text appendFormat:@"keyword line %d // note\n", i];
	NSString* leftFile  = [base stringByAppendingPathComponent:@"left.cmpt"];
	NSString* rightFile = [base stringByAppendingPathComponent:@"right.cmpt"];
	[text writeToFile:leftFile atomically:NO encoding:NSUTF8StringEncoding error:nil];
	[[text stringByAppendingString:@"keyword extra\n"] writeToFile:rightFile atomically:NO encoding:NSUTF8StringEncoding error:nil];
	controller = [[CompareWindowController alloc] initWithLeftPath:leftFile rightPath:rightFile focus:nil];
	[controller showWindow:nil];
	diff = controller.selectedDiffView;
	CHECK(WaitUntil(^{ return (BOOL)[diff.loadingText containsString:@"Highlighting: "]; }));
	CHECK([diff.loadingText hasPrefix:@"Opening “left.cmpt”…|"] && [diff.loadingText containsString:@" of 40,001 lines"]);
	// Slow in a sanitizer build: allow it time.
	NSDate* deadline = [NSDate dateWithTimeIntervalSinceNow:120];
	while((controller.comparisonCount == 0 || diff.loading) && deadline.timeIntervalSinceNow > 0)
		[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > 0 && !diff.loading); }));
	CHECK(!diff.isShowingLoading && diff.changeCount == 1);
	[controller close];
	[NSFileManager.defaultManager removeItemAtPath:base error:nil];
}

// The other tree follows a selection as it changes (posted while a click is
// still tracked), not only once it has changed (when the button comes up).
static void TestSelectionFollowsAtOnce (compare_fixture_t const& fixture)
{
	CompareWindowController* controller = Open(fixture, nil);
	NSOutlineView* left  = [controller outlineViewForLeftSide:YES];
	NSOutlineView* right = [controller outlineViewForLeftSide:NO];
	[left deselectAll:nil];
	NSInteger row = RowFor(left, @"grown.txt");
	CHECK(row != -1 && right.selectedRow == -1);

	// The left row is selected as a tracked click does it: no “did change” yet.
	[controller setValue:@YES forKey:@"_synchronizing"];
	[left selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
	[controller setValue:@NO forKey:@"_synchronizing"];
	CHECK(right.selectedRow == -1);
	[NSNotificationCenter.defaultCenter postNotificationName:NSOutlineViewSelectionIsChangingNotification object:left];
	CHECK(right.selectedRow == row);
	[controller close];
}

// Edit → Find in a file tab: both sides searched as you type, matches
// highlighted, the current one selected, and next and previous wrap around.
static void TestFindInFile (compare_fixture_t const& fixture)
{
	CompareWindowController* controller = Open(fixture, nil);
	[controller.window makeKeyAndOrderFront:nil];
	CompareDiffView* diff = Show(controller, @"multi.txt");
	CHECK(WaitUntil(^{ return (BOOL)(!diff.loading && diff.changeCount == 2); }));
	NSMenu* menu = compare::find_menu();
	NSMenuItem* find = [menu itemWithTitle:@"Find…"];
	NSMenuItem* next = [menu itemWithTitle:@"Find Next"];
	CHECK([find.keyEquivalent isEqualToString:@"f"] && [next.keyEquivalent isEqualToString:@"g"] && [[menu itemWithTitle:@"Find Previous"].keyEquivalent isEqualToString:@"G"]);
	CHECK([controller validateMenuItem:find] && ![controller validateMenuItem:next]);

	// Find… shows the bar with the field focused.
	[NSApp sendAction:find.action to:controller from:find];
	NSSearchField* field = [diff valueForKey:@"_findField"];
	CHECK(diff.findBarVisible);
	CHECK([controller.window.firstResponder isKindOfClass:NSText.class] && ((NSText*)controller.window.firstResponder).delegate == (id)field);

	// Only the right side has “changed” (lines 3 and 16).
	diff.findString = @"changed";
	CHECK(diff.findMatchCount == 2 && diff.currentFindMatch == 0);
	NSTextView* right = diff.rightTextView;
	CHECK([[right.string substringWithRange:right.selectedRange] isEqualToString:@"changed"]);
	CHECK([[right.string substringToIndex:right.selectedRange.location] hasSuffix:@"line 3 "]);
	CHECK([right.layoutManager temporaryAttribute:NSBackgroundColorAttributeName atCharacterIndex:right.selectedRange.location effectiveRange:nullptr] != nil);
	CHECK([controller validateMenuItem:next]);
	[NSApp sendAction:next.action to:controller from:next];
	CHECK(diff.currentFindMatch == 1 && [[right.string substringToIndex:right.selectedRange.location] hasSuffix:@"line 16 "]);
	[NSApp sendAction:next.action to:controller from:next];
	CHECK(diff.currentFindMatch == 0); // wraps around
	[controller findPreviousInComparison:nil];
	CHECK(diff.currentFindMatch == 1);
	CHECK([[[diff valueForKey:@"_findCountLabel"] stringValue] isEqualToString:@"2 of 2"]);

	// Both sides, in reading order: row by row, left before right. It starts
	// from the first match in view, as an incremental find does.
	diff.findString = @"line 1";
	CHECK(diff.findMatchCount == 22); // line 1 and 10–19, on each side
	NSTextView* left = diff.leftTextView;
	auto rowOf = ^NSUInteger(NSTextView* textView){
		return [[textView.string substringToIndex:textView.selectedRange.location] componentsSeparatedByString:@"\n"].count;
	};
	NSUInteger previousRow = 0;
	BOOL previousLeft = NO, ordered = YES;
	NSInteger first = diff.currentFindMatch;
	for(NSInteger step = 0; step < 22; ++step)
	{
		NSInteger index = (first + step) % 22;
		if(index == 0)
			previousRow = 0;
		NSTextView* side = diff.currentFindMatchIsOnLeft ? left : right;
		ordered &= [[side.string substringWithRange:side.selectedRange] isEqualToString:@"line 1"];
		NSUInteger row = rowOf(side);
		ordered &= index == 0 || row > previousRow || (row == previousRow && previousLeft && !diff.currentFindMatchIsOnLeft);
		previousRow = row;
		previousLeft = diff.currentFindMatchIsOnLeft;
		[diff findNext:nil];
	}
	CHECK(ordered && diff.currentFindMatch == first);

	// Match Case.
	diff.findString = @"LINE";
	CHECK(diff.findMatchCount == 40);
	diff.matchesCase = YES;
	CHECK(diff.findMatchCount == 0 && [[[diff valueForKey:@"_findCountLabel"] stringValue] isEqualToString:@"No matches"]);
	diff.matchesCase = NO;

	// Done (or Esc) hides it and its highlights.
	diff.findString = @"changed";
	NSUInteger location = right.selectedRange.location;
	[diff hideFindBar:nil];
	CHECK(!diff.findBarVisible && diff.findMatchCount == 0);
	CHECK([right.layoutManager temporaryAttribute:NSBackgroundColorAttributeName atCharacterIndex:location effectiveRange:nullptr] == nil);

	// In the Files tab, Find… goes to the name filter.
	[controller selectTabAtIndex:0];
	[NSApp sendAction:find.action to:controller from:find];
	CHECK([controller.window.firstResponder isKindOfClass:NSText.class] && ((NSText*)controller.window.firstResponder).delegate == [controller valueForKey:@"_searchField"]);
	[controller close];

	// A match out of view is scrolled to, both sides together.
	NSString* base = [NSTemporaryDirectory() stringByAppendingPathComponent:[@"compare-find-" stringByAppendingString:NSUUID.UUID.UUIDString]];
	[NSFileManager.defaultManager createDirectoryAtPath:base withIntermediateDirectories:YES attributes:nil error:nil];
	NSMutableString* text = [NSMutableString string];
	for(int i = 1; i <= 400; ++i)
		[text appendFormat:@"row %d\n", i];
	NSString* leftFile  = [base stringByAppendingPathComponent:@"left.txt"];
	NSString* rightFile = [base stringByAppendingPathComponent:@"right.txt"];
	[text writeToFile:leftFile atomically:NO encoding:NSUTF8StringEncoding error:nil];
	[[text stringByReplacingOccurrencesOfString:@"row 300\n" withString:@"changed 300\n"] writeToFile:rightFile atomically:NO encoding:NSUTF8StringEncoding error:nil];
	controller = [[CompareWindowController alloc] initWithLeftPath:leftFile rightPath:rightFile focus:nil];
	[controller.window setFrame:NSMakeRect(100, 100, 900, 320) display:NO];
	[controller showWindow:nil];
	diff = controller.selectedDiffView;
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > 0 && !diff.loading && diff.changeCount == 1); }));
	[diff showFindBar:nil];
	diff.findString = @"row 50\n";
	[controller.window layoutIfNeeded];
	NSClipView* leftClip  = diff.leftTextView.enclosingScrollView.contentView;
	NSClipView* rightClip = diff.rightTextView.enclosingScrollView.contentView;
	CHECK(diff.findMatchCount == 2);
	NSRect matchRect = [diff.leftTextView firstRectForCharacterRange:diff.leftTextView.selectedRange actualRange:nullptr];
	matchRect = [diff.leftTextView convertRect:[diff.leftTextView.window convertRectFromScreen:matchRect] fromView:nil];
	CHECK(NSIntersectsRect(matchRect, leftClip.documentVisibleRect));
	CHECK(NSMinY(leftClip.bounds) == NSMinY(rightClip.bounds));
	Snapshot(controller, @"find");
	[controller close];
	[NSFileManager.defaultManager removeItemAtPath:base error:nil];
}

// A first change far down: both sides open scrolled to it, together.
static void TestScrollToDistantChange ()
{
	NSString* base = [NSTemporaryDirectory() stringByAppendingPathComponent:[@"compare-scroll-" stringByAppendingString:NSUUID.UUID.UUIDString]];
	[NSFileManager.defaultManager createDirectoryAtPath:base withIntermediateDirectories:YES attributes:nil error:nil];
	NSMutableString* text = [NSMutableString string];
	for(int i = 1; i <= 400; ++i)
		[text appendFormat:@"line %d\n", i];
	NSString* left  = [base stringByAppendingPathComponent:@"left.txt"];
	NSString* right = [base stringByAppendingPathComponent:@"right.txt"];
	[text writeToFile:left atomically:NO encoding:NSUTF8StringEncoding error:nil];
	[[text stringByReplacingOccurrencesOfString:@"line 300\n" withString:@"changed 300\n"] writeToFile:right atomically:NO encoding:NSUTF8StringEncoding error:nil];

	CompareWindowController* controller = [[CompareWindowController alloc] initWithLeftPath:left rightPath:right focus:nil];
	[controller.window setFrame:NSMakeRect(100, 100, 900, 320) display:NO];
	[controller showWindow:nil];
	CompareDiffView* diff = controller.selectedDiffView;
	CHECK(WaitUntil(^{ return (BOOL)(controller.comparisonCount > 0 && !diff.loading && diff.changeCount == 1); }));
	Spin(1); // background layout, which used to pull the sides back
	[controller.window displayIfNeeded];
	NSClipView* leftClip  = diff.leftTextView.enclosingScrollView.contentView;
	NSClipView* rightClip = diff.rightTextView.enclosingScrollView.contentView;
	CHECK(NSMinY(leftClip.bounds) > 0);
	CHECK(NSMinY(rightClip.bounds) == NSMinY(leftClip.bounds));

	[controller close];
	[NSFileManager.defaultManager removeItemAtPath:base error:nil];
}

static void TestFocus (compare_fixture_t const& fixture)
{
	CompareWindowController* controller = Open(fixture, @"deep/a");
	NSOutlineView* left  = [controller outlineViewForLeftSide:YES];
	NSOutlineView* right = [controller outlineViewForLeftSide:NO];
	CHECK(RowFor(left, @"deep/a/b.txt") != -1);
	CHECK(RowFor(right, @"deep/a/b.txt") != -1);
	CHECK(Aligned(controller));

	// Re-requesting the window with another focus reveals it.
	controller.focus = @"newdir";
	CHECK(RowFor(left, @"newdir/x.txt") != -1);
	CHECK(Aligned(controller));
	[controller close];
}

// Language servers set up with TextMate's lspCommand setting (here a fake
// one, tests/fake_compare_lsp.py): each side's file gets the server for its
// own folder; definitions go to the same file, another file's tab or TextMate.
#if defined(COMPARE_TEST_PYTHON)
static NSRange RangeAfter (NSString* string, NSString* prefix, NSString* word)
{
	NSRange found = [string rangeOfString:[prefix stringByAppendingString:word]];
	return found.location == NSNotFound ? found : NSMakeRange(found.location + prefix.length, word.length);
}

static void TestLanguageServer ()
{
	compare_fixture_t folders;
	NSString* base = CompareCanonicalPath(NSTemporaryDirectory());
	base = [base stringByAppendingPathComponent:[@"compare-lsp-" stringByAppendingString:NSUUID.UUID.UUIDString]];
	folders.left  = [base stringByAppendingPathComponent:@"left"];
	folders.right = [base stringByAppendingPathComponent:@"right"];
	NSString* outside = [base stringByAppendingPathComponent:@"outside"];
	NSString* properties = [NSString stringWithFormat:@"lspCommand = \"%@ %@ %@\"\n", @COMPARE_TEST_PYTHON, @COMPARE_FAKE_LSP, outside];
	for(NSString* folder in @[ folders.left, folders.right ])
	{
		CHECK(compare_fixture::write(folder, @".tm_properties", properties) == nil);
		CHECK(compare_fixture::write(folder, @".clangd", @"") == nil); // the workspace root marker
		CHECK(compare_fixture::write(folder, @"lib.cmpt", @"// shared\nfunc shared\n") == nil);
	}
	CHECK(compare_fixture::write(folders.left,  @"main.cmpt", @"func helper\ncall helper\ncall shared\ncall external\ncall util\n") == nil);
	CHECK(compare_fixture::write(folders.right, @"main.cmpt", @"// right\nfunc helper\ncall helper\ncall shared\ncall external\ncall util\n") == nil);
	CHECK(compare_fixture::write(folders.left,  @"util.cmpt", @"// util\n// inserted\n// lines\nfunc util\n") == nil);
	CHECK(compare_fixture::write(folders.right, @"util.cmpt", @"// util\nfunc util\n") == nil);
	CHECK(compare_fixture::write(outside, @"ext.cmpt", @"// outside\n/* é */ func external\n") == nil);

	NSMutableArray<NSURL*>* opened = [NSMutableArray array];
	CompareWindowController.editHandler = ^(NSArray<NSURL*>* urls){ [opened addObjectsFromArray:urls]; };
	CompareWindowController* controller = Open(folders, nil);
	[controller.window setFrame:NSMakeRect(100, 100, 1000, 600) display:NO];
	[controller.window makeKeyAndOrderFront:nil];
	CompareDiffView* diff = Show(controller, @"main.cmpt");
	CHECK(WaitUntil(^{ return (BOOL)([diff isLanguageServerReadyOnLeft:YES] && [diff isLanguageServerReadyOnLeft:NO]); }));
	NSMenuItem* goToDefinition = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(goToDefinition:) keyEquivalent:@""];
	CHECK([diff validateMenuItem:goToDefinition]);

	// In the same file: selects the definition on that side.
	NSTextView* left = diff.leftTextView;
	[diff goToDefinitionAtIndex:RangeAfter(left.string, @"call ", @"helper").location + 2 onLeft:YES];
	NSRange expected = RangeAfter(left.string, @"func ", @"helper");
	CHECK(WaitUntil(^{ return NSEqualRanges(left.selectedRange, expected); }));

	// ⌘-click does the same, on the right.
	NSTextView* right = diff.rightTextView;
	NSUInteger call = RangeAfter(right.string, @"call ", @"helper").location;
	NSRect glyph = [right.layoutManager boundingRectForGlyphRange:[right.layoutManager glyphRangeForCharacterRange:NSMakeRange(call + 1, 1) actualCharacterRange:nullptr] inTextContainer:right.textContainer];
	NSPoint point = [right convertPoint:NSMakePoint(NSMidX(glyph) + right.textContainerOrigin.x, NSMidY(glyph) + right.textContainerOrigin.y) toView:nil];
	NSEvent* click = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:point modifierFlags:NSEventModifierFlagCommand timestamp:0 windowNumber:controller.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
	[right mouseDown:click];
	NSRange expectedRight = RangeAfter(right.string, @"func ", @"helper");
	CHECK(WaitUntil(^{ return NSEqualRanges(right.selectedRange, expectedRight); }));
	CHECK(controller.window.firstResponder == right);

	// Hover: the signature and the documentation.
	[diff showHoverAtIndex:call onLeft:NO];
	CHECK(WaitUntil(^{ return (BOOL)(diff.hoverText != nil); }));
	CHECK([diff.hoverText isEqualToString:@"func helper\n\nDocs for helper."]);

	// With unsaved copies a side's text no longer matches the server's file:
	// it is not asked until saved; the other side still is.
	diff.changeHandler(diff, 0, NO); // the right's first line, copied to the left
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }) && [diff isEditedOnLeft:YES]);
	[controller.window makeFirstResponder:left];
	CHECK(![diff validateMenuItem:goToDefinition]);
	left.selectedRange = NSMakeRange(0, 0);
	[diff goToDefinitionAtIndex:RangeAfter(left.string, @"call ", @"helper").location onLeft:YES];
	Spin(0.5);
	CHECK(NSEqualRanges(left.selectedRange, NSMakeRange(0, 0)));
	[diff showHoverAtIndex:RangeAfter(left.string, @"call ", @"helper").location onLeft:YES];
	Spin(0.5);
	CHECK(diff.hoverText == nil);
	[controller.window makeFirstResponder:right];
	CHECK([diff validateMenuItem:goToDefinition]);
	[controller.window.undoManager undo];
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }) && !diff.edited);
	[controller.window makeFirstResponder:left];
	CHECK([diff validateMenuItem:goToDefinition]);

	// In another file of the right folder (identical on both sides): its
	// tab opens, on the right, at the definition.
	NSUInteger tabs = controller.tabCount;
	[diff goToDefinitionAtIndex:RangeAfter(right.string, @"call ", @"shared").location onLeft:NO];
	CHECK(WaitUntil(^{ return (BOOL)(controller.tabCount == tabs + 1 && !controller.selectedDiffView.loading && controller.selectedDiffView.rightTextView.selectedRange.length); }));
	CompareDiffView* lib = controller.selectedDiffView;
	CHECK([lib.node.relativePath isEqualToString:@"lib.cmpt"]);
	CHECK(NSEqualRanges(lib.rightTextView.selectedRange, RangeAfter(lib.rightTextView.string, @"func ", @"shared")));
	CHECK(controller.window.firstResponder == lib.rightTextView);
	CHECK(opened.count == 0);

	// Into a tab with unsaved copies above the definition: the server's
	// position is in the file on disk, so it moves with the copied lines.
	CompareDiffView* util = Show(controller, @"util.cmpt");
	CHECK(WaitUntil(^{ return (BOOL)!util.loading; }));
	[controller copyToRight:nil]; // two lines inserted above “func util” on the right
	CHECK(WaitUntil(^{ return (BOOL)!util.loading; }) && [util isEditedOnLeft:NO]);
	[controller selectTabAtIndex:1];
	[diff goToDefinitionAtIndex:RangeAfter(right.string, @"call ", @"util").location onLeft:NO];
	CHECK(WaitUntil(^{ return (BOOL)(controller.selectedDiffView == util && util.rightTextView.selectedRange.length); }));
	CHECK(NSEqualRanges(util.rightTextView.selectedRange, RangeAfter(util.rightTextView.string, @"func ", @"util")));
	// The file also changes on disk; the tab keeps its copies, and the server
	// answers for the newer file: mapped from that, not from what the tab read.
	CHECK(compare_fixture::write(folders.right, @"util.cmpt", @"// newer\n// util\nfunc util\n") == nil);
	NSRange definition = RangeAfter(util.rightTextView.string, @"func ", @"util");
	BOOL landed = NO;
	for(int attempt = 0; attempt < 20 && !landed; ++attempt) // until the server has the newer file
	{
		[controller selectTabAtIndex:1];
		util.rightTextView.selectedRange = NSMakeRange(0, 0);
		[diff goToDefinitionAtIndex:RangeAfter(right.string, @"call ", @"util").location onLeft:NO];
		for(NSDate* until = [NSDate dateWithTimeIntervalSinceNow:1]; !landed && until.timeIntervalSinceNow > 0; )
		{
			[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
			landed = controller.selectedDiffView == util && NSEqualRanges(util.rightTextView.selectedRange, definition);
		}
	}
	CHECK(landed && util.edited);
	[controller.window.undoManager undo];
	CHECK(WaitUntil(^{ return (BOOL)(!util.loading && !util.edited); }));
	[controller selectTabAtIndex:1];

	// Outside the compared folders: TextMate opens it at the definition.
	[controller selectTabAtIndex:1];
	[diff goToDefinitionAtIndex:RangeAfter(left.string, @"call ", @"external").location onLeft:YES];
	CHECK(WaitUntil(^{ return (BOOL)(opened.count == 1); }));
	NSInteger line = 0;
	CHECK([CompareCanonicalPath(EditedPath(opened.firstObject, &line)) isEqualToString:[outside stringByAppendingPathComponent:@"ext.cmpt"]]);
	CHECK(line == 2);
	// TextMate counts columns in UTF-8 bytes: “é” is one UTF-16 unit, two bytes.
	CHECK([opened.firstObject.query hasSuffix:@"&line=2&column=15"]);
	CHECK(controller.tabCount == tabs + 2); // lib.cmpt and util.cmpt

	// Nothing to go to: nothing changes.
	NSRange before = left.selectedRange;
	[diff goToDefinitionAtIndex:0 onLeft:YES]; // “func” itself
	Spin(0.5);
	CHECK(NSEqualRanges(left.selectedRange, before) && opened.count == 1);

	// A hover answered after the file was shown again (same file, same
	// server) is not shown: it was for the text shown before.
	[controller selectTabAtIndex:1];
	[diff showHoverAtIndex:call onLeft:NO];
	[diff showNode:diff.node keepingChange:YES]; // the answer can only come once the run loop runs
	CHECK(WaitUntil(^{ return (BOOL)!diff.loading; }));
	Spin(0.5);
	CHECK(diff.hoverText == nil);

	// Another comparison showing the same file shares its document; when it
	// stops using it, this one keeps its server.
	NSString* third = [base stringByAppendingPathComponent:@"third"];
	CHECK(compare_fixture::write(third, @".tm_properties", properties) == nil);
	CHECK(compare_fixture::write(third, @".clangd", @"") == nil);
	CHECK(compare_fixture::write(third, @"main.cmpt", @"// third\nfunc helper\ncall helper\n") == nil);
	compare_fixture_t others = folders;
	others.right = third;
	CompareWindowController* other = Open(others, nil);
	CompareDiffView* otherDiff = Show(other, @"main.cmpt");
	CHECK(WaitUntil(^{ return [otherDiff isLanguageServerReadyOnLeft:YES]; }));
	[otherDiff showMessage:@"Closed"]; // as when its tab or window closes
	CHECK([otherDiff hasLanguageServerOnLeft:YES] == NO);
	CHECK([diff hasLanguageServerOnLeft:YES]);
	left.selectedRange = NSMakeRange(0, 0);
	[diff goToDefinitionAtIndex:RangeAfter(left.string, @"call ", @"helper").location onLeft:YES];
	CHECK(WaitUntil(^{ return NSEqualRanges(left.selectedRange, expected); }));
	[other close];

	CompareWindowController.editHandler = nil;
	[controller close];
}
#endif

int main (int argc, char const* argv[])
{
	@autoreleasepool
	{
		[NSApplication sharedApplication];
		[NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
		RegisterDefaults(); // tab widths, as Compare.app's main does
		// A test bundle (grammar and themes) plus these defaults, in the argument domain.
		CHECK(syntax_fixture::install(@{ @"compareFilter": @0, @"compareIncludeIgnored": @NO, @"themeAppearance": @"auto", kUserDefaultsFoldersOnTopKey: @YES }));
		CompareWindowController.gitExecutable = @COMPARE_TEST_GIT;
		CompareWindowController.confirmsChanges = NO;
		// Settings change while windows are open, so not in the argument domain;
		// start from the default.
		[NSUserDefaults.standardUserDefaults removeObjectForKey:CompareExcludedNamesDefaultsKey];

		compare_fixture_t fixture = compare_fixture::create(@COMPARE_TEST_GIT);
		CHECK(fixture.error == nil);
		if(!fixture.error)
		{
			TestChangedFilter(fixture);
			TestFileTabs(fixture);
			TestSyntaxHighlighting();
#if defined(COMPARE_TEST_PYTHON)
			TestLanguageServer();
#endif
			TestViewMenuShortcuts();
			TestDisplayModeAcrossWindows(fixture);
			TestExpandAndCollapseAll(fixture);
			TestEditInTextMate(fixture);

			// Transfers change files: use a fixture of their own.
			compare_fixture_t writable = compare_fixture::create(@COMPARE_TEST_GIT);
			CHECK(writable.error == nil);
			if(!writable.error)
				TestTransfers(writable);

			compare_fixture_t unsaved = compare_fixture::create(@COMPARE_TEST_GIT);
			CHECK(unsaved.error == nil);
			if(!unsaved.error)
				TestUnsavedCopies(unsaved);

			compare_fixture_t live = compare_fixture::create(@COMPARE_TEST_GIT);
			CHECK(live.error == nil);
			if(!live.error)
				TestLiveRefreshAndSearch(live);

			compare_fixture_t ignoring = compare_fixture::create(@COMPARE_TEST_GIT);
			CHECK(ignoring.error == nil);
			if(!ignoring.error)
				TestIgnoreSetting(ignoring);
			TestFocus(fixture);
			TestFilePairBranches(fixture);
			TestSwapSides(fixture);
			TestChooser(fixture);
			TestLoadingIndicator(fixture);
			TestFileLoadingIndicator(fixture);
			TestSelectionFollowsAtOnce(fixture);
			TestFindInFile(fixture);

			compare_fixture_t redo = compare_fixture::create(@COMPARE_TEST_GIT);
			CHECK(redo.error == nil);
			if(!redo.error)
				TestRedoAfterSwap(redo);
		}
		TestFilePair();
		TestScrollToDistantChange();
		TestStripFollowsRows();

		if(Failures)
			fprintf(stderr, "compare-window: %d assertion(s) failed\n", Failures);
		else
			fprintf(stdout, "compare-window: all checks passed\n");
		return Failures ? 1 : 0;
	}
}
