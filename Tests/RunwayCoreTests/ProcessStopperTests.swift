import Testing
@testable import RunwayCore

private func row(_ pid: Int32, _ ppid: Int32, group: Int32, _ name: String) -> ProcessRow {
    ProcessRow(pid: pid, ppid: ppid, pgid: group, name: name)
}

private func ownsGroup(_ rootPid: Int32, _ rows: [ProcessRow], myGroup: Int32 = 999) -> Bool {
    let root = rows.first { $0.pid == rootPid }!
    return ProcessStopper.ownsGroup(root, tree: ProcessStopper.tree(of: rootPid, in: rows), rows: rows, myGroup: myGroup)
}

struct ProcessStopperTests {
    @Test func aServerAloneInItsGroupGetsTheGroupSignal() {
        let rows = [row(100, 1, group: 100, "node"), row(101, 100, group: 100, "node"), row(200, 1, group: 200, "zsh")]
        #expect(ownsGroup(100, rows))
    }

    /// An MCP server spawned by `claude` sits in Claude Code's group: killpg would end the conversation.
    @Test func aServerInsideAClaudeCodeGroupIsStoppedAlone() {
        let rows = [row(61102, 500, group: 61102, "claude"),
                    row(61236, 61102, group: 61102, "node"),
                    row(94834, 61236, group: 61102, "node")]
        #expect(!ownsGroup(61236, rows))
        #expect(ProcessStopper.tree(of: 61236, in: rows) == [61236, 94834])
    }

    @Test func aServerInATerminalGroupIsStoppedAlone() {
        let rows = [row(300, 1, group: 300, "zsh"), row(301, 300, group: 300, "node"), row(302, 301, group: 300, "node")]
        #expect(!ownsGroup(301, rows))
    }

    @Test func runwaysOwnGroupIsNeverSignalled() {
        let rows = [row(400, 1, group: 400, "node")]
        #expect(!ownsGroup(400, rows, myGroup: 400))
    }

    @Test func treeFollowsEveryLevel() {
        let rows = [row(1, 0, group: 1, "launchd"), row(10, 1, group: 10, "a"), row(11, 10, group: 10, "b"),
                    row(12, 11, group: 10, "c"), row(20, 1, group: 20, "d")]
        #expect(ProcessStopper.tree(of: 10, in: rows) == [10, 11, 12])
    }
}
