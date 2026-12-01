#import "../src/TerminalA2A.h"
#import <EditorContextProtocol.h>

// Replace only the listener so queue routing can be tested inside environments
// that prohibit bind(). Production HTTP interoperability has separate tests.
@interface RoutingTestHTTP : NSObject
@property(readonly) NSString* origin;
- (void)stop;
@end
@implementation RoutingTestHTTP
- (NSString*)origin { return @"http://127.0.0.1:12345"; }
- (void)stop {}
@end
@interface RoutingTestGateway : TerminalA2A
- (BOOL)startListener;
@end
@implementation RoutingTestGateway
- (BOOL)startListener {
    [self setValue:[[RoutingTestHTTP alloc] init] forKey:@"http"];
    return YES;
}
@end

static void require(bool condition, NSString* message) {
    if(!condition) { fprintf(stderr, "%s\n", message.UTF8String); exit(1); }
}

int main() {
    @autoreleasepool {
        char pattern[] = "/tmp/textmate-routing-test-XXXXXX";
        require(mkdtemp(pattern) != nullptr, @"Could not create fixture directory.");
        TerminalA2A* gateway = [[RoutingTestGateway alloc] initWithDirectory:@(pattern)];
        auto queryFrom = [&](pid_t peer, NSString* session, NSString* method, NSDictionary* arguments = @{}) {
            return [gateway perform:method arguments:arguments session:session peer:peer
                provider:^EditorContextSnapshot*(NSString*, NSDictionary*) {
                    return [EditorContextSnapshot response:@{ @"windowId": @"routing-test" }];
                }];
        };
        auto query = [&](NSString* session, NSString* method, NSDictionary* arguments = @{}) {
            return queryFrom(getpid(), session, method, arguments);
        };
        for(NSString* session in @[@"sender", @"peer", @"unrelated"]) {
            NSDictionary* result = query(session, @"a2a_opt_in", @{
                @"projectPath": [session isEqual:@"sender"] ? @"/tmp/source" : @"/tmp/reviewer",
                @"projectId": [session isEqual:@"unrelated"] ? @"other-repository" : @"shared-git-directory",
                @"automatic": @YES });
            require(result[@"cardUrl"] != nil, @"Registration failed.");
        }
        // A second live helper in the reviewer's terminal (the agent may run more
        // than one) joins its registration instead of being locked out.
        pid_t second = getppid();
        NSString* peerCard = query(@"peer", @"a2a_opt_in")[@"cardUrl"];
        require([queryFrom(second, @"peer", @"a2a_opt_in")[@"cardUrl"] isEqual:peerCard], @"A second helper in the terminal was not admitted.");
        require([queryFrom(1, @"peer", @"a2a_claim")[@"error"] containsString:@"a2a_opt_in"], @"An unregistered helper was not told to opt in.");
        NSMutableArray<NSArray<NSString*>*>* typed = [NSMutableArray array];
        NSMutableArray<NSArray<NSString*>*>* withdrawn = [NSMutableArray array];
        gateway.terminalInput = ^(NSString* session, NSString* key, NSString* text){
            if(text) [typed addObject:@[session, key, text]];
            else     [withdrawn addObject:@[session, key]];
        };
        require([query(@"sender", @"a2a_list_reviewers")[@"reviewers"] count] == 2, @"Discovery crossed project boundaries.");
        NSDictionary* request = @{ @"review": @"A fixed diff.", @"messageId": @"stable-diff" };
        NSDictionary* submitted = query(@"sender", @"a2a_send_review", request);
        require(submitted[@"cardUrl"] != nil, @"Automatic selection failed.");
        NSString* taskID = submitted[@"task"][@"id"];
        // The request is announced in the other agent's terminal, where the user sees the review.
        require(typed.count == 1 && [typed[0][0] isEqual:@"peer"] && [typed[0][1] isEqual:taskID] && [typed[0][2] containsString:taskID] && [typed[0][2] containsString:@"a2a_claim"],
            @"The review was not announced in the reviewing agent's terminal.");
        require([query(@"sender", @"a2a_send_review", request) isEqual:submitted], @"A retry created a duplicate task.");
        require(typed.count == 1, @"A retry announced the review again.");
        require(query(@"sender", @"a2a_claim")[@"task"] == NSNull.null, @"The sender was given its own review.");
        require(query(@"unrelated", @"a2a_claim")[@"task"] == NSNull.null, @"Task leaked into another project.");
        // While the sender waits for the peer, the peer cannot be given a review of
        // its own back: both would block in a2a_send_review until the timeout.
        NSDictionary* reciprocal = query(@"peer", @"a2a_send_review", @{ @"review": @"The peer's diff.", @"messageId": @"peer-diff" });
        require([reciprocal[@"code"] isEqual:@"reviewer_busy"], @"A waiting agent was chosen as a reviewer.");
        require(withdrawn.count == 0, @"An announcement was withdrawn early.");
        NSDictionary* claimed = queryFrom(second, @"peer", @"a2a_claim")[@"task"];
        require([claimed[@"id"] isEqual:taskID], @"The reviewing agent could not claim the review.");
        // Claimed by other means (the user asked the agent) before the line was typed.
        require(withdrawn.count == 1 && [withdrawn[0][0] isEqual:@"peer"] && [withdrawn[0][1] isEqual:taskID], @"A claimed review was still to be typed.");
        require([claimed[@"metadata"][@"textmate"][@"sourceDirectory"] isEqual:@"/tmp/source"], @"Source worktree was lost.");
        require([query(@"peer", @"a2a_claim", @{ @"taskId": taskID })[@"task"][@"id"] isEqual:taskID], @"The reviewing agent could not recheck its review.");
        require([query(@"sender", @"a2a_send_review", @{
            @"review": @"Another diff.", @"messageId": @"stable-diff" })[@"code"] isEqual:@"message_id_conflict"], @"Conflicting retry was accepted.");
        NSDictionary* lookup = @{ @"cardUrl": submitted[@"cardUrl"], @"taskId": taskID };
        require([query(@"unrelated", @"a2a_get_task", lookup)[@"code"] isEqual:@"task_not_found"], @"Another sender read a private task.");
        queryFrom(second, @"peer", @"a2a_reply", @{ @"taskId": taskID, @"findings": @"example.cc:12 regresses.", @"outcome": @"completed" });
        NSDictionary* answered = query(@"sender", @"a2a_get_task", lookup);
        require([answered[@"status"][@"state"] isEqual:@"TASK_STATE_COMPLETED"] &&
            [answered[@"artifacts"][0][@"parts"][0][@"text"] isEqual:@"example.cc:12 regresses."], @"Findings did not reach the sender.");
        // A manually addressed review is not announced; its reviewer claims it when asked to.
        NSDictionary* manual = query(@"sender", @"a2a_send_review", @{
            @"review": @"A manual diff.", @"messageId": @"manual-diff", @"cardUrl": submitted[@"cardUrl"] });
        require(manual[@"task"][@"id"] != nil, @"Manual submission failed.");
        require(typed.count == 1, @"A manual review was announced.");
        require([query(@"sender", @"a2a_send_review", @{ @"review": @"A manual diff.", @"messageId": @"manual-diff" })[@"code"]
            isEqual:@"message_id_conflict"], @"Reusing a manual messageId for automatic review was accepted.");
        require([query(@"peer", @"a2a_claim")[@"task"][@"id"] isEqual:manual[@"task"][@"id"]], @"The agent could not claim its manual review.");
        query(@"peer", @"a2a_reply", @{ @"taskId": manual[@"task"][@"id"], @"findings": @"No findings.", @"outcome": @"completed" });
        // The reverse order: an automatic submission's messageId cannot be reused on any explicit card.
        NSDictionary* automatic = query(@"sender", @"a2a_send_review", @{ @"review": @"An automatic diff.", @"messageId": @"automatic-diff" });
        require(automatic[@"task"][@"id"] != nil, @"Automatic submission failed.");
        for(NSString* card in @[submitted[@"cardUrl"], automatic[@"cardUrl"]])
            require([query(@"sender", @"a2a_send_review", @{ @"review": @"An automatic diff.", @"messageId": @"automatic-diff", @"cardUrl": card })[@"code"]
                isEqual:@"message_id_conflict"], @"An explicit submission reused an automatic messageId.");
        query(@"sender", @"a2a_cancel_task", @{ @"cardUrl": automatic[@"cardUrl"], @"taskId": automatic[@"task"][@"id"] });
        // Once the sender no longer waits, the peer can ask it for a review.
        NSDictionary* peerReview = query(@"peer", @"a2a_send_review", @{ @"review": @"The peer's diff.", @"messageId": @"peer-diff-2" });
        require(peerReview[@"task"][@"id"] != nil, @"An agent that had its findings could not review.");
        require([typed.lastObject[0] isEqual:@"sender"], @"The peer's review was not announced to the sender.");
        query(@"peer", @"a2a_cancel_task", @{ @"cardUrl": peerReview[@"cardUrl"], @"taskId": peerReview[@"task"][@"id"] });
        // A canceled request that was never claimed must not be typed later.
        for(NSString* identifier in @[peerReview[@"task"][@"id"], automatic[@"task"][@"id"]]) {
            BOOL found = NO;
            for(NSArray* entry in withdrawn) found |= [entry[1] isEqual:identifier];
            require(found, @"A canceled review was still to be typed.");
        }
        [gateway revokeSession:@"peer"];
        // The original reviewer has retired, but the sender's retry still names its retained task.
        NSUInteger announced = typed.count;
        NSDictionary* retried = query(@"sender", @"a2a_send_review", request);
        require([retried[@"task"][@"id"] isEqual:taskID], @"A retry after the reviewer retired launched a second review.");
        require(typed.count == announced, @"A retry after the reviewer retired was announced.");
        // With no other agent for the project, nothing reviews in the sender's place.
        require([query(@"sender", @"a2a_send_review", @{ @"review": @"A new diff." })[@"code"] isEqual:@"reviewer_unavailable"],
            @"A sender without another agent was given a reviewer.");
        require(query(@"sender", @"a2a_claim")[@"task"] == NSNull.null, @"The sender was given its own review.");
        [gateway revokeSession:@"sender"];
        require([query(@"sender", @"a2a_send_review", request)[@"code"] isEqual:@"reviewer_unavailable"], @"Retired sender remained discoverable.");
        [gateway shutdown];
        [NSFileManager.defaultManager removeItemAtPath:@(pattern) error:nil];
        puts("Automatic review routing to another terminal, announcement, project isolation, delivery modes, retries, and retirement passed.");
    }
}
