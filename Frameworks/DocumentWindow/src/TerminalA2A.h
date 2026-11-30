#import <Foundation/Foundation.h>
#import "EditorContextService.h"

// Task state and terminal registration are confined to the main thread.
@interface TerminalA2A : NSObject
- (instancetype)initWithDirectory:(NSString*)directory;
- (NSDictionary*)perform:(NSString*)method arguments:(NSDictionary*)arguments
                 session:(NSString*)session peer:(pid_t)peer provider:(EditorContextProvider)provider;
- (void)revokeSession:(NSString*)session;
// Queues a prompt, under `key`, for the agent in a terminal session; the terminal
// types it once that agent can take a prompt. Nil `text` withdraws the prompt.
// Set by the owner of the sessions.
@property (copy) void (^terminalInput)(NSString* session, NSString* key, NSString* text);
// Called when a session's MCP process ends (its agent quit or crashed).
@property (copy) void (^sessionEnded)(NSString* session);
- (void)shutdown;
@end
