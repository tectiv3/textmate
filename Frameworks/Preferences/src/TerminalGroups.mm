#import "TerminalGroups.h"
#import "Keys.h"

NSString* const kTerminalGroupNameKey       = @"name";
NSString* const kTerminalGroupTabsKey       = @"tabs";
NSString* const kTerminalGroupTabTitleKey   = @"title";
NSString* const kTerminalGroupTabCommandKey = @"command";

static NSString* StringOrEmpty (id value)
{
	return [value isKindOfClass:NSString.class] ? value : @"";
}

NSArray<NSDictionary*>* TerminalGroupsFromValue (id value)
{
	NSMutableArray* groups = [NSMutableArray array];
	if(![value isKindOfClass:NSArray.class])
		return groups;
	NSMutableSet* names = [NSMutableSet set];
	for(id group in value)
	{
		if(![group isKindOfClass:NSDictionary.class])
			continue;
		NSString* name = [StringOrEmpty(group[kTerminalGroupNameKey]) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
		if(!name.length || [names containsObject:name])
			continue;
		[names addObject:name];
		NSMutableArray* tabs = [NSMutableArray array];
		id storedTabs = group[kTerminalGroupTabsKey];
		for(id tab in [storedTabs isKindOfClass:NSArray.class] ? storedTabs : @[ ])
		{
			if([tab isKindOfClass:NSDictionary.class])
				[tabs addObject:@{ kTerminalGroupTabTitleKey: StringOrEmpty(tab[kTerminalGroupTabTitleKey]), kTerminalGroupTabCommandKey: StringOrEmpty(tab[kTerminalGroupTabCommandKey]) }];
		}
		[groups addObject:@{ kTerminalGroupNameKey: name, kTerminalGroupTabsKey: tabs }];
	}
	return groups;
}

NSArray<NSDictionary*>* TerminalGroups ()
{
	return TerminalGroupsFromValue([NSUserDefaults.standardUserDefaults objectForKey:kUserDefaultsTerminalGroupsKey]);
}

NSDictionary* TerminalGroupNamed (NSArray<NSDictionary*>* groups, NSString* name)
{
	for(NSDictionary* group in groups)
	{
		if([group[kTerminalGroupNameKey] isEqualToString:name])
			return group;
	}
	return nil;
}

NSDictionary* TerminalDefaultGroup ()
{
	NSString* name = [NSUserDefaults.standardUserDefaults stringForKey:kUserDefaultsTerminalDefaultGroupKey];
	NSDictionary* group = name.length ? TerminalGroupNamed(TerminalGroups(), name) : nil;
	return [group[kTerminalGroupTabsKey] count] ? group : nil;
}
