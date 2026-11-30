import SwiftTerm

/// An agent's state as its hooks report it through TextMate (`textmate-mcp
/// --report-status`, installed by tm-codex), for agents that emit no OSC 7501.
///
/// Each report is parsed as the OSC 7501 record it stands for, by a terminal of
/// its own: writing the sequence to the agent's terminal could split one of the
/// agent's own escape sequences while it redraws. The records use their own id,
/// so they sit beside anything the program reports itself.
final class ReportedAgentStatus: TerminalDelegate {
    static let recordID = "textmate-hooks"
    private lazy var parser = Terminal(delegate: self)

    var records: [TerminalProgramStatus] { parser.programStatusRecords }

    /// `state` is an OSC 7501 state or `clear`; `kind` qualifies `blocked`.
    func report(state: String, kind: String?) {
        let allowed = Set("abcdefghijklmnopqrstuvwxyz")
        guard !state.isEmpty, state.allSatisfy(allowed.contains), kind?.allSatisfy(allowed.contains) ?? true else { return }
        var fields = "state=\(state):id=\(Self.recordID)"
        if let kind, !kind.isEmpty { fields += ":kind=\(kind)" }
        parser.feed(text: "\u{1b}]7501;\(fields)\u{7}")
    }

    func send(source: Terminal, data: ArraySlice<UInt8>) {}
    func showCursor(source: Terminal) {}
    func hideCursor(source: Terminal) {}
    func setTerminalTitle(source: Terminal, title: String) {}
    func setTerminalIconTitle(source: Terminal, title: String) {}
    func windowCommand(source: Terminal, command: Terminal.WindowManipulationCommand) -> [UInt8]? { nil }
    func sizeChanged(source: Terminal) {}
    func bufferActivated(source: Terminal) {}
    func bell(source: Terminal) {}
}
