#import <Foundation/Foundation.h>

@class OakDocument;

typedef void (^EditorContextAction)(double deadline, BOOL (^canCommit)(void), void (^completion)(NSDictionary*));

// Capture on the main thread; await on a worker thread. Query snapshots render
// there; asynchronous editor actions return to the main thread to query or commit.
@interface EditorContextSnapshot : NSObject
+ (instancetype)response:(NSDictionary*)response;
+ (instancetype)renderer:(NSDictionary* (^)(double deadline))renderer;
+ (instancetype)action:(EditorContextAction)action;
- (NSDictionary*)renderBefore:(double)deadline;
@end

typedef EditorContextSnapshot* (^EditorContextProvider)(NSString* method, NSDictionary* arguments);
@interface EditorContextService : NSObject
+ (instancetype)sharedService;
- (NSDictionary<NSString*, NSString*>*)environmentForSession:(NSUUID*)session provider:(EditorContextProvider)provider;
// `input` queues a prompt, under a key, for the agent in the session's terminal,
// for A2A to announce a review request there; nil text withdraws it. `status`
// receives the agent's state as its hooks report it (report_agent_status), and
// `clear` once its MCP connection ends.
- (NSDictionary<NSString*, NSString*>*)environmentForSession:(NSUUID*)session provider:(EditorContextProvider)provider input:(void (^)(NSString* key, NSString* text))input status:(void (^)(NSString* state, NSString* kind))status;
- (void)revokeSession:(NSUUID*)session;
// The single definition of a document revision: buffer revision plus a content
// generation, because undo can rewind the buffer revision to an earlier value.
- (NSString*)revisionForDocument:(OakDocument*)document;
@end
