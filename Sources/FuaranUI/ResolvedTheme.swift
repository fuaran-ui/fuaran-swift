// SPDX-License-Identifier: Apache-2.0
// Copyright Diametrical Ltd.
//
// Bounded §21.1 `ResolvedTheme` JSON decoder and O(1) lookup table (Phase 3163).
// Zero runtime OKLCH derivation and zero CSS parsing.

/// Light or dark mode selector into `ResolvedTheme`.
public enum ThemeMode: UInt8, Equatable, Hashable, Sendable {
  case light = 0
  case dark = 1

  public var wireName: String {
    switch self {
    case .light: return "Light"
    case .dark: return "Dark"
    }
  }

  public var slug: String {
    switch self {
    case .light: return "light"
    case .dark: return "dark"
    }
  }

  public static func tryParse(_ raw: String) -> ThemeMode? {
    switch raw.fuaranAsciiTrimmedLowercase() {
    case "light": return .light
    case "dark": return .dark
    default: return nil
    }
  }
}

/// Concrete structural surface resolved top-down (1-byte carrier).
public enum ConcreteSurface: UInt8, CaseIterable, Equatable, Hashable, Sendable {
  case canvas = 0
  case region = 1
  case sunken = 2
  case chrome = 3
  case overlay = 4

  public var wireName: String {
    switch self {
    case .canvas: return "Canvas"
    case .region: return "Region"
    case .sunken: return "Sunken"
    case .chrome: return "Chrome"
    case .overlay: return "Overlay"
    }
  }

  public var slug: String {
    switch self {
    case .canvas: return "canvas"
    case .region: return "region"
    case .sunken: return "sunken"
    case .chrome: return "chrome"
    case .overlay: return "overlay"
    }
  }

  public static func fromWire(_ role: SurfaceRole) -> ConcreteSurface? {
    switch role {
    case .auto: return nil
    case .canvas: return .canvas
    case .region: return .region
    case .sunken: return .sunken
    case .chrome: return .chrome
    case .overlay: return .overlay
    }
  }

  public var toWire: SurfaceRole {
    switch self {
    case .canvas: return .canvas
    case .region: return .region
    case .sunken: return .sunken
    case .chrome: return .chrome
    case .overlay: return .overlay
    }
  }

  public static func tryParse(_ raw: String) -> ConcreteSurface? {
    switch raw.fuaranAsciiTrimmedLowercase() {
    case "canvas": return .canvas
    case "region": return .region
    case "sunken": return .sunken
    case "chrome": return .chrome
    case "overlay": return .overlay
    default: return nil
    }
  }
}

/// Concrete visual appearance lowered from `Appearance`.
public enum ConcreteAppearance: UInt8, CaseIterable, Equatable, Hashable, Sendable {
  case plain = 0
  case subtle = 1
  case outline = 2
  case solid = 3

  public var wireName: String {
    switch self {
    case .plain: return "Plain"
    case .subtle: return "Subtle"
    case .outline: return "Outline"
    case .solid: return "Solid"
    }
  }

  public static func fromWire(_ app: Appearance) -> ConcreteAppearance? {
    switch app {
    case .auto: return nil
    case .plain: return .plain
    case .subtle: return .subtle
    case .outline: return .outline
    case .solid: return .solid
    }
  }

  public var toWire: Appearance {
    switch self {
    case .plain: return .plain
    case .subtle: return .subtle
    case .outline: return .outline
    case .solid: return .solid
    }
  }

  public static func tryParse(_ raw: String) -> ConcreteAppearance? {
    switch raw.fuaranAsciiTrimmedLowercase() {
    case "plain": return .plain
    case "subtle": return .subtle
    case "outline": return .outline
    case "solid": return .solid
    default: return nil
    }
  }
}

/// Light vs dark polarity of an individual surface palette.
public enum SurfacePolarity: UInt8, Equatable, Hashable, Sendable {
  case lightSurface = 0
  case darkSurface = 1

  public var wireName: String {
    switch self {
    case .lightSurface: return "LightSurface"
    case .darkSurface: return "DarkSurface"
    }
  }

  public static func tryParse(_ raw: String) -> SurfacePolarity? {
    switch raw.fuaranAsciiTrimmedLowercase() {
    case "lightsurface", "light": return .lightSurface
    case "darksurface", "dark": return .darkSurface
    default: return nil
    }
  }
}

/// Exact 8-bit sRGBA colour decoded from `#rrggbb` or `#rrggbbaa`.
public struct Rgba8: Equatable, Hashable, Sendable {
  public let r: UInt8
  public let g: UInt8
  public let b: UInt8
  public let a: UInt8

  public init(r: UInt8, g: UInt8, b: UInt8, a: UInt8 = 255) {
    self.r = r
    self.g = g
    self.b = b
    self.a = a
  }

  public static func parseHex(_ raw: String) -> Rgba8? {
    let trimmed = raw.fuaranAsciiTrimmed()
    guard trimmed.hasPrefix("#") else { return nil }
    let hex = String(trimmed.dropFirst())
    let bytes = Array(hex.utf8)
    guard bytes.count == 6 || bytes.count == 8 else { return nil }
    func hexByte(_ hi: UInt8, _ lo: UInt8) -> UInt8? {
      guard let h = hexNibble(hi), let l = hexNibble(lo) else { return nil }
      return (h << 4) | l
    }
    guard let r = hexByte(bytes[0], bytes[1]),
      let g = hexByte(bytes[2], bytes[3]),
      let b = hexByte(bytes[4], bytes[5])
    else { return nil }
    let a: UInt8
    if bytes.count == 8 {
      guard let alpha = hexByte(bytes[6], bytes[7]) else { return nil }
      a = alpha
    } else {
      a = 255
    }
    return Rgba8(r: r, g: g, b: b, a: a)
  }

  public var hexString: String {
    if a == 255 {
      return "#" + formatHexByte(r) + formatHexByte(g) + formatHexByte(b)
    }
    return "#" + formatHexByte(r) + formatHexByte(g) + formatHexByte(b) + formatHexByte(a)
  }
}

/// Fill or border paint emitted by `ResolvedTheme` lookup.
public enum ResolvedPaint: Equatable, Hashable, Sendable {
  case transparent
  case solid(Rgba8)

  public var isTransparent: Bool {
    if case .transparent = self { return true }
    return false
  }

  public var rgba: Rgba8? {
    if case .solid(let c) = self { return c }
    return nil
  }

  public var wireString: String {
    switch self {
    case .transparent: return "transparent"
    case .solid(let c): return c.hexString
    }
  }
}

// ─── 5-layer orthogonal runtime state ────────────────────────────────────────

public enum SelectionState: UInt8, Equatable, Hashable, Sendable {
  case unselected = 0
  case selected = 1
  case active = 2

  public var wireName: String {
    switch self {
    case .unselected: return "Unselected"
    case .selected: return "Selected"
    case .active: return "Active"
    }
  }

  public static func tryParse(_ raw: String) -> SelectionState? {
    switch raw.fuaranAsciiTrimmedLowercase() {
    case "unselected", "none": return .unselected
    case "selected": return .selected
    case "active": return .active
    default: return nil
    }
  }
}

public enum ValidationState: UInt8, Equatable, Hashable, Sendable {
  case valid = 0
  case invalid = 1

  public var wireName: String {
    switch self {
    case .valid: return "Valid"
    case .invalid: return "Invalid"
    }
  }

  public static func tryParse(_ raw: String) -> ValidationState? {
    switch raw.fuaranAsciiTrimmedLowercase() {
    case "valid", "none": return .valid
    case "invalid": return .invalid
    default: return nil
    }
  }
}

public enum PointerState: UInt8, Equatable, Hashable, Sendable {
  case rest = 0
  case hover = 1
  case pressed = 2

  public var wireName: String {
    switch self {
    case .rest: return "Rest"
    case .hover: return "Hover"
    case .pressed: return "Pressed"
    }
  }

  public static func tryParse(_ raw: String) -> PointerState? {
    switch raw.fuaranAsciiTrimmedLowercase() {
    case "rest", "idle", "none": return .rest
    case "hover": return .hover
    case "pressed", "active": return .pressed
    default: return nil
    }
  }
}

public enum FocusState: UInt8, Equatable, Hashable, Sendable {
  case unfocused = 0
  case focusVisible = 1

  public var wireName: String {
    switch self {
    case .unfocused: return "Unfocused"
    case .focusVisible: return "FocusVisible"
    }
  }

  public static func tryParse(_ raw: String) -> FocusState? {
    switch raw.fuaranAsciiTrimmedLowercase() {
    case "unfocused", "none": return .unfocused
    case "focusvisible", "focused", "focus": return .focusVisible
    default: return nil
    }
  }
}

public enum AvailabilityState: UInt8, Equatable, Hashable, Sendable {
  case enabled = 0
  case disabled = 1

  public var wireName: String {
    switch self {
    case .enabled: return "Enabled"
    case .disabled: return "Disabled"
    }
  }

  public static func tryParse(_ raw: String) -> AvailabilityState? {
    switch raw.fuaranAsciiTrimmedLowercase() {
    case "enabled": return .enabled
    case "disabled": return .disabled
    default: return nil
    }
  }
}

public struct RuntimeState: Equatable, Hashable, Sendable {
  public static let idle = RuntimeState()

  public var selection: SelectionState
  public var validation: ValidationState
  public var pointer: PointerState
  public var focus: FocusState
  public var availability: AvailabilityState

  public init(
    selection: SelectionState = .unselected,
    validation: ValidationState = .valid,
    pointer: PointerState = .rest,
    focus: FocusState = .unfocused,
    availability: AvailabilityState = .enabled
  ) {
    self.selection = selection
    self.validation = validation
    self.pointer = pointer
    self.focus = focus
    self.availability = availability
  }
}

// ─── Palette records ─────────────────────────────────────────────────────────

public struct SurfaceBaselines: Equatable, Sendable {
  public let surfaceBg: Rgba8
  public let primaryInk: Rgba8
  public let secondaryInk: Rgba8
  public let mutedInk: Rgba8
  public let decorativeRule: Rgba8
  public let controlBorder: Rgba8
  public let focusRingColor: Rgba8
  public let selectionBg: Rgba8
  public let selectionInk: Rgba8
  public let selectionIndicator: Rgba8
}

public struct ResolvedToneIdle: Equatable, Sendable {
  public let subtleBg: Rgba8
  public let subtleBorder: Rgba8
  public let fg: Rgba8
  public let outlineBorder: Rgba8
  public let solidBg: Rgba8
  public let onSolid: Rgba8
}

public struct ResolvedToneStates: Equatable, Sendable {
  public let hoverSubtleBg: Rgba8
  public let activeSubtleBg: Rgba8
  public let hoverFg: Rgba8
  public let activeFg: Rgba8
  public let focusBorder: Rgba8
  public let hoverSolidBg: Rgba8
  public let activeSolidBg: Rgba8
  public let disabledBg: Rgba8
  public let disabledFg: Rgba8
  public let disabledBorder: Rgba8
}

public struct ResolvedAccent: Equatable, Sendable {
  public let fg: Rgba8
  public let onSolid: Rgba8
  public let subtleBg: Rgba8
  public let solidBg: Rgba8
  public let outlineBorder: Rgba8
  public let graphical: Rgba8
}

public struct ResolvedCodeSyntax: Equatable, Sendable {
  public let bg: Rgba8
  public let fg: Rgba8
  public let comment: Rgba8
  public let keyword: Rgba8
  public let string: Rgba8
  public let typeName: Rgba8
  public let number: Rgba8
  public let punctuation: Rgba8
}

public struct ToneTable<T: Equatable & Sendable>: Equatable, Sendable {
  public let `default`: T
  public let subdued: T
  public let brand: T
  public let success: T
  public let warning: T
  public let critical: T
  public let info: T

  public func get(_ tone: ToneVariant) -> T {
    switch tone {
    case .default: return `default`
    case .subdued: return subdued
    case .brand: return brand
    case .success: return success
    case .warning: return warning
    case .critical: return critical
    case .info: return info
    }
  }
}

public struct SurfaceTable<T: Equatable & Sendable>: Equatable, Sendable {
  public let canvas: T
  public let region: T
  public let sunken: T
  public let chrome: T
  public let overlay: T

  public func get(_ surface: ConcreteSurface) -> T {
    switch surface {
    case .canvas: return canvas
    case .region: return region
    case .sunken: return sunken
    case .chrome: return chrome
    case .overlay: return overlay
    }
  }
}

public struct SurfacePalette: Equatable, Sendable {
  public let polarity: SurfacePolarity
  public let baselines: SurfaceBaselines
  public let tones: ToneTable<ResolvedToneIdle>
  public let states: ToneTable<ResolvedToneStates>
  public let accent: ResolvedAccent
}

public struct ResolvedScaleTokens: Equatable, Sendable {
  public let spacing: [String: String]
  public let radius: [String: String]
  public let fontScale: [String: String]
  public let fontWeight: [String: Double]
  public let lineHeight: [String: Double]
  public let borderWidth: String
  public let focusRingWidth: String
  public let focusRingOffset: String
  public let buttonPadX: String
  public let buttonPadY: String
  public let fontSans: String
  public let fontMono: String
  public let fontDisplay: String
  public let chartSeries: [Rgba8]
  public let chartPositive: Rgba8
  public let chartNegative: Rgba8
  public let chartNeutral: Rgba8
}

public struct BoxSurfaceRule: Equatable, Sendable {
  public let boxRole: BoxRole
  public let surface: ConcreteSurface

  public init(boxRole: BoxRole, surface: ConcreteSurface) {
    self.boxRole = boxRole
    self.surface = surface
  }
}

public struct AutoAppearanceRule: Equatable, Sendable {
  public let nodeKind: String?
  public let boxRole: BoxRole?
  public let tone: ToneVariant?
  public let surface: ConcreteSurface?
  public let appearance: ConcreteAppearance
}

public struct ComponentStyleOverride: Equatable, Sendable {
  public let nodeKind: String
  public let mode: ThemeMode?
  public let surface: ConcreteSurface?
  public let tone: ToneVariant?
  public let appearance: ConcreteAppearance?
  public let fill: Rgba8?
  public let ink: Rgba8?
  public let border: Rgba8?
  public let iconInk: Rgba8?
}

public struct ResolvedTypographyRole: Equatable, Sendable {
  public let role: String
  public let fontSizeRem: Double
  public let fontWeight: Double
  public let lineHeight: Double
  public let trackingEm: Double
}

public struct ResolvedTypography: Equatable, Sendable {
  public let baseSizePx: Double
  public let scaleRatio: Double
  public let roles: [String: ResolvedTypographyRole]
}

public struct ResolvedSpatial: Equatable, Sendable {
  public let cornerRadiusPx: Double
  public let borderWeightPx: Double
  public let density: String
  public let separation: String
}

public struct ThemeMeta: Equatable, Sendable {
  public let name: String?
  public let version: String?
  public let description: String?
}

public struct ResolvedElementStyle: Equatable, Sendable {
  public let concreteSurface: ConcreteSurface
  public let concreteAppearance: ConcreteAppearance
  public let polarity: SurfacePolarity
  public let fill: ResolvedPaint
  public let ink: Rgba8
  public let border: ResolvedPaint
  public let iconInk: Rgba8

  public init(
    concreteSurface: ConcreteSurface,
    concreteAppearance: ConcreteAppearance,
    polarity: SurfacePolarity,
    fill: ResolvedPaint,
    ink: Rgba8,
    border: ResolvedPaint,
    iconInk: Rgba8
  ) {
    self.concreteSurface = concreteSurface
    self.concreteAppearance = concreteAppearance
    self.polarity = polarity
    self.fill = fill
    self.ink = ink
    self.border = border
    self.iconInk = iconInk
  }
}

public struct ResolvedStateStyle: Equatable, Sendable {
  public let concreteSurface: ConcreteSurface
  public let concreteAppearance: ConcreteAppearance
  public let polarity: SurfacePolarity
  public let surfaceBg: Rgba8
  public let decorativeRule: Rgba8
  public let fill: ResolvedPaint
  public let ink: Rgba8
  public let border: ResolvedPaint
  public let iconInk: Rgba8
  public let focusRing: Rgba8?
  public let selectionIndicator: Rgba8?

  public init(
    concreteSurface: ConcreteSurface,
    concreteAppearance: ConcreteAppearance,
    polarity: SurfacePolarity,
    surfaceBg: Rgba8,
    decorativeRule: Rgba8,
    fill: ResolvedPaint,
    ink: Rgba8,
    border: ResolvedPaint,
    iconInk: Rgba8,
    focusRing: Rgba8?,
    selectionIndicator: Rgba8?
  ) {
    self.concreteSurface = concreteSurface
    self.concreteAppearance = concreteAppearance
    self.polarity = polarity
    self.surfaceBg = surfaceBg
    self.decorativeRule = decorativeRule
    self.fill = fill
    self.ink = ink
    self.border = border
    self.iconInk = iconInk
    self.focusRing = focusRing
    self.selectionIndicator = selectionIndicator
  }
}

/// Pre-compiled §21.1 `ResolvedTheme` for deterministic zero-math lookup.
public struct ResolvedTheme: Equatable, Sendable {
  public static let maxDocumentBytes = 33_554_432

  public let meta: ThemeMeta
  public let designLanguageId: String
  public let designLanguageVersion: String
  public let chromaticDistribution: String
  public let tonalDepth: Double
  public let light: SurfaceTable<SurfacePalette>
  public let dark: SurfaceTable<SurfacePalette>
  public let scale: ResolvedScaleTokens
  public let lightCodeSyntax: ResolvedCodeSyntax?
  public let darkCodeSyntax: ResolvedCodeSyntax?
  public let legacyHoverBorders: ToneTable<Rgba8>
  public let legacyActiveBorders: ToneTable<Rgba8>
  public let sequentialRamp: [Rgba8]
  public let divergingRamp: [Rgba8]
  public let rampLabel: Rgba8
  public let buttonFontSize: String
  public let focusRingStyle: String
  public let tabPaddingY: String
  public let tabPaddingX: String
  public let tabIndicatorHeight: String
  public let breakpoints: [String: String]
  public let boxSurfaceRules: [BoxSurfaceRule]
  public let appearanceRules: [AutoAppearanceRule]
  public let defaultAppearance: ConcreteAppearance
  public let componentOverrides: [ComponentStyleOverride]
  public let typography: ResolvedTypography?
  public let spatial: ResolvedSpatial?

  /// Bounded §21.1 JSON decode (`MAX_DOCUMENT_BYTES` + `JSON.parse` limits).
  public static func tryDecode(_ json: String) throws -> ResolvedTheme {
    if json.utf8.count > maxDocumentBytes {
      throw FuaranDecodeError(
        code: .limitExceeded, path: "$",
        message: "document exceeds WIRE_FORMAT.md §21.1 MAX_DOCUMENT_BYTES = \(maxDocumentBytes)")
    }
    let root = try JSON.parse(json)
    return try fromJSON(root)
  }

  /// Convenience decode returning `nil` on refusal.
  public static func decode(_ json: String) -> ResolvedTheme? {
    try? tryDecode(json)
  }

  public func surfacePalette(mode: ThemeMode, surface: ConcreteSurface) -> SurfacePalette {
    switch mode {
    case .light: return light.get(surface)
    case .dark: return dark.get(surface)
    }
  }

  public func codeSyntax(mode: ThemeMode) -> ResolvedCodeSyntax? {
    switch mode {
    case .light: return lightCodeSyntax
    case .dark: return darkCodeSyntax
    }
  }

  /// Resolve a node's concrete structural surface given `parentSurface` (§4.3 step 1).
  public func resolveConcreteSurface(
    parentSurface: ConcreteSurface,
    nodeKind: String,
    boxRole: BoxRole?,
    requestedSurface: SurfaceRole
  ) -> ConcreteSurface {
    if let explicit = ConcreteSurface.fromWire(requestedSurface) {
      return explicit
    }
    let kindNorm = nodeKind.fuaranAsciiTrimmedLowercase()
    if kindNorm == "modal" {
      return .overlay
    }
    if kindNorm == "box", let role = boxRole {
      for rule in boxSurfaceRules where rule.boxRole == role {
        return rule.surface
      }
    }
    return parentSurface
  }

  /// Resolve a node's concrete appearance given `(nodeKind, boxRole, tone, concreteSurface)` (§4.3 step 2).
  public func resolveConcreteAppearance(
    nodeKind: String,
    boxRole: BoxRole?,
    tone: ToneVariant,
    concreteSurface: ConcreteSurface,
    requestedAppearance: Appearance
  ) -> ConcreteAppearance {
    if let explicit = ConcreteAppearance.fromWire(requestedAppearance) {
      return explicit
    }
    let kindNorm = nodeKind.fuaranAsciiTrimmedLowercase()
    for rule in appearanceRules {
      let kindOk: Bool
      if let nk = rule.nodeKind {
        kindOk = nk == "*" || nk.fuaranAsciiTrimmedLowercase() == kindNorm
      } else {
        kindOk = true
      }
      let roleOk = rule.boxRole == nil || rule.boxRole == boxRole
      let toneOk = rule.tone == nil || rule.tone == tone
      let surfOk = rule.surface == nil || rule.surface == concreteSurface
      if kindOk && roleOk && toneOk && surfOk {
        return rule.appearance
      }
    }
    return defaultAppearance
  }

  /// Resolve idle `{Fill, Ink, Border, IconInk}` for a semantic node (§4.3).
  public func resolveElementStyle(
    mode: ThemeMode,
    parentSurface: ConcreteSurface,
    nodeKind: String,
    boxRole: BoxRole?,
    tone: ToneVariant,
    requestedAppearance: Appearance,
    requestedSurface: SurfaceRole
  ) -> ResolvedElementStyle {
    let concreteSurface = resolveConcreteSurface(
      parentSurface: parentSurface,
      nodeKind: nodeKind,
      boxRole: boxRole,
      requestedSurface: requestedSurface)
    let concreteAppearance = resolveConcreteAppearance(
      nodeKind: nodeKind,
      boxRole: boxRole,
      tone: tone,
      concreteSurface: concreteSurface,
      requestedAppearance: requestedAppearance)
    let palette = surfacePalette(mode: mode, surface: concreteSurface)
    let toneIdle = palette.tones.get(tone)

    let baseFill: ResolvedPaint
    let baseBorder: ResolvedPaint
    let baseInk: Rgba8
    let baseIcon: Rgba8

    switch concreteAppearance {
    case .plain:
      baseFill = .transparent
      baseBorder = .transparent
      baseInk = toneIdle.fg
      baseIcon = toneIdle.fg
    case .subtle:
      baseFill = .solid(toneIdle.subtleBg)
      baseBorder = .solid(toneIdle.subtleBorder)
      baseInk = toneIdle.fg
      baseIcon = toneIdle.fg
    case .outline:
      baseFill = .transparent
      baseBorder = .solid(toneIdle.outlineBorder)
      baseInk = toneIdle.fg
      baseIcon = toneIdle.fg
    case .solid:
      baseFill = .solid(toneIdle.solidBg)
      baseBorder = .solid(toneIdle.solidBg)
      baseInk = toneIdle.onSolid
      baseIcon = toneIdle.onSolid
    }

    let kindNorm = nodeKind.fuaranAsciiTrimmedLowercase()
    let matchingOverride = componentOverrides.first { ov in
      ov.nodeKind.fuaranAsciiTrimmedLowercase() == kindNorm
        && (ov.mode == nil || ov.mode == mode)
        && (ov.surface == nil || ov.surface == concreteSurface)
        && (ov.tone == nil || ov.tone == tone)
        && (ov.appearance == nil || ov.appearance == concreteAppearance)
    }

    guard let ov = matchingOverride else {
      return ResolvedElementStyle(
        concreteSurface: concreteSurface,
        concreteAppearance: concreteAppearance,
        polarity: palette.polarity,
        fill: baseFill,
        ink: baseInk,
        border: baseBorder,
        iconInk: baseIcon)
    }

    return ResolvedElementStyle(
      concreteSurface: concreteSurface,
      concreteAppearance: concreteAppearance,
      polarity: palette.polarity,
      fill: ov.fill.map { .solid($0) } ?? baseFill,
      ink: ov.ink ?? baseInk,
      border: ov.border.map { .solid($0) } ?? baseBorder,
      iconInk: ov.iconInk ?? ov.ink ?? baseIcon)
  }

  /// Resolve element style + 5-layer runtime state cascade (`Selection < Validation < Pointer < Focus < Availability`).
  public func resolveStateStyle(
    mode: ThemeMode,
    parentSurface: ConcreteSurface,
    nodeKind: String,
    boxRole: BoxRole?,
    tone: ToneVariant,
    requestedAppearance: Appearance,
    requestedSurface: SurfaceRole,
    runtime: RuntimeState = .idle
  ) -> ResolvedStateStyle {
    let base = resolveElementStyle(
      mode: mode,
      parentSurface: parentSurface,
      nodeKind: nodeKind,
      boxRole: boxRole,
      tone: tone,
      requestedAppearance: requestedAppearance,
      requestedSurface: requestedSurface)
    let palette = surfacePalette(mode: mode, surface: base.concreteSurface)
    let baselines = palette.baselines
    let toneIdle = palette.tones.get(tone)
    let toneStates = palette.states.get(tone)
    let criticalIdle = palette.tones.get(.critical)

    var fill = base.fill
    var ink = base.ink
    var border = base.border
    var iconInk = base.iconInk
    var selectionIndicator: Rgba8? = nil
    var focusRing: Rgba8? = nil

    // Layer 1: Selection
    if runtime.selection != .unselected {
      fill = .solid(baselines.selectionBg)
      ink = baselines.selectionInk
      iconInk = baselines.selectionInk
      selectionIndicator = baselines.selectionIndicator
      if base.concreteAppearance != .plain {
        border = .solid(baselines.selectionIndicator)
      }
    }

    // Layer 2: Validation
    if runtime.validation == .invalid {
      border = .solid(criticalIdle.outlineBorder)
      if runtime.selection == .unselected {
        if base.concreteAppearance != .plain {
          fill = .solid(criticalIdle.subtleBg)
        }
        ink = criticalIdle.fg
        iconInk = criticalIdle.fg
      }
    }

    // Layer 3: Pointer
    if runtime.availability == .enabled,
      runtime.pointer != .rest,
      runtime.selection == .unselected,
      runtime.validation == .valid
    {
      switch (base.concreteAppearance, runtime.pointer) {
      case (.plain, .hover):
        fill = .solid(toneStates.hoverSubtleBg)
        ink = toneStates.hoverFg
        iconInk = toneStates.hoverFg
      case (.plain, .pressed):
        fill = .solid(toneStates.activeSubtleBg)
        ink = toneStates.activeFg
        iconInk = toneStates.activeFg
      case (.subtle, .hover), (.outline, .hover):
        fill = .solid(toneStates.hoverSubtleBg)
        border = .solid(toneStates.hoverFg)
        ink = toneStates.hoverFg
        iconInk = toneStates.hoverFg
      case (.subtle, .pressed), (.outline, .pressed):
        fill = .solid(toneStates.activeSubtleBg)
        border = .solid(toneStates.activeFg)
        ink = toneStates.activeFg
        iconInk = toneStates.activeFg
      case (.solid, .hover):
        fill = .solid(toneStates.hoverSolidBg)
        border = .solid(toneStates.hoverSolidBg)
        ink = toneIdle.onSolid
        iconInk = toneIdle.onSolid
      case (.solid, .pressed):
        fill = .solid(toneStates.activeSolidBg)
        border = .solid(toneStates.activeSolidBg)
        ink = toneIdle.onSolid
        iconInk = toneIdle.onSolid
      case (_, .rest):
        break
      }
    }

    // Layer 4: Focus
    if runtime.availability == .enabled && runtime.focus == .focusVisible {
      focusRing = baselines.focusRingColor
    }

    // Layer 5: Availability
    if runtime.availability == .disabled {
      focusRing = nil
      if runtime.selection == .unselected {
        ink = toneStates.disabledFg
        iconInk = toneStates.disabledFg
        if base.concreteAppearance != .plain {
          fill = .solid(toneStates.disabledBg)
          border = .solid(toneStates.disabledBorder)
        }
      }
    }

    return ResolvedStateStyle(
      concreteSurface: base.concreteSurface,
      concreteAppearance: base.concreteAppearance,
      polarity: base.polarity,
      surfaceBg: baselines.surfaceBg,
      decorativeRule: baselines.decorativeRule,
      fill: fill,
      ink: ink,
      border: border,
      iconInk: iconInk,
      focusRing: focusRing,
      selectionIndicator: selectionIndicator)
  }

  /// Resolve a wire `Node` against `parentSurface` and return `(style, nextChildSurface)`.
  public func resolveNodeStyle(
    mode: ThemeMode,
    parentSurface: ConcreteSurface,
    node: Node,
    runtime: RuntimeState = .idle
  ) -> (ResolvedStateStyle, ConcreteSurface) {
    let boxRole: BoxRole?
    if case .box(let spec) = node.kind {
      boxRole = spec.role
    } else {
      boxRole = nil
    }
    let resolved = resolveStateStyle(
      mode: mode,
      parentSurface: parentSurface,
      nodeKind: node.kind.typeName,
      boxRole: boxRole,
      tone: node.style.tone,
      requestedAppearance: node.style.appearance,
      requestedSurface: node.style.surface,
      runtime: runtime)
    return (resolved, resolved.concreteSurface)
  }

  public static func fromJSON(_ root: JSON) throws -> ResolvedTheme {
    let obj = try asObject("$", root)
    if let ty = obj["$type"], ty != .null {
      let tyStr = try asString("$.$type", ty)
      guard tyStr == "ResolvedTheme" else {
        throw FuaranDecodeError(
          code: .wrongType, path: "$.$type",
          message: "expected '$type' = 'ResolvedTheme', got '\(tyStr)'")
      }
    }

    let meta = try obj["meta"].flatMap { $0 == .null ? nil : $0 }.map {
      try decodeMeta("$.meta", $0)
    } ?? ThemeMeta(name: nil, version: nil, description: nil)

    let designLanguageId = try reqNonEmptyString("$", "designLanguageId", obj)
    let designLanguageVersion = try optString("$", "designLanguageVersion", obj) ?? "1.0.0"
    let chromaticDistribution = try optString("$", "chromaticDistribution", obj) ?? "Balanced"
    let tonalDepth: Double
    if let td = obj["tonalDepth"], td != .null {
      tonalDepth = try asDouble("$.tonalDepth", td)
    } else {
      tonalDepth = 0.5
    }

    let light = try decodeSurfaceTable("$.light", reqField("$", "light", obj), decodePalette)
    let dark = try decodeSurfaceTable("$.dark", reqField("$", "dark", obj), decodePalette)
    let scale = try decodeScale("$.scale", reqField("$", "scale", obj))

    let lightCodeSyntax = try obj["lightCodeSyntax"].flatMap { $0 == .null ? nil : $0 }.map {
      try decodeCodeSyntax("$.lightCodeSyntax", $0)
    }
    let darkCodeSyntax = try obj["darkCodeSyntax"].flatMap { $0 == .null ? nil : $0 }.map {
      try decodeCodeSyntax("$.darkCodeSyntax", $0)
    }

    let legacyHoverBorders = try decodeToneTable(
      "$.legacyHoverBorders", reqField("$", "legacyHoverBorders", obj), decodeHex)
    let legacyActiveBorders = try decodeToneTable(
      "$.legacyActiveBorders", reqField("$", "legacyActiveBorders", obj), decodeHex)

    let sequentialRamp = try decodeHexArray(
      "$.sequentialRampHex", reqField("$", "sequentialRampHex", obj))
    let divergingRamp = try decodeHexArray(
      "$.divergingRampHex", reqField("$", "divergingRampHex", obj))
    let rampLabel = try decodeHex("$.rampLabelHex", reqField("$", "rampLabelHex", obj))

    let buttonFontSize = try optString("$", "buttonFontSize", obj) ?? "14px"
    let focusRingStyle = try optString("$", "focusRingStyle", obj) ?? "solid"
    let tabPaddingY = try optString("$", "tabPaddingY", obj) ?? "8px"
    let tabPaddingX = try optString("$", "tabPaddingX", obj) ?? "16px"
    let tabIndicatorHeight = try optString("$", "tabIndicatorHeight", obj) ?? "2px"

    let breakpoints: [String: String]
    if let bp = obj["breakpoints"], bp != .null {
      breakpoints = try decodeStringMap("$.breakpoints", bp)
    } else {
      breakpoints = ["sm": "640px", "md": "768px", "lg": "1024px"]
    }

    let boxSurfaceRules: [BoxSurfaceRule]
    if let rules = obj["boxSurfaceRules"], rules != .null {
      boxSurfaceRules = try decodeArray("$.boxSurfaceRules", rules, decodeBoxSurfaceRule)
    } else {
      boxSurfaceRules = []
    }

    let appearanceRules: [AutoAppearanceRule]
    if let rules = obj["appearanceRules"], rules != .null {
      appearanceRules = try decodeArray("$.appearanceRules", rules, decodeAutoAppearanceRule)
    } else {
      appearanceRules = []
    }

    let defaultAppearance: ConcreteAppearance
    if let da = obj["defaultAppearance"], da != .null {
      defaultAppearance = try decodeConcreteAppearance("$.defaultAppearance", da)
    } else {
      defaultAppearance = .plain
    }

    let componentOverrides: [ComponentStyleOverride]
    if let ovs = obj["componentOverrides"], ovs != .null {
      componentOverrides = try decodeArray("$.componentOverrides", ovs, decodeComponentOverride)
    } else {
      componentOverrides = []
    }

    let typography = try obj["typography"].flatMap { $0 == .null ? nil : $0 }.map {
      try decodeTypography("$.typography", $0)
    }
    let spatial = try obj["spatial"].flatMap { $0 == .null ? nil : $0 }.map {
      try decodeSpatial("$.spatial", $0)
    }

    return ResolvedTheme(
      meta: meta,
      designLanguageId: designLanguageId,
      designLanguageVersion: designLanguageVersion,
      chromaticDistribution: chromaticDistribution,
      tonalDepth: tonalDepth,
      light: light,
      dark: dark,
      scale: scale,
      lightCodeSyntax: lightCodeSyntax,
      darkCodeSyntax: darkCodeSyntax,
      legacyHoverBorders: legacyHoverBorders,
      legacyActiveBorders: legacyActiveBorders,
      sequentialRamp: sequentialRamp,
      divergingRamp: divergingRamp,
      rampLabel: rampLabel,
      buttonFontSize: buttonFontSize,
      focusRingStyle: focusRingStyle,
      tabPaddingY: tabPaddingY,
      tabPaddingX: tabPaddingX,
      tabIndicatorHeight: tabIndicatorHeight,
      breakpoints: breakpoints,
      boxSurfaceRules: boxSurfaceRules,
      appearanceRules: appearanceRules,
      defaultAppearance: defaultAppearance,
      componentOverrides: componentOverrides,
      typography: typography,
      spatial: spatial)
  }
}

// ─── JSON decoding helpers ───────────────────────────────────────────────────

private func hexNibble(_ b: UInt8) -> UInt8? {
  switch b {
  case 48...57: return b - 48
  case 65...70: return b - 55
  case 97...102: return b - 87
  default: return nil
  }
}

private func formatHexByte(_ b: UInt8) -> String {
  let digits = Array("0123456789abcdef")
  return String([digits[Int(b >> 4)], digits[Int(b & 0x0F)]])
}

extension String {
  fileprivate func fuaranAsciiTrimmed() -> String {
    var start = unicodeScalars.startIndex
    var end = unicodeScalars.endIndex
    while start < end && isTrimScalar(unicodeScalars[start]) {
      start = unicodeScalars.index(after: start)
    }
    while end > start {
      let prev = unicodeScalars.index(before: end)
      if !isTrimScalar(unicodeScalars[prev]) { break }
      end = prev
    }
    return String(unicodeScalars[start..<end])
  }

  fileprivate func fuaranAsciiTrimmedLowercase() -> String {
    let trimmed = fuaranAsciiTrimmed()
    var out = String.UnicodeScalarView()
    for s in trimmed.unicodeScalars {
      if s.value >= 65 && s.value <= 90, let lower = Unicode.Scalar(s.value + 32) {
        out.append(lower)
      } else {
        out.append(s)
      }
    }
    return String(out)
  }
}

private func isTrimScalar(_ s: Unicode.Scalar) -> Bool {
  s == " " || s == "\t" || s == "\n" || s == "\r"
}

private func childPath(_ parent: String, _ key: String) -> String { "\(parent).\(key)" }

private func reqField(_ path: String, _ key: String, _ obj: [String: JSON]) throws -> JSON {
  guard let val = obj[key] else {
    throw FuaranDecodeError(
      code: .missingField, path: childPath(path, key), message: "missing required field '\(key)'")
  }
  return val
}

private func asObject(_ path: String, _ v: JSON) throws -> [String: JSON] {
  guard case .object(let obj) = v else {
    throw FuaranDecodeError(code: .wrongType, path: path, message: "expected JSON object")
  }
  return obj
}

private func asArray(_ path: String, _ v: JSON) throws -> [JSON] {
  guard case .array(let arr) = v else {
    throw FuaranDecodeError(code: .wrongType, path: path, message: "expected JSON array")
  }
  return arr
}

private func asString(_ path: String, _ v: JSON) throws -> String {
  guard case .string(let s) = v else {
    throw FuaranDecodeError(code: .wrongType, path: path, message: "expected JSON string")
  }
  return s
}

private func asDouble(_ path: String, _ v: JSON) throws -> Double {
  guard case .number(let n) = v, n.isFinite else {
    throw FuaranDecodeError(code: .wrongType, path: path, message: "expected finite JSON number")
  }
  return n
}

private func reqString(_ path: String, _ key: String, _ obj: [String: JSON]) throws -> String {
  try asString(childPath(path, key), reqField(path, key, obj))
}

private func reqNonEmptyString(_ path: String, _ key: String, _ obj: [String: JSON]) throws -> String {
  let cp = childPath(path, key)
  let s = try asString(cp, reqField(path, key, obj))
  if s.fuaranAsciiTrimmed().isEmpty {
    throw FuaranDecodeError(code: .wrongType, path: cp, message: "'\(key)' must be non-empty")
  }
  return s
}

private func optString(_ path: String, _ key: String, _ obj: [String: JSON]) throws -> String? {
  guard let v = obj[key], v != .null else { return nil }
  return try asString(childPath(path, key), v)
}

private func optNonEmptyString(_ path: String, _ key: String, _ obj: [String: JSON]) throws -> String? {
  guard let v = obj[key], v != .null else { return nil }
  let cp = childPath(path, key)
  let s = try asString(cp, v)
  if s.fuaranAsciiTrimmed().isEmpty {
    throw FuaranDecodeError(code: .wrongType, path: cp, message: "'\(key)' must be non-empty when present")
  }
  return s
}

private func decodeHex(_ path: String, _ v: JSON) throws -> Rgba8 {
  let s = try asString(path, v)
  guard let c = Rgba8.parseHex(s) else {
    throw FuaranDecodeError(
      code: .wrongType, path: path,
      message: "expected #rrggbb or #rrggbbaa hex colour, got '\(s)'")
  }
  return c
}

private func reqHex(_ path: String, _ key: String, _ obj: [String: JSON]) throws -> Rgba8 {
  try decodeHex(childPath(path, key), reqField(path, key, obj))
}

private func optHex(_ path: String, _ key: String, _ obj: [String: JSON]) throws -> Rgba8? {
  guard let v = obj[key], v != .null else { return nil }
  return try decodeHex(childPath(path, key), v)
}

private func decodeHexArray(_ path: String, _ v: JSON) throws -> [Rgba8] {
  try asArray(path, v).enumerated().map { idx, item in
    try decodeHex("\(path)[\(idx)]", item)
  }
}

private func decodeArray<T>(_ path: String, _ v: JSON, _ elem: (String, JSON) throws -> T) throws -> [T] {
  try asArray(path, v).enumerated().map { idx, item in
    try elem("\(path)[\(idx)]", item)
  }
}

private func decodeStringMap(_ path: String, _ v: JSON) throws -> [String: String] {
  let obj = try asObject(path, v)
  var out: [String: String] = [:]
  out.reserveCapacity(obj.count)
  for (k, val) in obj {
    out[k] = try asString(childPath(path, k), val)
  }
  return out
}

private func decodeDoubleMap(_ path: String, _ v: JSON) throws -> [String: Double] {
  let obj = try asObject(path, v)
  var out: [String: Double] = [:]
  out.reserveCapacity(obj.count)
  for (k, val) in obj {
    out[k] = try asDouble(childPath(path, k), val)
  }
  return out
}

private func decodeMeta(_ path: String, _ v: JSON) throws -> ThemeMeta {
  let obj = try asObject(path, v)
  return ThemeMeta(
    name: try optString(path, "name", obj),
    version: try optString(path, "version", obj),
    description: try optString(path, "description", obj))
}

private func decodeSurfaceTable<T: Equatable & Sendable>(
  _ path: String,
  _ v: JSON,
  _ decodeVal: (String, JSON) throws -> T
) throws -> SurfaceTable<T> {
  let obj = try asObject(path, v)
  return SurfaceTable(
    canvas: try decodeVal(childPath(path, "canvas"), reqField(path, "canvas", obj)),
    region: try decodeVal(childPath(path, "region"), reqField(path, "region", obj)),
    sunken: try decodeVal(childPath(path, "sunken"), reqField(path, "sunken", obj)),
    chrome: try decodeVal(childPath(path, "chrome"), reqField(path, "chrome", obj)),
    overlay: try decodeVal(childPath(path, "overlay"), reqField(path, "overlay", obj)))
}

private func decodeToneTable<T: Equatable & Sendable>(
  _ path: String,
  _ v: JSON,
  _ decodeVal: (String, JSON) throws -> T
) throws -> ToneTable<T> {
  let obj = try asObject(path, v)
  return ToneTable(
    default: try decodeVal(childPath(path, "default"), reqField(path, "default", obj)),
    subdued: try decodeVal(childPath(path, "subdued"), reqField(path, "subdued", obj)),
    brand: try decodeVal(childPath(path, "brand"), reqField(path, "brand", obj)),
    success: try decodeVal(childPath(path, "success"), reqField(path, "success", obj)),
    warning: try decodeVal(childPath(path, "warning"), reqField(path, "warning", obj)),
    critical: try decodeVal(childPath(path, "critical"), reqField(path, "critical", obj)),
    info: try decodeVal(childPath(path, "info"), reqField(path, "info", obj)))
}

private func decodePalette(_ path: String, _ v: JSON) throws -> SurfacePalette {
  let obj = try asObject(path, v)
  let polarity: SurfacePolarity
  if let pv = obj["polarity"], pv != .null {
    let s = try asString(childPath(path, "polarity"), pv)
    guard let parsed = SurfacePolarity.tryParse(s) else {
      throw FuaranDecodeError(
        code: .unknownDuCase, path: childPath(path, "polarity"),
        message: "unknown SurfacePolarity '\(s)'")
    }
    polarity = parsed
  } else {
    polarity = .lightSurface
  }
  let baselines = try decodeBaselines(childPath(path, "baselines"), reqField(path, "baselines", obj))
  let tones = try decodeToneTable(childPath(path, "tones"), reqField(path, "tones", obj), decodeToneIdle)
  let states = try decodeToneTable(childPath(path, "states"), reqField(path, "states", obj), decodeToneStates)
  let accent: ResolvedAccent
  if let av = obj["accent"], av != .null {
    accent = try decodeAccent(childPath(path, "accent"), av)
  } else {
    accent = ResolvedAccent(
      fg: tones.brand.fg,
      onSolid: tones.brand.onSolid,
      subtleBg: tones.brand.subtleBg,
      solidBg: tones.brand.solidBg,
      outlineBorder: tones.brand.outlineBorder,
      graphical: tones.brand.solidBg)
  }
  return SurfacePalette(polarity: polarity, baselines: baselines, tones: tones, states: states, accent: accent)
}

private func decodeBaselines(_ path: String, _ v: JSON) throws -> SurfaceBaselines {
  let f = try asObject(path, v)
  return SurfaceBaselines(
    surfaceBg: try reqHex(path, "surfaceBg", f),
    primaryInk: try reqHex(path, "primaryInk", f),
    secondaryInk: try reqHex(path, "secondaryInk", f),
    mutedInk: try reqHex(path, "mutedInk", f),
    decorativeRule: try reqHex(path, "decorativeRule", f),
    controlBorder: try reqHex(path, "controlBorder", f),
    focusRingColor: try reqHex(path, "focusRingColor", f),
    selectionBg: try reqHex(path, "selectionBg", f),
    selectionInk: try reqHex(path, "selectionInk", f),
    selectionIndicator: try reqHex(path, "selectionIndicator", f))
}

private func decodeToneIdle(_ path: String, _ v: JSON) throws -> ResolvedToneIdle {
  let f = try asObject(path, v)
  return ResolvedToneIdle(
    subtleBg: try reqHex(path, "subtleBg", f),
    subtleBorder: try reqHex(path, "subtleBorder", f),
    fg: try reqHex(path, "fg", f),
    outlineBorder: try reqHex(path, "outlineBorder", f),
    solidBg: try reqHex(path, "solidBg", f),
    onSolid: try reqHex(path, "onSolid", f))
}

private func decodeToneStates(_ path: String, _ v: JSON) throws -> ResolvedToneStates {
  let f = try asObject(path, v)
  return ResolvedToneStates(
    hoverSubtleBg: try reqHex(path, "hoverSubtleBg", f),
    activeSubtleBg: try reqHex(path, "activeSubtleBg", f),
    hoverFg: try reqHex(path, "hoverFg", f),
    activeFg: try reqHex(path, "activeFg", f),
    focusBorder: try reqHex(path, "focusBorder", f),
    hoverSolidBg: try reqHex(path, "hoverSolidBg", f),
    activeSolidBg: try reqHex(path, "activeSolidBg", f),
    disabledBg: try reqHex(path, "disabledBg", f),
    disabledFg: try reqHex(path, "disabledFg", f),
    disabledBorder: try reqHex(path, "disabledBorder", f))
}

private func decodeAccent(_ path: String, _ v: JSON) throws -> ResolvedAccent {
  let f = try asObject(path, v)
  return ResolvedAccent(
    fg: try reqHex(path, "fg", f),
    onSolid: try reqHex(path, "onSolid", f),
    subtleBg: try reqHex(path, "subtleBg", f),
    solidBg: try reqHex(path, "solidBg", f),
    outlineBorder: try reqHex(path, "outlineBorder", f),
    graphical: try reqHex(path, "graphical", f))
}

private func decodeCodeSyntax(_ path: String, _ v: JSON) throws -> ResolvedCodeSyntax {
  let f = try asObject(path, v)
  return ResolvedCodeSyntax(
    bg: try reqHex(path, "bg", f),
    fg: try reqHex(path, "fg", f),
    comment: try reqHex(path, "comment", f),
    keyword: try reqHex(path, "keyword", f),
    string: try reqHex(path, "string", f),
    typeName: try reqHex(path, "type", f),
    number: try reqHex(path, "number", f),
    punctuation: try reqHex(path, "punctuation", f))
}

private func decodeScale(_ path: String, _ v: JSON) throws -> ResolvedScaleTokens {
  let f = try asObject(path, v)
  return ResolvedScaleTokens(
    spacing: try decodeStringMap(childPath(path, "spacing"), reqField(path, "spacing", f)),
    radius: try decodeStringMap(childPath(path, "radius"), reqField(path, "radius", f)),
    fontScale: try decodeStringMap(childPath(path, "fontScale"), reqField(path, "fontScale", f)),
    fontWeight: try decodeDoubleMap(childPath(path, "fontWeight"), reqField(path, "fontWeight", f)),
    lineHeight: try decodeDoubleMap(childPath(path, "lineHeight"), reqField(path, "lineHeight", f)),
    borderWidth: try reqString(path, "borderWidth", f),
    focusRingWidth: try reqString(path, "focusRingWidth", f),
    focusRingOffset: try reqString(path, "focusRingOffset", f),
    buttonPadX: try reqString(path, "buttonPadX", f),
    buttonPadY: try reqString(path, "buttonPadY", f),
    fontSans: try reqString(path, "fontSans", f),
    fontMono: try reqString(path, "fontMono", f),
    fontDisplay: try reqString(path, "fontDisplay", f),
    chartSeries: try decodeHexArray(childPath(path, "chartSeriesHex"), reqField(path, "chartSeriesHex", f)),
    chartPositive: try reqHex(path, "chartPositiveHex", f),
    chartNegative: try reqHex(path, "chartNegativeHex", f),
    chartNeutral: try reqHex(path, "chartNeutralHex", f))
}

private func decodeThemeMode(_ path: String, _ v: JSON) throws -> ThemeMode {
  let s = try asString(path, v)
  guard let m = ThemeMode.tryParse(s) else {
    throw FuaranDecodeError(code: .unknownDuCase, path: path, message: "unknown ThemeMode '\(s)'")
  }
  return m
}

private func decodeConcreteSurface(_ path: String, _ v: JSON) throws -> ConcreteSurface {
  let s = try asString(path, v)
  guard let surf = ConcreteSurface.tryParse(s) else {
    throw FuaranDecodeError(code: .unknownDuCase, path: path, message: "unknown ConcreteSurface '\(s)'")
  }
  return surf
}

private func decodeConcreteAppearance(_ path: String, _ v: JSON) throws -> ConcreteAppearance {
  let s = try asString(path, v)
  guard let app = ConcreteAppearance.tryParse(s) else {
    throw FuaranDecodeError(code: .unknownDuCase, path: path, message: "unknown ConcreteAppearance '\(s)'")
  }
  return app
}

private func decodeBoxRole(_ path: String, _ v: JSON) throws -> BoxRole {
  let s = try asString(path, v)
  switch s.fuaranAsciiTrimmedLowercase() {
  case "group": return .group
  case "section": return .section
  case "main": return .main
  case "navigation": return .navigation
  case "aside": return .aside
  case "header": return .header
  case "footer": return .footer
  default:
    throw FuaranDecodeError(code: .unknownDuCase, path: path, message: "unknown BoxRole '\(s)'")
  }
}

private func decodeToneVariant(_ path: String, _ v: JSON) throws -> ToneVariant {
  let s = try asString(path, v)
  switch s.fuaranAsciiTrimmedLowercase() {
  case "default": return .default
  case "subdued": return .subdued
  case "brand": return .brand
  case "success": return .success
  case "warning": return .warning
  case "critical": return .critical
  case "info": return .info
  default:
    throw FuaranDecodeError(code: .unknownDuCase, path: path, message: "unknown ToneVariant '\(s)'")
  }
}

private func decodeBoxSurfaceRule(_ path: String, _ v: JSON) throws -> BoxSurfaceRule {
  let f = try asObject(path, v)
  return BoxSurfaceRule(
    boxRole: try decodeBoxRole(childPath(path, "boxRole"), reqField(path, "boxRole", f)),
    surface: try decodeConcreteSurface(childPath(path, "surface"), reqField(path, "surface", f)))
}

private func decodeAutoAppearanceRule(_ path: String, _ v: JSON) throws -> AutoAppearanceRule {
  let f = try asObject(path, v)
  let nodeKind = try optNonEmptyString(path, "nodeKind", f)
  let boxRole = try f["boxRole"].flatMap { $0 == .null ? nil : $0 }.map {
    try decodeBoxRole(childPath(path, "boxRole"), $0)
  }
  let tone = try f["tone"].flatMap { $0 == .null ? nil : $0 }.map {
    try decodeToneVariant(childPath(path, "tone"), $0)
  }
  let surface = try f["surface"].flatMap { $0 == .null ? nil : $0 }.map {
    try decodeConcreteSurface(childPath(path, "surface"), $0)
  }
  let appearance = try decodeConcreteAppearance(
    childPath(path, "appearance"), reqField(path, "appearance", f))
  return AutoAppearanceRule(
    nodeKind: nodeKind,
    boxRole: boxRole,
    tone: tone,
    surface: surface,
    appearance: appearance)
}

private func decodeComponentOverride(_ path: String, _ v: JSON) throws -> ComponentStyleOverride {
  let f = try asObject(path, v)
  let nodeKind = try reqNonEmptyString(path, "nodeKind", f)
  let mode = try f["mode"].flatMap { $0 == .null ? nil : $0 }.map {
    try decodeThemeMode(childPath(path, "mode"), $0)
  }
  let surface = try f["surface"].flatMap { $0 == .null ? nil : $0 }.map {
    try decodeConcreteSurface(childPath(path, "surface"), $0)
  }
  let tone = try f["tone"].flatMap { $0 == .null ? nil : $0 }.map {
    try decodeToneVariant(childPath(path, "tone"), $0)
  }
  let appearance = try f["appearance"].flatMap { $0 == .null ? nil : $0 }.map {
    try decodeConcreteAppearance(childPath(path, "appearance"), $0)
  }
  return ComponentStyleOverride(
    nodeKind: nodeKind,
    mode: mode,
    surface: surface,
    tone: tone,
    appearance: appearance,
    fill: try optHex(path, "fillHex", f),
    ink: try optHex(path, "inkHex", f),
    border: try optHex(path, "borderHex", f),
    iconInk: try optHex(path, "iconInkHex", f))
}

private func decodeTypography(_ path: String, _ v: JSON) throws -> ResolvedTypography {
  let f = try asObject(path, v)
  let baseSizePx = try f["baseSizePx"].flatMap { $0 == .null ? nil : $0 }.map {
    try asDouble(childPath(path, "baseSizePx"), $0)
  } ?? 14.0
  let scaleRatio = try f["scaleRatio"].flatMap { $0 == .null ? nil : $0 }.map {
    try asDouble(childPath(path, "scaleRatio"), $0)
  } ?? 1.2
  var roles: [String: ResolvedTypographyRole] = [:]
  if let rv = f["roles"], rv != .null {
    let rpath = childPath(path, "roles")
    for (idx, item) in try asArray(rpath, rv).enumerated() {
      let ipath = "\(rpath)[\(idx)]"
      let rf = try asObject(ipath, item)
      let role = try reqNonEmptyString(ipath, "role", rf)
      let fontSizeRem = try rf["fontSizeRem"].flatMap { $0 == .null ? nil : $0 }.map {
        try asDouble(childPath(ipath, "fontSizeRem"), $0)
      } ?? 1.0
      let fontWeight = try rf["fontWeight"].flatMap { $0 == .null ? nil : $0 }.map {
        try asDouble(childPath(ipath, "fontWeight"), $0)
      } ?? 400.0
      let lineHeight = try rf["lineHeight"].flatMap { $0 == .null ? nil : $0 }.map {
        try asDouble(childPath(ipath, "lineHeight"), $0)
      } ?? 1.5
      let trackingEm = try rf["trackingEm"].flatMap { $0 == .null ? nil : $0 }.map {
        try asDouble(childPath(ipath, "trackingEm"), $0)
      } ?? 0.0
      roles[role] = ResolvedTypographyRole(
        role: role,
        fontSizeRem: fontSizeRem,
        fontWeight: fontWeight,
        lineHeight: lineHeight,
        trackingEm: trackingEm)
    }
  }
  return ResolvedTypography(baseSizePx: baseSizePx, scaleRatio: scaleRatio, roles: roles)
}

private func decodeSpatial(_ path: String, _ v: JSON) throws -> ResolvedSpatial {
  let f = try asObject(path, v)
  let cornerRadiusPx = try f["cornerRadiusPx"].flatMap { $0 == .null ? nil : $0 }.map {
    try asDouble(childPath(path, "cornerRadiusPx"), $0)
  } ?? 6.0
  let borderWeightPx = try f["borderWeightPx"].flatMap { $0 == .null ? nil : $0 }.map {
    try asDouble(childPath(path, "borderWeightPx"), $0)
  } ?? 1.0
  let density = try optString(path, "density", f) ?? "Standard"
  let separation = try optString(path, "separation", f) ?? "Borders"
  return ResolvedSpatial(
    cornerRadiusPx: cornerRadiusPx,
    borderWeightPx: borderWeightPx,
    density: density,
    separation: separation)
}
