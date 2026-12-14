// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Diametrical Ltd.
//
// The SwiftUI tone bridge (Phase 541) — the Swift twin of the Kotlin Material
// tone bridge. The wire's class-name / tone vocabulary (the Phase 12-H styling
// contract: `ToneVariant`, `Emphasis`, `StyleWeight`, `StyleRole`) is
// mapped onto a SwiftUI styling layer so server-emitted styling *intent* renders
// with native styling and adapts to the platform light/dark colour scheme with
// no per-node colour handling.
//
// `FuaranTheme` provides a scheme-matched `FuaranTonePalette` through
// `@Environment(\.fuaranTones)`; because the palette is provided per-scheme, the
// same tone token resolves to different, scheme-correct colours in light vs dark
// — the acceptance-criterion "differs visibly and correctly between light and
// dark". Spacing + emphasis/heading typography are pure (scheme-independent) and
// unit-testable without a live view.
//
// Guarded by `#if canImport(SwiftUI)` — the whole bridge is SwiftUI-typed.

#if canImport(SwiftUI)

  import FuaranUI
  import SwiftUI

  // ── Tone colour tokens ──────────────────────────────────────────────────────

  /// A resolved tone swatch: a filled container, its readable foreground, and an
  /// accent for emphasis.
  public struct ToneSwatch: Sendable {
    public let container: Color
    public let onContainer: Color
    public let accent: Color
    public init(container: Color, onContainer: Color, accent: Color) {
      self.container = container
      self.onContainer = onContainer
      self.accent = accent
    }
  }

  /// The full tone palette for one platform scheme. A light and a dark instance
  /// exist (`LightTones` / `DarkTones`); `FuaranTheme` provides the
  /// scheme-appropriate one so a tone token is scheme-aware by construction.
  public struct FuaranTonePalette: Sendable {
    public let defaultTone: ToneSwatch
    public let subdued: ToneSwatch
    public let brand: ToneSwatch
    public let success: ToneSwatch
    public let warning: ToneSwatch
    public let critical: ToneSwatch
    public let info: ToneSwatch

    /// Resolve a `ToneVariant` to its swatch. Exhaustive over the sealed vocab.
    public func swatch(_ tone: ToneVariant) -> ToneSwatch {
      switch tone {
      case .default: return defaultTone
      case .subdued: return subdued
      case .brand: return brand
      case .success: return success
      case .warning: return warning
      case .critical: return critical
      case .info: return info
      }
    }
  }

  private func rgb(_ r: Int, _ g: Int, _ b: Int) -> Color {
    Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255)
  }

  /// Light-scheme tones — higher-luminance containers, dark foregrounds.
  public let LightTones = FuaranTonePalette(
    defaultTone: ToneSwatch(container: rgb(242, 242, 245), onContainer: rgb(27, 27, 31), accent: rgb(58, 58, 64)),
    subdued: ToneSwatch(container: rgb(230, 230, 234), onContainer: rgb(90, 90, 98), accent: rgb(116, 116, 124)),
    brand: ToneSwatch(container: rgb(220, 227, 255), onContainer: rgb(0, 26, 65), accent: rgb(45, 91, 208)),
    success: ToneSwatch(container: rgb(211, 241, 218), onContainer: rgb(4, 54, 26), accent: rgb(30, 123, 69)),
    warning: ToneSwatch(container: rgb(253, 231, 194), onContainer: rgb(62, 46, 0), accent: rgb(154, 106, 0)),
    critical: ToneSwatch(container: rgb(253, 218, 214), onContainer: rgb(65, 0, 2), accent: rgb(186, 26, 26)),
    info: ToneSwatch(container: rgb(207, 231, 245), onContainer: rgb(4, 48, 63), accent: rgb(12, 110, 147)))

  /// Dark-scheme tones — low-luminance containers, light foregrounds.
  public let DarkTones = FuaranTonePalette(
    defaultTone: ToneSwatch(container: rgb(42, 42, 46), onContainer: rgb(228, 226, 230), accent: rgb(199, 198, 203)),
    subdued: ToneSwatch(container: rgb(53, 53, 58), onContainer: rgb(182, 181, 188), accent: rgb(154, 154, 161)),
    brand: ToneSwatch(container: rgb(21, 52, 111), onContainer: rgb(219, 225, 255), accent: rgb(174, 198, 255)),
    success: ToneSwatch(container: rgb(20, 81, 44), onContainer: rgb(185, 240, 197), accent: rgb(138, 214, 162)),
    warning: ToneSwatch(container: rgb(92, 66, 0), onContainer: rgb(252, 223, 166), accent: rgb(231, 180, 91)),
    critical: ToneSwatch(container: rgb(147, 0, 10), onContainer: rgb(255, 218, 214), accent: rgb(255, 180, 171)),
    info: ToneSwatch(container: rgb(0, 73, 95), onContainer: rgb(188, 231, 250), accent: rgb(127, 208, 240)))

  // ── The ambient palette + theme wrapper ─────────────────────────────────────

  extension Color {
    /// Convert a decoded 8-bit sRGBA token from `ResolvedTheme` directly into SwiftUI sRGB `Color`
    /// without intermediate CSS or runtime OKLCH conversion.
    public static func fuaran(_ c: Rgba8) -> Color {
      Color(
        .sRGB,
        red: Double(c.r) / 255.0,
        green: Double(c.g) / 255.0,
        blue: Double(c.b) / 255.0,
        opacity: Double(c.a) / 255.0)
    }
  }

  private struct FuaranTonesKey: EnvironmentKey {
    static let defaultValue: FuaranTonePalette = LightTones
  }

  private struct FuaranResolvedThemeKey: EnvironmentKey {
    static let defaultValue: ResolvedTheme? = nil
  }

  private struct FuaranThemeModeKey: EnvironmentKey {
    static let defaultValue: ThemeMode = .light
  }

  private struct FuaranSurfaceKey: EnvironmentKey {
    static let defaultValue: ConcreteSurface = .canvas
  }

  extension EnvironmentValues {
    /// The ambient tone palette; defaults to the light set so a tone read outside
    /// `FuaranTheme` still resolves.
    public var fuaranTones: FuaranTonePalette {
      get { self[FuaranTonesKey.self] }
      set { self[FuaranTonesKey.self] = newValue }
    }

    /// Optional compiled §21.1 `ResolvedTheme` driving zero-math O(1) surface and state lookups.
    public var fuaranResolvedTheme: ResolvedTheme? {
      get { self[FuaranResolvedThemeKey.self] }
      set { self[FuaranResolvedThemeKey.self] = newValue }
    }

    /// Active `ThemeMode` (light vs dark) installed by `FuaranTheme`.
    public var fuaranThemeMode: ThemeMode {
      get { self[FuaranThemeModeKey.self] }
      set { self[FuaranThemeModeKey.self] = newValue }
    }

    /// 1-byte `ConcreteSurface` propagated top-down by enclosing structural containers.
    public var fuaranSurface: ConcreteSurface {
      get { self[FuaranSurfaceKey.self] }
      set { self[FuaranSurfaceKey.self] = newValue }
    }
  }

  /// Pure cross-surface style resolver bridging `ResolvedTheme` and legacy `FuaranTonePalette`.
  public enum FuaranStyleResolver {
    private static let defaultFallbackBoxRules: [BoxSurfaceRule] = [
      BoxSurfaceRule(boxRole: .main, surface: .canvas),
      BoxSurfaceRule(boxRole: .section, surface: .region),
      BoxSurfaceRule(boxRole: .navigation, surface: .region),
      BoxSurfaceRule(boxRole: .header, surface: .region),
    ]

    public static func resolve(
      theme: ResolvedTheme?,
      mode: ThemeMode,
      parentSurface: ConcreteSurface,
      nodeKind: String,
      boxRole: BoxRole? = nil,
      tone: ToneVariant = .default,
      appearance: Appearance = .auto,
      surface: SurfaceRole = .auto,
      tones: FuaranTonePalette = LightTones,
      runtime: RuntimeState = .idle
    ) -> ResolvedStateStyle {
      if let theme {
        return theme.resolveStateStyle(
          mode: mode,
          parentSurface: parentSurface,
          nodeKind: nodeKind,
          boxRole: boxRole,
          tone: tone,
          requestedAppearance: appearance,
          requestedSurface: surface,
          runtime: runtime)
      }
      return resolveFallback(
        mode: mode,
        parentSurface: parentSurface,
        nodeKind: nodeKind,
        boxRole: boxRole,
        tone: tone,
        appearance: appearance,
        surface: surface,
        runtime: runtime)
    }

    private static func resolveFallback(
      mode: ThemeMode,
      parentSurface: ConcreteSurface,
      nodeKind: String,
      boxRole: BoxRole?,
      tone: ToneVariant,
      appearance: Appearance,
      surface: SurfaceRole,
      runtime: RuntimeState
    ) -> ResolvedStateStyle {
      let concreteSurface: ConcreteSurface = {
        if let explicit = ConcreteSurface.fromWire(surface) { return explicit }
        let kindNorm = nodeKind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if kindNorm == "modal" { return .overlay }
        if kindNorm == "box", let boxRole {
          for rule in defaultFallbackBoxRules where rule.boxRole == boxRole {
            return rule.surface
          }
        }
        return parentSurface
      }()
      let concreteAppearance: ConcreteAppearance = {
        if let explicit = ConcreteAppearance.fromWire(appearance) { return explicit }
        let kindNorm = nodeKind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if kindNorm == "button" {
          return (tone == .brand || tone == .critical) ? .solid : .outline
        }
        if kindNorm == "badge" || kindNorm == "callout" || kindNorm == "toast" {
          return .subtle
        }
        if kindNorm == "box", boxRole == .section {
          return .outline
        }
        return .plain
      }()

      let isDark = mode == .dark
      let polarity: SurfacePolarity = isDark ? .darkSurface : .lightSurface
      let surfaceBg = isDark ? Rgba8(r: 17, g: 24, b: 39) : Rgba8(r: 255, g: 255, b: 255)
      let primaryInk = isDark ? Rgba8(r: 243, g: 244, b: 246) : Rgba8(r: 19, g: 22, b: 28)
      let rule = isDark ? Rgba8(r: 55, g: 65, b: 81) : Rgba8(r: 221, g: 224, b: 227)
      let focus = Rgba8(r: 59, g: 107, b: 223)
      let selectionBg = isDark ? Rgba8(r: 30, g: 58, b: 138) : Rgba8(r: 233, g: 240, b: 255)
      let selectionInk = isDark ? Rgba8(r: 191, g: 219, b: 254) : Rgba8(r: 29, g: 78, b: 216)

      let fallbackRgba: (Rgba8, Rgba8) = {
        switch tone {
        case .default: return (surfaceBg, primaryInk)
        case .subdued: return (rule, isDark ? Rgba8(r: 156, g: 163, b: 175) : Rgba8(r: 75, g: 85, b: 99))
        case .brand: return (selectionBg, selectionInk)
        case .success: return (isDark ? Rgba8(r: 6, g: 78, b: 59) : Rgba8(r: 209, g: 250, b: 229), isDark ? Rgba8(r: 110, g: 231, b: 183) : Rgba8(r: 4, g: 120, b: 87))
        case .warning: return (isDark ? Rgba8(r: 120, g: 53, b: 15) : Rgba8(r: 254, g: 243, b: 199), isDark ? Rgba8(r: 252, g: 211, b: 77) : Rgba8(r: 180, g: 83, b: 9))
        case .critical: return (isDark ? Rgba8(r: 127, g: 29, b: 29) : Rgba8(r: 254, g: 226, b: 226), isDark ? Rgba8(r: 252, g: 165, b: 165) : Rgba8(r: 185, g: 28, b: 28))
        case .info: return (selectionBg, isDark ? Rgba8(r: 147, g: 197, b: 253) : Rgba8(r: 30, g: 64, b: 175))
        }
      }()

      var fill: ResolvedPaint = .transparent
      var border: ResolvedPaint = .transparent
      var ink = fallbackRgba.1
      switch concreteAppearance {
      case .plain:
        break
      case .subtle:
        fill = .solid(fallbackRgba.0)
        border = .solid(rule)
      case .outline:
        border = .solid(fallbackRgba.1)
      case .solid:
        let solidBg = (tone == .default || tone == .subdued) ? primaryInk : fallbackRgba.1
        fill = .solid(solidBg)
        border = .solid(solidBg)
        ink = isDark && (tone == .default || tone == .subdued)
          ? Rgba8(r: 17, g: 24, b: 39) : Rgba8(r: 255, g: 255, b: 255)
      }

      var focusRing: Rgba8? = nil
      var selIndicator: Rgba8? = nil
      if runtime.selection != .unselected {
        fill = .solid(selectionBg)
        ink = selectionInk
        selIndicator = selectionInk
        if concreteAppearance != .plain { border = .solid(selectionInk) }
      }
      if runtime.validation == .invalid {
        let crit = isDark ? Rgba8(r: 252, g: 165, b: 165) : Rgba8(r: 185, g: 28, b: 28)
        border = .solid(crit)
        if runtime.selection == .unselected {
          ink = crit
          if concreteAppearance != .plain {
            fill = .solid(isDark ? Rgba8(r: 127, g: 29, b: 29) : Rgba8(r: 254, g: 226, b: 226))
          }
        }
      }
      if runtime.availability == .enabled && runtime.focus == .focusVisible {
        focusRing = focus
      }
      if runtime.availability == .disabled {
        focusRing = nil
        if runtime.selection == .unselected {
          let muted = Rgba8(r: 107, g: 114, b: 128)
          ink = muted
          if concreteAppearance != .plain {
            fill = .solid(isDark ? Rgba8(r: 31, g: 41, b: 55) : Rgba8(r: 243, g: 244, b: 246))
            border = .solid(rule)
          }
        }
      }

      return ResolvedStateStyle(
        concreteSurface: concreteSurface,
        concreteAppearance: concreteAppearance,
        polarity: polarity,
        surfaceBg: surfaceBg,
        decorativeRule: rule,
        fill: fill,
        ink: ink,
        border: border,
        iconInk: ink,
        focusRing: focusRing,
        selectionIndicator: selIndicator)
    }
  }

  /// Install the Fuaran tone theme and optional compiled §21.1 `ResolvedTheme`.
  /// Follows the platform light/dark preference by default; pass `dark` to force a scheme.
  public struct FuaranTheme<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    private let forcedDark: Bool?
    private let resolvedTheme: ResolvedTheme?
    private let content: Content

    public init(
      dark: Bool? = nil,
      resolvedTheme: ResolvedTheme? = nil,
      @ViewBuilder content: () -> Content
    ) {
      self.forcedDark = dark
      self.resolvedTheme = resolvedTheme
      self.content = content()
    }

    public var body: some View {
      let dark = forcedDark ?? (colorScheme == .dark)
      content
        .environment(\.fuaranTones, dark ? DarkTones : LightTones)
        .environment(\.fuaranThemeMode, dark ? .dark : .light)
        .environment(\.fuaranResolvedTheme, resolvedTheme)
        .environment(\.fuaranSurface, .canvas)
    }
  }

  /// State-aware button style resolving `Plain | Subtle | Outline | Solid` + `Auto`
  /// rules and all 5 runtime state layers (`Selection < Validation < Pointer < Focus < Availability`)
  /// from `ResolvedTheme` when installed.
  public struct FuaranSurfaceButtonStyle: ButtonStyle {
    public let style: SemanticStyle
    public let isDisabled: Bool
    public let isSelected: Bool
    public let isInvalid: Bool
    public let isFocused: Bool

    public init(
      style: SemanticStyle,
      isDisabled: Bool = false,
      isSelected: Bool = false,
      isInvalid: Bool = false,
      isFocused: Bool = false
    ) {
      self.style = style
      self.isDisabled = isDisabled
      self.isSelected = isSelected
      self.isInvalid = isInvalid
      self.isFocused = isFocused
    }

    public func makeBody(configuration: Configuration) -> some View {
      ButtonBody(
        label: configuration.label,
        isPressed: configuration.isPressed,
        style: style,
        isDisabled: isDisabled,
        isSelected: isSelected,
        isInvalid: isInvalid,
        isFocused: isFocused)
    }

    private struct ButtonBody<Label: View>: View {
      @Environment(\.fuaranResolvedTheme) private var resolvedTheme
      @Environment(\.fuaranThemeMode) private var themeMode
      @Environment(\.fuaranSurface) private var parentSurface
      @Environment(\.fuaranTones) private var tones
      @State private var isHovered = false

      let label: Label
      let isPressed: Bool
      let style: SemanticStyle
      let isDisabled: Bool
      let isSelected: Bool
      let isInvalid: Bool
      let isFocused: Bool

      var body: some View {
        let runtime = RuntimeState(
          selection: isSelected ? .selected : .unselected,
          validation: isInvalid ? .invalid : .valid,
          pointer: isPressed ? .pressed : (isHovered ? .hover : .rest),
          focus: isFocused ? .focusVisible : .unfocused,
          availability: isDisabled ? .disabled : .enabled)
        let resolved = FuaranStyleResolver.resolve(
          theme: resolvedTheme,
          mode: themeMode,
          parentSurface: parentSurface,
          nodeKind: "Button",
          boxRole: nil,
          tone: style.tone,
          appearance: style.appearance,
          surface: style.surface,
          tones: tones,
          runtime: runtime)
        let radius = CGFloat(resolvedTheme?.spatial?.cornerRadiusPx ?? 6.0)
        let borderWidth = CGFloat(resolvedTheme?.spatial?.borderWeightPx ?? 1.0)
        let padX = FuaranSpacing.gap(style.weight) + 4
        let padY = FuaranSpacing.pad(style.weight)

        let shape = RoundedRectangle(cornerRadius: radius)
        let basePad = resolved.concreteAppearance == .plain
          ? AnyView(label.padding(.horizontal, 4).padding(.vertical, 2))
          : AnyView(label.padding(.horizontal, padX).padding(.vertical, padY))

        basePad
          .foregroundStyle(Color.fuaran(resolved.ink))
          .background(
            resolved.fill.rgba.map { Color.fuaran($0) } ?? Color.clear,
            in: shape)
          .overlay(
            shape.stroke(
              resolved.border.rgba.map { Color.fuaran($0) } ?? Color.clear,
              lineWidth: resolved.border.isTransparent ? 0 : borderWidth))
          .overlay(
            shape
              .inset(by: -2)
              .stroke(
                resolved.focusRing.map { Color.fuaran($0) } ?? Color.clear,
                lineWidth: resolved.focusRing == nil ? 0 : 2))
          .onHover { isHovered = $0 }
      }
    }
  }

  // ── Typography tokens (pure — scheme-independent) ───────────────────────────

  /// The font weight the `Emphasis` facet maps to.
  public func emphasisWeight(_ emphasis: Emphasis) -> Font.Weight {
    switch emphasis {
    case .quiet: return .light
    case .normal: return .regular
    case .loud: return .bold
    }
  }

  /// A relative type-scale multiplier the `Emphasis` facet maps to (1.0 = base).
  public func emphasisScale(_ emphasis: Emphasis) -> CGFloat {
    switch emphasis {
    case .quiet: return 0.9
    case .normal: return 1.0
    case .loud: return 1.15
    }
  }

  /// The base heading point size (before `emphasisScale`) for a role × level.
  public func headingSize(_ role: StyleRole = .none, _ level: Int) -> CGFloat {
    let base: CGFloat = {
      switch min(max(level, 1), 6) {
      case 1: return 26
      case 2: return 22
      case 3: return 19
      case 4: return 17
      case 5: return 15
      default: return 13
      }
    }()
    switch role {
    case .lede: return base * 1.1
    case .eyebrow: return 12
    case .caption: return 11
    case .none, .data:
      return base
    }
  }

  // ── Spacing tokens (pure) ───────────────────────────────────────────────────

  /// Spacing tokens keyed off the `StyleWeight` density vocabulary.
  public enum FuaranSpacing {
    /// The inner padding a themed container applies at each density.
    public static func pad(_ weight: StyleWeight) -> CGFloat {
      switch weight {
      case .compact: return 4
      case .standard: return 8
      case .spacious: return 14
      }
    }

    /// The gap between siblings at each density.
    public static func gap(_ weight: StyleWeight) -> CGFloat {
      switch weight {
      case .compact: return 2
      case .standard: return 6
      case .spacious: return 12
      }
    }
  }

#endif
