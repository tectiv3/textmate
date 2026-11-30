import SwiftTerm
import Testing
@testable import OakSwiftUI

@Test func agentPromptWaitsForAnAgentAtRest() {
    var prompts = TerminalAgentPrompts()
    prompts.queue("review request", key: "task")
    #expect(prompts.takeDeliverable() == nil) // reports nothing: never typed into
    prompts.statusChanged([.working])
    #expect(prompts.takeDeliverable() == nil)
    prompts.statusChanged([.blocked]) // a Return would answer the approval
    #expect(prompts.takeDeliverable() == nil)
    prompts.statusChanged([.done, .working]) // a worker is still running
    #expect(prompts.takeDeliverable() == nil)
    prompts.statusChanged([.done])
    #expect(prompts.takeDeliverable() == "review request")
    #expect(!prompts.hasPending)
}

@Test func agentPromptNeverJoinsTheUsersDraft() {
    var prompts = TerminalAgentPrompts()
    prompts.statusChanged([.done])
    prompts.user(.edit)
    prompts.queue("review request", key: "task")
    #expect(prompts.takeDeliverable() == nil)
    prompts.statusChanged([.idle]) // still at rest: the draft may still be there
    prompts.user(.other) // Escape leaves the input line alone
    #expect(prompts.takeDeliverable() == nil)
    prompts.user(.submit) // the user sent it
    prompts.statusChanged([.working])
    prompts.statusChanged([.done])
    #expect(prompts.takeDeliverable() == "review request")
}

@Test func agentPromptTypingDuringWorkIsStillADraft() {
    var prompts = TerminalAgentPrompts()
    prompts.statusChanged([.working])
    prompts.user(.edit) // typed ahead while the agent worked
    prompts.statusChanged([.done])
    prompts.queue("review request", key: "task")
    #expect(prompts.takeDeliverable() == nil)
}

@Test func agentPromptResumingAfterAnApprovalKeepsTheDraft() {
    var prompts = TerminalAgentPrompts()
    prompts.statusChanged([.working])
    prompts.user(.edit) // typed ahead
    prompts.statusChanged([.blocked])
    prompts.user(.submit) // Return answers the approval, not the input line
    prompts.statusChanged([.working]) // resumes: no prompt was submitted
    prompts.statusChanged([.done])
    prompts.queue("review request", key: "task")
    #expect(prompts.takeDeliverable() == nil)
}

@Test func agentPromptAnsweringAnApprovalIsNotADraft() {
    var prompts = TerminalAgentPrompts()
    prompts.statusChanged([.blocked])
    prompts.user(.edit) // "1" chooses an approval option
    prompts.statusChanged([.working])
    prompts.statusChanged([.done])
    prompts.queue("review request", key: "task")
    #expect(prompts.takeDeliverable() == "review request")
}

@Test func agentPromptReachesAFreshlyLaunchedAgent() {
    var prompts = TerminalAgentPrompts()
    prompts.user(.edit) // typing tm-codex at the shell
    prompts.user(.submit) // and running it
    prompts.queue("review request", key: "task")
    prompts.statusChanged([.idle]) // SessionStart: waiting for a first prompt
    #expect(prompts.takeDeliverable() == "review request")
}

@Test func agentPromptsGoOneAtATimeAndCanBeWithdrawn() {
    var prompts = TerminalAgentPrompts()
    prompts.queue("first", key: "a")
    prompts.queue("second", key: "b")
    prompts.queue("third", key: "c")
    prompts.withdraw(key: "b") // claimed or canceled before it was typed
    prompts.statusChanged([.done])
    #expect(prompts.takeDeliverable() == "first")
    #expect(prompts.takeDeliverable() == nil) // the agent has a prompt to work on
    prompts.statusChanged([.working])
    prompts.statusChanged([.done])
    #expect(prompts.takeDeliverable() == "third")
    #expect(prompts.takeDeliverable() == nil)
}

@Test func reportedAgentStateBecomesStatusRecords() {
    let reported = ReportedAgentStatus()
    reported.report(state: "working", kind: nil)
    #expect(reported.records.map(\.state) == [.working])
    #expect(reported.records.first?.id == ReportedAgentStatus.recordID)
    reported.report(state: "blocked", kind: "permission")
    #expect(reported.records.first?.state == .blocked && reported.records.first?.kind == .permission)
    reported.report(state: "done", kind: nil)
    #expect(reported.records.map(\.state) == [.done])
    reported.report(state: "clear", kind: nil)
    #expect(reported.records.isEmpty)
}

@Test func reportedAgentStateRejectsInjectedFields() {
    let reported = ReportedAgentStatus()
    reported.report(state: "done:id=other", kind: nil)
    reported.report(state: "blocked", kind: "permission:msg=x")
    reported.report(state: "done\u{7}", kind: nil)
    #expect(reported.records.isEmpty)
}

@Test func reportedStateDrivesPromptDelivery() {
    let reported = ReportedAgentStatus()
    var prompts = TerminalAgentPrompts()
    prompts.queue("review request", key: "task")
    reported.report(state: "idle", kind: nil) // SessionStart
    prompts.statusChanged(reported.records.map(\.state))
    #expect(prompts.takeDeliverable() == "review request")
}
