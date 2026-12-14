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

    @MainActor
    func testFuaranStyleResolverHonoursInvertedChromeAndFiveStateLayers() throws {
      func buildThemeJSON() -> String {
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
          {"$type":"ResolvedTheme","designLanguageId":"renderer-test","light":{"canvas":\##(lc),"region":\##(lc),"sunken":\##(lc),"chrome":\##(ch),"overlay":\##(lc)},"dark":{"canvas":\##(dk),"region":\##(dk),"sunken":\##(dk),"chrome":\##(ch),"overlay":\##(dk)},"scale":{"spacing":{"xs":"4px","lg":"16px"},"radius":{"sm":"4px","md":"6px"},"fontScale":{"base":"14px"},"fontWeight":{"regular":400},"lineHeight":{"normal":1.5},"borderWidth":"1px","focusRingWidth":"2px","focusRingOffset":"2px","buttonPadX":"12px","buttonPadY":"8px","fontSans":"sans","fontMono":"mono","fontDisplay":"display","chartSeriesHex":["#1a86ac"],"chartPositiveHex":"#21a766","chartNegativeHex":"#d3241b","chartNeutralHex":"#999999"},"legacyHoverBorders":\##(th),"legacyActiveBorders":\##(th),"sequentialRampHex":["#e9f0ff","#1d4ed8"],"divergingRampHex":["#b91c1c","#1d4ed8"],"rampLabelHex":"#13161c","boxSurfaceRules":[{"boxRole":"Navigation","surface":"Chrome"},{"boxRole":"Section","surface":"Region"}],"appearanceRules":[{"appearance":"Solid","nodeKind":"button","tone":"Brand"},{"appearance":"Outline","nodeKind":"button"},{"appearance":"Outline","boxRole":"Section","nodeKind":"box"}],"defaultAppearance":"Plain"}
          """##
      }

      let theme = try ResolvedTheme.tryDecode(buildThemeJSON())
      let nav = FuaranStyleResolver.resolve(
        theme: theme, mode: .light, parentSurface: .canvas,
        nodeKind: "Box", boxRole: .navigation)
      XCTAssertEqual(nav.concreteSurface, .chrome)
      XCTAssertEqual(nav.polarity, .darkSurface)
      XCTAssertEqual(nav.surfaceBg.hexString, "#161a23")

      let cta = FuaranStyleResolver.resolve(
        theme: theme, mode: .light, parentSurface: nav.concreteSurface,
        nodeKind: "Button", tone: .brand)
      XCTAssertEqual(cta.concreteSurface, .chrome)
      XCTAssertEqual(cta.concreteAppearance, .solid)
      XCTAssertEqual(cta.fill.wireString, "#366cf8")
      XCTAssertEqual(cta.ink.hexString, "#ffffff")

      let selectedHover = FuaranStyleResolver.resolve(
        theme: theme, mode: .light, parentSurface: .chrome,
        nodeKind: "Button", tone: .default, appearance: .outline,
        runtime: RuntimeState(selection: .selected, pointer: .hover))
      XCTAssertEqual(selectedHover.fill.wireString, "#e9f0ff")
      XCTAssertEqual(selectedHover.selectionIndicator?.hexString, "#1d4ed8")

      let disabledSelected = FuaranStyleResolver.resolve(
        theme: theme, mode: .light, parentSurface: .chrome,
        nodeKind: "Button", tone: .default, appearance: .outline,
        runtime: RuntimeState(selection: .selected, focus: .focusVisible, availability: .disabled))
      XCTAssertNil(disabledSelected.focusRing)
      XCTAssertEqual(disabledSelected.fill.wireString, "#e9f0ff")

      let nodeJSON = #"""
        {
          "id": "root",
          "kind": {
            "$type": "Box",
            "layout": { "$type": "Auto" },
            "role": "Section",
            "children": [
              { "id": "div", "kind": { "$type": "Divider", "label": "Section" } }
            ]
          }
        }
        """#
      let rootNode = try RenderProjection.decodeNode(nodeJSON)
      let view = FuaranTheme(dark: false, resolvedTheme: theme) {
        FuaranNode(rootNode, BindingContext.empty)
      }
      _ = view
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
