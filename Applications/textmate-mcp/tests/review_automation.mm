#import <Foundation/Foundation.h>
#import <EditorContextProtocol.h>
#include <mutex>
#include <thread>

// Exercise the helper's registration and its wait for findings without opening
// a socket. Reviews are done by an agent in another terminal tab, played here by
// a thread answering through a2a_reply; the helper itself never reviews.
static std::mutex stateMutex;
static NSMutableDictionary* currentTask;
static NSDictionary* enrolled;
static bool claimedByHelper = false;
static bool canceledByHelper = false;
namespace editor_context {
static NSDictionary* query(NSString* method, NSDictionary* arguments) {
    std::lock_guard<std::mutex> lock(stateMutex);
    if([method isEqual:@"a2a_opt_in"]) {
        enrolled = arguments;
        return @{ @"cardUrl": @"test-card" };
    }
    if([method isEqual:@"a2a_send_review"]) {
        currentTask = [@{ @"id": @"test-task", @"status": @{ @"state": @"TASK_STATE_SUBMITTED" },
            @"history": @[@{ @"parts": @[@{ @"text": arguments[@"review"] }] }] } mutableCopy];
        return @{ @"cardUrl": @"test-card", @"task": [currentTask copy] };
    }
    if([method isEqual:@"a2a_claim"] || [method isEqual:@"a2a_reply"]) {
        claimedByHelper = true;
        return failure(@"The helper must not take or answer reviews.");
    }
    if([method isEqual:@"a2a_get_task"]) return [currentTask copy];
    if([method isEqual:@"a2a_cancel_task"]) {
        canceledByHelper = true;
        currentTask[@"status"] = @{ @"state": @"TASK_STATE_CANCELED" };
        return [currentTask copy];
    }
    return failure(@"Unexpected test method.");
}
}
#import "../src/ReviewAutomation.h"

static void require(bool condition, NSString* message) {
    if(!condition) { fprintf(stderr, "%s\n", message.UTF8String); exit(1); }
}

// The reviewing agent in the other terminal: claims, then answers with findings.
static void answer(NSString* findings) {
    std::lock_guard<std::mutex> lock(stateMutex);
    currentTask[@"status"] = @{ @"state": @"TASK_STATE_COMPLETED" };
    currentTask[@"artifacts"] = @[@{ @"parts": @[@{ @"text": findings }] }];
}

int main(int argc, char const* argv[]) {
    @autoreleasepool {
        NSString* scenario = argc > 1 ? @(argv[1]) : @"success";
        char pattern[] = "/tmp/textmate-review-test-XXXXXX";
        require(mkdtemp(pattern) != nullptr, @"Cannot create fixture directory.");
        NSString* directory = @(pattern);
        setenv("TM_A2A_AUTOMATIC", "1", 1);
        setenv("TM_A2A_PROJECT", directory.UTF8String, 1);
        ReviewAutomation automation;
        automation.start();
        require([enrolled[@"automatic"] boolValue], @"Helper did not register for automatic reviews.");
        require([enrolled[@"projectPath"] isEqual:[directory stringByResolvingSymlinksInPath]], @"Wrong project registered.");

        std::atomic<bool> canceled{false};
        NSDictionary* result = nil;
        std::thread sender([&] { @autoreleasepool {
            result = automation.send(@{ @"review": @"FIXED DIFF CONTENT", @"messageId": @"stable-diff" }, canceled);
        } });
        usleep(500000); // the helper waits; nothing reviews in its place
        {
            std::lock_guard<std::mutex> lock(stateMutex);
            require([currentTask[@"status"][@"state"] isEqual:@"TASK_STATE_SUBMITTED"], @"The review was picked up without a reviewing agent.");
        }
        if([scenario isEqual:@"success"]) answer(@"example.cc:12 has a regression.");
        if([scenario isEqual:@"cancel"]) canceled = true;
        if([scenario isEqual:@"shutdown"]) automation.stop();
        sender.join();

        require(!claimedByHelper, @"The helper claimed or answered a review itself.");
        if([scenario isEqual:@"success"]) {
            require([result[@"task"][@"status"][@"state"] isEqual:@"TASK_STATE_COMPLETED"], @"The sender did not get the completed task.");
            require([result[@"task"][@"artifacts"][0][@"parts"][0][@"text"] containsString:@"example.cc:12"], @"Findings did not reach the sender.");
        }
        else {
            require([result[@"code"] isEqual:@"review_timeout"], @"Cancellation did not end the sender's wait.");
            require(canceledByHelper, @"The abandoned review was not canceled.");
        }
        [NSFileManager.defaultManager removeItemAtPath:directory error:nil];
        printf("Automatic review %s passed.\n", scenario.UTF8String);
    }
}
