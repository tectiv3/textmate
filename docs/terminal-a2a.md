# A2A reviews between TextMate terminal tabs

TextMate routes fixed diff reviews between agents in embedded terminal tabs.
Every review is done by an agent you can see: one running in another
terminal tab, launched with `tm-codex`, `tm-claude`, or another launcher.
TextMate never starts a hidden reviewer.

## Automatic reviews

Start an agent normally with `tm-codex`, `tm-claude`, `tm-copilot`,
`tm-opencode`, or `tm-pi`. Its MCP connection registers automatically for
that launch directory. No Agent Card URLs need to be copied. Sessions
launched in related Git worktrees discover each other using their common
Git directory. Unrelated projects have separate reviewer lists. Moving a
terminal to another window preserves its registration. Launch a new agent
from the new project directory when switching projects.

To have reviews, open at least two terminal tabs for the project, each
running an agent: one to do the work and one to review it. They can be
different agents, for example Claude Code reviewed by Codex.

The MCP server supplies standing instructions to request independent review
before reporting a coding task complete, address actionable findings, and
re-review relevant fixes. The agent sends a fixed diff, source worktree, and
base revision to `a2a_send_review`, omitting `cardUrl`. Supply a stable
`messageId` for retries of the exact same diff. The tool sends the request
to the agent in another terminal tab for the same project, the one with the
fewest reviews in progress, and waits up to eleven minutes for its findings.
An agent never reviews its own requests, and an agent that is itself waiting
for a review is not chosen: it cannot take a prompt until its own review is
answered, so two agents asking each other would both wait until the timeout.
With no other agent for the project, the request fails with
`reviewer_unavailable`. When every other agent is waiting for a review, it
fails with `reviewer_busy`, telling the requesting agent to use `a2a_claim`
to answer any review waiting for it first.

TextMate announces the request by typing a line into the reviewing agent's
terminal:

> TextMate: review request `<task-id>` is waiting. Use a2a_claim to take it:
> the diff is in the task it returns, not in the editor. Review it
> independently and answer with a2a_reply.

The line is typed only when it cannot disturb you or the agent:

- The agent reports, through the terminal status protocol (OSC 7501; see
  [Embedded terminal](embedded-terminal.md)), that it is idle or finished, not
  working and not waiting for an approval or answer.
- You have no unsent input in that tab. Anything you type or paste counts as
  a draft until you press Return, which sends it (or runs the shell command,
  such as `tm-codex` itself). Keys you press while the agent waits for an
  approval or answer go to that question, so they neither start nor end a
  draft. If you delete a draft instead of sending it, the request waits for
  your next Return.

Until then the request waits, and the tab shows a dot whose tooltip says a
review request is waiting. An agent that does not report its status is never
typed into: ask it yourself to use `a2a_claim`.

Codex emits no OSC 7501, so `tm-codex` gives it hooks that report its state
instead: `SessionStart` and `Interrupt` report idle, `UserPromptSubmit` and
`PostToolUse` working, `PermissionRequest` waiting for approval, `Stop`
finished, and `SessionEnd` clears the state. Each runs
`"$TM_MCP_SERVER" --report-status <state>`, which tells TextMate over the
terminal's editor connection; the tab then shows Codex's state like any
other agent's. Codex runs a hook only once you have trusted it: on the first
launch it warns that hooks need review, so open `/hooks` and trust the seven
TextMate hooks. Their text never changes, so this is needed once, not after
each TextMate update. Until then Codex is never typed into. The hooks are
left out when `TM_A2A_AUTOMATIC=0`. A
request that is claimed, canceled, or fails before it is typed is withdrawn.
The line goes to the program as one bracketed paste followed by Return.

The reviewing agent claims the task, reviews the diff in that tab with its
existing tool permissions, and replies. You see the review as it happens.
A retry with the same `messageId` is not announced again.
`a2a_list_reviewers` shows the connected reviewers and their launch
directories; `ownSession` marks the requesting terminal.

Agent hosts decide how to apply MCP instructions and existing tool permissions.
Automatic review requests depend on the agent following those instructions.
Failed or unavailable reviews are returned explicitly and must be reported as
such. A sender can cancel a queued or running review with `a2a_cancel_task`.
Closing the reviewing agent's terminal fails its outstanding reviews. Old registrations retire when their processes or
terminals close; reconnecting registers again with fresh addresses.

Set `TM_A2A_AUTOMATIC=0` when launching an agent to disable automatic
registration and the standing review instructions for that session; it then
neither requests nor receives automatic reviews. For example, `TM_A2A_AUTOMATIC=0 tm-codex` retains the manual workflow
below. Explicit card URLs continue to use asynchronous submission.

## Try the round-trip

1. Launch the updated TextMate build. Open two embedded terminal tabs and
   start an agent in each with `TM_A2A_AUTOMATIC=0` for this manual walkthrough.
2. In the reviewer tab, ask **“Use `a2a_opt_in` and show me the Agent Card URL
   and window ID.”**
3. In the sender tab, paste the Agent Card URL and ask **“Use
   `a2a_send_review` with this card URL. Send the supplied diff and include
   its source worktree and base revision. Show me the task ID and status.”**
   Supply a fixed diff. Review text can be up to 64 KiB in UTF-8 bytes.
   Split larger diffs into separate reviews. The returned task starts in
   `TASK_STATE_SUBMITTED`.
4. To check window routing, move the reviewer tab to a new window before
   claiming. In that same conversation, ask **“Use `a2a_claim` and show me
   the task ID and window ID. Check the current editor context, review the
   supplied diff, and use `a2a_reply` to return findings with file and line
   references.”** After a move, the task ID should match and the window ID
   and editor context should identify the destination.
5. In the sender tab, ask **“Use `a2a_get_task` with the original card URL and
   task ID and show me the findings.”** Expect `TASK_STATE_COMPLETED` with
   a findings artifact.

Pickup in this manual mode is explicit. `a2a_claim` returns the in-progress task before claiming
the next queued task. A reviewer can close a claimed review with
`a2a_reply` using `outcome: "rejected"` or `outcome: "failed"` and put the
reason in `findings`. The sender can use `a2a_cancel_task` with the card URL
and task ID to cancel a queued or in-progress review. A sender can supply a
stable `messageId` to retry a submission. File and line references are
relative to the diff and worktree supplied by the sender.

## Local A2A clients

TextMate owns the in-memory task state and terminal routing. Its bundled
MCP helper uses the existing authenticated editor-context socket. In-app
senders use the card URL as an opaque local address. TextMate authorizes
task retrieval against the submitting terminal's registration.

The first reviewer opt-in starts an IPv4 loopback HTTP listener on an
ephemeral port. Fetch the Agent Card from the full per-reviewer URL returned
by opt-in, with path `/agents/<reviewer-id>/.well-known/agent-card.json`. It
advertises the interface URL for asynchronous, single-turn text reviews
using the [A2A 1.0 HTTP+JSON binding](https://a2a-protocol.org/v1.0.0/specification/#11-httpjsonrest-protocol-binding).

Use the exact `127.0.0.1:<port>` from the card URL as the HTTP Host. Each HTTP
request has a three-second deadline. Send `A2A-Version: 1.0` and an
`Authorization: Bearer <token>` header on task requests. The token lives in
the mode-0600 file named by the opt-in response's `credentialFile` field.
All holders of a route's bearer share one HTTP sender identity. They can
list, retrieve, or cancel that identity's HTTP tasks. In-app tasks are
scoped to the submitting terminal.

Use `POST <interface-url>/message:send` with
`configuration.returnImmediately: true` for submission. Blocking sends are
unsupported. Poll `GET <interface-url>/tasks/<task-id>`, list with
`GET <interface-url>/tasks`, or cancel with
`POST <interface-url>/tasks/<task-id>:cancel`.

A route belongs to the terminal tab, not to one MCP process. Every live MCP
helper started in the tab (an agent may run more than one, or start a new one
while an old one lingers) joins the same route when it opts in, and any of
them can claim and reply. Closing the reviewer terminal, or the exit of the
last of its MCP processes, retires the route and marks outstanding tasks as
failed. A new MCP process in the same tab can then opt in and receive a new
route. Recent task
results stay in memory and remain available through the original route,
with a limit of 32 tasks per route and 64 routes. Older finished tasks and
retired routes are evicted as their limits fill. The listener and task
state are released on TextMate shutdown.
