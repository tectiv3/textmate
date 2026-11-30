#pragma once
#import <EditorContextProtocol.h>
// editor_context::query comes from the includer: the helper's connection, or a test double.
#include <atomic>

// Each live MCP helper registers its terminal as a reviewer for its project.
// Reviews are done by the agent in another terminal tab, where the user sees
// them: TextMate types a prompt there and that agent claims and answers.
class ReviewAutomation {
    std::atomic<bool> stopping{false};
    NSString* directory = nil;
    NSString* project = nil;

    void identifyProject() {
        directory = [directory stringByResolvingSymlinksInPath];
        project = directory;
        NSTask* git = [[NSTask alloc] init];
        git.executableURL = [NSURL fileURLWithPath:@"/usr/bin/git"];
        git.currentDirectoryURL = [NSURL fileURLWithPath:directory];
        git.arguments = @[@"rev-parse", @"--show-toplevel", @"--path-format=absolute", @"--git-common-dir"];
        NSPipe* output = [NSPipe pipe];
        git.standardOutput = output;
        git.standardError = NSFileHandle.fileHandleWithNullDevice;
        git.standardInput = NSFileHandle.fileHandleWithNullDevice;
        if(![git launchAndReturnError:nil]) return;
        double deadline = editor_context::now() + 2;
        while(git.running && editor_context::now() < deadline) usleep(20000);
        if(git.running) {
            [git terminate];
            [git waitUntilExit];
            return;
        }
        if(git.terminationStatus) return;
        NSString* text = [[NSString alloc] initWithData:[output.fileHandleForReading readDataToEndOfFile] encoding:NSUTF8StringEncoding];
        NSArray* paths = [text componentsSeparatedByString:@"\n"];
        if(paths.count < 2 || ![paths[0] isAbsolutePath] || ![paths[1] isAbsolutePath]) return;
        directory = [paths[0] stringByResolvingSymlinksInPath];
        project = [paths[1] stringByResolvingSymlinksInPath];
    }

public:
    void start() {
        NSDictionary* environment = NSProcessInfo.processInfo.environment;
        if(directory || ![environment[@"TM_A2A_AUTOMATIC"] isEqual:@"1"] || ![environment[@"TM_A2A_PROJECT"] isAbsolutePath]) return;
        directory = environment[@"TM_A2A_PROJECT"];
        identifyProject();
        NSDictionary* result = editor_context::query(@"a2a_opt_in", @{
            @"projectPath": directory, @"projectId": project, @"automatic": @YES });
        if(result[@"error"]) fprintf(stderr, "textmate-mcp: Automatic review registration failed: %s\n", [result[@"error"] UTF8String]);
    }
    // Ends waits for findings so shutdown is not held up by them.
    void stop() { stopping = true; }

    NSDictionary* send(NSDictionary* arguments, std::atomic<bool>& cancelled) {
        NSDictionary* submission = editor_context::query(@"a2a_send_review", arguments);
        if(arguments[@"cardUrl"] || submission[@"error"] || !submission[@"task"][@"id"]) return submission;
        NSDictionary* lookup = @{ @"cardUrl": submission[@"cardUrl"], @"taskId": submission[@"task"][@"id"] };
        double deadline = editor_context::now() + 660;
        NSDictionary* task = submission[@"task"];
        while(!cancelled && !stopping && editor_context::now() < deadline) {
            NSString* state = task[@"status"][@"state"];
            if(![@[@"TASK_STATE_SUBMITTED", @"TASK_STATE_WORKING"] containsObject:state])
                return @{ @"cardUrl": lookup[@"cardUrl"], @"task": task };
            usleep(200000);
            task = editor_context::query(@"a2a_get_task", lookup);
            if(task[@"error"]) return task;
        }
        editor_context::query(@"a2a_cancel_task", lookup);
        return editor_context::failure(@"The review was canceled or exceeded its deadline.", @"review_timeout");
    }
};
