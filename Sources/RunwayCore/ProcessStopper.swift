import Foundation
import AppKit
import Darwin

/// Stops what a Memory row points at. Always re-checks pid + start time first, and never touches
/// pid ≤ 1, Runway itself or the process group Runway runs in.
public struct ProcessStopper: MemoryStopping {
    public static let grace: TimeInterval = 3
    public static let simulatorGrace: TimeInterval = 10

    public init() {}

    public func stop(_ target: MemoryTarget) async -> StopOutcome { await run(target, force: false) }
    public func forceStop(_ target: MemoryTarget) async -> StopOutcome { await run(target, force: true) }

    private func run(_ target: MemoryTarget, force: Bool) async -> StopOutcome {
        switch target {
        case .process(let pid, let start): return await stopProcess(pid, start, force: force)
        case .simulator(let udid): return await shutdownSimulator(udid)
        case .app(let pid, let start): return await quitApp(pid, start, force: force)
        }
    }

    // MARK: Processes

    private func stopProcess(_ pid: Int32, _ start: UInt64, force: Bool) async -> StopOutcome {
        let src = LibprocSource()
        guard pid > 1, pid != getpid(), let root = src.row(pid: pid), root.startTime == start else { return .gone }
        let sig = force ? SIGKILL : SIGTERM
        let me = getpid()
        let rows = src.processes()
        let tree = Self.tree(of: pid, in: rows)
        if Self.ownsGroup(root, tree: tree, rows: rows, myGroup: getpgrp()) {
            killpg(root.pgid, sig)
        } else {
            for p in tree where p > 1 && p != me { kill(p, sig) }
        }
        return await waitUntil(Self.grace) { !Self.isAlive(src, pid, start) } ? .stopped : .notResponding
    }

    /// The whole group can be signalled only when it is this tree and nothing else. A group shared with
    /// a shell, an IDE or a Claude Code session (an MCP server it spawned) gets the tree, pid by pid.
    static func ownsGroup(_ root: ProcessRow, tree: Set<Int32>, rows: [ProcessRow], myGroup: Int32) -> Bool {
        guard root.pgid > 1, root.pgid != myGroup else { return false }
        let group = rows.filter { $0.pgid == root.pgid }
        return !group.isEmpty && group.allSatisfy { tree.contains($0.pid) }
    }

    /// `pid` and every process below it.
    static func tree(of pid: Int32, in rows: [ProcessRow]) -> Set<Int32> {
        let children = Dictionary(grouping: rows, by: \.ppid)
        var tree: Set<Int32> = [], stack = [pid]
        while let p = stack.popLast() {
            guard tree.insert(p).inserted else { continue }
            stack += (children[p] ?? []).map(\.pid)
        }
        return tree
    }

    private static func isAlive(_ src: LibprocSource, _ pid: Int32, _ start: UInt64) -> Bool {
        guard let r = src.row(pid: pid), r.startTime == start else { return false }
        return !src.isZombie(pid: pid)
    }

    // MARK: Simulators

    private func shutdownSimulator(_ udid: String) async -> StopOutcome {
        let src = LibprocSource()
        @Sendable func booted() -> Bool {
            src.processes().contains { $0.name == "launchd_sim" && SystemMemoryScanner.udid(in: src.arguments(of: $0.pid)) == udid }
        }
        guard booted() else { return .gone }
        await Task.detached {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
            p.arguments = ["simctl", "shutdown", udid]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return }
            p.waitUntilExit()
        }.value
        return await waitUntil(Self.simulatorGrace) { !booted() } ? .stopped : .notResponding
    }

    // MARK: Apps

    private func quitApp(_ pid: Int32, _ start: UInt64, force: Bool) async -> StopOutcome {
        let src = LibprocSource()
        guard pid > 1, pid != getpid(), let row = src.row(pid: pid), row.startTime == start else { return .gone }
        let asked = await MainActor.run { () -> Bool? in
            guard let app = NSRunningApplication(processIdentifier: pid) else { return nil }
            return force ? app.forceTerminate() : app.terminate()
        }
        // A background agent inside an .app has no NSRunningApplication: a signal does it.
        if asked == nil { kill(pid, force ? SIGKILL : SIGTERM) }
        if asked == false && !Self.isAlive(src, pid, start) { return .stopped }
        return await waitUntil(Self.grace) { !Self.isAlive(src, pid, start) } ? .stopped : .notResponding
    }

    // MARK: Polling

    private func waitUntil(_ seconds: TimeInterval, _ condition: @Sendable () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while true {
            if condition() { return true }
            if Date() >= deadline { return false }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}
