// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Diametrical Ltd.
//
// The SwiftUI renderer floor (Phase 540): the first genuinely native render
// target of the Fuaran UI vocabulary. `FuaranNode` projects a decoded `Node`
// (the sealed Phase 538 model) as SwiftUI views — the wire tree rendered as
// SwiftUI, not HTML. A **pure projection**: no wire-JSON parsing happens here
// (decode ran first, in `FuaranUI.RenderProjection`).
//
// The dispatch spine `fuaranNodeBody` is an **exhaustive `switch` over the
// sealed `NodeKind` with no `default` arm** — a new wire kind is a compile error
// until its arm lands (the render-floor twin of the Phase 538 decode spine). A
// visible development placeholder (`fallbackPlaceholder`) is the *defined*
// fallback a host may deliberately route an unimplemented kind through; it is
// structurally unreachable from the exhaustive spine and its use is loud
// (coverage-tracked).
//
// The whole file is guarded by `#if canImport(SwiftUI)` — on a platform without
// SwiftUI (Linux / Windows dev boxes) it compiles to nothing and the pure model
// + decoder (Phase 538) stand alone, mirroring how `Session.swift` is guarded on
// the native-core flag. The reference target is macOS (the CI `swift` job).

#if canImport(SwiftUI)

  import Foundation
  import FuaranUI
  import SwiftUI

  // The tone bridge (ToneSwatch / the light+dark FuaranTonePalette / FuaranTheme)
  // lives in Theme.swift (Phase 541). Tone-bearing arms read the scheme-aware
  // palette via @Environment(\.fuaranTones); interaction-bearing arms read the
  // action sink via @Environment(\.fuaranActionSink) — both nil/light-default in
  // the static floor, so the pure render path is unchanged.

  // ── Public entry — the exhaustive dispatch spine ──────────────────────────

  /// Render a decoded `Node` as SwiftUI. A pure projection of the sealed model.
  public struct FuaranNode: View {
    let node: Node
    let ctx: BindingContext

    public init(_ node: Node, _ ctx: BindingContext = .empty) {
      self.node = node
      self.ctx = ctx
    }

    public var body: some View { fuaranNodeBody(node, ctx) }
  }

  /// The dispatch: record coverage, render the kind, then apply the node's
  /// accessibility projection.
  ///
  /// **The projection's single emission site.** A SwiftUI surface has no wrapper
  /// view, so `fuaranNodeKindBody` returns exactly the view the kind arm renders
  /// — the node's semantic element — and the projection lands on it here. That
  /// is the reference host's placement rule (`../fuaran-dotnet/docs/DECISIONS.md`
  /// D4) in the only shape this platform offers, held at one site by
  /// construction rather than by convention. See `Accessibility.swift`.
  ///
  /// A node with no projectable trait returns the arm's view untouched, so the
  /// render path for the shared corpus (which carries no `accessibility` trait
  /// on any fixture) is unchanged.
  @MainActor
  func fuaranNodeBody(_ node: Node, _ ctx: BindingContext) -> AnyView {
    ctx.coverage?.count(node.kind.typeName)
    let kindBody = fuaranNodeKindBody(node, ctx)
    // §3.1 (Phase 1112) — the tooltip trait. A DESCRIPTION, never a name, so it
    // lands on `accessibilityHint` (this platform's supplementary-description
    // channel, `aria-describedby`'s role) and NEVER on `accessibilityLabel`;
    // and the hint is RENDERED adjacent to the node's own body rather than
    // revealed on a timer, which is how obligation 3's hoverable + persistent
    // halves are satisfied structurally instead of by timing code.
    //
    // Applied BEFORE the accessibility projection, so a node-level
    // `Accessibility.label` still wins the NAME — the two slots say different
    // things and an icon-only control needs both.
    let body = fuaranTooltipBody(kindBody, tooltipProjection(node, resolveText: ctx.resolveText))
    let projection = accessibilityProjection(node.accessibility, ctx)
    return projection.isEmpty ? body : body.fuaranAccessibility(projection)
  }

  /// Apply a projected tooltip, or return the body untouched.
  ///
  /// **Nothing at all when there is no hint** (§3.1 obligation 5): no rendered
  /// element and no description. Advertising a description that is not there is
  /// worse than silence, and `tooltipProjection` already returns `nil` for a
  /// hint that resolves to empty or whitespace — so the emptiness rule lives in
  /// the pure projection, asserted on every platform, and this arm only applies
  /// it.
  @MainActor
  func fuaranTooltipBody(_ body: AnyView, _ tooltip: TooltipProjection?) -> AnyView {
    guard let tooltip else { return body }
    return AnyView(
      VStack(alignment: .leading, spacing: 2) {
        body
        Text(tooltip.hint)
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      .accessibilityHint(Text(tooltip.hint)))
  }

  /// The kind dispatch: an **exhaustive `switch` with no `default`** over the
  /// sealed `NodeKind`. Written as a plain function (returning `AnyView`) rather
  /// than a `@ViewBuilder` so the coverage side-effect statement is legal and so
  /// a coverage walk can invoke it directly, node by node, without a live render
  /// pass.
  @MainActor
  func fuaranNodeKindBody(_ node: Node, _ ctx: BindingContext) -> AnyView {
    switch node.kind {
    // Layout
    case .box(let k): return AnyView(RenderBox(k: k, style: node.style, ctx: ctx))
    case .divider(let k): return AnyView(RenderDivider(k: k, style: node.style, ctx: ctx))
    case .splitPanel(let k): return AnyView(RenderSplitPanel(k: k, ctx: ctx))
    case .tabs(let k): return AnyView(RenderTabs(k: k, style: node.style, ctx: ctx))
    case .stepper(let k): return AnyView(RenderStepper(k: k, ctx: ctx))
    case .summaryList(let k): return AnyView(RenderSummaryList(k: k, ctx: ctx))
    case .disclosure(let k): return AnyView(RenderDisclosure(k: k, ctx: ctx))
    case .modal(let k): return AnyView(RenderModal(k: k, style: node.style, ctx: ctx))
    case .scrollArea(let k): return AnyView(RenderScrollArea(k: k, ctx: ctx))
    // Display
    case .heading(let k): return AnyView(RenderHeading(k: k, style: node.style, ctx: ctx))
    case .text(let k): return AnyView(RenderText(text: k.text, style: node.style, ctx: ctx))
    case .markdown(let k): return AnyView(RenderText(text: k.text, style: node.style, ctx: ctx))
    case .metric(let k): return AnyView(RenderMetric(k: k, style: node.style, ctx: ctx))
    case .badge(let k): return AnyView(RenderBadge(k: k, style: node.style, ctx: ctx))
    case .sparkline(let k): return AnyView(RenderSparkline(k: k, ctx: ctx))
    case .callout(let k): return AnyView(RenderCallout(k: k, style: node.style, ctx: ctx))
    case .progress(let k): return AnyView(RenderProgress(k: k, ctx: ctx))
    case .skeleton(let k): return AnyView(RenderSkeleton(rows: k.rows))
    case .icon(let k): return AnyView(RenderIcon(k: k, style: node.style, ctx: ctx))
    case .fact(let k): return AnyView(RenderFact(k: k, style: node.style, ctx: ctx))
    case .labelValueRow(let k): return AnyView(RenderLabelValueRow(k: k, style: node.style, ctx: ctx))
    case .link(let k): return AnyView(RenderLink(k: k, style: node.style, ctx: ctx))
    case .image(let k): return AnyView(RenderImage(k: k, ctx: ctx))
    case .media(let k): return AnyView(RenderMedia(k: k, ctx: ctx))
    case .embed(let k): return AnyView(RenderEmbed(k: k, ctx: ctx))
    case .tree(let k): return AnyView(RenderTree(k: k, ctx: ctx))
    case .list(let k): return AnyView(RenderList(k: k, ctx: ctx))
    case .toast(let k): return AnyView(RenderToast(k: k, style: node.style, ctx: ctx))
    case .codeBlock(let k): return AnyView(RenderCodeBlock(code: k.code))
    case .math(let k):
      return AnyView(Text(k.source).font(.system(.body, design: .monospaced)).padding(2))
    case .drawing(let k): return AnyView(RenderDrawing(k: k, ctx: ctx))
    // Input
    case .form(let k): return AnyView(RenderForm(k: k, ctx: ctx))
    case .filters(let items): return AnyView(RenderFilters(items: items, ctx: ctx))
    case .button(let k): return AnyView(RenderButton(k: k, style: node.style, ctx: ctx))
    case .fileUpload(let k): return AnyView(RenderFileUpload(k: k, ctx: ctx))
    case .select(let k): return AnyView(RenderSelect(k: k, ctx: ctx))
    // Visualisation
    case .dataGrid(let k): return AnyView(RenderDataGrid(k: k, nodeId: node.id, ctx: ctx))
    case .chart(let k): return AnyView(RenderChart(k: k, ctx: ctx))
    case .map(let k):
      return AnyView(
        InfoCard(
          title: "Map", subtitle: "lat \(k.centreLatitude), lng \(k.centreLongitude) · z\(k.zoom)"))
    // Structural
    case .custom(let k):
      // WIRE_FORMAT.md §25.4 — what an unregistered component shows a reader is
      // a normative decision, so it lives in the pure projection (asserted on
      // every platform) and this arm is only its application.
      let placeholder = customPlaceholder(k)
      return AnyView(InfoCard(title: placeholder.title, subtitle: placeholder.identity))
    // The `fallback` subtree is decoded and carried, and NOTHING ON ANY HOST
    // RENDERS IT — the reference renderer takes the child too. Worth stating
    // rather than leaving as an apparently arbitrary arm, because the obvious
    // repair is wrong in two ways. It cannot be a DECODE fallback: decoding is
    // total, so a malformed child fails the whole document long before this arm is
    // reached, and swallowing that here would make this surface accept a tree the
    // conformant hosts refuse. And it cannot be a RENDER fallback invented locally
    // — what an error boundary catches is a normative decision, the wire
    // specification does not make it, and a native surface that guessed would
    // disagree with the reference host about a tree they both accept. Reaching this
    // arm needs a specification change first; until then the child is the whole of
    // the behaviour, on every host, deliberately.
    case .errorBoundary(let k): return AnyView(FuaranNode(k.child, ctx))
    case .switchKind(let k): return AnyView(RenderSwitch(k: k, ctx: ctx))
    case .fragmentDecl(let k): return AnyView(FuaranNode(k.body, ctx))
    case .fragmentRef(let k): return AnyView(InfoCard(title: "Fragment", subtitle: k.name))
    case .mount(let k):
      return AnyView(
        InfoCard(
          title: "Mount", subtitle: k.scopeId + " · " + k.capabilities.joined(separator: ",")))
    }
  }

  /// The defined visible development placeholder for a kind a host deliberately
  /// leaves unimplemented (never a silent skip). Structurally unreachable from
  /// the exhaustive spine — a new kind is a compile error — it exists so hosts
  /// have a loud, coverage-tracked fallback rather than a blank.
  @MainActor
  func fallbackPlaceholder(_ discriminator: String, _ ctx: BindingContext) -> AnyView {
    ctx.coverage?.fallback(discriminator)
    return AnyView(
      Text("⚠ unrendered node kind: \(discriminator)")
        .font(.caption)
        .foregroundStyle(Color.red)
        .padding(6)
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.red, lineWidth: 1)))
  }

  // ── Shared helpers ────────────────────────────────────────────────────────

  private struct InfoCard: View {
    let title: String
    let subtitle: String
    var body: some View {
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.system(size: 14, weight: .semibold))
        if !subtitle.isEmpty { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
      }
      .padding(8)
      .background(Color.gray.opacity(0.08))
      .clipShape(RoundedRectangle(cornerRadius: 6))
      .padding(2)
    }
  }

  /// A vertical stack over an array of child nodes (the common container body).
  private struct NodeStack: View {
    let children: [Node]
    let ctx: BindingContext
    var spacing: CGFloat = 2
    var body: some View {
      VStack(alignment: .leading, spacing: spacing) {
        ForEach(children.indices, id: \.self) { i in FuaranNode(children[i], ctx) }
      }
    }
  }

  private struct RenderChildren: View {
    let children: [Node]
    let layout: BoxLayout
    let ctx: BindingContext
    var body: some View {
      switch layout {
      case .flex(let direction, let gap, _):
        let g = CGFloat(gap ?? 4)
        if direction == .horizontal {
          HStack(alignment: .top, spacing: g) {
            ForEach(children.indices, id: \.self) { i in FuaranNode(children[i], ctx) }
          }
        } else {
          VStack(alignment: .leading, spacing: g) {
            ForEach(children.indices, id: \.self) { i in FuaranNode(children[i], ctx) }
          }
        }
      case .grid(let cols, let gap, _):
        let g = CGFloat(gap ?? 4)
        let rows = chunked(children, max(cols, 1))
        VStack(alignment: .leading, spacing: g) {
          ForEach(rows.indices, id: \.self) { r in
            HStack(alignment: .top, spacing: g) {
              ForEach(rows[r].indices, id: \.self) { ci in FuaranNode(rows[r][ci], ctx) }
            }
          }
        }
      case .masonry(let cols, let gap):
        // WIRE_FORMAT §3.6.7 — `Grid` fills by ROW, `Masonry` by COLUMN, and
        // that difference is the whole content of the case. The HTML hosts
        // realise it with the CSS multi-column family; SwiftUI has no
        // multi-column primitive, so the faithful projection is the SEMANTIC
        // one: an HStack of VStacks whose children run DOWN each column in
        // document order, balanced the way `column-count` balances them.
        let g = CGFloat(gap ?? 4)
        let columns = columnFilled(children, max(cols, 1))
        HStack(alignment: .top, spacing: g) {
          ForEach(columns.indices, id: \.self) { c in
            VStack(alignment: .leading, spacing: g) {
              ForEach(columns[c].indices, id: \.self) { i in FuaranNode(columns[c][i], ctx) }
            }
          }
        }
      case .auto:
        VStack(alignment: .leading) {
          ForEach(children.indices, id: \.self) { i in FuaranNode(children[i], ctx) }
        }
      }
    }
  }

  /// Distribute `items` into `count` COLUMNS filled top-to-bottom, the
  /// reading order §3.6.7 pins for `Masonry`. Contrast `chunked`, which cuts
  /// the same list into ROWS for `Grid`.
  private func columnFilled<T>(_ items: [T], _ count: Int) -> [[T]] {
    guard count > 0, !items.isEmpty else { return [items] }
    let per = (items.count + count - 1) / count
    var out: [[T]] = []
    var i = 0
    while i < items.count {
      out.append(Array(items[i..<min(i + per, items.count)]))
      i += per
    }
    return out
  }

  private func chunked<T>(_ items: [T], _ size: Int) -> [[T]] {
    guard size > 0 else { return [items] }
    var out: [[T]] = []
    var i = 0
    while i < items.count {
      out.append(Array(items[i..<min(i + size, items.count)]))
      i += size
    }
    return out
  }

  // ── Layout ────────────────────────────────────────────────────────────────

  private struct RenderBox: View {
    @Environment(\.fuaranResolvedTheme) private var resolvedTheme
    @Environment(\.fuaranThemeMode) private var themeMode
    @Environment(\.fuaranSurface) private var parentSurface
    @Environment(\.fuaranTones) private var tones
    let k: BoxSpec
    let style: SemanticStyle
    let ctx: BindingContext
    var body: some View {
      let resolved = FuaranStyleResolver.resolve(
        theme: resolvedTheme,
        mode: themeMode,
        parentSurface: parentSurface,
        nodeKind: "Box",
        boxRole: k.role,
        tone: style.tone,
        appearance: style.appearance,
        surface: style.surface,
        tones: tones)
      let cornerRadius = CGFloat(resolvedTheme?.spatial?.cornerRadiusPx ?? 8.0)
      let borderWidth = CGFloat(resolvedTheme?.spatial?.borderWeightPx ?? 1.0)
      let pad: CGFloat = {
        switch k.role {
        case .main: return 12
        case .section: return 10
        case .navigation, .header, .footer, .aside: return 8
        case .group:
          return (resolved.concreteAppearance != .plain || resolved.concreteSurface != parentSurface)
            ? 8 : 2
        }
      }()
      let shape = RoundedRectangle(cornerRadius: cornerRadius)
      let bgColor: Color = {
        if let fill = resolved.fill.rgba { return Color.fuaran(fill) }
        if resolvedTheme != nil && resolved.concreteSurface != parentSurface {
          return Color.fuaran(resolved.surfaceBg)
        }
        if resolvedTheme == nil && (style.surface == .region || style.appearance == .outline) {
          return Color.gray.opacity(0.06)
        }
        return Color.clear
      }()
      let styled = VStack(alignment: .leading, spacing: 4) { inner }
        .padding(pad)
        .foregroundStyle(resolvedTheme != nil ? Color.fuaran(resolved.ink) : Color.primary)
        .background(bgColor, in: shape)
        .overlay(
          shape.stroke(
            resolved.border.rgba.map { Color.fuaran($0) } ?? Color.clear,
            lineWidth: resolved.border.isTransparent ? 0 : borderWidth))
        .environment(\.fuaranSurface, resolved.concreteSurface)

      if resolved.concreteSurface != parentSurface || !resolved.border.isTransparent
        || !resolved.fill.isTransparent
      {
        styled.padding(4)
      } else {
        styled
      }
    }

    @ViewBuilder private var inner: some View {
      if let heading = k.heading {
        Text(ctx.resolveText(heading)).font(.system(size: 15, weight: .semibold))
      }
      RenderChildren(children: k.children, layout: k.layout, ctx: ctx)
    }
  }

  private struct RenderDivider: View {
    @Environment(\.fuaranResolvedTheme) private var resolvedTheme
    @Environment(\.fuaranThemeMode) private var themeMode
    @Environment(\.fuaranSurface) private var parentSurface
    @Environment(\.fuaranTones) private var tones
    let k: DividerSpec
    let style: SemanticStyle
    let ctx: BindingContext
    var body: some View {
      let resolved = resolvedTheme.map {
        $0.resolveStateStyle(
          mode: themeMode,
          parentSurface: parentSurface,
          nodeKind: "Divider",
          boxRole: nil,
          tone: style.tone,
          requestedAppearance: style.appearance,
          requestedSurface: style.surface)
      }
      let ruleColor = resolved.map { Color.fuaran($0.decorativeRule) }
      let borderWidth = CGFloat(resolvedTheme?.spatial?.borderWeightPx ?? 1.0)
      let labelColor: Color = {
        if let theme = resolvedTheme, let res = resolved {
          return Color.fuaran(theme.surfacePalette(mode: themeMode, surface: res.concreteSurface).baselines.mutedInk)
        }
        return Color.secondary
      }()
      let _ = tones
      if let label = k.label {
        HStack(spacing: 8) {
          ruleLine(ruleColor: ruleColor, borderWidth: borderWidth)
          Text(ctx.resolveText(label)).font(.caption).foregroundStyle(labelColor)
          ruleLine(ruleColor: ruleColor, borderWidth: borderWidth)
        }
        .padding(.vertical, 4)
      } else {
        ruleLine(ruleColor: ruleColor, borderWidth: borderWidth).padding(.vertical, 4)
      }
    }

    @ViewBuilder
    private func ruleLine(ruleColor: Color?, borderWidth: CGFloat) -> some View {
      if let ruleColor {
        Rectangle().fill(ruleColor).frame(height: max(borderWidth, 1.0))
      } else {
        Divider()
      }
    }
  }

  private struct RenderSplitPanel: View {
    let k: SplitPanelSpec
    let ctx: BindingContext
    var body: some View {
      HStack(alignment: .top, spacing: 4) {
        ForEach(k.children.indices, id: \.self) { i in FuaranNode(k.children[i], ctx).padding(2) }
      }
    }
  }

  private struct RenderTabs: View {
    @Environment(\.fuaranResolvedTheme) private var resolvedTheme
    @Environment(\.fuaranThemeMode) private var themeMode
    @Environment(\.fuaranSurface) private var parentSurface
    @Environment(\.fuaranTones) private var tones
    let k: TabsSpec
    let style: SemanticStyle
    let ctx: BindingContext
    var body: some View {
      let active = min(max(ctx.resolveInt(k.activeIndex, 0), 0), max(k.children.count - 1, 0))
      let surface = resolvedTheme?.resolveConcreteSurface(
        parentSurface: parentSurface, nodeKind: "Tabs", boxRole: nil, requestedSurface: style.surface)
        ?? ConcreteSurface.fromWire(style.surface) ?? parentSurface
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 4) {
          ForEach(k.children.indices, id: \.self) { i in
            let label =
              k.tabHeaders.flatMap { $0.indices.contains(i) ? ctx.resolveText($0[i].label) : nil }
              ?? "Tab \(i + 1)"
            let selected = i == active
            let tabStyle = FuaranStyleResolver.resolve(
              theme: resolvedTheme,
              mode: themeMode,
              parentSurface: surface,
              nodeKind: "Tabs",
              boxRole: nil,
              tone: style.tone,
              appearance: style.appearance,
              surface: .auto,
              tones: tones,
              runtime: RuntimeState(selection: selected ? .selected : .unselected))
            VStack(spacing: 2) {
              Text(label)
                .font(.system(size: 13, weight: selected ? .bold : .regular))
                .foregroundStyle(resolvedTheme != nil ? Color.fuaran(tabStyle.ink) : Color.primary)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(tabStyle.fill.rgba.map { Color.fuaran($0) } ?? Color.clear)
              if let ind = tabStyle.selectionIndicator {
                Rectangle().fill(Color.fuaran(ind)).frame(height: 2)
              }
            }
          }
        }
        Divider()
        if k.children.indices.contains(active) {
          FuaranNode(k.children[active], ctx).environment(\.fuaranSurface, surface)
        }
      }
      .environment(\.fuaranSurface, surface)
    }
  }

  private struct RenderStepper: View {
    let k: StepperSpec
    let ctx: BindingContext
    var body: some View {
      let active = ctx.resolveInt(k.activeStep, 0)
      VStack(alignment: .leading, spacing: 4) {
        ForEach(k.children.indices, id: \.self) { i in
          HStack(alignment: .center, spacing: 4) {
            Text("\(i + 1). ").font(.system(size: 13, weight: i == active ? .bold : .regular))
            FuaranNode(k.children[i], ctx)
          }
        }
      }
    }
  }

  private struct RenderSummaryList: View {
    let k: SummaryListSpec
    let ctx: BindingContext
    var body: some View {
      VStack(alignment: .leading, spacing: 2) {
        if let heading = k.heading {
          Text(ctx.resolveText(heading)).font(.system(size: 15, weight: .semibold))
        }
        NodeStack(children: k.children, ctx: ctx)
      }
    }
  }

  private struct RenderDisclosure: View {
    let k: DisclosureSpec
    let ctx: BindingContext
    var body: some View {
      let open: Bool = {
        if case .staticValue = k.open { return ctx.resolveBool(k.open) }
        return k.defaultOpen
      }()
      VStack(alignment: .leading, spacing: 2) {
        Text((open ? "▼ " : "▶ ") + ctx.resolveText(k.heading)).font(
          .system(size: 14, weight: .semibold))
        if open { NodeStack(children: k.children, ctx: ctx).padding(.leading, 12) }
      }
    }
  }

  private struct RenderModal: View {
    @Environment(\.fuaranResolvedTheme) private var resolvedTheme
    @Environment(\.fuaranThemeMode) private var themeMode
    @Environment(\.fuaranSurface) private var parentSurface
    @Environment(\.fuaranTones) private var tones
    let k: ModalSpec
    let style: SemanticStyle
    let ctx: BindingContext
    var body: some View {
      let resolved = FuaranStyleResolver.resolve(
        theme: resolvedTheme,
        mode: themeMode,
        parentSurface: parentSurface,
        nodeKind: "Modal",
        boxRole: nil,
        tone: style.tone,
        appearance: style.appearance,
        surface: style.surface,
        tones: tones)
      let cornerRadius = CGFloat(resolvedTheme?.spatial?.cornerRadiusPx ?? 8.0)
      let borderWidth = CGFloat(resolvedTheme?.spatial?.borderWeightPx ?? 1.0)
      let shape = RoundedRectangle(cornerRadius: cornerRadius)
      let bg = resolved.fill.rgba.map { Color.fuaran($0) }
        ?? (resolvedTheme != nil ? Color.fuaran(resolved.surfaceBg) : Color.gray.opacity(0.06))
      let borderCol = resolved.border.rgba.map { Color.fuaran($0) }
        ?? (resolvedTheme != nil ? Color.fuaran(resolved.decorativeRule) : Color.clear)
      VStack(alignment: .leading, spacing: 4) {
        if let heading = k.heading {
          Text(ctx.resolveText(heading)).font(.system(size: 15, weight: .bold))
        }
        NodeStack(children: k.children, ctx: ctx)
      }
      .padding(10)
      .foregroundStyle(resolvedTheme != nil ? Color.fuaran(resolved.ink) : Color.primary)
      .background(bg, in: shape)
      .overlay(shape.stroke(borderCol, lineWidth: resolvedTheme != nil ? borderWidth : 0))
      .padding(4)
      .environment(\.fuaranSurface, resolved.concreteSurface)
    }
  }

  private struct RenderScrollArea: View {
    let k: ScrollAreaSpec
    let ctx: BindingContext
    var body: some View {
      ScrollView { NodeStack(children: k.children, ctx: ctx) }
    }
  }

  private struct RenderSwitch: View {
    let k: SwitchSpec
    let ctx: BindingContext

    /// Phase 1535 — is this case taken, given the switch's resolved selector?
    ///
    /// Exhaustive over the two case spellings, and they consult DIFFERENT things. A
    /// `match` compares a literal against the selector and is taken only when the
    /// selector RESOLVED: an absent selector is not the empty string, so a switch with
    /// no `on` and no state key must not fall into a `match("")` case. A `when`
    /// consults no selector at all — which is why an all-predicate switch needs none —
    /// and is taken on a RESOLVED `true` only, so a resolved `false`, an unresolved
    /// binding and an errored one all fall through to the next case and ultimately to
    /// `default`. `resolveBool` already answers `false` for all three.
    private static func isTaken(
      _ c: FuaranUI.SwitchCase, selector: String?, _ ctx: BindingContext
    ) -> Bool {
      switch c.condition {
      case .match(let literal):
        guard let selector else { return false }
        return literal == selector
      case .when(let predicate):
        return ctx.resolveBool(predicate)
      }
    }

    var body: some View {
      // `on` is the more specific declaration and wins where both are present; the
      // decoder has already refused a Switch carrying neither, so the empty tail is
      // unreachable rather than a silent default-to-empty.
      let selector: FuaranUI.Binding? =
        k.on ?? k.stateKey.map { FuaranUI.Binding.state(key: $0, defaultValue: .stringOpt(nil)) }
      let current = selector.map { ctx.resolve($0) }
      // First-match-wins in AUTHORED order: `first(where:)` evaluates case *n* fully
      // before considering case *n+1*, which is the specified evaluation order — the
      // matches must not be batched ahead of the predicates.
      let chosen =
        k.cases.first { Self.isTaken($0, selector: current, ctx) }?.child ?? k.defaultChild
      FuaranNode(chosen, ctx)
    }
  }

  /// The standalone glyph.
  ///
  /// The uniform icon-hook contract the HTML hosts also honour: the glyph NAME is the
  /// payload and the EMBEDDING APP owns the name -> glyph mapping, so this floor must not
  /// invent a glyph set. What it can do faithfully is carry the name, size and tone
  /// through and get the accessibility right - the half a placeholder box silently drops.
  ///
  /// Accessibility mirrors the HTML hosts exactly: no `label` means DECORATIVE, so the
  /// node is hidden from the accessibility tree rather than read out as its internal
  /// glyph name; a labelled icon carries the label. An icon announced as "sparkles" is
  /// worse than one announced as nothing at all.
  private struct RenderIcon: View {
    @Environment(\.fuaranResolvedTheme) private var resolvedTheme
    @Environment(\.fuaranThemeMode) private var themeMode
    @Environment(\.fuaranSurface) private var parentSurface
    @Environment(\.fuaranTones) private var tones
    let k: IconSpec
    let style: SemanticStyle
    let ctx: BindingContext
    var body: some View {
      let size: CGFloat =
        switch k.size {
        case .small: 11
        case .medium: 14
        case .large: 20
        }
      let tint: Color = {
        if let theme = resolvedTheme {
          let resolved = theme.resolveStateStyle(
            mode: themeMode,
            parentSurface: parentSurface,
            nodeKind: "Icon",
            boxRole: nil,
            tone: style.tone,
            requestedAppearance: style.appearance,
            requestedSurface: style.surface)
          return Color.fuaran(resolved.iconInk)
        }
        return tones.swatch(style.tone).accent
      }()
      Text(k.icon)
        .font(.system(size: size))
        .foregroundStyle(tint)
        .accessibilityHidden(k.label == nil)
        .accessibilityLabel(k.label ?? "")
    }
  }

  // ── Display ───────────────────────────────────────────────────────────────

  private struct RenderText: View {
    @Environment(\.fuaranResolvedTheme) private var resolvedTheme
    @Environment(\.fuaranThemeMode) private var themeMode
    @Environment(\.fuaranSurface) private var parentSurface
    let text: TextSource
    let style: SemanticStyle
    let ctx: BindingContext
    var body: some View {
      let tint: Color = {
        if let theme = resolvedTheme {
          let resolved = theme.resolveStateStyle(
            mode: themeMode,
            parentSurface: parentSurface,
            nodeKind: "Text",
            boxRole: nil,
            tone: style.tone,
            requestedAppearance: style.appearance,
            requestedSurface: style.surface)
          return Color.fuaran(resolved.ink)
        }
        return Color.primary
      }()
      Text(ctx.resolveText(text)).foregroundStyle(tint).padding(2)
    }
  }

  private struct RenderHeading: View {
    @Environment(\.fuaranResolvedTheme) private var resolvedTheme
    @Environment(\.fuaranThemeMode) private var themeMode
    @Environment(\.fuaranSurface) private var parentSurface
    let k: HeadingSpec
    let style: SemanticStyle
    let ctx: BindingContext
    var body: some View {
      let size = headingSize(style.role, k.level)
      let tint: Color = {
        if let theme = resolvedTheme {
          let resolved = theme.resolveStateStyle(
            mode: themeMode,
            parentSurface: parentSurface,
            nodeKind: "Heading",
            boxRole: nil,
            tone: style.tone,
            requestedAppearance: style.appearance,
            requestedSurface: style.surface)
          return Color.fuaran(resolved.ink)
        }
        return Color.primary
      }()
      Text(ctx.resolveText(k.text))
        .font(.system(size: size, weight: .bold))
        .foregroundStyle(tint)
        .padding(.vertical, 2)
    }
  }

  private struct RenderMetric: View {
    @Environment(\.fuaranTones) private var tones
    let k: MetricSpec
    let style: SemanticStyle
    let ctx: BindingContext
    var body: some View {
      let accent = tones.swatch(style.tone).accent
      VStack(alignment: .leading, spacing: 1) {
        Text(ctx.resolveText(k.label)).font(.caption).foregroundStyle(.secondary)
        Text(ctx.resolve(k.value)).font(.system(size: 22, weight: .bold)).foregroundStyle(accent)
        if let subtext = k.subtext {
          Text(ctx.resolveText(subtext)).font(.caption2).foregroundStyle(.secondary)
        }
        if let trend = k.trend {
          // Phase 867 §3.6.1 — the trend reads through its declared polarity.
          // The numeric text is UNCHANGED by that reading; what the sentiment
          // adds is a colour and a glyph beside it. `k.tone` is not consulted
          // here and is not written to: the palette entries below are selected
          // by SENTIMENT, so an emitter's deliberate `Critical` tile survives a
          // metric that is improving from a bad place.
          let text = ctx.resolve(trend)
          let sentiment = trendSentiment(k.trendPolarity, resolvedTrend: text)
          HStack(spacing: 3) {
            if let s = sentiment {
              Text(s.glyph)
                .font(.caption2)
                .accessibilityLabel(s.accessibilityLabel)
            }
            Text(text).font(.caption2)
          }
          .foregroundStyle(trendTint(sentiment, tones))
        }
      }
      .padding(4)
    }
  }

  private struct RenderBadge: View {
    @Environment(\.fuaranResolvedTheme) private var resolvedTheme
    @Environment(\.fuaranThemeMode) private var themeMode
    @Environment(\.fuaranSurface) private var parentSurface
    @Environment(\.fuaranTones) private var tones
    let k: BadgeSpec
    let style: SemanticStyle
    let ctx: BindingContext
    var body: some View {
      let badgeView: AnyView = {
        if let theme = resolvedTheme {
          let resolved = theme.resolveStateStyle(
            mode: themeMode,
            parentSurface: parentSurface,
            nodeKind: "Badge",
            boxRole: nil,
            tone: style.tone,
            requestedAppearance: style.appearance,
            requestedSurface: style.surface)
          let shape = RoundedRectangle(cornerRadius: 8)
          return AnyView(
            Text(ctx.resolveText(k.label))
              .font(.caption)
              .foregroundStyle(Color.fuaran(resolved.ink))
              .padding(.horizontal, 8)
              .padding(.vertical, 2)
              .background(resolved.fill.rgba.map { Color.fuaran($0) } ?? Color.clear, in: shape)
              .overlay(
                shape.stroke(
                  resolved.border.rgba.map { Color.fuaran($0) } ?? Color.clear,
                  lineWidth: resolved.border.isTransparent ? 0 : 1)))
        }
        let swatch = style.tone == .default ? tones.subdued : tones.swatch(style.tone)
        return AnyView(
          Text(ctx.resolveText(k.label))
            .font(.caption)
            .foregroundStyle(swatch.onContainer)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(swatch.container)
            .clipShape(RoundedRectangle(cornerRadius: 8)))
      }()
      badgeView
    }
  }

  /// Phase 1099 — a real lowered drawing, not a placeholder.
  ///
  /// The arm resolves the series and hands it to `sparklineDrawing`, whose
  /// output goes through the SAME `FuaranDrawing` canvas an authored `Drawing`
  /// does. There is one picture-drawing path on this surface and the sparkline
  /// is on it; no hand-written vector output survives here.
  ///
  /// A series with nothing to draw keeps a visible fallback — the lowering
  /// returns `nil` for that case deliberately, because the fallback is a HOST
  /// element rather than a `Shape` and an empty canvas would be a picture
  /// claiming to be one. The em-dash is the reference tiers' own fallback mark.
  private struct RenderSparkline: View {
    let k: SparklineSpec
    let ctx: BindingContext
    var body: some View {
      if let drawing = sparklineDrawing(series: ctx.resolveNumbers(k.source)) {
        FuaranDrawing(drawing, ctx).frame(width: 80, height: 24)
      } else {
        Text("—").font(.caption).foregroundStyle(.secondary)
      }
    }
  }

  /// §3.6.8 (Phase 1111) — the sandboxed third-party embed.
  ///
  /// **The floor has no browsing context**, so the arm is a labelled frame
  /// placeholder reporting the declarations it would honour — the `RenderMedia`
  /// boundary, at the kind where honouring them means running somebody else's
  /// document. That boundary is smaller than it looks: every obligation is a
  /// decision about what a surface MAY do, all three are discharged in
  /// `embedFramePlan`, and all three are asserted on every platform. What waits
  /// is the frame, not the contract.
  ///
  /// The arm reads `plan.source` and never `k.src`: the `embed` egress class is
  /// what stands between a decoded tree and a document that executes, and a
  /// future arm that gains a real frame inherits the refusal by reading the same
  /// field.
  private struct RenderEmbed: View {
    let k: EmbedSpec
    let ctx: BindingContext
    var body: some View {
      let plan = embedFramePlan(
        k, resolvedTitle: ctx.resolveText(k.title), resolvedSrc: k.src.map { ctx.resolve($0) } ?? "")
      return VStack(alignment: .leading, spacing: 2) {
        Text(plan.title).font(.system(size: 12, weight: .semibold))
        Text(frameSummary(plan)).font(.system(size: 9)).foregroundStyle(.secondary)
      }
      .padding(8)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.gray.opacity(0.08))
      .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.gray.opacity(0.35), lineWidth: 1))
      .clipShape(RoundedRectangle(cornerRadius: 4))
      .accessibilityLabel(Text(plan.title))
    }

    /// The declarations the placeholder reports.
    ///
    /// The sandbox is named ALWAYS and named EMPTY when nothing is granted —
    /// never omitted — because an omitted declaration and an empty one are the
    /// difference between a sandboxed frame and an unsandboxed one, and a
    /// summary that hid the distinction would hide exactly the fact this kind's
    /// first obligation is about.
    private func frameSummary(_ plan: EmbedFramePlan) -> String {
      var parts: [String] = []
      parts.append(plan.source ?? (plan.sourceRefused ? "source refused" : "no source"))
      parts.append("sandbox=[" + plan.sandbox.joined(separator: " ") + "]")
      if !plan.allow.isEmpty { parts.append("allow=" + plan.allow.joined(separator: " ")) }
      if plan.aspectRatio != .natural { parts.append(plan.aspectRatio.rawValue) }
      if plan.lazyLoading { parts.append("lazy") }
      return parts.joined(separator: " · ")
    }
  }

  /// §3.6.12 (Phase 1120) — recursive disclosure with tree semantics.
  ///
  /// A REAL render, not a placeholder: the hierarchy, the labels, the icons, the
  /// indentation and the open/closed state all come off `treeRowPlans`, which
  /// computes them from the wire plus the two named State slots. Movement — the
  /// six key bindings — is an interactive host's addition over this identical
  /// structure and is deliberately not here (obligation 6).
  ///
  /// **The row's accessible name is its own label** (obligation 5), which on
  /// this platform means the row view is one accessibility element with a stated
  /// label: without `.accessibilityElement(children: .ignore)` a parent row
  /// would announce its whole branch, which is precisely the failure the
  /// obligation exists to prevent.
  private struct RenderTree: View {
    let k: TreeSpec
    let ctx: BindingContext
    var body: some View {
      let rows = treeRowPlans(
        k,
        expandedIds: expandedIds(),
        selectedId: k.selectionStateKey.flatMap { ctx.state[$0] }.map(jsonScalar),
        resolveText: ctx.resolveText)
      return VStack(alignment: .leading, spacing: 1) {
        RenderTreeRows(rows: rows)
      }
      .padding(4)
    }

    /// The expansion set, or `nil` where the document names no key at all.
    ///
    /// The two are different states and the distinction is load-bearing: `nil`
    /// renders FULLY EXPANDED (a tree with no reader-driven affordance still
    /// shows its content), where an empty set is a document that named a key
    /// over which every row is closed. A state value of some other shape reads
    /// as EMPTY rather than as an error — this is the host's own slot, not a
    /// wire document, and refusing would blank a tree over a value the reader
    /// never authored.
    private func expandedIds() -> Set<String>? {
      guard let key = k.expandedStateKey else { return nil }
      guard case .array(let items)? = ctx.state[key] else { return [] }
      return Set(
        items.compactMap { item -> String? in
          if case .string(let id) = item { return id }
          return nil
        })
    }
  }

  /// The recursive half.
  ///
  /// `body` is `AnyView` and NOT `some View`, and that is a language constraint
  /// rather than a style choice: this view renders itself for a row's children,
  /// so an opaque return type would be defined in terms of itself and the
  /// compiler would refuse it. The dispatch spine erases for the same reason.
  private struct RenderTreeRows: View {
    let rows: [TreeRowPlan]
    var body: AnyView {
      AnyView(
        ForEach(rows.indices, id: \.self) { i in
          let row = rows[i]
          VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
            // The disclosure marker is emitted on rows that HAVE children and on
            // no others: on a leaf it would assert a subtree that does not
            // exist, and a reader would be told there is more when there is not.
              if let expanded = row.expanded {
                Text(expanded ? "▾" : "▸").font(.system(size: 9)).foregroundStyle(.secondary)
              } else {
                Text(" ").font(.system(size: 9))
              }
              if let icon = row.icon {
                Text(icon).font(.system(size: 9)).foregroundStyle(.secondary)
              }
              Text(row.label).font(.system(size: 12))
              if row.selected == true {
                Text("•").font(.system(size: 9)).foregroundStyle(.secondary)
              }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(row.label))
            // Only the widget's single tab stop is a focus stop; every other row
            // is reachable by the arrow keys an interactive host adds.
            .accessibilityAddTraits(Self.traits(row))

            if row.hasChildren, row.expanded == true {
              RenderTreeRows(rows: row.children).padding(.leading, 12)
            }
          }
        })
    }

    /// Spelled out rather than written inline, so the empty case has a declared
    /// type: an `AccessibilityTraits` option set and a bare `[]` literal do not
    /// unify on their own in a ternary.
    private static func traits(_ row: TreeRowPlan) -> AccessibilityTraits {
      var out: AccessibilityTraits = []
      if row.selected == true { out.insert(.isSelected) }
      return out
    }
  }

  private struct RenderCallout: View {
    @Environment(\.fuaranResolvedTheme) private var resolvedTheme
    @Environment(\.fuaranThemeMode) private var themeMode
    @Environment(\.fuaranSurface) private var parentSurface
    @Environment(\.fuaranTones) private var tones
    let k: CalloutSpec
    let style: SemanticStyle
    let ctx: BindingContext
    var body: some View {
      if let theme = resolvedTheme {
        let resolved = theme.resolveStateStyle(
          mode: themeMode,
          parentSurface: parentSurface,
          nodeKind: "Callout",
          boxRole: nil,
          tone: style.tone,
          requestedAppearance: style.appearance,
          requestedSurface: style.surface)
        let shape = RoundedRectangle(cornerRadius: CGFloat(theme.spatial?.cornerRadiusPx ?? 6.0))
        let borderW = CGFloat(theme.spatial?.borderWeightPx ?? 1.0)
        VStack(alignment: .leading, spacing: 2) {
          if let heading = k.heading {
            Text(ctx.resolveText(heading)).font(.system(size: 14, weight: .bold))
              .foregroundStyle(Color.fuaran(resolved.ink))
          }
          Text(ctx.resolveText(k.body)).foregroundStyle(Color.fuaran(resolved.ink))
        }
        .padding(10)
        .background(resolved.fill.rgba.map { Color.fuaran($0) } ?? Color.clear, in: shape)
        .overlay(
          shape.stroke(
            resolved.border.rgba.map { Color.fuaran($0) } ?? Color.clear,
            lineWidth: resolved.border.isTransparent ? 0 : borderW))
      } else {
        let swatch = tones.swatch(style.tone)
        VStack(alignment: .leading, spacing: 2) {
          if let heading = k.heading {
            Text(ctx.resolveText(heading)).font(.system(size: 14, weight: .bold)).foregroundStyle(
              swatch.onContainer)
          }
          Text(ctx.resolveText(k.body)).foregroundStyle(swatch.onContainer)
        }
        .padding(10)
        .background(swatch.container)
        .clipShape(RoundedRectangle(cornerRadius: 6))
      }
    }
  }

  private struct RenderProgress: View {
    let k: ProgressSpec
    let ctx: BindingContext
    var body: some View {
      VStack(alignment: .leading, spacing: 2) {
        if let label = k.label { Text(ctx.resolveText(label)).font(.caption) }
        if k.indeterminate {
          ProgressView()
        } else {
          ProgressView(value: min(max(ctx.resolveFloat(k.fraction, 0), 0), 1))
        }
      }
    }
  }

  private struct RenderSkeleton: View {
    let rows: Int
    var body: some View {
      VStack(alignment: .leading, spacing: 4) {
        ForEach(0..<min(max(rows, 0), 20), id: \.self) { _ in
          RoundedRectangle(cornerRadius: 2).fill(Color.gray.opacity(0.15)).frame(height: 12)
        }
      }
    }
  }

  private struct RenderLabelValueRow: View {
    let k: LabelValueRowSpec
    let style: SemanticStyle
    let ctx: BindingContext
    var body: some View {
      HStack {
        Text(ctx.resolveText(k.label)).foregroundStyle(.secondary)
        Spacer()
        Text(ctx.resolve(k.value)).font(.system(size: 13, weight: emphasisWeight(style.emphasis)))
      }
    }
  }

  private struct RenderFact: View {
    @Environment(\.fuaranTones) private var tones
    let k: FactSpec
    let style: SemanticStyle
    let ctx: BindingContext
    var body: some View {
      let accent = tones.swatch(style.tone).accent
      HStack {
        Text(ctx.resolveText(k.label)).foregroundStyle(.secondary)
        Spacer()
        Text(ctx.resolveText(k.value))
          .font(.system(size: 13, weight: emphasisWeight(style.emphasis)))
          .foregroundStyle(accent)
      }
    }
  }

  private struct RenderLink: View {
    @Environment(\.fuaranResolvedTheme) private var resolvedTheme
    @Environment(\.fuaranThemeMode) private var themeMode
    @Environment(\.fuaranSurface) private var parentSurface
    let k: LinkSpec
    let style: SemanticStyle
    let ctx: BindingContext
    var body: some View {
      let tint: Color = {
        if let theme = resolvedTheme {
          let resolved = theme.resolveStateStyle(
            mode: themeMode,
            parentSurface: parentSurface,
            nodeKind: "Link",
            boxRole: nil,
            tone: style.tone == .default ? .brand : style.tone,
            requestedAppearance: style.appearance,
            requestedSurface: style.surface)
          return Color.fuaran(resolved.ink)
        }
        return Color(red: 0.08, green: 0.40, blue: 0.75)
      }()
      Text(ctx.resolveText(k.label)).foregroundStyle(tint).padding(2)
    }
  }

  /// The image arm — the placeholder box, plus the §3.6.2–§3.6.5 presentation
  /// projection from `ImagePresentation.swift`.
  ///
  /// The floor still has no network image loader, so the box is a label rather
  /// than a picture. What the presentation slots buy even here is not cosmetic:
  /// **`aspectRatio` reserves the box before any bytes arrive**, which on this
  /// surface is `.aspectRatio(_:contentMode:)` on the placeholder — a CSS-only
  /// obligation on an HTML host, and here likewise a layout-pass obligation
  /// settled without script, hydration or a loaded image. The reservation is
  /// what stops everything below the image moving later, and it is testable
  /// today; the picture is what waits.
  ///
  /// **`caption` present means the figure BINDING**, so the container is one
  /// accessibility element combining the image's own label with the caption
  /// text — the SwiftUI form of `<figure>`/`<figcaption>` announcing together.
  /// Absent, there is no wrapper at all: the arm returns the bare box a
  /// pre-caption document always produced.
  ///
  /// **`expandable` renders a real, visible affordance or none.** With no
  /// loader there is nothing to open in place, so the arm marks the expansion
  /// and hands the target to the embedding app; what it must never do is show
  /// the marker over a source the floor refused, which is why it reads
  /// `plan.expansion` rather than `k.expandable`.
  private struct RenderImage: View {
    let k: ImageSpec
    let ctx: BindingContext
    var body: some View {
      let alt = ctx.resolveText(k.alt)
      let plan = imagePresentationPlan(
        k,
        resolvedSrc: ctx.resolve(k.src),
        resolvedCandidates: k.srcSet.map { (url: ctx.resolve($0.src), width: $0.width) },
        resolvedCaption: k.caption.map { ctx.resolveText($0) })
      let box =
        Text(alt.isEmpty ? "image" : alt)
        .font(.system(size: 10))
        .foregroundStyle(.secondary)
        .frame(width: 72, height: 72)
        .background(Color.gray.opacity(0.08))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.gray.opacity(0.4), lineWidth: 1))
        .overlay(alignment: .topTrailing) {
          // The declared expansion, only where it has a working target.
          if plan.expansion != nil {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
              .font(.system(size: 8))
              .padding(2)
              .accessibilityLabel(Text("expand"))
          }
        }

      // `fit` is what happens to pixels that do not match the box; `aspectRatio`
      // is the box itself. Independent by contract — neither derived from the
      // other — which is why the content mode and the ratio are applied from
      // two separate slots.
      let contentMode: ContentMode = plan.fit == .cover ? .fill : .fit
      let sized = Group {
        if let ratio = plan.aspectRatio.ratio {
          box.aspectRatio(ratio, contentMode: contentMode)
        } else {
          box
        }
      }

      if let caption = plan.caption {
        VStack(alignment: .leading, spacing: 2) {
          sized
          Text(caption).font(.system(size: 10)).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
      } else {
        sized
      }
    }
  }

  /// The media arm (§3.6.6) — the three NORMATIVE obligations, applied from the
  /// plan in `MediaPlayback.swift` rather than re-derived here.
  ///
  /// The floor has no player, so this is a labelled transport placeholder
  /// reporting the declarations it would honour. That boundary is worth naming
  /// precisely, because it is smaller than it looks: the obligations are
  /// decisions about WHAT a surface may do, and every one of them is discharged
  /// in the plan and asserted on every platform. What waits is the playback
  /// element, not the contract.
  ///
  ///   * the accessible name is applied ALWAYS — no branch, because the wire
  ///     has no decorative case for a transport. A node-level
  ///     `Accessibility.label` still wins, because `fuaranNodeBody` applies the
  ///     node projection AFTER this view and a later `.accessibilityLabel`
  ///     replaces an earlier one (see the precedence note in
  ///     `MediaPlaybackPlan`).
  ///   * `plan.muted` is read, never `plan.autoplay` alone, wherever muting is
  ///     stated — the pairing is the declaration's meaning, and on this type it
  ///     is not separately representable.
  ///   * nothing here branches on autoplay for an audio surface, because an
  ///     audio plan has no autoplay to branch on.
  private struct RenderMedia: View {
    let k: MediaSpec
    let ctx: BindingContext
    // `AnyView` rather than an opaque `some View`: the transcript arm returns a
    // different composition from the bare one, and an opaque return type must be
    // one type on every path.
    var body: AnyView {
      let plan = mediaPlaybackPlan(
        k,
        resolvedLabel: ctx.resolveText(k.label),
        resolvedSrc: ctx.resolve(k.src),
        resolvedPoster: { () -> String? in
          if case .video(_, let poster) = k.kind, let poster { return ctx.resolve(poster) }
          return nil
        }(),
        resolveText: ctx.resolveText,
        resolveBinding: ctx.resolve)
      let glyph = plan.surface == .video ? "play.rectangle" : "waveform"
      // Rendered before the view builder rather than inside its `ForEach`, so
      // the closure captures a local array instead of `self`.
      let trackLines = plan.tracks.map(Self.trackSummary)
      let transport =
        HStack(spacing: 6) {
          Image(systemName: glyph).font(.system(size: 14))
          VStack(alignment: .leading, spacing: 1) {
            Text(plan.accessibilityLabel).font(.system(size: 11))
            Text(transportSummary(plan)).font(.system(size: 9)).foregroundStyle(.secondary)
            // The tracks are the element's CHILDREN, in the plan's order —
            // which is the AUTHORED order, never re-sorted. The floor has no
            // player, so what the placeholder shows is the menu a user agent
            // would build from them, in the order it would build it.
            ForEach(trackLines.indices, id: \.self) { i in
              Text(trackLines[i])
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
            }
          }
          Spacer(minLength: 0)
        }
        .padding(6)
        .background(Color.gray.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .accessibilityLabel(Text(plan.accessibilityLabel))

      // §3.6.6 — the transcript renders as a disclosure BESIDE the transport,
      // never inside it, carrying the MEDIA's resolved label as its own
      // accessible name. On this platform "beside" is a sibling in the stack:
      // a transcript placed among the tracks would be the fallback content a
      // browser never shows, one platform over.
      guard let transcript = plan.transcript else { return AnyView(transport) }
      return AnyView(
        VStack(alignment: .leading, spacing: 4) {
          transport
          DisclosureGroup {
            Text(transcript.text).font(.system(size: 11))
          } label: {
            Text("Transcript").font(.system(size: 11, weight: .semibold))
          }
          .accessibilityLabel(Text(transcript.accessibilityLabel))
        })
    }

    /// One track's menu entry. The default election shown here is the RESOLVED
    /// one, so a second election of an already-defaulted kind reads without the
    /// marker — which is what the obligation says the emitted track does.
    private static func trackSummary(_ track: MediaTrackPlan) -> String {
      let mark = track.isDefault ? " ✓" : ""
      return "\(track.kind.htmlToken) · \(track.srcLang) · \(track.label)\(mark)"
    }

    /// The declarations the placeholder reports, in the plan's own vocabulary.
    /// `muted` is listed beside `autoplay` and never on its own — a muted
    /// declaration with no autoplay is the same defect in the other direction.
    private func transportSummary(_ plan: MediaPlaybackPlan) -> String {
      var parts: [String] = [plan.surface.rawValue]
      if plan.source == nil { parts.append("source refused") }
      if plan.controls { parts.append("controls") }
      if plan.loop { parts.append("loop") }
      if plan.autoplay { parts.append(plan.muted ? "autoplay muted" : "autoplay") }
      if plan.poster != nil { parts.append("poster") }
      return parts.joined(separator: " · ")
    }
  }

  private struct RenderList: View {
    let k: ListSpec
    let ctx: BindingContext
    var body: some View {
      VStack(alignment: .leading, spacing: 1) {
        ForEach(k.items.indices, id: \.self) { i in
          Text((k.ordered ? "\(i + 1). " : "• ") + ctx.resolveText(k.items[i]))
        }
      }
    }
  }

  private struct RenderToast: View {
    @Environment(\.fuaranResolvedTheme) private var resolvedTheme
    @Environment(\.fuaranThemeMode) private var themeMode
    @Environment(\.fuaranSurface) private var parentSurface
    @Environment(\.fuaranTones) private var tones
    let k: ToastSpec
    let style: SemanticStyle
    let ctx: BindingContext
    var body: some View {
      if let theme = resolvedTheme {
        let resolved = theme.resolveStateStyle(
          mode: themeMode,
          parentSurface: parentSurface,
          nodeKind: "Toast",
          boxRole: nil,
          tone: style.tone,
          requestedAppearance: style.appearance,
          requestedSurface: style.surface)
        let shape = RoundedRectangle(cornerRadius: CGFloat(theme.spatial?.cornerRadiusPx ?? 6.0))
        Text(ctx.resolveText(k.message))
          .foregroundStyle(Color.fuaran(resolved.ink))
          .padding(8)
          .background(resolved.fill.rgba.map { Color.fuaran($0) } ?? Color.clear, in: shape)
          .overlay(
            shape.stroke(
              resolved.border.rgba.map { Color.fuaran($0) } ?? Color.clear,
              lineWidth: resolved.border.isTransparent ? 0 : 1))
      } else {
        let swatch = tones.swatch(style.tone)
        Text(ctx.resolveText(k.message))
          .foregroundStyle(swatch.onContainer)
          .padding(8)
          .background(swatch.container)
          .clipShape(RoundedRectangle(cornerRadius: 6))
      }
    }
  }

  private struct RenderCodeBlock: View {
    let code: String
    var body: some View {
      Text(code)
        .font(.system(.caption, design: .monospaced))
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }
  }

  /// The Drawing arm — the geometry itself lives in `DrawingCanvas.swift`; this
  /// is its frame and, more consequentially, its accessible identity.
  ///
  /// **The root summary.** A drawing is ONE announced graphic, not a container
  /// an assistive technology walks into: `children: .ignore` plus a composed
  /// name is the SwiftUI form of the web root's `role="img"` + `aria-label`, and
  /// it is what makes a chart's generated summary — kind, series, extent, peak —
  /// the thing a reader actually hears. The composition rule (title first,
  /// terminated, then the description) is not written here; it is
  /// `drawingAccessibilityName`, in the pure lowering, so the announced string
  /// is asserted on every platform rather than only where SwiftUI compiles.
  ///
  /// The visible `<title>` is ALSO drawn as a heading, exactly as the web
  /// surface shows it, which is why it appears twice in the source and once to
  /// each reader: sighted readers see the heading, a screen reader hears the
  /// composed name and never reaches the heading behind the ignored children.
  private struct RenderDrawing: View {
    let k: DrawingSpec
    let ctx: BindingContext

    var body: some View {
      let name = drawingAccessibilityName(
        title: k.title.map(ctx.resolveText), description: k.description.map(ctx.resolveText))

      let framed =
        VStack(alignment: .leading, spacing: 4) {
          if let title = k.title {
            Text(ctx.resolveText(title)).font(.system(size: 14, weight: .semibold))
          }
          FuaranDrawing(k, ctx)
        }
        .padding(8)
        .background(Color.gray.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 6))

      if let name {
        return AnyView(framed.accessibilityElement(children: .ignore).accessibilityLabel(name))
      }
      return AnyView(framed)
    }
  }

  // ── Input (render-only — interaction is Phase 541) ────────────────────────

  private struct RenderForm: View {
    let k: FormSpec
    let ctx: BindingContext
    var body: some View {
      VStack(alignment: .leading, spacing: 6) {
        ForEach(k.fields.indices, id: \.self) { i in RenderFormField(field: k.fields[i], ctx: ctx) }
        Button(ctx.resolveText(k.submitLabel)) {}.disabled(ctx.resolveBool(k.disabled))
      }
      .padding(4)
    }
  }

  /// **Write-back audit (Phase 667).** Every value-carrying arm below is one of two things,
  /// deliberately, and the distinction is the whole finding:
  ///
  /// * **Wired** — `.text` / `.number` (`StatefulTextField`) and `.checkbox`
  ///   (`StatefulToggle`) are live controls that commit through `stateKeyOf(value)` to
  ///   `FuaranHost.writeBack`.
  /// * **Inert by construction** — `.choice`, `.combobox`, `.date`, `.textArea`, `.range`,
  ///   `.rangedNumber` are `.disabled(true)` over a `.constant` binding, and `.segmentedChoice` /
  ///   `.dateRange` / `.tokens` / `.rating` / `.color` are plain `Text` and shapes. The user
  ///   cannot edit them at all, so there is no input to drop.
  ///
  /// That second group is a **render floor, not the Kotlin defect class**. The sibling host had
  /// live, editable controls whose `onValueChange` updated a local buffer and never reached the
  /// store — a user's typing vanishing silently. Nothing here does that: an arm either commits
  /// or refuses input up front. Wiring `writeBack` into a `.constant`/`.disabled` arm would be
  /// dead code that merely looked like a fix.
  ///
  /// Making these live is renderer feature work (real pickers, live slider thumbs), not a
  /// write-back gap, and it is deliberately not done here.
  ///
  /// **Forward-coupling:** a NEW value-carrying arm must either wire `stateKeyOf` +
  /// `writeBack` in the same change, or land `.disabled(true)` and join the list above. The
  /// tree is sealed, so the compiler forces the arm to EXIST — it cannot force it to WRITE.
  private struct RenderFormField: View {
    let field: FormField
    let ctx: BindingContext
    var body: some View {
      let label = ctx.resolveText(field.label) + (field.required ? " *" : "")
      switch field.kind {
      case .text(let value, _), .number(let value, _):
        // Write-back (Phase 541): a state-backed field edit writes through the
        // session's $state channel via the ambient action sink.
        StatefulTextField(label: label, initial: ctx.resolve(value), stateKey: stateKeyOf(value))
      case .choice(_, let value, _), .dateTime(let value, _, _, _, _, _):
        labelled(label) { TextField("", text: .constant(ctx.resolve(value))).disabled(true) }
      // §3.6.9 (Phase 1113) — the searchable form of `choice`, rendered on
      // `choice`'s own control because the two ARE the same value contract; a
      // document migrating between them changes its `$type` and nothing else.
      //
      // INERT BY CONSTRUCTION, and listed in the write-back audit above: the
      // control is `.disabled(true)` over a `.constant` binding, so a reader
      // cannot edit it and there is no input to drop. The typeahead popup, the
      // filtering and the six keystrokes are the RENDERER's affordance under
      // the affordance→op rule, and making this live is renderer feature work
      // (a real searchable picker), not a write-back gap.
      //
      // `allowFreeText` is SHOWN rather than enforced. §3.6.9 obligation 4 is
      // explicit that no static surface can enforce membership and that a host
      // MUST NOT claim it as if it could — a claim inert markup cannot keep is
      // worse than an honest absence.
      case .combobox(_, let value, let allowFreeText, _):
        labelled(label + (allowFreeText ? " (free text)" : "")) {
          TextField("", text: .constant(ctx.resolve(value))).disabled(true)
        }
      case .textArea(_, let value, _):
        labelled(label) {
          TextField("", text: .constant(ctx.resolve(value)), axis: .vertical).disabled(true)
        }
      case .checkbox(let value, _):
        StatefulToggle(label: label, initial: ctx.resolveBool(value), stateKey: stateKeyOf(value))
      // The switch affordance over the same boolean slot as `checkbox`. SwiftUI's Toggle
      // IS a switch on this platform, so the two share a control and differ only in the
      // vocabulary that selected them.
      case .toggle(let value, _):
        StatefulToggle(label: label, initial: ctx.resolveBool(value), stateKey: stateKeyOf(value))
      case .range(let value, let minV, let maxV, _, _):
        // 0.2.0 dual-thumb range — render floor shows the resolved pair over
        // its bounds; live thumbs are host work.
        let lo = minV ?? 0
        let hi = maxV ?? 100
        VStack(alignment: .leading, spacing: 1) {
          Text("\(label): \(ctx.resolve(value))").font(.caption)
          Slider(value: .constant(lo), in: lo...max(hi, lo + 1)).disabled(true)
        }
      case .rangedNumber(let value, let minV, let maxV, _, _):
        let lo = minV ?? 0
        let hi = maxV ?? 100
        VStack(alignment: .leading, spacing: 1) {
          Text("\(label): \(numberString(ctx.resolveFloat(value, lo)))").font(.caption)
          Slider(
            value: .constant(min(max(ctx.resolveFloat(value, lo), lo), hi)),
            in: lo...max(hi, lo + 1)
          ).disabled(true)
        }
      case .segmentedChoice(let options, _, let value, _):
        let selected = ctx.resolve(value)
        let opts = ctx.resolve(options).split(separator: ",").map {
          $0.trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }
        let shown = opts.isEmpty ? [selected.isEmpty ? "—" : selected] : opts
        VStack(alignment: .leading, spacing: 2) {
          Text(label).font(.caption).foregroundStyle(.secondary)
          HStack(spacing: 6) {
            ForEach(shown.indices, id: \.self) { i in
              Text(shown[i])
                .font(.caption)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                  shown[i] == selected ? Color.gray.opacity(0.2) : Color.gray.opacity(0.06)
                )
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
          }
        }
      case .dateTimeRange(let value, _, _, _, _, _):
        // 0.7.0 — the single-control date range. The structural intent that
        // transfers from the reference renderer is ONE pair with ONE write-back,
        // not two coordinated `date` fields — so this renders one labelled row
        // showing both ends over a separator, not a pair of independent
        // controls. (The reference's CSS-class contract does not transfer;
        // SwiftUI has no class vocabulary.) Inert like the other non-text
        // controls at this render floor; `BindingContext.flatten` supplies the
        // "from – to" form for a resolved static pair.
        labelled(label) {
          HStack(spacing: 4) {
            Text(ctx.resolve(value)).font(.caption)
          }
        }
      // §3.6.19 (Phase 1121) — SEVERAL values accumulated as chips. The list is
      // ORDERED and a host must not sort or de-duplicate it, so the chips are shown in
      // the order the resolved value carries them.
      //
      // INERT BY CONSTRUCTION: there is no entry field and no removal affordance, so
      // nothing a reader types can be dropped. `allowFreeText` is SHOWN rather than
      // enforced, on §3.6.9 obligation 4's reasoning — no static surface can enforce
      // membership, and a claim inert markup cannot keep is worse than an honest
      // absence. Note the polarity: it omits at `true` here, the OPPOSITE of
      // `combobox`, so the hint appears on the RESTING shape of this case.
      case .tokens(let value, _, let allowFreeText, _):
        let chips = ctx.resolve(value).split(separator: ",").map {
          $0.trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }
        let shown = chips.isEmpty ? ["—"] : chips
        VStack(alignment: .leading, spacing: 2) {
          Text(label + (allowFreeText ? " (free text)" : ""))
            .font(.caption).foregroundStyle(.secondary)
          HStack(spacing: 6) {
            ForEach(shown.indices, id: \.self) { i in
              Text(shown[i])
                .font(.caption)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.gray.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
          }
        }
      // §3.6.17 (Phase 1130) — a subjective score on a small ordinal scale. The score
      // is a float even where nothing can type a fraction, because the commonest rating
      // a reader sees is an AVERAGE arriving through a query — so the pips are filled
      // against the resolved value and the number is printed beside them rather than
      // rounded away.
      //
      // `allowHalf` is deliberately NOT read: it governs ENTRY, never display, and this
      // floor has no entry. Showing it would be a claim about a control that is not here.
      case .rating(let value, let maxV, _, _):
        let score = ctx.resolveFloat(value, 0)
        let positions = max(maxV, 1)
        VStack(alignment: .leading, spacing: 2) {
          Text(label).font(.caption).foregroundStyle(.secondary)
          HStack(spacing: 3) {
            ForEach(0..<positions, id: \.self) { i in
              Circle()
                .fill(Double(i) + 1 <= score ? Color.gray.opacity(0.65) : Color.gray.opacity(0.18))
                .frame(width: 8, height: 8)
            }
            Text("\(numberString(score)) / \(positions)")
              .font(.caption).foregroundStyle(.secondary)
          }
        }
      // §3.6.17 (Phase 1130) — the platform's own colour picker. This floor has no
      // picker to open, so it renders the one thing it can render faithfully: the
      // swatch the value names, beside the value itself. The value is `#rrggbb` and
      // case is PRESERVED rather than normalised, so the hex is printed as authored.
      case .color(let value, _):
        let hex = ctx.resolve(value)
        labelled(label) {
          HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3)
              .fill(swatch(hex))
              .frame(width: 14, height: 14)
              .overlay(
                RoundedRectangle(cornerRadius: 3).stroke(Color.gray.opacity(0.35), lineWidth: 1))
            Text(hex.isEmpty ? "—" : hex).font(.caption)
          }
        }
      case .slider(let maxV, let minV, _, _, let unit, let value):
        let lo = minV
        let hi = max(maxV, lo + 1)
        let current = min(max(ctx.resolveFloat(value, lo), lo), hi)
        let unitSuffix = unit.map { " \($0)" } ?? ""
        VStack(alignment: .leading, spacing: 1) {
          Text("\(label): \(numberString(current))\(unitSuffix)").font(.caption)
          Slider(value: .constant(current), in: lo...hi).disabled(true)
        }
      case .curve(let method, _, let value, let x, let y):
        let pts = ctx.resolve(value)
        labelled(label) {
          Text(
            "\(method.rawValue) (\(numberString(x.min))…\(numberString(x.max)) × \(numberString(y.min))…\(numberString(y.max))): \(pts.isEmpty ? "—" : pts)"
          ).font(.caption)
        }
      }
    }

    /// The colour a `#rgb` / `#rrggbb` value names, or a neutral placeholder where it
    /// names no literal colour. Reuses the drawing surface's parser and its honesty
    /// rule: inventing a colour for a value this surface cannot read would be a claim
    /// about the document rather than a rendering of it.
    private func swatch(_ value: String) -> Color {
      guard let rgb = parseDrawColour(value) else { return Color.gray.opacity(0.18) }
      return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    @ViewBuilder private func labelled(_ label: String, @ViewBuilder _ control: () -> some View)
      -> some View
    {
      VStack(alignment: .leading, spacing: 1) {
        Text(label).font(.caption).foregroundStyle(.secondary)
        control()
      }
    }
  }

  /// A text/number field with local edit state that writes back through the
  /// `$state.<key>` channel on change when the binding is a state slot and a live
  /// action sink is present (Phase 541). Inert when the sink is nil (static floor).
  private struct StatefulTextField: View {
    @Environment(\.fuaranActionSink) private var sink
    let label: String
    let stateKey: String?
    @State private var value: String

    init(label: String, initial: String, stateKey: String?) {
      self.label = label
      self.stateKey = stateKey
      _value = State(initialValue: initial)
    }

    var body: some View {
      VStack(alignment: .leading, spacing: 1) {
        Text(label).font(.caption).foregroundStyle(.secondary)
        TextField("", text: $value)
          .onChange(of: value) { newValue in
            if let key = stateKey { sink?.writeState(stateKey: key, value: .string(newValue)) }
          }
      }
    }
  }

  /// A checkbox with local state that writes back a boolean through the state
  /// channel on toggle.
  private struct StatefulToggle: View {
    @Environment(\.fuaranActionSink) private var sink
    let label: String
    let stateKey: String?
    @State private var on: Bool

    init(label: String, initial: Bool, stateKey: String?) {
      self.label = label
      self.stateKey = stateKey
      _on = State(initialValue: initial)
    }

    var body: some View {
      Toggle(isOn: $on) { Text(label) }
        .onChange(of: on) { newValue in
          if let key = stateKey { sink?.writeState(stateKey: key, value: .bool(newValue)) }
        }
    }
  }

  private struct RenderButton: View {
    // Interaction round-trip (Phase 541): dispatch onClick through the live host
    // when one is present; inert (the static-floor behaviour) when the sink is nil.
    @Environment(\.fuaranActionSink) private var sink
    @SwiftUI.FocusState private var isFocused: Bool
    let k: ButtonSpec
    let style: SemanticStyle
    let ctx: BindingContext
    var body: some View {
      let isDisabled = ctx.resolveBool(k.disabled)
      Button(ctx.resolveText(k.label)) { sink?.send(k.onClick) }
        .buttonStyle(
          FuaranSurfaceButtonStyle(style: style, isDisabled: isDisabled, isFocused: isFocused)
        )
        .focused($isFocused)
        .disabled(isDisabled)
    }
  }

  /// The upload floor: a labelled, disabled-aware button and NO file picker.
  ///
  /// Phase 1548 — the two declared ceilings reach the render as VALUE-FREE
  /// read-markers, never as numbers. `UploadCeilings.swift` carries the whole
  /// reasoning; the short form is that this arm opens no picker, so it enforces
  /// nothing, and a control captioned `max 5 MB` beside a button that admits no
  /// file at all would promise a bound that is not there. An upload declaring
  /// neither ceiling renders exactly as it did before this revision — the marker
  /// line is absent, not empty.
  private struct RenderFileUpload: View {
    let k: FileUploadSpec
    let ctx: BindingContext
    var body: some View {
      let markers = uploadCeilingMarkers(k)
      VStack(alignment: .leading, spacing: 1) {
        Button(ctx.resolveText(k.label)) {}.disabled(ctx.resolveBool(k.disabled))
        if let summary = markers.summary {
          Text(summary).font(.caption).foregroundStyle(.secondary)
        }
      }
    }
  }

  private struct RenderSelect: View {
    let k: SelectSpec
    let ctx: BindingContext
    var body: some View {
      let bound = k.multiple ? k.values : k.value
      let display: String = {
        let v = bound.map { ctx.resolve($0) } ?? ""
        if !v.isEmpty { return v }
        return k.placeholder.map { ctx.resolveText($0) } ?? ""
      }()
      let sections = selectOptionSections(
        items: ctx.resolveSelectOptions(k.source),
        groups: k.groups)
      VStack(alignment: .leading, spacing: 2) {
        Text(ctx.resolveText(k.label)).font(.caption).foregroundStyle(.secondary)
        TextField("", text: .constant(display)).disabled(true)
        if !k.groups.isEmpty && !sections.isEmpty {
          VStack(alignment: .leading, spacing: 2) {
            ForEach(sections.indices, id: \.self) { si in
              let section = sections[si]
              if let header = section.label {
                Text(header)
                  .font(.caption2)
                  .fontWeight(.semibold)
                  .foregroundStyle(.secondary)
                  .padding(.top, si == 0 ? 0 : 4)
              }
              ForEach(section.options.indices, id: \.self) { oi in
                Text(section.options[oi].label)
                  .font(.caption)
                  .padding(.leading, section.label == nil ? 0 : 8)
              }
            }
          }
          .padding(.top, 2)
        }
      }
    }
  }

  private struct RenderFilters: View {
    let items: [FilterSpec]
    let ctx: BindingContext
    var body: some View {
      VStack(alignment: .leading, spacing: 4) {
        ForEach(items.indices, id: \.self) { i in
          HStack(spacing: 4) {
            Text(ctx.resolveText(items[i].label) + ": ").font(.caption).foregroundStyle(.secondary)
            Text(items[i].name).font(.caption)
          }
        }
      }
    }
  }

  // ── Grid cells (Phase 752) ────────────────────────────────────────────────

  /// One grid cell: the column's kind decides the rendering, the row supplies
  /// the datum. An **exhaustive `switch` with no `default`**, so a new cell kind
  /// is a build error here rather than a silently blank cell.
  private struct RenderGridCell: View {
    @Environment(\.fuaranTones) private var tones
    let column: ColumnErased
    let row: JSON
    let ctx: BindingContext

    /// The column's own declarative `field` projection, formatted.
    private var value: String {
      guard let field = column.field else { return "" }
      return formatCellValue(projectRowFieldString(row, field), column.format)
    }

    var body: some View {
      switch column.kind {
      case .text, .numeric, .date:
        Text(value).font(.caption)
      case .editable:
        // Inert on this surface: the write-back seam is a separate concern
        // (the native-host write-back work), so the value shows but does not
        // commit. Rendering it as an editable-looking box would promise an
        // interaction that is not wired.
        Text(value).font(.caption).padding(.horizontal, 4).padding(.vertical, 1)
          .overlay(RoundedRectangle(cornerRadius: 3).stroke(.secondary.opacity(0.4)))
      case .checkbox:
        // The `get` accessor is a closure, so a decoded tree carries no state:
        // the box reads unchecked, matching the other hosts' decoded-path floor.
        Image(systemName: "square").font(.caption)
      case .button(let label):
        Button(ctx.resolveText(label)) {}.font(.caption).buttonStyle(.borderless)
      case .buttonGroup(let labels):
        HStack(spacing: 4) {
          ForEach(labels.indices, id: \.self) { i in
            Button(ctx.resolveText(labels[i])) {}.font(.caption).buttonStyle(.borderless)
          }
        }
      case .link:
        // `hrefFn` is a closure and never rides the wire, so the projected value
        // is shown link-styled without a destination — visible, not clickable.
        Text(value).font(.caption).underline().foregroundStyle(tones.brand.accent)
      case .pill:
        // The closure pill: its tone is `(row) -> ToneVariant`, which the wire
        // cannot carry, so every row takes the default tone. That flatness is
        // exactly the gap `TonedPill` closes.
        pillChip(label: value, swatch: tones.swatch(.default))
      case .tonedPill(let field, let map, let defaultTone):
        // Phase 750 — the declarative twin. Deliberately the SAME chip as the
        // closure `pill` arm above: the wire variant exists to make the tone
        // rule expressible, not to render differently.
        let lowered = tonedPillOf(row, field, map, defaultTone)
        pillChip(label: lowered.label, swatch: tones.swatch(lowered.tone))
      case .progress:
        // The fraction accessor is a closure; a decoded tree reads 0.
        ProgressView(value: 0).frame(width: 48)
      case .custom:
        Text("—").font(.caption).foregroundStyle(.secondary)
      }
    }

    private func pillChip(label: String, swatch: ToneSwatch) -> some View {
      Text(label)
        .font(.caption)
        .foregroundStyle(swatch.onContainer)
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .background(swatch.container)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
  }

  // ── Visualisation ─────────────────────────────────────────────────────────

  /// §3.6.24's marker, in this surface's idiom.
  ///
  /// The reference tiers emit a class a stylesheet keys a pointer cursor on.
  /// There is no class vocabulary here, so the marker is a faint row fill plus a
  /// whole-row hit region — the smallest honest way to say "this row can be
  /// activated" on a view tree.
  ///
  /// **No gesture is attached, deliberately.** The declared action is a closure
  /// the wire cannot carry, so there is nothing for a tap to invoke; §3.6.24
  /// admits exactly that ("the marker says the DOCUMENT declared a row action,
  /// not that a click will reach one in the tier you are looking at"). An
  /// unmarked row is left byte-identical to what it rendered before — the
  /// modifier applies nothing at all — so the marker's ABSENCE is as observable
  /// as its presence.
  private struct InteractiveRow: ViewModifier {
    let marked: Bool
    func body(content: Content) -> some View {
      if marked {
        content
          .contentShape(Rectangle())
          .background(Color.gray.opacity(0.08))
      } else {
        content
      }
    }
  }

  private struct RenderDataGrid: View {
    let k: GridSpec
    let nodeId: String
    let ctx: BindingContext

    /// §3.6.24 — one marker per RENDERED row. The arm asks the projection
    /// rather than reading `onRowClick` itself, so the static-mode rule (rule 2)
    /// cannot be lost by an edit here: on that leg every marker is `false` by
    /// construction and the modifier below is provably a no-op.
    private var interactivity: GridRowInteractivity {
      gridRowInteractivity(k, rows: ctx.rows(for: nodeId))
    }

    var body: some View {
      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 12) {
          ForEach(k.columns.indices, id: \.self) { i in
            Text(k.columns[i].label).font(.system(size: 12, weight: .semibold))
          }
        }
        Divider()
        if let staticRows = k.staticRows {
          ForEach(staticRows.rows.indices, id: \.self) { r in
            HStack(spacing: 12) {
              ForEach(staticRows.rows[r].indices, id: \.self) { ci in
                Text(ctx.resolveText(staticRows.rows[r][ci])).font(.caption)
              }
            }
            .modifier(InteractiveRow(marked: interactivity.markers[r]))
          }
        } else {
          // Phase 752 — data-bound rows, seeded by the host from the core's
          // resolved-rows hand-off. The three outcomes render differently ON
          // PURPOSE: an unresolved source is not an empty grid, and showing
          // "no data" for "not yet" is the failure this seam exists to prevent.
          switch ctx.rows(for: nodeId) {
          case .rows(let rows) where rows.isEmpty:
            Text("No rows").font(.caption2).foregroundStyle(.secondary)
          case .rows(let rows):
            ForEach(rows.indices, id: \.self) { r in
              HStack(spacing: 12) {
                ForEach(k.columns.indices, id: \.self) { ci in
                  RenderGridCell(column: k.columns[ci], row: rows[r], ctx: ctx)
                }
              }
              .modifier(InteractiveRow(marked: interactivity.markers[r]))
            }
          case .notResolved:
            Text("Loading…").font(.caption2).foregroundStyle(.secondary)
          case .noRowSource:
            Text("(no row source)").font(.caption2).foregroundStyle(.secondary)
          }
        }
      }
      .padding(4)
      .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.gray.opacity(0.3), lineWidth: 1))
    }
  }

  private struct RenderChart: View {
    let k: ChartSpec
    let ctx: BindingContext
    var body: some View {
      VStack(alignment: .leading, spacing: 2) {
        if let title = k.title {
          Text(ctx.resolveText(title)).font(.system(size: 14, weight: .semibold))
        }
        Text("\(k.kind.rawValue) chart · \(k.xField) × \(k.yFields.joined(separator: ","))")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      .padding(8)
      .background(Color.gray.opacity(0.06))
      .clipShape(RoundedRectangle(cornerRadius: 6))
    }
  }

  // ── Coverage-walk child extraction ────────────────────────────────────────

  /// Every embedded `Node` the floor can render, for the coverage walk to
  /// recurse into. An **exhaustive `switch` with no `default`** — a new kind
  /// that carries child nodes is a compile error until it is enumerated here, so
  /// the coverage walk can never silently miss a nested kind.
  public func fuaranCoverageChildren(_ node: Node) -> [Node] {
    switch node.kind {
    case .box(let k): return k.children
    case .splitPanel(let k): return k.children
    case .tabs(let k): return k.children
    case .stepper(let k): return k.children
    case .summaryList(let k): return k.children
    case .disclosure(let k): return k.children
    case .modal(let k): return k.children
    case .scrollArea(let k): return k.children
    case .errorBoundary(let k): return [k.child, k.fallback]
    case .switchKind(let k): return k.cases.map { $0.child } + [k.defaultChild]
    case .fragmentDecl(let k): return [k.body]
    case .fragmentRef(let k): return slotTrees(k.args)
    case .mount(let k): return slotTrees(k.inputs)
    // Leaf / non-child-bearing kinds.
    // `Tree` belongs HERE and not above: its rows are `TreeItem` records, not
    // `Node`s, so a tree carries no embedded node for the walk to recurse into
    // however deep the hierarchy goes. That is also why its nesting is bounded
    // on its own axis (§21.5) rather than by the node-depth counter.
    case .heading, .text, .markdown, .metric, .badge, .sparkline, .callout, .progress, .skeleton,
      .divider, .icon, .fact, .labelValueRow, .link, .image, .media, .embed, .tree, .list, .toast,
      .codeBlock, .math, .drawing, .form, .filters, .button, .fileUpload, .select, .dataGrid,
      .chart, .map, .custom:
      return []
    }
  }

  private func slotTrees(_ args: [FragmentArgEntry]) -> [Node] {
    args.compactMap { entry in
      if case .slot(let tree) = entry.arg { return tree }
      return nil
    }
  }

#endif
