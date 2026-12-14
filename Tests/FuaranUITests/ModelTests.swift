// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Diametrical Ltd.
//
// Focused unit checks over the sealed model + render-projection decoder that do
// not depend on the shared corpus (so they run even in a standalone checkout).

import XCTest

@testable import FuaranUI

final class ModelTests: XCTestCase {
  func testHeadingDecodesToTypedShape() throws {
    let json = #"""
      {"id":"heading-1","kind":{"$type":"Heading","level":2,"text":{"$type":"Literal","text":"Channel performance"},"variant":"Standard"}}
      """#
    let node = try RenderProjection.decodeNode(json)
    XCTAssertEqual(node.id, "heading-1")
    guard case .heading(let spec) = node.kind else {
      return XCTFail("expected .heading, got \(node.kind.typeName)")
    }
    XCTAssertEqual(spec.level, 2)
    XCTAssertEqual(spec.text, .literal("Channel performance"))
    XCTAssertEqual(node.style.role, .none)
    XCTAssertEqual(node.kind.category, .display)
  }

  func testBareStringTextShorthandDecodes() throws {
    // §16 shorthand: Markdown.text may be a bare JSON string.
    let json = #"{"id":"m","kind":{"$type":"Markdown","text":"hello **world**"}}"#
    let node = try RenderProjection.decodeNode(json)
    guard case .markdown(let spec) = node.kind else { return XCTFail("expected markdown") }
    XCTAssertEqual(spec.text, .literal("hello **world**"))
  }

  func testLegacyCardUpgradesToBox() throws {
    let json = #"{"id":"c","kind":{"$type":"Card","children":[],"heading":"Title"}}"#
    let node = try RenderProjection.decodeNode(json)
    guard case .box(let spec) = node.kind else { return XCTFail("expected box") }
    XCTAssertEqual(spec.role, .section)
    XCTAssertEqual(node.style.surface, .region)
    XCTAssertEqual(node.style.appearance, .outline)
    XCTAssertEqual(node.kind.typeName, "Box")
  }

  func testUnknownKindHardRefuses() {
    let json = #"{"id":"x","kind":{"$type":"Hologram"}}"#
    XCTAssertThrowsError(try RenderProjection.decodeNode(json)) { error in
      guard let e = error as? FuaranDecodeError else { return XCTFail("wrong error type") }
      XCTAssertEqual(e.code, .wrongNodeKind)
    }
  }

  func testEmptyIdRejected() {
    let json = #"{"id":"","kind":{"$type":"Markdown","text":"x"}}"#
    XCTAssertThrowsError(try RenderProjection.decodeNode(json)) { error in
      XCTAssertEqual((error as? FuaranDecodeError)?.code, .emptyNodeId)
    }
  }

  func testMissingFieldReported() {
    // Heading requires `level`.
    let json = #"{"id":"h","kind":{"$type":"Heading","text":"x","variant":"Standard"}}"#
    XCTAssertThrowsError(try RenderProjection.decodeNode(json)) { error in
      let e = error as? FuaranDecodeError
      XCTAssertEqual(e?.code, .missingField)
      XCTAssertEqual(e?.path, "$.kind.level")
    }
  }

  func testStyleAndDefaultsRoundTrip() throws {
    let json = #"""
      {"id":"n","kind":{"$type":"Markdown","text":"x"},"style":{"emphasis":"Loud","tone":"Brand","weight":"Standard","role":"Data","voice":"Display"}}
      """#
    let node = try RenderProjection.decodeNode(json)
    XCTAssertEqual(node.style.emphasis, .loud)
    XCTAssertEqual(node.style.tone, .brand)
    XCTAssertEqual(node.style.role, .data)
    XCTAssertEqual(node.style.voice, .display)
  }

  func testSelectGroupsTextDividerAndLegacyStyleLowerings() throws {
    let textJson = #"{"id":"t","kind":{"$type":"Text","text":"Plain body"}}"#
    let textNode = try RenderProjection.decodeNode(textJson)
    guard case .text(let textSpec) = textNode.kind else { return XCTFail("expected .text") }
    XCTAssertEqual(textSpec.text, .literal("Plain body"))

    let sepJson = #"{"id":"sep","kind":{"$type":"Box","role":"Separator","layout":{"$type":"Auto"},"children":[]}}"#
    let sepNode = try RenderProjection.decodeNode(sepJson)
    guard case .divider = sepNode.kind else { return XCTFail("expected .divider") }

    let badgeJson = #"{"id":"b","kind":{"$type":"Badge","label":"Beta","variant":"Warning"}}"#
    let badgeNode = try RenderProjection.decodeNode(badgeJson)
    XCTAssertEqual(badgeNode.style.tone, .warning)

    let btnJson = #"""
      {"id":"btn","kind":{"$type":"Button","label":"Save","variant":"Primary","onClick":{"$type":"Action.Print"}}}
      """#
    let btnNode = try RenderProjection.decodeNode(btnJson)
    XCTAssertEqual(btnNode.style.tone, .brand)
    XCTAssertEqual(btnNode.style.appearance, .solid)

    let selectJson = #"""
      {
        "id":"sel",
        "kind":{
          "$type":"Select",
          "label":"Regions",
          "multiple":true,
          "values":{"$type":"Static","value":["eu","us"]},
          "source":{"$type":"Static","value":[{"value":"us","label":"US"},{"value":"au","label":"AU"},{"value":"eu","label":"EU"}]},
          "groups":[{"label":"Core","values":["eu","us"]}]
        }
      }
      """#
    let selectNode = try RenderProjection.decodeNode(selectJson)
    guard case .select(let selectSpec) = selectNode.kind else { return XCTFail("expected .select") }
    XCTAssertTrue(selectSpec.multiple)
    XCTAssertNotNil(selectSpec.values)
    XCTAssertEqual(selectSpec.groups, [SelectOptionGroup(label: "Core", values: ["eu", "us"])])
  }
}
