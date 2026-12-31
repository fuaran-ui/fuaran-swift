// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Diametrical Ltd.
//
// The driver-semantics family of the program wire specification, driven through
// `FuaranSession.dispatch` (Phase 2131). Each scenario is a tree, an ordered
// event script and the per-step trace a conformant loop produces from them.
//
// Every comparison reads only what this surface returned. The tree at each step is
// rebuilt from the step's own delta in a SECOND session, so a delta that omitted a
// change diverges here instead of being hidden by a re-read of the first.
//
// The corpus is a separate artefact. `FUARAN_PROGRAM_SPEC` names a checkout of it;
// failing that, one beside this repository is used. A claimed corpus that cannot
// be read FAILS; only an unclaimed, absent one skips.

import Foundation
import FuaranWireCorpus
import XCTest

@testable import FuaranUI

final class DriverSemanticsTests: XCTestCase {
  #if FUARAN_CORE_AVAILABLE

    private struct HarnessError: Error, CustomStringConvertible { let description: String }

    /// One step as this host saw it, or as the corpus recorded it.
    private struct Observation: Equatable {
      let tree: String
      let effects: [String]
      let refused: Bool
      /// Compared only where a scenario names the host policy it presumes.
      let denials: [JSON]?
    }

    private struct Scenario {
      let name: String
      let policy: DispatchPolicy
      let namesPolicy: Bool
      let tree: String
      let events: [JSON]
      let expectation: [[String: Any]]
    }

    private func fixtures() throws -> URL {
      let declared = ProcessInfo.processInfo.environment["FUARAN_PROGRAM_SPEC"] ?? ""
      let root =
        declared.isEmpty
        ? WireCorpus.repoRoot.deletingLastPathComponent()
          .appendingPathComponent("fuaran-program-spec")
        : URL(fileURLWithPath: declared)
      let fixtures = root.appendingPathComponent("wire-fixtures")
      let manifest = fixtures.appendingPathComponent("manifest.json").path
      if FileManager.default.fileExists(atPath: manifest) { return fixtures }
      if declared.isEmpty {
        throw XCTSkip("no driver scenario corpus beside this repository, and none is declared")
      }
      throw HarnessError(description: "FUARAN_PROGRAM_SPEC names no scenario corpus: \(declared)")
    }

    private func object(_ value: Any?, _ what: String) throws -> [String: Any] {
      guard let object = value as? [String: Any] else {
        throw HarnessError(description: "\(what) is not an object")
      }
      return object
    }

    private func text(_ value: Any) throws -> String {
      String(
        decoding: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]),
        as: UTF8.self)
    }

    /// The host policy a scenario's name denotes. A name this harness does not know
    /// is refused: running it under another policy would report a scenario it
    /// could not evaluate as one it passed.
    private func policy(named name: String?) throws -> DispatchPolicy {
      switch name {
      case nil: return .permissive
      case "local-egress-only":
        return DispatchPolicy(actions: .all, effects: .all, egress: .local)
      default: throw HarnessError(description: "unknown host policy \(name ?? "")")
      }
    }

    private func load(_ fixtures: URL) throws -> [Scenario] {
      func read(_ path: String) throws -> Data {
        try Data(contentsOf: fixtures.appendingPathComponent(path))
      }
      let manifest = try object(
        JSONSerialization.jsonObject(with: read("manifest.json")), "the manifest")
      let entries = (manifest["scenarios"] as? [[String: Any]] ?? [])
        .filter { $0["family"] as? String == "driver-semantics" }
      return try entries.map { entry in
        let name = entry["name"] as? String ?? "?"
        guard let files = entry["files"] as? [String: String], let tree = files["tree"],
          let events = files["events"], let expectation = files["expectation"],
          case .array(let script) = try JSON.parse(
            String(decoding: read(events), as: UTF8.self)),
          let steps = try JSONSerialization.jsonObject(with: read(expectation))
            as? [[String: Any]]
        else { throw HarnessError(description: "\(name): the scenario does not read") }
        let policyName = entry["hostPolicy"] as? String
        return Scenario(
          name: name, policy: try policy(named: policyName), namesPolicy: policyName != nil,
          tree: String(decoding: try read(tree), as: UTF8.self), events: script,
          expectation: steps)
      }
    }

    /// The recorded trace, its trees put through the core's codec so that two
    /// spellings of one tree compare equal.
    private func expected(_ scenario: Scenario) async throws -> [Observation] {
      var out: [Observation] = []
      for step in scenario.expectation {
        let recorded = try FuaranSession(treeJSON: text(object(step["tree"], "a recorded tree")))
        var denials: [JSON]?
        if scenario.namesPolicy {
          guard case .array(let items) = try JSON.parse(text(step["denials"] ?? [Any]())) else {
            throw HarnessError(description: "\(scenario.name): recorded denials do not read")
          }
          denials = items
        }
        out.append(
          Observation(
            tree: await recorded.treeJSON(), effects: step["effects"] as? [String] ?? [],
            refused: step["refused"] as? Bool ?? false, denials: denials))
      }
      return out
    }

    private func observed(_ scenario: Scenario) async throws -> [Observation] {
      let session = try FuaranSession(treeJSON: scenario.tree)
      try await session.setDispatchPolicy(scenario.policy)
      let first = await session.resolvedTreeJSON()
      let mirror = try FuaranSession(treeJSON: first)
      var out = [
        Observation(
          tree: first, effects: [], refused: false, denials: scenario.namesPolicy ? [] : nil)
      ]
      for event in scenario.events {
        guard case .object(let members) = event, case .string(let nodeId)? = members["nodeId"],
          case .string(let name)? = members["event"]
        else { throw HarnessError(description: "\(scenario.name): an event does not read") }
        var payload: [String: EventValue] = [:]
        if case .object(let fields)? = members["payload"] {
          for (key, value) in fields {
            switch value {
            case .string(let s): payload[key] = .string(s)
            case .number(let n): payload[key] = .number(n)
            case .bool(let b): payload[key] = .bool(b)
            default: throw HarnessError(description: "\(scenario.name): \(key) is not a scalar")
            }
          }
        }
        var effects: [String] = []
        var denials: [JSON] = []
        var refused = false
        do {
          let step = try await session.dispatch(nodeId: nodeId, event: name, payload: payload)
          effects = step.effects.map(\.document)
          denials = step.effects.compactMap(\.denial)
          let response = try object(
            JSONSerialization.jsonObject(with: Data(step.document.utf8)), "the response")
          for op in response["delta"] as? [Any] ?? [] { try await mirror.applyOp(text(op)) }
        } catch let e as FuaranError where e.errorClass == "dispatch" {
          refused = true
        }
        let tree = await mirror.treeJSON()
        let resolved = await session.resolvedTreeJSON()
        XCTAssertEqual(tree, resolved, "\(scenario.name): the delta misses a change")
        out.append(
          Observation(
            tree: tree, effects: effects, refused: refused,
            denials: scenario.namesPolicy ? denials : nil))
      }
      return out
    }

    func testEveryScenarioIsStepIdentical() async throws {
      let scenarios = try load(fixtures())
      XCTAssertFalse(scenarios.isEmpty, "the corpus enumerates no driver-semantics scenario")
      for scenario in scenarios {
        let want = try await expected(scenario)
        let got = try await observed(scenario)
        XCTAssertEqual(got.count, want.count, "\(scenario.name): step count")
        for (index, pair) in zip(got, want).enumerated() {
          XCTAssertEqual(pair.0, pair.1, "\(scenario.name), step \(index)")
        }
      }
      print("driver-semantics: \(scenarios.count) scenarios step-identical through the C-ABI")
    }

    /// A trace with one step altered must be told apart from what the loop does, or
    /// the comparison above proves nothing.
    func testAnAlteredTraceDiverges() async throws {
      for scenario in try load(fixtures()) {
        let want = try await expected(scenario)
        let got = try await observed(scenario)
        guard let last = want.last else { continue }
        let altered =
          want.dropLast() + [
            Observation(
              tree: last.tree, effects: last.effects + [#"{"kind":"Print"}"#],
              refused: last.refused, denials: last.denials)
          ]
        XCTAssertNotEqual(got, Array(altered), scenario.name)
      }
    }

  #else

    func testDriverSemanticsSkipsWhenCoreUnavailable() throws {
      throw XCTSkip("the native core is not linked; the driver-semantics leg needs it")
    }

  #endif
}
