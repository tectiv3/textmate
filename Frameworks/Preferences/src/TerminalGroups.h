#ifndef TERMINAL_GROUPS_H_7QK2M4XD
#define TERMINAL_GROUPS_H_7QK2M4XD

#import <Foundation/Foundation.h>

// A terminal group opens several terminal tabs at once (Settings → Terminal):
//   @{ @"name": @"Web dev", @"tabs": @[ @{ @"title": @"Server", @"command": @"npm run dev" }, … ] }
// A tab's command runs through the login shell and the tab closes when it
// exits; an empty command is a plain login shell. An empty title keeps the
// title the shell reports.

extern NSString* const kTerminalGroupNameKey;
extern NSString* const kTerminalGroupTabsKey;
extern NSString* const kTerminalGroupTabTitleKey;
extern NSString* const kTerminalGroupTabCommandKey;

// The valid groups in `value` (as stored in user defaults): each has a name,
// unique and not blank, and tabs whose title and command are strings (missing
// ones are empty). Anything else is left out.
NSArray<NSDictionary*>* TerminalGroupsFromValue (id value);

// The groups in user defaults.
NSArray<NSDictionary*>* TerminalGroups ();

// The group named `name` in `groups`, or nil.
NSDictionary* TerminalGroupNamed (NSArray<NSDictionary*>* groups, NSString* name);

// The group an empty terminal panel opens with; nil for a single terminal,
// also when the chosen group no longer exists or has no tabs.
NSDictionary* TerminalDefaultGroup ();

#endif /* end of include guard: TERMINAL_GROUPS_H_7QK2M4XD */
