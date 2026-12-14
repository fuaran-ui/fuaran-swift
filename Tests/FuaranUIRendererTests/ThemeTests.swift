// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Diametrical Ltd.
//
// The Phase 541 tone-bridge gate. The tone palette + typography/spacing tokens
// are pure (scheme-independent construction), so they are proven headlessly:
// the light and dark palettes differ per tone token (the "differs visibly and
// correctly between light and dark" acceptance, established at the palette level
// rather than by pixel-diffing a live view), the badge vocabulary maps onto the
// palette, and the emphasis/spacing/heading tokens ramp as specified. Skips
// cleanly where SwiftUI is unavailable.

import XCTest

@testable import FuaranUI
@testable import FuaranUIRenderer

#if canImport(SwiftUI)

  import SwiftUI

  final class ThemeTests: XCTestCase {
    func testLightAndDarkTonesDifferPerToken() {
      for tone in ToneVariant.allCases {
        XCTAssertNotEqual(
          LightTones.swatch(tone).container, DarkTones.swatch(tone).container,
          "\(tone) container should differ between light and dark")
      }
    }

    func testBadgeMapsOntoThePalette() {
      XCTAssertEqual(LightTones.swatch(.subdued).container, LightTones.subdued.container)
      XCTAssertEqual(LightTones.swatch(.brand).container, LightTones.brand.container)
      XCTAssertEqual(DarkTones.swatch(.critical).container, DarkTones.critical.container)
    }

    func testEmphasisTypographyTokens() {
      XCTAssertEqual(emphasisWeight(.loud), .bold)
      XCTAssertEqual(emphasisWeight(.quiet), .light)
      XCTAssertEqual(emphasisWeight(.normal), .regular)
      XCTAssertGreaterThan(emphasisScale(.loud), emphasisScale(.normal))
      XCTAssertLessThan(emphasisScale(.quiet), emphasisScale(.normal))
    }

    func testSpacingTokensIncreaseWithDensity() {
      XCTAssertLessThan(FuaranSpacing.pad(.compact), FuaranSpacing.pad(.standard))
      XCTAssertLessThan(FuaranSpacing.pad(.standard), FuaranSpacing.pad(.spacious))
      XCTAssertLessThan(FuaranSpacing.gap(.compact), FuaranSpacing.gap(.spacious))
    }

    func testHeadingSizeShrinksWithLevel() {
      XCTAssertGreaterThan(headingSize(.none, 1), headingSize(.none, 3))
      XCTAssertGreaterThan(headingSize(.none, 3), headingSize(.none, 6))
      XCTAssertGreaterThan(headingSize(.lede, 2), headingSize(.none, 2))
    }
  }

#else

  final class ThemeTests: XCTestCase {
    func testThemeLegSkipsWhenSwiftUIAbsent() throws {
      throw XCTSkip("SwiftUI not available — the tone bridge is a SwiftUI leg; skipping.")
    }
  }

#endif

final class SelectOptionSectionTests: XCTestCase {
  func testSelectOptionSectionsPreservesSourceOrderAndPutsUngroupedLast() {
    let source = JSON.array([
      .object(["value": .string("us"), "label": .string("United States")]),
      .object(["value": .string("au"), "label": .string("Australia")]),
      .object(["value": .string("ca"), "label": .string("Canada")]),
      .object(["value": .string("gb"), "label": .string("United Kingdom")]),
      .string("jp"),
    ])
    let groups = [
      SelectOptionGroup(label: "Europe", values: ["gb"]),
      SelectOptionGroup(label: "Empty", values: ["missing"]),
      SelectOptionGroup(label: "North America", values: ["ca", "us"]),
    ]
    let sections = selectOptionSections(sourceJSON: source, groups: groups)
    XCTAssertEqual(sections.map { $0.label }, ["Europe", "North America", nil])
    XCTAssertEqual(sections[0].options, [SelectOptionItem(value: "gb", label: "United Kingdom")])
    // Within "North America", `source` order (`us` before `ca`) is preserved rather than group order.
    XCTAssertEqual(
      sections[1].options,
      [
        SelectOptionItem(value: "us", label: "United States"),
        SelectOptionItem(value: "ca", label: "Canada"),
      ])
    XCTAssertEqual(
      sections[2].options,
      [
        SelectOptionItem(value: "au", label: "Australia"),
        SelectOptionItem(value: "jp", label: "jp"),
      ])
  }
}
