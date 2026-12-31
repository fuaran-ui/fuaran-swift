// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Diametrical Ltd.
//
// The C-ABI session round-trip: seed a `FuaranSession` from a fixture tree →
// apply a TreeOp through the session → read back tree_json → re-project with the
// Phase 538 decoder → assert the expected native model shape. Exercises the live
// Rust reference core end-to-end. Skips cleanly when the native core is not
// linked (the FUARAN_CORE_AVAILABLE flag is unset — e.g. a machine without the
// Rust staticlib / XCFramework leg).

import XCTest

@testable import FuaranUI

final class SessionTests: XCTestCase {
  #if FUARAN_CORE_AVAILABLE

    private let headingTree = #"""
      {"id":"h","kind":{"$type":"Heading","level":2,"text":{"$type":"Literal","text":"Hello"},"variant":"Standard"}}
      """#

    /// new → tree_json → decode: the seeded tree round-trips through the core and
    /// re-projects into the sealed model.
    func testNewReadRoundTrip() async throws {
      let session = try FuaranSession(treeJSON: headingTree)
      let json = await session.treeJSON()
      let node = try RenderProjection.decodeNode(json)
      XCTAssertEqual(node.id, "h")
      guard case .heading(let spec) = node.kind else {
        return XCTFail("expected .heading, got \(node.kind.typeName)")
      }
      XCTAssertEqual(spec.level, 2)
      XCTAssertEqual(spec.text, .literal("Hello"))
    }

    /// Apply an `EditNode` TreeOp through the session, then observe the mutation
    /// by reading tree_json back and decoding it.
    func testApplyEditNodeMutatesTree() async throws {
      let session = try FuaranSession(treeJSON: headingTree)
      let op = #"""
        {"$type":"EditNode","target":"h","newKind":{"$type":"Heading","level":3,"text":{"$type":"Literal","text":"Hello"},"variant":"Standard"}}
        """#
      try await session.applyOp(op)
      let node = try RenderProjection.decodeNode(await session.treeJSON())
      guard case .heading(let spec) = node.kind else { return XCTFail("expected heading") }
      XCTAssertEqual(spec.level, 3, "EditNode should have raised the heading level to 3")
    }

    /// A structurally-valid but non-applicable op (unknown target) surfaces a
    /// typed `FuaranError` with the canonical code — no silent-nil path.
    func testApplyBadOpThrowsTypedError() async throws {
      let session = try FuaranSession(treeJSON: headingTree)
      let op = #"""
        {"$type":"RemoveNode","target":"does-not-exist"}
        """#
      do {
        try await session.applyOp(op)
        XCTFail("expected applyOp to throw for an unknown target")
      } catch let e as FuaranError {
        XCTAssertFalse(e.code.isEmpty)
      }
    }

    /// A malformed tree fails `session_new`; the failure surfaces as a thrown
    /// `FuaranError` (the core's last-error envelope), never a nil session.
    func testInvalidTreeThrowsOnOpen() {
      XCTAssertThrowsError(try FuaranSession(treeJSON: "{ not json")) { error in
        XCTAssertTrue(error is FuaranError, "expected FuaranError, got \(type(of: error))")
      }
    }

    // ── Local dispatch (Phase 2131) ──────────────────────────────────────────

    private let toggleTree = #"""
      {"id":"root","kind":{"$type":"Box","children":[{"id":"on","kind":{"$type":"Button","label":"On","onClick":{"$type":"Chain","ops":[{"$type":"SetState","key":"lamp","value":"lit"},{"$type":"Focus","nodeId":"readout"}]}}},{"id":"readout","kind":{"$type":"Markdown","text":{"$type":"Bound","binding":{"$type":"State","defaultValue":"dark","key":"lamp"}}}}],"layout":{"$type":"Auto"}}}
      """#

    private func readout(_ session: FuaranSession) async throws -> TextSource? {
      let node = try RenderProjection.decodeNode(await session.resolvedTreeJSON())
      guard case .box(let box) = node.kind, case .markdown(let spec)? = box.children.last?.kind
      else { return nil }
      return spec.text
    }

    /// A state toggle runs with nothing but the session: no server, no transport.
    func testALocalToggleRunsInTheCore() async throws {
      let session = try FuaranSession(treeJSON: toggleTree)
      try await session.setDispatchPolicy(
        DispatchPolicy(actions: .only(["Chain", "SetState", "Focus"]), effects: .only(["Focus"])))
      let before = try await readout(session)
      XCTAssertEqual(before, .literal("dark"))

      let step = try await session.dispatch(nodeId: "on", event: "click")
      let after = try await readout(session)
      XCTAssertEqual(after, .literal("lit"))
      XCTAssertEqual(step.delta.count, 1)
      XCTAssertEqual(step.toPerform.map(\.kind), ["Focus"])
      XCTAssertEqual(step.toPerform.first?.members["nodeId"], .string("readout"))
    }

    /// An effect this host never said it performs is reported, with its denial,
    /// and is not among the ones to perform.
    func testAnUndeclaredEffectIsReportedAndNotHandedOver() async throws {
      let session = try FuaranSession(treeJSON: toggleTree)
      try await session.setDispatchPolicy(DispatchPolicy(actions: .all))
      let step = try await session.dispatch(nodeId: "on", event: "click")
      XCTAssertEqual(step.effects.map(\.document), [#"{"kind":"Focus","nodeId":"readout"}"#])
      XCTAssertNotNil(step.effects.first?.denial)
      XCTAssertTrue(step.toPerform.isEmpty)
    }

    /// A session that declared nothing runs nothing, and says which check refused.
    func testDispatchIsDeniedUntilAPolicyIsDeclared() async throws {
      let session = try FuaranSession(treeJSON: toggleTree)
      do {
        try await session.dispatch(nodeId: "on", event: "click")
        XCTFail("an undeclared session must refuse the event")
      } catch let e as FuaranError {
        XCTAssertEqual(e.errorClass, "dispatch")
        XCTAssertEqual(e.code, "DispatchDenied")
      }
      let unchanged = try await readout(session)
      XCTAssertEqual(unchanged, .literal("dark"))
    }

    /// The core judges a policy's names, so a misspelt one is an error here.
    func testAPolicyNamingAnUnknownActionIsRefused() async throws {
      let session = try FuaranSession(treeJSON: toggleTree)
      do {
        try await session.setDispatchPolicy(DispatchPolicy(actions: .only(["Setstate"])))
        XCTFail("an unknown action name must be refused")
      } catch let e as FuaranError {
        XCTAssertEqual(e.errorClass, "request")
      }
    }

    /// The session renders its tree to a non-empty HTML fragment.
    func testRenderProducesHtml() async throws {
      let session = try FuaranSession(treeJSON: headingTree)
      let html = await session.render()
      XCTAssertFalse(html.isEmpty, "render() should produce a non-empty HTML fragment")
      XCTAssertTrue(html.contains("Hello"), "rendered HTML should contain the heading text")
    }

    // A Badge whose label is a scalar Transform (count of a 2-row embedded
    // frame). The decode-only surface cannot evaluate the Transform itself — the
    // core's resolved projection (Phase 650) folds it to the literal "2".
    private let scalarTransformTree = #"""
      {"id":"root","kind":{"$type":"Box","children":[{"id":"count-badge","kind":{"$type":"Badge","label":{"$type":"Bound","binding":{"$type":"Transform","pipeline":[{"$type":"groupBy","aggs":[{"fn":"count","name":"n","of":"id"}],"keys":[]}],"source":{"columns":{"id":{"values":["A","B"]}},"schema":[{"name":"id","type":"string"}]}}},"variant":"Neutral"}}],"layout":{"$type":"Auto"},"role":"Group"}}
      """#

    // A grid whose rows come from an embedded Transform — the shape a decode-only
    // surface cannot resolve for itself, plus a sibling of a kind with no row
    // source so the NO_ROW_SOURCE arm has a real node to be asked about.
    private let boundGridTree = #"""
      {"id":"root","kind":{"$type":"Box","children":[{"id":"shipments","kind":{"$type":"DataGrid","columns":[{"field":"status","kind":{"$type":"TonedPill","default":"Subdued","field":"status","map":{"Delayed":"Warning"}},"label":"Status"}],"rowKeyField":"status","source":{"$type":"Transform","pipeline":[],"source":{"columns":{"status":{"validity":[true,true],"values":["Delayed","Other"]}},"schema":[{"name":"status","type":"string"}]}}}},{"id":"heading","kind":{"$type":"Heading","level":1,"text":"Shipments","variant":"Standard"}}],"layout":{"$type":"Auto"},"role":"Group"}}
      """#

    // A grid bound to a Query no host has fed — the unresolved case.
    private let queryGridTree = #"""
      {"id":"g","kind":{"$type":"DataGrid","columns":[],"rowKeyField":"id","source":{"$type":"Query","dependsOn":[],"name":"shipments"}}}
      """#

    /// projectResolved folds a scalar-slot Transform to the literal it evaluates
    /// to; the raw treeJSON still carries the unresolved Transform (additive).
    func testProjectResolvedFoldsScalarTransform() async throws {
      let session = try FuaranSession(treeJSON: scalarTransformTree)

      let raw = await session.treeJSON()
      XCTAssertTrue(
        raw.contains(#""$type":"Transform""#),
        "treeJSON keeps the raw Transform (the resolved projection is additive)")

      let projected = try RenderProjection.decodeNode(await session.projectResolved())
      guard case .box(let box) = projected.kind, let badge = box.children.first,
        case .badge(let spec) = badge.kind
      else { return XCTFail("expected a Box > Badge projection") }
      XCTAssertEqual(
        spec.label, .literal("2"),
        "the Badge label Transform must fold to the literal count 2")
    }

    /// The Phase 752 rows hand-off, against the live core. The premise is
    /// asserted rather than assumed: `projectResolved` still carries the raw
    /// Transform, because a resolved COLLECTION cannot ride a `Static` slot
    /// (§2 rule 11) — which is the whole reason this call exists. If a future
    /// change ever does fold rows into the tree, this fails and the seam gets
    /// revisited rather than quietly outliving its reason.
    func testResolvedRowsHandsOverWhatTheTreeCannotCarry() async throws {
      let session = try FuaranSession(treeJSON: boundGridTree)

      let projected = await session.projectResolved()
      XCTAssertTrue(
        projected.contains(#""$type":"Transform""#),
        "the resolved projection cannot carry row-context Transforms")

      guard case .rows(let rows) = await session.resolvedRows(nodeId: "shipments") else {
        return XCTFail("expected resolved rows")
      }
      XCTAssertEqual(rows.count, 2)
      XCTAssertEqual(rows.first, .object(["status": .string("Delayed")]))
    }

    /// The three outcomes stay apart across the boundary. Collapsing the middle
    /// one into zero rows is the defect this seam was shaped to prevent: it
    /// would render "no data" for "not yet".
    func testTheThreeRowOutcomesAreDistinguishable() async throws {
      let session = try FuaranSession(treeJSON: boundGridTree)
      // A real node of a kind with no row source, and an id naming nothing.
      let heading = await session.resolvedRows(nodeId: "heading")
      XCTAssertEqual(heading, .noRowSource)
      let missing = await session.resolvedRows(nodeId: "nope")
      XCTAssertEqual(missing, .noRowSource)

      // A grid bound to a Query the host has not fed yet — loading, not empty.
      let pending = try FuaranSession(treeJSON: queryGridTree)
      let unfed = await pending.resolvedRows(nodeId: "g")
      XCTAssertEqual(unfed, .notResolved)
      // Fed, it resolves — including to genuinely zero rows, the empty state.
      try await pending.setQuery(name: "shipments", valueJSON: "[]")
      let fed = await pending.resolvedRows(nodeId: "g")
      XCTAssertEqual(fed, .rows([]))
    }

    // ── Placement (Phase 833; `move` Phase 1673; the other four Phase 1703) ──
    //
    // All five verbs EXERCISED, not merely declared in a header. They existed on
    // the Rust library surface from Phase 833 and were reachable from nowhere
    // else: this projection is decode-only, so without the C-ABI entry points the
    // only way to place a node from Swift was to author the ops by hand — a
    // second implementation of an algebra this core is the reference for.

    /// The placement seed, SHARED BYTE-FOR-BYTE with the Kotlin surface's own
    /// placement leg (`fuaran-core`'s session round-trip). One seed, two hosts:
    /// the two projections are independent of each other and depend on the same
    /// core, so a divergence between what they exercise it with would be exactly
    /// the kind of difference nobody notices until the two answers differ.
    ///
    /// `note` is a CHILDLESS kind, and it is here rather than a third Box on
    /// purpose: the refusals half of this surface — `ChildlessKind` on a place,
    /// `CannotNudgeRoot` on the root — needs a node that cannot take children and
    /// a sibling list to nudge within, and a seed that affords only the happy
    /// path certifies the half nobody gets wrong.
    private var placementTree: String {
      #"""
      {"id":"root","kind":{"$type":"Box","children":[{"id":"left","kind":{"$type":"Box","children":[{"id":"a","kind":{"$type":"Markdown","text":"A"}},{"id":"b","kind":{"$type":"Markdown","text":"B"}}],"layout":{"$type":"Flex","direction":"Vertical","wrap":false},"role":"Group"}},{"id":"right","kind":{"$type":"Box","children":[],"layout":{"$type":"Flex","direction":"Vertical","wrap":false},"role":"Group"}},{"id":"note","kind":{"$type":"Markdown","text":"N"}}],"layout":{"$type":"Flex","direction":"Vertical","wrap":false},"role":"Group"}}
      """#
    }

    /// A canonical wire `Node` document to insert. The tier is decode-only, so a
    /// caller hands over a document rather than a `Node` — this is what one looks
    /// like at the call site.
    private let freshNode = #"{"id":"fresh","kind":{"$type":"Markdown","text":"F"}}"#

    /// The ids of a Box's children, read off the session's OWN tree — so what is
    /// asserted is the tree the core holds, never a Swift-side echo of the
    /// request. Box-only, which is all the fixture above contains; a non-Box
    /// parent reads as childless and would fail the assertion loudly rather than
    /// quietly matching.
    private func childIds(_ treeJSON: String, of parentId: String) throws -> [String] {
      let root = try RenderProjection.decodeNode(treeJSON)
      func kids(_ node: Node) -> [Node] {
        if case .box(let spec) = node.kind { return spec.children }
        return []
      }
      func find(_ node: Node) -> Node? {
        if node.id == parentId { return node }
        for child in kids(node) {
          if let hit = find(child) { return hit }
        }
        return nil
      }
      guard let parent = find(root) else {
        XCTFail("no node '\(parentId)' in the session tree")
        return []
      }
      return kids(parent).map(\.id)
    }

    /// One call moves a node between containers, and the node KEEPS ITS ID — the
    /// property that separates a move from a duplicate, and the reason it cannot
    /// be spelled as place-then-remove.
    func testMoveRelocatesANodeAndKeepsItsId() async throws {
      let session = try FuaranSession(treeJSON: placementTree)
      let op = try await session.move(source: "a", parentId: "right", placement: .last)
      XCTAssertTrue(op.contains("\"MoveNode\""), "expected a MoveNode op, got: \(op)")

      let tree = await session.treeJSON()
      XCTAssertEqual(
        try childIds(tree, of: "left"), ["b"],
        "the moved node should have left its old parent")
      XCTAssertEqual(
        try childIds(tree, of: "right"), ["a"],
        "the moved node should have arrived, under its own id")
    }

    /// A move with an anchor lands in the right PLACE, not merely under the right
    /// parent — the reorder the core folds into the same call.
    func testMoveBeforeAnAnchorLandsInPosition() async throws {
      let session = try FuaranSession(treeJSON: placementTree)
      _ = try await session.move(source: "right", parentId: "left", placement: .before("b"))
      // Bound first: XCTAssert* take AUTOCLOSURES, which cannot carry an `await`.
      let tree = await session.treeJSON()
      XCTAssertEqual(try childIds(tree, of: "left"), ["a", "right", "b"])
    }

    /// A refusal is TYPED and the held tree is untouched — the pre-stated
    /// apply-side rejection a drag UI greys out on, rather than a failed apply.
    func testMoveIntoItselfIsRefusedAndChangesNothing() async throws {
      let session = try FuaranSession(treeJSON: placementTree)
      let before = await session.treeJSON()
      do {
        _ = try await session.move(source: "left", parentId: "left", placement: .last)
        XCTFail("moving a node into itself should throw")
      } catch let e as FuaranError {
        XCTAssertEqual(e.errorClass, "placement")
        XCTAssertEqual(e.code, "MoveIntoSelf")
      }
      let after = await session.treeJSON()
      XCTAssertEqual(before, after, "a refused move must change nothing")
    }

    /// The request encoder ESCAPES rather than splicing an id into JSON and
    /// hoping. An unescaped quote would close the string and the core would
    /// report a parse failure — a Swift-side defect wearing a core-side error's
    /// clothes, and indistinguishable from one until someone used an awkward id.
    func testAQuoteInANodeIdIsEscapedRatherThanBreakingTheRequest() async throws {
      let session = try FuaranSession(treeJSON: placementTree)
      do {
        _ = try await session.move(source: "no\"such", parentId: "right", placement: .last)
        XCTFail("expected a refusal for an absent node")
      } catch let e as FuaranError {
        // The core READ the document and judged its content: the id is absent.
        // Unescaped, this would have been a `request` parse error instead.
        XCTAssertEqual(e.errorClass, "placement", "got: \(e)")
        XCTAssertEqual(e.code, "NodeNotFound", "got: \(e)")
      }
    }

    // ── The other four verbs (Phase 1703) ────────────────────────────────────

    /// `place` inserts a node the tree did not have, in POSITION — the reorder
    /// the core folds into the same call, which is the whole reason the verb
    /// exists over a bare `InsertChild` (that op appends, and says nothing about
    /// where).
    func testPlaceInsertsANewNodeInPosition() async throws {
      let session = try FuaranSession(treeJSON: placementTree)
      let op = try await session.place(childJSON: freshNode, parentId: "left", placement: .before("b"))
      XCTAssertTrue(op.contains("\"InsertChild\""), "expected an InsertChild op, got: \(op)")
      XCTAssertTrue(
        op.contains("\"ReorderChildren\""),
        "a Before placement must carry the reorder that puts it there, got: \(op)")

      let tree = await session.treeJSON()
      XCTAssertEqual(try childIds(tree, of: "left"), ["a", "fresh", "b"])
    }

    /// A place into a kind with no children field is refused BEFORE any op is
    /// emitted, with the apply-side code pre-stated — what a drop target greys
    /// itself out on.
    func testPlaceIntoAChildlessKindIsRefused() async throws {
      let session = try FuaranSession(treeJSON: placementTree)
      let before = await session.treeJSON()
      do {
        _ = try await session.place(childJSON: freshNode, parentId: "note", placement: .last)
        XCTFail("placing into a childless kind should throw")
      } catch let e as FuaranError {
        XCTAssertEqual(e.errorClass, "placement")
        XCTAssertEqual(e.code, "ChildlessKind")
      }
      let after = await session.treeJSON()
      XCTAssertEqual(before, after, "a refused place must change nothing")
    }

    /// `nudge` reorders a node among its OWN siblings — no destination, because
    /// it never leaves its parent.
    func testNudgeMovesANodeAmongItsSiblings() async throws {
      let session = try FuaranSession(treeJSON: placementTree)
      let op = try await session.nudge(target: "a", delta: 1)
      XCTAssertTrue(op.contains("\"ReorderChildren\""), "expected a ReorderChildren op, got: \(op)")

      let tree = await session.treeJSON()
      XCTAssertEqual(try childIds(tree, of: "left"), ["b", "a"])
    }

    /// The root has no siblings, so nudging it is refused rather than clamped —
    /// and a held-key repeat past the end is refused the same way, so the caller
    /// can tell "did not move" from "moved nowhere".
    func testNudgingTheRootAndNudgingPastTheEndAreBothRefused() async throws {
      let session = try FuaranSession(treeJSON: placementTree)
      do {
        _ = try await session.nudge(target: "root", delta: 1)
        XCTFail("nudging the root should throw")
      } catch let e as FuaranError {
        XCTAssertEqual(e.code, "CannotNudgeRoot")
      }
      do {
        _ = try await session.nudge(target: "a", delta: -1)
        XCTFail("nudging past the start of the sibling list should throw")
      } catch let e as FuaranError {
        XCTAssertEqual(e.errorClass, "placement")
        XCTAssertEqual(e.code, "NudgeOutOfRange")
      }
    }

    /// `duplicate` MINTS: the copy cannot carry the source's id, so the derived
    /// strategy names it `<oldId>-copy`. That is the property that separates it
    /// from `move`, which keeps the id and mints nothing.
    func testDuplicateMintsACopyRatherThanMovingTheSource() async throws {
      let session = try FuaranSession(treeJSON: placementTree)
      _ = try await session.duplicate(source: "note", parentId: "right", placement: .last)

      let tree = await session.treeJSON()
      XCTAssertEqual(try childIds(tree, of: "right"), ["note-copy"])
      XCTAssertEqual(
        try childIds(tree, of: "root"), ["left", "right", "note"],
        "the source must still be where it was — a duplicate is not a move")
    }

    /// `idPrefix` selects the DETERMINISTIC strategy, so a caller that must
    /// predict the minted ids can.
    func testDuplicateUnderAnIdPrefixMintsPredictableIds() async throws {
      let session = try FuaranSession(treeJSON: placementTree)
      _ = try await session.duplicate(
        source: "left", parentId: "right", placement: .last, idPrefix: "dup")

      let tree = await session.treeJSON()
      XCTAssertEqual(try childIds(tree, of: "right"), ["dup-1"])
      XCTAssertEqual(
        try childIds(tree, of: "dup-1"), ["dup-2", "dup-3"],
        "every id in the clone is minted in traversal order under the prefix")
    }

    /// `paste` places a subtree from ELSEWHERE, remapping the ids that collide
    /// with the tree it lands in and preserving the ones that do not. That
    /// remapping is the whole difference from `place`, which refuses a collision.
    func testPasteRemapsCollidingIdsAndPreservesTheRest() async throws {
      let session = try FuaranSession(treeJSON: placementTree)
      let clipboard = #"""
        {"id":"tray","kind":{"$type":"Box","children":[{"id":"a","kind":{"$type":"Markdown","text":"A2"}},{"id":"z","kind":{"$type":"Markdown","text":"Z"}}],"layout":{"$type":"Flex","direction":"Vertical","wrap":false},"role":"Group"}}
        """#
      _ = try await session.paste(subtreeJSON: clipboard, parentId: "right", placement: .last)

      let tree = await session.treeJSON()
      XCTAssertEqual(
        try childIds(tree, of: "right"), ["tray"],
        "'tray' collides with nothing, so it keeps its id")
      XCTAssertEqual(
        try childIds(tree, of: "tray"), ["a-copy", "z"],
        "'a' collides and is remapped; 'z' does not and is preserved")
    }

    /// A `place` whose child id ALREADY EXISTS is refused, rather than remapped.
    /// Stated as a test because it is the one place two verbs of this family
    /// differ on the same input: `paste` remaps that id and `place` refuses it,
    /// and a surface that quietly did either would be wrong half the time.
    func testPlaceRefusesACollidingIdWherePasteWouldRemapIt() async throws {
      let session = try FuaranSession(treeJSON: placementTree)
      do {
        _ = try await session.place(
          childJSON: #"{"id":"a","kind":{"$type":"Markdown","text":"A2"}}"#,
          parentId: "right", placement: .last)
        XCTFail("placing a node whose id is already in the tree should throw")
      } catch let e as FuaranError {
        XCTAssertEqual(e.errorClass, "placement")
        XCTAssertEqual(e.code, "DuplicateId")
      }
    }

    /// A malformed node DOCUMENT is judged by the core's parser, not by this
    /// tier: the splice is not a hole in the encoder, because the decoder that
    /// owns the judgement is the one that makes it — and it comes back as a
    /// `request` error, distinct from every `placement` refusal above.
    func testAMalformedChildDocumentIsARequestError() async throws {
      let session = try FuaranSession(treeJSON: placementTree)
      do {
        _ = try await session.place(
          childJSON: #"{"id":"broken","kind":{"$type":"NoSuchKind"}}"#,
          parentId: "right", placement: .last)
        XCTFail("a malformed child document should throw")
      } catch let e as FuaranError {
        XCTAssertEqual(e.errorClass, "request", "got: \(e)")
      }
    }

    // ── Native ResolvedTheme lookup over the C-ABI (Phase 3163) ─────────────

    private func buildSessionThemeJSON() -> String {
      func idle(_ bg: String, _ sb: String, _ fg: String, _ ob: String, _ sol: String, _ onSol: String) -> String {
        ##"{"subtleBg":"\##(bg)","subtleBorder":"\##(sb)","fg":"\##(fg)","outlineBorder":"\##(ob)","solidBg":"\##(sol)","onSolid":"\##(onSol)"}"##
      }
      func states(_ disFg: String, _ disBg: String, _ disBd: String, _ hovFg: String, _ hovBg: String, _ hovSol: String) -> String {
        ##"{"hoverSubtleBg":"\##(hovBg)","activeSubtleBg":"#d1d9ea","hoverFg":"\##(hovFg)","activeFg":"#062fc9","focusBorder":"#3b6bdf","hoverSolidBg":"\##(hovSol)","activeSolidBg":"#0731c7","disabledBg":"\##(disBg)","disabledFg":"\##(disFg)","disabledBorder":"\##(disBd)"}"##
      }
      func palette(_ pol: String, _ bg: String, _ ink: String, _ brandSol: String, _ rule: String) -> String {
        let i = idle("#e9f0ff", "#a9c5ff", ink, "#628ae3", brandSol, "#ffffff")
        let b = idle("#e9f0ff", "#a9c5ff", "#1d4ed8", "#628ae3", brandSol, "#ffffff")
        let c = idle("#fee2e2", "#fca5a5", "#b91c1c", "#dc2626", "#b91c1c", "#ffffff")
        let s = states("#646a70", "#edeeef", "#dde0e3", "#103fd2", "#dde4f4", "#1140d0")
        return ##"{"polarity":"\##(pol)","baselines":{"surfaceBg":"\##(bg)","primaryInk":"\##(ink)","secondaryInk":"#474e55","mutedInk":"#646a70","decorativeRule":"\##(rule)","controlBorder":"#83888d","focusRingColor":"#3b6bdf","selectionBg":"#e9f0ff","selectionInk":"#1d4ed8","selectionIndicator":"#1d4ed8"},"tones":{"default":\##(i),"subdued":\##(i),"brand":\##(b),"success":\##(i),"warning":\##(i),"critical":\##(c),"info":\##(i)},"states":{"default":\##(s),"subdued":\##(s),"brand":\##(s),"success":\##(s),"warning":\##(s),"critical":\##(s),"info":\##(s)}}"##
      }
      let lc = palette("LightSurface", "#ffffff", "#13161c", "#1d4ed8", "#dde0e3")
      let ch = palette("DarkSurface", "#161a23", "#eaeff7", "#366cf8", "#2d3544")
      let dk = palette("DarkSurface", "#0f1218", "#eaeff7", "#366cf8", "#2d3544")
      let th = ##"{"default":"#83888d","subdued":"#83888d","brand":"#628ae3","success":"#628ae3","warning":"#628ae3","critical":"#dc2626","info":"#628ae3"}"##
      return ##"""
        {"$type":"ResolvedTheme","designLanguageId":"swift-ffi-test","light":{"canvas":\##(lc),"region":\##(lc),"sunken":\##(lc),"chrome":\##(ch),"overlay":\##(lc)},"dark":{"canvas":\##(dk),"region":\##(dk),"sunken":\##(dk),"chrome":\##(ch),"overlay":\##(dk)},"scale":{"spacing":{"xs":"4px","lg":"16px"},"radius":{"sm":"4px","md":"6px"},"fontScale":{"base":"14px"},"fontWeight":{"regular":400},"lineHeight":{"normal":1.5},"borderWidth":"1px","focusRingWidth":"2px","focusRingOffset":"2px","buttonPadX":"12px","buttonPadY":"8px","fontSans":"sans","fontMono":"mono","fontDisplay":"display","chartSeriesHex":["#1a86ac"],"chartPositiveHex":"#21a766","chartNegativeHex":"#d3241b","chartNeutralHex":"#999999"},"legacyHoverBorders":\##(th),"legacyActiveBorders":\##(th),"sequentialRampHex":["#e9f0ff","#1d4ed8"],"divergingRampHex":["#b91c1c","#1d4ed8"],"rampLabelHex":"#13161c","boxSurfaceRules":[{"boxRole":"Navigation","surface":"Chrome"}],"appearanceRules":[{"appearance":"Solid","nodeKind":"button","tone":"Brand"},{"appearance":"Outline","nodeKind":"button"}],"defaultAppearance":"Plain"}
        """##
    }

    func testResolvedThemeNativeCBoundaryRoundTrip() async throws {
      XCTAssertThrowsError(try FuaranThemeSession(resolvedThemeJSON: "{bad")) { err in
        XCTAssertEqual((err as? FuaranError)?.code, "INVALID_JSON")
      }

      let session = try FuaranThemeSession(resolvedThemeJSON: buildSessionThemeJSON())
      let nav = try await session.resolveStyle(
        mode: .light, parentSurface: .canvas, nodeKind: "Box",
        boxRole: .navigation, tone: .default, appearance: .auto, surface: .auto)
      XCTAssertEqual(nav.concreteSurface, .chrome)
      XCTAssertEqual(nav.polarity, .darkSurface)
      XCTAssertEqual(nav.surfaceBg.hexString, "#161a23")

      let cta = try await session.resolveStyle(
        mode: .light, parentSurface: nav.concreteSurface, nodeKind: "Button",
        tone: .brand, appearance: .auto, surface: .auto,
        runtime: RuntimeState(selection: .selected, pointer: .hover, focus: .focusVisible))
      XCTAssertEqual(cta.concreteSurface, .chrome)
      XCTAssertEqual(cta.concreteAppearance, .solid)
      XCTAssertEqual(cta.fill.wireString, "#e9f0ff")
      XCTAssertEqual(cta.focusRing?.hexString, "#3b6bdf")
      XCTAssertEqual(cta.selectionIndicator?.hexString, "#1d4ed8")
    }

  #else

    func testSessionLegSkipsWhenCoreAbsent() throws {
      throw XCTSkip(
        "FuaranCore (Rust staticlib / XCFramework) not linked — the C-ABI session leg is a native-core build; skipping."
      )
    }

  #endif
}
