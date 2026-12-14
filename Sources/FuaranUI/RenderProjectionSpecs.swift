// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Diametrical Ltd.
//
// The per-kind spec decode legs of the render projection, plus the node
// envelope and the `NodeKind` dispatch (including the legacy decode-upgrade
// tags folded onto their modern equivalents). Ported from the reference host.

import Foundation

extension Decode {
  // ── Display specs ──────────────────────────────────────────────────────────

  static func metricSpec(_ path: String, _ j: JSON) throws -> MetricSpec {
    let f = try object(path, j)
    if let v = f["tone"] { _ = try toneVariant("\(path).tone", v) }
    if let v = f["weight"] {
      let _: StyleWeight = try bareEnum("\(path).weight", v, "StyleWeight")
    }
    if let v = f["emphasis"] { _ = try emphasisEnum("\(path).emphasis", v) }
    var trendFormat: CellFormat? = nil
    if let v = f["trendFormat"] { trendFormat = try cellFormat("\(path).trendFormat", v) }
    var comparisons: [MetricComparison] = []
    if let v = f["comparisons"] {
      comparisons = try array("\(path).comparisons", v).enumerated()
        .map { try metricComparison("\(path).comparisons[\($0.0)]", $0.1) }
    }
    return MetricSpec(
      label: try reqTextSource(path, f, "label"),
      // 0.2.0 rename law — scalar displayed value ⇒ `value`; the retired
      // `source` spelling is a hard error, the web-prior `data` alias remains.
      value: try reqBindingSlotAliased(path, f, "value", ["data"], .float),
      format: try optCellFormatDefault(path, f, "format"),
      trend: try optBindingSlot(path, f, "trend", .float),
      trendFormat: trendFormat,
      trendPolarity: try optTrendPolarityDefault(path, f, "trendPolarity"),
      comparisons: comparisons,
      icon: try optString(path, f, "icon"),
      subtext: try optTextSource(path, f, "subtext"))
  }

  static func headingSpec(_ path: String, _ j: JSON) throws -> HeadingSpec {
    let f = try object(path, j)
    if let v = f["variant"] { _ = try legacyHeadingVariant("\(path).variant", v) }
    return HeadingSpec(
      level: try reqInt(path, f, "level"),
      text: try reqTextSource(path, f, "text"))
  }

  static func labelValueRowSpec(_ path: String, _ j: JSON) throws -> LabelValueRowSpec {
    let f = try object(path, j)
    if let v = f["emphasis"] { _ = try emphasisFlag("\(path).emphasis", v) }
    let labelV = try reqTextSource(path, f, "label")
    // 0.2.0 rename law — scalar displayed value ⇒ `value` (`data` alias kept).
    let valueV = try reqBindingSlotAliased(path, f, "value", ["data"], .float)
    let formatV = try optCellFormatDefault(path, f, "format")
    let helpV = try optTextSource(path, f, "help")
    return LabelValueRowSpec(
      format: formatV,
      label: labelV,
      value: valueV,
      help: helpV)
  }

  static func factSpec(_ path: String, _ j: JSON) throws -> FactSpec {
    let f = try object(path, j)
    if let v = f["emphasis"] { _ = try emphasisFlag("\(path).emphasis", v) }
    if let v = f["tone"] { _ = try toneVariant("\(path).tone", v) }
    let labelV = try reqTextSource(path, f, "label")
    let valueV = try reqTextSource(path, f, "value")
    let helpV = try optTextSource(path, f, "help")
    let iconV = try optString(path, f, "icon")
    let referenceV = try optString(path, f, "reference")
    return FactSpec(
      help: helpV,
      icon: iconV,
      label: labelV,
      value: valueV,
      reference: referenceV)
  }

  static func markdownSpec(_ path: String, _ j: JSON) throws -> MarkdownSpec {
    let f = try object(path, j)
    let citations = try markdownCitations(path, f["citations"])
    return MarkdownSpec(citations: citations, text: try reqTextSource(path, f, "text"))
  }

  static func badgeSpec(_ path: String, _ j: JSON) throws -> BadgeSpec {
    let f = try object(path, j)
    if let v = f["variant"] { _ = try legacyBadgeVariant("\(path).variant", v) }
    return BadgeSpec(label: try reqTextSource(path, f, "label"))
  }

  static func linkSpec(_ path: String, _ j: JSON) throws -> LinkSpec {
    let f = try object(path, j)
    // `protection` is an optional closed BARE enumeration — a plain string, no
    // `$type` on the wire — so an unknown case is UNKNOWN_DU_CASE at
    // `$.kind.protection`, with no `.$type` suffix (Phase 1073; the corpus
    // reject family pins exactly that path).
    let protection: LinkProtection? =
      try f["protection"].map { try bareEnum("\(path).protection", $0, "LinkProtection") }
    return LinkSpec(
      href: try reqBindingSlot(path, f, "href", .str),
      label: try reqTextSource(path, f, "label"),
      download: try optBool(path, f, "download") ?? false,
      rel: try optString(path, f, "rel"),
      target: try optString(path, f, "target"),
      protection: protection)
  }

  /// §3.6.4 — one `srcSet` entry. `width` is checked for the POSITIVE floor
  /// here, at decode, because the floor is a decode rule (a `0w` candidate is
  /// one a client can never select). The refusal names the entry by INDEX, so
  /// a corpus fixture that puts a well-formed entry first has to see the
  /// second identified.
  static func srcSetEntry(_ path: String, _ j: JSON) throws -> SrcSetEntry {
    let f = try object(path, j)
    let width = try reqInt(path, f, "width")
    guard width >= 1 else {
      throw wrongType("\(path).width", "a positive integer pixel width (>= 1)")
    }
    return SrcSetEntry(src: try reqBindingSlot(path, f, "src", .str), width: width)
  }

  static func imageSpec(_ path: String, _ j: JSON) throws -> ImageSpec {
    let f = try object(path, j)
    // §3.6.4 — absent MEANS the empty list. An explicit `null` is REFUSED
    // (`WRONG_TYPE` at `$.kind.srcSet`) rather than read as absence: absence
    // already has a spelling, and admitting a second would let two conformant
    // hosts emit different canonical bytes for one document. `array` refuses a
    // `.null` at exactly that path, so the refusal falls out of the reader
    // rather than needing a branch of its own. AUTHORED ORDER is preserved —
    // `map` over the parsed array, never a sort.
    var srcSet: [SrcSetEntry] = []
    if let v = f["srcSet"] {
      srcSet = try array("\(path).srcSet", v).enumerated()
        .map { try srcSetEntry("\(path).srcSet[\($0.0)]", $0.1) }
    }
    let altV = try reqTextSource(path, f, "alt")
    let srcV = try reqBindingSlot(path, f, "src", .str)
    let variantV: ImageVariant =
      try f["variant"].map { try bareEnum("\(path).variant", $0, "ImageVariant") } ?? .default
    // §3.6.2 — bare enums, so an unknown token reports at the FIELD's own
    // path with no `.$type` suffix (Phase 1073; `reject-unknown-image-aspect`
    // pins it). Absent decodes to the identity default, which is what makes a
    // pre-1077 document decode to today's behaviour.
    let fitV: ImageFit =
      try f["fit"].map { try bareEnum("\(path).fit", $0, "ImageFit") } ?? .natural
    let aspectRatioV: ImageAspect =
      try f["aspectRatio"].map {
        try bareEnum("\(path).aspectRatio", $0, "ImageAspect")
      } ?? .natural
    let loadingV: ImageLoading =
      try f["loading"].map { try bareEnum("\(path).loading", $0, "ImageLoading") }
      ?? .eager
    // §3.6.3 — a TextSource, so the enveloped `{"$type":"Literal","text":…}`
    // input canonicalises exactly as it does on `alt`.
    let captionV = try optTextSource(path, f, "caption")
    // §3.6.5 — a plain bool. A stringified boolean is REFUSED rather than
    // coerced: a truthiness rule would have to rule on `"false"` and `""` as
    // well, and two hosts ruling differently would disagree about whether a
    // document declares an affordance at all.
    let expandableV = try optBool(path, f, "expandable") ?? false
    return ImageSpec(
      alt: altV,
      src: srcV,
      variant: variantV,
      fit: fitV,
      aspectRatio: aspectRatioV,
      loading: loadingV,
      srcSet: srcSet,
      expandable: expandableV,
      caption: captionV)
  }

  /// §3.6.6 — the `MediaKind` variant, `$type`-discriminated at `kind.kind`.
  /// The set is CLOSED at `Video | Audio`, so an unknown case reports at
  /// `$.kind.kind.$type` — the `Binding` / `TextSource` position, not the
  /// bare-enum one (§6) — and admitting a third surface later is an ADDITION
  /// rather than a re-meaning of shipped bytes.
  static func mediaKind(_ path: String, _ j: JSON) throws -> MediaKind {
    let f = try object(path, j)
    switch try unionTag(path, try disc(path, f), MediaKindTag.self) {
    case .video:
      return .video(
        autoplay: try optBool(path, f, "autoplay") ?? false,
        poster: try optBindingSlot(path, f, "poster", .str))
    // No slot is read here, and that is the point: `Audio` declares none, so
    // an `"autoplay":true` riding an Audio payload has nowhere to land.
    case .audio:
      return .audio
    }
  }

  /// §3.6.6 (Phase 1110) — one `TrackEntry`, the strictest record on the wire.
  ///
  /// FOUR required members and one omitted-at-`false` slot, and the strictness
  /// is the contract rather than this host being fussy: a track with no
  /// language is one nothing downstream can route, and an unlabelled track is
  /// offered as its kind alone, so a reader choosing between a plain and a
  /// verbose captions cut is shown two identical choices.
  ///
  /// **The path carries the array index** (`$.kind.tracks[0].srcLang`), which is
  /// why this reader takes the already-indexed path from its caller rather than
  /// composing one: a document with four tracks must name the one at fault.
  ///
  /// `default` goes through the ordinary strict `bool` reader, so the
  /// stringified boolean is REFUSED rather than coerced. That is the position
  /// `reject-media-track-default-nonbool` pins — one level further in than
  /// `reject-media-autoplay-nonbool`, at exactly the place a host decoding array
  /// ELEMENTS with a looser walker than its records gets it wrong. This host was
  /// that host until this change: the whole slot was unmodelled, so both track
  /// reject vectors decoded happily.
  static func trackEntry(_ path: String, _ j: JSON) throws -> TrackEntry {
    let f = try object(path, j)
    return TrackEntry(
      kind: try bareEnum("\(path).kind", try req(path, f, "kind"), "TrackKind"),
      src: try reqBindingSlot(path, f, "src", .str),
      srcLang: try reqString(path, f, "srcLang"),
      label: try reqTextSource(path, f, "label"),
      isDefault: try optBool(path, f, "default") ?? false)
  }

  static func mediaSpec(_ path: String, _ j: JSON) throws -> MediaSpec {
    let f = try object(path, j)
    // §3.6.6 — absent MEANS the empty list, exactly as `ImageSpec.srcSet` does,
    // and AUTHORED ORDER is preserved: `map` over the parsed array, never a
    // sort. The re-sort is the failure this slot is most likely to attract,
    // because the neighbouring `srcSet` rule is its exact opposite.
    var tracks: [TrackEntry] = []
    if let v = f["tracks"] {
      tracks = try array("\(path).tracks", v).enumerated()
        .map { try trackEntry("\(path).tracks[\($0.0)]", $0.1) }
    }
    return MediaSpec(
      kind: try mediaKind("\(path).kind", try req(path, f, "kind")),
      // REQUIRED — a transport is never decorative, so there is no default to
      // fall back to (`reject-media-missing-label`, MISSING_FIELD at
      // `$.kind.label`).
      label: try reqTextSource(path, f, "label"),
      src: try reqBindingSlot(path, f, "src", .str),
      // Omitted at TRUE — the `Toast.dismissable` polarity.
      controls: try optBool(path, f, "controls") ?? true,
      loop: try optBool(path, f, "loop") ?? false,
      tracks: tracks,
      // An ORDINARY optional: absent means the document offers no transcript,
      // which is a different statement from offering an empty one.
      transcript: try optTextSource(path, f, "transcript"))
  }

  // ── Embed (§3.6.8) ─────────────────────────────────────────────────────────

  /// §3.6.8 (Phase 1111) — the sandboxed third-party embed.
  ///
  /// `EmbedPermission` is a BARE enum (§3.5), so an unrecognised token reports
  /// at the ELEMENT's own path with no `$type` suffix —
  /// `$.kind.permissions[0]`, which is what `reject-embed-unknown-permission`
  /// pins against the HTML token `"allow-top-navigation"` an author reaches for
  /// from memory.
  ///
  /// **A decoder MUST NOT silently drop an unrecognised permission.** That would
  /// turn a document asking for something this vocabulary has no name for into a
  /// document asking for LESS, which reads as success — the one failure mode a
  /// default-deny list makes tempting. A non-string element is `WRONG_TYPE` at
  /// the same path (`reject-embed-permission-nonstring`): a bare `true` is
  /// refused rather than read as a present-and-enabled flag, since a host that
  /// coerced it would have to invent WHICH permission it names.
  static func embedSpec(_ path: String, _ j: JSON) throws -> EmbedSpec {
    let f = try object(path, j)
    let src = try optBindingSlot(path, f, "src", .str)
    let srcDoc = try optString(path, f, "srcDoc")
    let title = try reqTextSource(path, f, "title")
    var permissions: [EmbedPermission] = []
    if let v = f["permissions"] {
      permissions = try array("\(path).permissions", v).enumerated()
        .map { try bareEnum("\(path).permissions[\($0.0)]", $0.1, "EmbedPermission") }
    }
    let aspectRatio: ImageAspect =
      try f["aspectRatio"].map { try bareEnum("\(path).aspectRatio", $0, "ImageAspect") }
      ?? .natural
    if src != nil && srcDoc != nil {
      throw wrongType(
        "\(path).srcDoc", "absent srcDoc when src is set (Embed takes exactly one of src or srcDoc)"
      )
    }
    if src == nil && srcDoc == nil {
      throw missing(path, "src")
    }
    if let doc = srcDoc, doc.unicodeScalars.count > WireLimits.maxStringLength {
      throw err(
        .limitExceeded, "\(path).srcDoc",
        "Embed.srcDoc exceeds maxStringLength (\(WireLimits.maxStringLength) code points)")
    }
    return EmbedSpec(
      src: src,
      title: title,
      permissions: permissions,
      aspectRatio: aspectRatio,
      srcDoc: srcDoc)
  }

  // ── Tree (§3.6.12) ─────────────────────────────────────────────────────────

  /// §3.6.12 / §21.5 (Phase 1120) — one `TreeItem`, and the format's first
  /// self-referential recursion.
  ///
  /// The §21.5 item budget is entered HERE, before the shape check, so a
  /// hierarchy past the bound is refused for being too deep rather than for
  /// whatever the over-deep value happens to look like — the `enterNode`
  /// ordering, applied to the axis that node counter structurally cannot see.
  ///
  /// `id` and `label` are required at every level, and the nested reject vector
  /// exists because a host whose child walker is looser than its root walker
  /// passes the two top-level ones. There is exactly one reader here and the
  /// recursion goes through it, so that divergence is unavailable.
  static func treeItem(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> TreeItem {
    try walk.enterItem(path)
    defer { walk.exitItem() }
    let f = try object(path, j)
    var children: [TreeItem] = []
    if let v = f["children"] {
      children = try array("\(path).children", v).enumerated()
        .map { try treeItem("\(path).children[\($0.0)]", $0.1, walk) }
    }
    return TreeItem(
      id: try reqString(path, f, "id"),
      label: try reqTextSource(path, f, "label"),
      icon: try optString(path, f, "icon"),
      children: children)
  }

  static func treeSpec(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> TreeSpec {
    let f = try object(path, j)
    let items = try array("\(path).items", try req(path, f, "items")).enumerated()
      .map { try treeItem("\(path).items[\($0.0)]", $0.1, walk) }
    return TreeSpec(
      items: items,
      // Both State slots are NAMES, never state. A host reads the value under
      // the named key; nothing about the reader's current expansion or
      // selection rides the wire.
      expandedStateKey: try optString(path, f, "expandedStateKey"),
      selectionStateKey: try optString(path, f, "selectionStateKey"),
      onSelect: optClosure(f, "onSelect"))
  }

  static func listSpec(_ path: String, _ j: JSON) throws -> ListSpec {
    let f = try object(path, j)
    let items = try array("\(path).items", try req(path, f, "items")).enumerated()
      .map { try textSource("\(path).items[\($0.0)]", $0.1) }
    return ListSpec(items: items, ordered: try optBool(path, f, "ordered") ?? false)
  }

  static func toastSpec(_ path: String, _ j: JSON) throws -> ToastSpec {
    let f = try object(path, j)
    if let v = f["tone"] { _ = try toneVariant("\(path).tone", v) }
    let messageV = try reqTextSource(path, f, "message")
    let openV = try reqBindingSlot(path, f, "open", .bool)
    let dismissableV = try optBool(path, f, "dismissable") ?? true
    return ToastSpec(
      dismissable: dismissableV,
      message: messageV,
      open: openV)
  }

  static func codeBlockSpec(_ path: String, _ j: JSON) throws -> CodeBlockSpec {
    let f = try object(path, j)
    let lines =
      try f["highlightLines"].map {
        try array("\(path).highlightLines", $0).enumerated()
          .map { try int("\(path).highlightLines[\($0.0)]", $0.1) }
      } ?? []
    let codeV = try reqString(path, f, "code")
    let languageV = try reqString(path, f, "language")
    let lineNumbersV = try optBool(path, f, "lineNumbers") ?? false
    let copyableV = try optBool(path, f, "copyable") ?? true
    return CodeBlockSpec(
      code: codeV,
      copyable: copyableV,
      highlightLines: lines,
      language: languageV,
      lineNumbers: lineNumbersV)
  }

  static func mathSpec(_ path: String, _ j: JSON) throws -> MathSpec {
    let f = try object(path, j)
    return MathSpec(
      source: try reqString(path, f, "source"),
      display: try bareEnum("\(path).display", try req(path, f, "display"), "MathDisplay"))
  }

  static func sparklineSpec(_ path: String, _ j: JSON) throws -> SparklineSpec {
    let f = try object(path, j)
    // Field alias: data → source.
    return SparklineSpec(source: try reqBindingSlotAliased(path, f, "source", ["data"], .floatSeq))
  }

  static func skeletonSpec(_ path: String, _ j: JSON) throws -> SkeletonSpec {
    let f = try object(path, j)
    // §21.9 (Phase 1666) — `rows` names a number of placeholder rows a renderer
    // EMITS, so the document gives its reader no size signal at all and this
    // bound is the only thing between a handful of bytes and the expansion.
    //
    // `reqInt` DECIDES FIRST, and that ordering is the whole of what keeps the
    // two rules apart: §7.1 governs what the slot can HOLD, so a fraction, a
    // non-finite or an out-of-32-bit value stays a WRONG_TYPE and is never a
    // limit breach; this then refuses a value the slot CAN hold, for the work it
    // names. Answering WRONG_TYPE at `2147483647` would be the same misreading
    // that refuses the at-the-bound document every host must accept.
    //
    // UPPER bound only. A negative count expands nothing, so reporting it here
    // would send an author to come back under a ceiling when what they wrote
    // cannot be drawn at all — an authoring defect, and this decode-only
    // projection carries no pre-emit validator.
    let rows = try reqInt(path, f, "rows")
    if rows > WireLimits.maxSkeletonRows {
      throw err(
        .limitExceeded, "\(path).rows",
        "skeleton rows \(rows), above the \(WireLimits.maxSkeletonRows) one Skeleton may name "
          + "(WIRE_FORMAT.md §21.9)")
    }
    return SkeletonSpec(rows: rows)
  }

  static func calloutSpec(_ path: String, _ j: JSON) throws -> CalloutSpec {
    let f = try object(path, j)
    if let v = f["tone"] { _ = try toneVariant("\(path).tone", v) }
    return CalloutSpec(
      body: try reqTextSource(path, f, "body"),
      dismissable: try optBool(path, f, "dismissable") ?? false,
      heading: try optTextSourceAliased(path, f, "heading", ["title"]),
      icon: try optString(path, f, "icon"))
  }

  static func progressSpec(_ path: String, _ j: JSON) throws -> ProgressSpec {
    let f = try object(path, j)
    if let v = f["tone"] { _ = try toneVariant("\(path).tone", v) }
    return ProgressSpec(
      fraction: try reqBindingSlot(path, f, "fraction", .float),
      indeterminate: try optBool(path, f, "indeterminate") ?? false,
      label: try optTextSource(path, f, "label"),
      caveat: try optTextSource(path, f, "caveat"))
  }

  // ── Drawing ────────────────────────────────────────────────────────────────

  static func viewBox(_ path: String, _ j: JSON) throws -> ViewBox {
    let f = try object(path, j)
    return ViewBox(
      minX: try reqFloat(path, f, "minX"), minY: try reqFloat(path, f, "minY"),
      width: try reqFloat(path, f, "width"), height: try reqFloat(path, f, "height"))
  }

  static func drawPoint(_ path: String, _ j: JSON) throws -> DrawPoint {
    let f = try object(path, j)
    return DrawPoint(x: try reqFloat(path, f, "x"), y: try reqFloat(path, f, "y"))
  }

  static func reqPoint(_ path: String, _ f: [String: JSON], _ key: String) throws -> DrawPoint {
    try drawPoint("\(path).\(key)", try req(path, f, key))
  }

  static func pointList(_ path: String, _ f: [String: JSON]) throws -> [DrawPoint] {
    try array("\(path).points", try req(path, f, "points")).enumerated()
      .map { try drawPoint("\(path).points[\($0.0)]", $0.1) }
  }

  static func drawStyle(_ path: String, _ j: JSON) throws -> DrawStyle {
    let f = try object(path, j)
    var textAnchor: TextAnchor? = nil
    if let v = f["textAnchor"] { textAnchor = try bareEnum("\(path).textAnchor", v, "TextAnchor") }
    var emphasis: Emphasis? = nil
    if let v = f["emphasis"] { emphasis = try emphasisEnum("\(path).emphasis", v) }
    return DrawStyle(
      fill: try optBindingSlot(path, f, "fill", .str),
      stroke: try optBindingSlot(path, f, "stroke", .str),
      strokeWidth: try optBindingSlot(path, f, "strokeWidth", .float),
      opacity: try optBindingSlot(path, f, "opacity", .float),
      textAnchor: textAnchor,
      fontSize: try optFloat(path, f, "fontSize"),
      emphasis: emphasis,
      fontFamily: try optString(path, f, "fontFamily"),
      // Phase 642 — keyed mark identity; omitted-when-None.
      markId: try optString(path, f, "markId"),
      // Label rotation (degrees, clockwise) and the per-mark hover readout. Both
      // omitted-when-None on the wire; both taken as-authored — the projection
      // re-rounds neither, so a decoded drawing carries exactly the numbers the
      // emitter wrote.
      rotation: try optFloat(path, f, "rotation"),
      tip: try optTextSource(path, f, "tip"))
  }

  static func styleOrDefault(_ path: String, _ f: [String: JSON]) throws -> DrawStyle {
    guard let v = f["style"] else { return .empty }
    return try drawStyle("\(path).style", v)
  }

  static func curveCommand(_ path: String, _ j: JSON) throws -> CurveCommand {
    let f = try object(path, j)
    switch try unionTag(path, try disc(path, f), CurveCommandTag.self) {
    case .moveTo: return .moveTo(try reqPoint(path, f, "to"))
    case .lineTo: return .lineTo(try reqPoint(path, f, "to"))
    case .cubicTo:
      return .cubicTo(
        control1: try reqPoint(path, f, "control1"),
        control2: try reqPoint(path, f, "control2"), to: try reqPoint(path, f, "to"))
    case .quadraticTo:
      return .quadraticTo(
        control: try reqPoint(path, f, "control"), to: try reqPoint(path, f, "to"))
    case .close: return .close
    }
  }

  static func shape(_ path: String, _ j: JSON, depth: Int = 0) throws -> Shape {
    guard depth < WireLimits.maxNodeDepth else {
      throw err(
        .limitExceeded, path,
        "shape group nesting deeper than the wire limit maxNodeDepth = \(WireLimits.maxNodeDepth)")
    }
    let f = try object(path, j)
    let style = try styleOrDefault(path, f)
    switch try unionTag(path, try disc(path, f), ShapeTag.self) {
    case .group:
      let children = try array("\(path).children", try req(path, f, "children")).enumerated()
        .map { try shape("\(path).children[\($0.0)]", $0.1, depth: depth + 1) }
      return .group(children: children, style: style)
    case .rectangle:
      return .rectangle(
        x: try reqFloat(path, f, "x"), y: try reqFloat(path, f, "y"),
        width: try reqFloat(path, f, "width"), height: try reqFloat(path, f, "height"),
        cornerRadius: try optFloat(path, f, "cornerRadius"), style: style)
    case .line:
      return .line(
        x1: try reqFloat(path, f, "x1"), y1: try reqFloat(path, f, "y1"),
        x2: try reqFloat(path, f, "x2"), y2: try reqFloat(path, f, "y2"), style: style)
    case .polyline: return .polyline(points: try pointList(path, f), style: style)
    case .polygon: return .polygon(points: try pointList(path, f), style: style)
    case .curve:
      let commands = try array("\(path).commands", try req(path, f, "commands")).enumerated()
        .map { try curveCommand("\(path).commands[\($0.0)]", $0.1) }
      return .curve(commands: commands, style: style)
    case .circle:
      return .circle(
        cx: try reqFloat(path, f, "cx"), cy: try reqFloat(path, f, "cy"),
        r: try reqFloat(path, f, "r"), style: style)
    case .ellipse:
      return .ellipse(
        cx: try reqFloat(path, f, "cx"), cy: try reqFloat(path, f, "cy"),
        rx: try reqFloat(path, f, "rx"), ry: try reqFloat(path, f, "ry"), style: style)
    case .label:
      return .label(
        x: try reqFloat(path, f, "x"), y: try reqFloat(path, f, "y"),
        text: try reqTextSource(path, f, "text"), style: style)
    }
  }

  static func drawingSpec(_ path: String, _ j: JSON) throws -> DrawingSpec {
    let f = try object(path, j)
    let shapes = try array("\(path).shapes", try req(path, f, "shapes")).enumerated()
      .map { try shape("\(path).shapes[\($0.0)]", $0.1) }
    let style = try drawStyle("\(path).style", try req(path, f, "style"))
    let vb = try viewBox("\(path).viewBox", try req(path, f, "viewBox"))
    let title = try optTextSource(path, f, "title")
    let desc = try optTextSource(path, f, "description")
    let handles = try drawingHandles("\(path).handles", f["handles"])
    let manip = try f["manipulation"].map { try drawingManipulation("\(path).manipulation", $0) }
    try checkDrawingCrossSlot(path, handles: handles, manipulation: manip)
    return DrawingSpec(
      viewBox: vb,
      shapes: shapes,
      style: style,
      title: title,
      description: desc,
      handles: handles,
      manipulation: manip)
  }

  // ── Input specs ────────────────────────────────────────────────────────────

  /// Phase 596 — the auto-bind context for a control's ABSENT `value` slot. One
  /// rule across the whole control vocabulary: every control may omit `value`;
  /// a filter chip auto-binds `Filter(name)` (0.2.0) and a form field
  /// auto-binds `State(field id)` with the slot's typed placeholder as the
  /// State default (0.2.1).
  enum ControlAutoBind {
    case filterChip(String)
    case formFieldId(String)

    func autoBinding(_ placeholder: StaticValue) -> Binding {
      switch self {
      case .filterChip(let name): return .filter(name: name, defaultValue: nil)
      case .formFieldId(let id): return .state(key: id, defaultValue: placeholder)
      }
    }
  }

  /// The typed placeholders for the 0.2.1 form-field auto-bind, pinned by the
  /// reference implementations: empty string / `0` / `false` / null-choice /
  /// `{min 0, max 0}` / ISO-empty date.
  enum ControlValueDefaults {
    static let text = StaticValue.ast(.string(""))
    static let number = StaticValue.ast(.number(0))
    static let checkbox = StaticValue.ast(.bool(false))
    static let choice = StaticValue.stringOpt(nil)
    static let range = StaticValue.floatPair(0.0, 0.0)
    static let dateTime = StaticValue.ast(.string(""))
    /// ISO-empty both ends — the pair analogue of `dateTime`'s "" placeholder.
    static let dateTimeRange = StaticValue.stringPair("", "")
    /// Phase 1121 — the EMPTY LIST. The token list is ordered and the order is
    /// the reader's, so an auto-bound token field starts with no chips rather
    /// than with a placeholder one.
    static let tokens = StaticValue.stringList([])
    /// Phase 1130 — `Rating` shares `Number`'s zero placeholder: an auto-bound
    /// rating starts unrated.
    static let rating = StaticValue.ast(.number(0))
    /// Phase 1130 — the unset swatch. A native colour input substitutes its own
    /// default when handed nothing, and `#000000` is that default's wire
    /// spelling — the one `#rrggbb` form the control can hold.
    static let color = StaticValue.ast(.string("#000000"))
  }

  /// Phase 1811 — the `variant` of a `DateTime` / `DateTimeRange` field, read
  /// through the §16 `Time` / `TimeRange` alias rule. Under the canonical tag (or
  /// the pre-rename alias) `variant` is required as it always was. Under the
  /// time-alias tag the alias SUPPLIES `Time` when the member is absent, and an
  /// explicit member beside it must agree — a `$type` of `Time` carrying
  /// `variant: "Date"` is refused as ambiguous rather than resolved to either.
  static func temporalVariant(
    _ path: String, _ f: [String: JSON], _ tag: String, _ timeAlias: String
  ) throws -> DateTimeVariant {
    if tag != timeAlias {
      return try bareEnum("\(path).variant", try req(path, f, "variant"), "DateTimeVariant")
    }
    guard let v = f["variant"] else { return .time }
    let variant: DateTimeVariant = try bareEnum("\(path).variant", v, "DateTimeVariant")
    guard variant == .time else {
      throw Decode.wrongType(
        "\(path).variant",
        "the variant Time, or no variant at all — a $type of \(timeAlias) already fixes the "
          + "variant to Time, and a different one beside it is ambiguous")
    }
    return .time
  }

  static func formFieldKind(
    _ autoBind: ControlAutoBind, _ path: String, _ j: JSON
  ) throws -> FormFieldKind {
    let f = try object(path, j)
    // Phase 2177 — ONE change-handler name on every case, `Checkbox` and `Toggle`
    // included. The retired `onToggle` spelling is a member those cases do not
    // declare, so it is tolerated and ignored like any other: the field decodes
    // handler-free (the write-back default), never with a handler. The public
    // payload label stays `onToggle` (the `Dialect.swift` entry says why).
    let onChange = optClosure(f, "onChange")
    // Value slot: present ⇒ typed decode; absent ⇒ the context's auto-binding —
    // Filter(name) on a chip, State(field id, typed placeholder) on a form
    // field (Phase 596).
    func valueOr(_ slot: StaticSlot, _ placeholder: StaticValue) throws -> Binding {
      guard let v = f["value"] else { return autoBind.autoBinding(placeholder) }
      return try bindingSlot("\(path).value", v, slot)
    }
    let tag = try disc(path, f)
    // §16 (Phase 1811): `Date` and `Time` read as `DateTime`, `DateRange` and
    // `TimeRange` as `DateTimeRange`; `temporalVariant` reads the raw tag.
    let temporalAliases: [String: FormFieldKindTag] = [
      "Date": .dateTime, "DateRange": .dateTimeRange, "Time": .dateTime,
      "TimeRange": .dateTimeRange,
    ]
    switch try unionTag(path, tag, FormFieldKindTag.self, aliases: temporalAliases) {
    case .text:
      return .text(value: try valueOr(.str, ControlValueDefaults.text), onChange: onChange)
    case .number:
      return .number(value: try valueOr(.float, ControlValueDefaults.number), onChange: onChange)
    case .checkbox:
      return .checkbox(
        value: try valueOr(.bool, ControlValueDefaults.checkbox), onToggle: onChange)
    // The switch affordance beside a Checkbox: the same boolean slot, a different control.
    case .toggle:
      return .toggle(
        value: try valueOr(.bool, ControlValueDefaults.checkbox), onToggle: onChange)
    case .choice:
      return .choice(
        options: try reqBindingSlot(path, f, "options", .options),
        value: try valueOr(.stringOpt, ControlValueDefaults.choice), onChange: onChange)
    // §3.6.9 (Phase 1113) — the searchable form of `Choice`, and its value
    // contract is `Choice`'s BY THE SPECIFICATION rather than by convenience:
    // `valueOr(.stringOpt, …)` is the same call one arm up, so a document
    // migrating between the two changes its `$type` and nothing else.
    case .combobox:
      return .combobox(
        // The case's ONLY required member — a combobox with no option source is
        // not a control. A `Query` binding here IS the async suggestion feed;
        // the slot reader is the ordinary one and needs no async vocabulary.
        options: try reqBindingSlot(path, f, "options", .options),
        value: try valueOr(.stringOpt, ControlValueDefaults.choice),
        // Omitted at `false`, and read through the STRICT bool reader:
        // `reject-combobox-allowfreetext-nonbool` refuses a string rather than
        // coercing it, because the slot decides whether off-list values are
        // admitted and a truthiness rule would widen the field on `"no"` and
        // `"false"` alike.
        allowFreeText: try optBool(path, f, "allowFreeText") ?? false,
        onChange: onChange)
    // 0.2.0 — the dual-thumb numeric range (absorbed the retired RangeFilter).
    // The canonical Static pair rides as the BARE `{min, max}` object (no
    // `$type`) — accept it before the generic binding dispatch.
    case .range:
      let value: Binding
      if case .object(let pf)? = f["value"], pf["$type"] == nil, pf["min"] != nil,
        pf["max"] != nil
      {
        value = .staticValue(try StaticSlot.floatPair.parse("\(path).value", .object(pf)))
      } else {
        value = try valueOr(.floatPair, ControlValueDefaults.range)
      }
      return .range(
        value: value, min: try optFloat(path, f, "min"), max: try optFloat(path, f, "max"),
        step: try optFloat(path, f, "step"), onChange: onChange)
    case .rangedNumber:
      return .rangedNumber(
        value: try valueOr(.float, ControlValueDefaults.number),
        min: try optFloat(path, f, "min"),
        max: try optFloat(path, f, "max"), step: try optFloat(path, f, "step"),
        onChange: onChange)
    case .segmentedChoice:
      // Lenient omitted-when-default (§3.6): absent restores the language
      // default `Horizontal` (decode-optional).
      let orient: Orientation
      if let v = f["orientation"] {
        orient = try orientation("\(path).orientation", v)
      } else {
        orient = .horizontal
      }
      return .segmentedChoice(
        options: try reqBindingSlot(path, f, "options", .options),
        orientation: orient,
        value: try valueOr(.stringOpt, ControlValueDefaults.choice), onChange: onChange)
    case .textArea:
      return .textArea(
        rows: try reqInt(path, f, "rows"),
        value: try valueOr(.str, ControlValueDefaults.text),
        onChange: onChange)
    // Phase 1811 — `DateTime` is canonical. `Date` is the pre-rename spelling, kept
    // as a §16 lenient alias by the reference host's D8 ruling; `Time` is the
    // invented spelling the rename exists to make findable — a
    // `DateTime{variant:"Time"}` reached for by intent, so the alias SUPPLIES the
    // variant when absent and REFUSES a disagreeing one beside it.
    case .dateTime:
      return .dateTime(
        value: try valueOr(.str, ControlValueDefaults.dateTime),
        variant: try temporalVariant(path, f, tag, "Time"),
        min: try optString(path, f, "min"), max: try optString(path, f, "max"),
        step: try optFloat(path, f, "step"), onChange: onChange)
    // Phase 1811 — `DateTimeRange` is canonical; `DateRange` (pre-rename) and
    // `TimeRange` (invented, fixes `variant` to `Time`) are its §16 lenient aliases
    // on exactly the `DateTime` rule above.
    case .dateTimeRange:
      // The canonical Static pair rides as the BARE `{from, to}` object (no
      // `$type`) — accept it before the generic binding dispatch, exactly as
      // `Range` does above. The `valueOr` fallback carries both lenient forms
      // (bare two-element array, and the explicit `Static` envelope).
      let value: Binding
      if case .object(let pf)? = f["value"], pf["$type"] == nil, pf["from"] != nil,
        pf["to"] != nil
      {
        value = .staticValue(try StaticSlot.stringPair.parse("\(path).value", .object(pf)))
      } else {
        value = try valueOr(.stringPair, ControlValueDefaults.dateTimeRange)
      }
      return .dateTimeRange(
        value: value,
        variant: try temporalVariant(path, f, tag, "TimeRange"),
        min: try optString(path, f, "min"), max: try optString(path, f, "max"),
        step: try optFloat(path, f, "step"), onChange: onChange)
    // Phase 1121 — every member OPTIONAL, and `allowFreeText` omits at TRUE.
    // The one decode refusal is the control that CANNOT EXIST: free text denied
    // and no suggestion source, so no gesture could ever put a token in. It is
    // refused at `allowFreeText` rather than at `suggestions`, because the
    // member that was WRITTEN is the one naming the impossible state — an
    // absent `suggestions` is the ordinary open token box.
    case .tokens:
      let suggestions = try optBindingSlot(path, f, "suggestions", .options)
      let allowFreeText = try optBool(path, f, "allowFreeText") ?? true
      if !allowFreeText && suggestions == nil {
        throw wrongType(
          "\(path).allowFreeText",
          "a Tokens field admitting no free text to declare a suggestion source — with neither, "
            + "no gesture could ever put a token into it")
      }
      return .tokens(
        value: try valueOr(.stringList, ControlValueDefaults.tokens),
        suggestions: suggestions, allowFreeText: allowFreeText, onChange: onChange)
    // Phase 1130 — `max` IS the scale, so it is required and a value below 1 is
    // refused rather than clamped. Note the asymmetry the corpus pins: the
    // SCALE is refused here and the VALUE is not, because a bound value is
    // invisible to a decoder and a rule enforced only on literals would be two
    // rules wearing one name.
    case .rating:
      let scale = try reqInt(path, f, "max")
      if scale < 1 {
        throw wrongType(
          "\(path).max",
          "a rating scale of at least 1 — a scale with no positions has nothing to draw and no "
            + "keystroke that could change anything")
      }
      return .rating(
        value: try valueOr(.float, ControlValueDefaults.rating), max: scale,
        // Governs ENTRY granularity, never display: a host must not quantise a
        // resolved value to it.
        allowHalf: try optBool(path, f, "allowHalf") ?? false, onChange: onChange)
    // Phase 1130 — only the STATIC case is judged here, and the split is
    // recorded rather than hidden: a state / query / selection binding carries
    // its text from outside the document, where a decoder cannot see it.
    case .color:
      let value = try valueOr(.str, ControlValueDefaults.color)
      if case .staticValue(.ast(.string(let literal))) = value, !isHexColour(literal) {
        throw wrongType(
          "\(path).value",
          "a `#rrggbb` colour — the one shape a native colour input can hold, so a literal "
            + "outside it names a colour this control could never carry")
      }
      return .color(value: value, onChange: onChange)
    case .slider:
      let min = try reqFloat(path, f, "min")
      guard min.isFinite else {
        throw wrongType("\(path).min", "a finite slider minimum bound")
      }
      let max = try reqFloat(path, f, "max")
      guard max.isFinite else {
        throw wrongType("\(path).max", "a finite slider maximum bound")
      }
      guard min < max else {
        throw wrongType(path, "slider min (\(min)) strictly less than max (\(max))")
      }
      let step = try optFloat(path, f, "step")
      if let step, !step.isFinite || step <= 0 {
        throw wrongType("\(path).step", "a finite strictly-positive slider step (> 0)")
      }
      return .slider(
        max: max,
        min: min,
        onChange: onChange,
        step: step,
        unit: try optString(path, f, "unit"),
        value: try valueOr(.float, ControlValueDefaults.number))
    case .curve:
      let method: CurveMethod
      if let m = f["method"] {
        method = try bareEnum("\(path).method", m, "CurveMethod")
      } else {
        method = .linear
      }
      let x = try curveScale("\(path).x", try req(path, f, "x"))
      let y = try curveScale("\(path).y", try req(path, f, "y"))
      let seeded = StaticValue.ast(
        .array([.array([.number(x.min), .number(y.min)]), .array([.number(x.max), .number(y.max)])]))
      let value = try valueOr(.untyped, seeded)
      if case .staticValue(.ast(let rawKnots)) = value {
        try validateCurveKnots("\(path).value", rawKnots)
      }
      return .curve(method: method, onChange: onChange, value: value, x: x, y: y)
    }
  }

  /// `#rrggbb` — six hexadecimal digits after a `#`, either case (§3.6.17).
  /// Deliberately narrower than CSS: it is the one shape a native colour input
  /// can hold or return, so `#fff`, `rebeccapurple`, `rgb(0 0 0)` and an alpha
  /// channel all name a colour this control could never carry.
  static func isHexColour(_ s: String) -> Bool {
    let u = Array(s.utf8)
    return u.count == 7 && u[0] == UInt8(ascii: "#")
      && u[1...].allSatisfy {
        ($0 >= 48 && $0 <= 57) || ($0 >= 65 && $0 <= 70) || ($0 >= 97 && $0 <= 102)
      }
  }

  /// The cross-field operand: an operator plus a `Binding` to compare against.
  static func compareRule(_ path: String, _ j: JSON) throws -> CompareRule {
    let f = try object(path, j)
    let opV: CompareOp = try bareEnum("\(path).op", try req(path, f, "op"), "CompareOp")
    let againstV = try reqBinding(path, f, "against")
    return CompareRule(
      against: againstV,
      op: opV)
  }

  /// A field's declared constraint. Every slot is optional structurally, and
  /// two shapes are refused here as POLICY (mirroring the reference host):
  ///
  /// - a rule with every constraint slot absent. A rule that constrains nothing
  ///   is a defect, not a no-op: it decodes, validates and renders while
  ///   declaring nothing — the fake-affordance shape the near-miss set also
  ///   forecloses, arriving through an empty object instead of a wrong key.
  ///   `message` alone does not rescue it: the message is the prose shown when
  ///   some OTHER slot is unmet.
  /// - `minLength` above `maxLength`. An inverted bound admits no value at all,
  ///   so the field could never be submitted and the form is dead on arrival.
  ///
  /// Neither is a shape — both are relations BETWEEN slots — which is why they
  /// live here rather than in the structural layer.
  static func fieldRule(_ path: String, _ j: JSON) throws -> FieldRule {
    let f = try object(path, j)
    var format: TextFormat? = nil
    if let v = f["format"] { format = try bareEnum("\(path).format", v, "TextFormat") }
    let pattern = try optString(path, f, "pattern")
    let minLength = try optInt(path, f, "minLength")
    let maxLength = try optInt(path, f, "maxLength")
    var compare: CompareRule? = nil
    if let v = f["compare"] { compare = try compareRule("\(path).compare", v) }
    let message = try optTextSource(path, f, "message")

    if format == nil && pattern == nil && minLength == nil && maxLength == nil && compare == nil {
      throw err(
        .wrongType, path,
        "a rule that constrains nothing is a defect, not a no-op — declare at least one of "
          + "format / pattern / minLength / maxLength / compare, or omit 'rule' entirely")
    }
    if let lo = minLength, let hi = maxLength, lo > hi {
      throw err(
        .wrongType, path,
        "minLength \(lo) is above maxLength \(hi) — an inverted length bound admits no value "
          + "at all, so the field could never be submitted")
    }
    return FieldRule(
      compare: compare, format: format, maxLength: maxLength, message: message,
      minLength: minLength, pattern: pattern)
  }

  static func formField(_ path: String, _ j: JSON) throws -> FormField {
    let f = try object(path, j)
    // The near-miss check runs BEFORE the rule decode, so a field carrying both
    // `validation` and a well-formed `rule` still names the ignored key rather
    // than passing silently.
    try refuseNearMiss(
      path, f,
      [("validation", "rule"), ("constraints", "rule"), ("validate", "rule")])
    // Field alias: name → id. Id decodes first so the form context's auto-bind
    // can use it (Phase 596).
    let id = try reqStringAliased(path, f, "id", ["name"])
    var rule: FieldRule? = nil
    if let v = f["rule"] { rule = try fieldRule("\(path).rule", v) }
    return FormField(
      id: id,
      kind: try formFieldKind(.formFieldId(id), "\(path).kind", try req(path, f, "kind")),
      label: try reqTextSource(path, f, "label"),
      required: try optBool(path, f, "required") ?? false,
      help: try optTextSource(path, f, "help"),
      rule: rule,
      affordance: try f["affordance"].map { try affordance("\(path).affordance", $0, set: true) })
  }

  static func formSpec(_ path: String, _ j: JSON) throws -> FormSpec {
    let f = try object(path, j)
    let fields = try array("\(path).fields", try req(path, f, "fields")).enumerated()
      .map { try formField("\(path).fields[\($0.0)]", $0.1) }
    return FormSpec(
      fields: fields,
      onSubmit: try reqAction(path, f, "onSubmit"),
      submitLabel: try reqTextSource(path, f, "submitLabel"),
      disabled: try optBindingSlot(path, f, "disabled", .bool))
  }

  static func filterSpec(_ path: String, _ j: JSON) throws -> FilterSpec {
    let f = try object(path, j)
    // 0.2.0 filters-unification: the chip's control is an ordinary
    // FormFieldKind; its absent `value` auto-binds Filter(name). Name decodes
    // first so the synthesis can use it.
    let name = try reqString(path, f, "name")
    return FilterSpec(
      kind: try formFieldKind(.filterChip(name), "\(path).kind", try req(path, f, "kind")),
      label: try reqTextSource(path, f, "label"),
      name: name)
  }

  static func buttonSpec(_ path: String, _ j: JSON) throws -> ButtonSpec {
    let f = try object(path, j)
    if let v = f["variant"] { _ = try legacyButtonVariant("\(path).variant", v) }
    return ButtonSpec(
      label: try reqTextSource(path, f, "label"),
      onClick: try reqAction(path, f, "onClick"),
      icon: try optString(path, f, "icon"),
      disabled: try optBindingSlot(path, f, "disabled", .bool),
      affordance: try f["affordance"].map { try affordance("\(path).affordance", $0, set: false) })
  }

  static func selectSpec(_ path: String, _ j: JSON) throws -> SelectSpec {
    let f = try object(path, j)
    var values: Binding? = nil
    if let v = f["values"] { values = try bindingSlot("\(path).values", v, .stringList) }
    let labelV = try reqTextSource(path, f, "label")
    // Field aliases: options / data → source.
    let sourceV = try reqBindingSlotAliased(path, f, "source", ["options", "data"], .options)
    let multipleV = try optBool(path, f, "multiple") ?? false
    // Phase 1962 (3.2) — a single-select carries `value`; a multi-select carries `values` and NO
    // `value`. A single-select without it is refused (the IDL row reads optional because the
    // relation is between two siblings); a `value` on a multi-select is read and dropped.
    let valueV: Binding?
    if multipleV {
      if let v = f["value"] { _ = try bindingSlot("\(path).value", v, .stringOpt) }
      valueV = nil
    } else {
      valueV = try reqBindingSlot(path, f, "value", .stringOpt)
    }
    let placeholderV = try optTextSource(path, f, "placeholder")
    let disabledV = try optBindingSlot(path, f, "disabled", .bool)
    let affordanceV = try f["affordance"].map { try affordance("\(path).affordance", $0, set: true) }
    var groupsV: [SelectOptionGroup] = []
    if let v = f["groups"] {
      groupsV = try array("\(path).groups", v).enumerated()
        .map { try selectOptionGroup("\(path).groups[\($0.0)]", $0.1) }
    }
    try checkSelectGroups(path, source: sourceV, groups: groupsV)
    return SelectSpec(
      label: labelV,
      onChange: optClosure(f, "onChange"),
      onChangeMulti: optClosure(f, "onChangeMulti"),
      source: sourceV,
      value: valueV,
      placeholder: placeholderV,
      disabled: disabledV,
      multiple: multipleV,
      values: values,
      affordance: affordanceV,
      groups: groupsV)
  }

  static func fileUploadSpec(_ path: String, _ j: JSON) throws -> FileUploadSpec {
    let f = try object(path, j)
    let accept = try array("\(path).accept", try req(path, f, "accept")).enumerated()
      .map { try string("\(path).accept[\($0.0)]", $0.1) }
    // Phase 1116 — OPTIONAL, not omit-at-default: an absent member asks for the
    // ordinary picker, which is not one of the two devices wearing a default,
    // and an unrecognised value MUST NOT fall back to either device.
    var captureV: CaptureSource? = nil
    if let c = f["capture"] {
      captureV = try bareEnum("\(path).capture", c, "CaptureSource")
    }
    // Phase 1117 — the empty string is a name no host registers, so a document
    // carrying it describes an upload that can never stream. Refused rather
    // than read as absence: that coercion silently turns an upload the author
    // meant to stream into a client-only one, while every visible thing about
    // the control still works.
    let destinationV = try optString(path, f, "destination")
    if destinationV == "" {
      throw wrongType(
        "\(path).destination",
        "a registered destination name — an absent member is already the spelling for an upload "
          + "that streams nowhere")
    }
    let labelV = try reqTextSource(path, f, "label")
    let multipleV = try optBool(path, f, "multiple") ?? false
    let disabledV = try optBindingSlot(path, f, "disabled", .bool)
    // Phase 1115 — read through the STRICT bool reader: each slot decides
    // whether a whole ingress route exists, and a truthiness read would open
    // a drop target on `"no"` and `"false"` alike.
    let dropTargetV = try optBool(path, f, "dropTarget") ?? false
    let acceptPasteV = try optBool(path, f, "acceptPaste") ?? false
    // Phase 1548 — the two declared ceilings. `maxFiles` is NOT cross-checked
    // against `multiple`: beside `"multiple":false` the member is INERT by
    // specification, and a host refusing it would reject documents every
    // other host accepts, which is the divergence a declared ceiling exists
    // to remove.
    let maxBytesV = try optPositive(
      path, f, "maxBytes",
      "a positive per-file byte ceiling — a ceiling of zero is not a small ceiling but an "
        + "upload that can accept no file at all, and an absent member is already the spelling "
        + "for no ceiling")
    let maxFilesV = try optPositive(
      path, f, "maxFiles",
      "a positive selection-count ceiling — a multiple upload admitting zero files has no "
        + "reachable selection, and an absent member is already the spelling for no ceiling")
    return FileUploadSpec(
      accept: accept,
      label: labelV,
      multiple: multipleV,
      onSelect: optClosure(f, "onSelect"),
      disabled: disabledV,
      acceptPaste: acceptPasteV,
      dropTarget: dropTargetV,
      capture: captureV,
      destination: destinationV,
      maxBytes: maxBytesV,
      maxFiles: maxFilesV)
  }

  /// §3.6.23 — one OPTIONAL, POSITIVE integer ceiling, read at decode.
  ///
  /// The floor is a DECODE RULE rather than a type because this format has no
  /// refined-integer type; it is the same rule `SrcSetEntry.width` and
  /// `Switch.autoAdvanceMs` already stand on, and it is mirrored by
  /// `minimum: 1` in the published JSON Schema so the two expressions of the
  /// contract agree. The strict integer reader runs FIRST and refuses a
  /// fraction, a §7 sentinel string and anything outside §7.1's signed 32-bit
  /// slot, so what is left for this guard is the sign alone.
  static func optPositive(
    _ path: String, _ f: [String: JSON], _ key: String, _ expectation: String
  ) throws -> Int? {
    guard let v = f[key] else { return nil }
    let n = try int("\(path).\(key)", v)
    guard n >= 1 else { throw wrongType("\(path).\(key)", expectation) }
    return n
  }

  // ── Visualisation specs ────────────────────────────────────────────────────

  /// The tone-map field names a `TonedPill` cell accepts, canonical first. `map` is
  /// the shortest honest name for a value→tone dictionary and the least descriptive.
  static let toneMapKeys = ["map", "toneMap", "tones"]

  /// Phase 750 — a `TonedPill`'s `map`: a string-keyed object whose VALUES are
  /// `ToneVariant`s. Routed through `toneVariant` per entry, so the §3.6 tone aliases
  /// work inside the map exactly as they do at a `tone` field; a second, private tone
  /// reader here is precisely how this position would come to accept a vocabulary the
  /// `tone` field does not.
  ///
  /// The refusal is RE-ISSUED rather than passed through, for the MESSAGE rather than
  /// the path. `unknownEnumCase` now reports at the entry's own path (Phase 1073), so
  /// the location is already right; what the raw error still says is "unknown
  /// discriminator", and a map value is neither a discriminator nor a `ToneVariant`
  /// slot by name. The re-issue keeps the code and the seven legal names, names the
  /// offending KEY and says what it should have been, because "one of your tones is
  /// wrong" is not an actionable report when the map has nine entries. A non-string
  /// value is a `wrongType` and already reports correctly, so it passes through
  /// untouched.
  static func toneMap(_ path: String, _ j: JSON) throws -> [String: ToneVariant] {
    let f = try object(path, j)
    var out: [String: ToneVariant] = [:]
    out.reserveCapacity(f.count)
    for (key, v) in f {
      let entryPath = "\(path).\(key)"
      do {
        out[key] = try toneVariant(entryPath, v)
      } catch let e as FuaranDecodeError where e.code == .unknownDuCase {
        let got: String
        if case .string(let s) = v { got = s } else { got = "" }
        throw err(
          .unknownDuCase, entryPath,
          "tone-map value '\(got)' for '\(key)' is not a ToneVariant; expected "
            + ToneVariant.allCases.map { $0.rawValue }.joined(separator: " | "))
      }
    }
    return out
  }

  /// The shared body of the canonical `TonedPill` case and the `Pill`-tagged §16
  /// shorthand — ONE reader, so the two spellings cannot drift apart in what they
  /// accept.
  static func tonedPill(_ path: String, _ f: [String: JSON]) throws -> CellKindErased {
    let field = try reqString(path, f, "field")
    let map = try toneMap(
      "\(path).map", try reqAliased(path, f, toneMapKeys[0], Array(toneMapKeys.dropFirst())))
    // `default` is omitted-when-`.default` (Phase 460); an absent key restores the
    // identity, and an aliased `Neutral` normalises to `.default` — two rules
    // composing, in that order.
    let defaultTone = try optToneDefault(path, f, "default")
    return .tonedPill(field: field, map: map, defaultTone: defaultTone)
  }

  static func cellKindErased(_ path: String, _ j: JSON) throws -> CellKindErased {
    let f = try object(path, j)
    switch try unionTag(path, try disc(path, f), CellKindErasedTag.self) {
    // Lenient-ingest (WIRE_FORMAT.md §16, Phase 750): "pill" is the WORD for the
    // thing, so a declarative tone rule arrives tagged `Pill` more often than tagged
    // `TonedPill`. Before this phase those keys were accepted and DISCARDED — the
    // author's whole intent gone, silently, with no error to notice. Presence of a
    // tone map is the unambiguous tell: a closure `Pill` carries only
    // `labelFn`/`toneFn` and can never carry one.
    case .pill where toneMapKeys.contains(where: { f[$0] != nil }):
      return try tonedPill(path, f)
    case .tonedPill: return try tonedPill(path, f)
    case .text: return .text
    case .numeric: return .numeric
    case .date: return .date
    case .editable: return .editable
    case .checkbox: return .checkbox
    case .button: return .button(label: try reqTextSource(path, f, "label"))
    case .buttonGroup:
      let labels = try array("\(path).buttons", try req(path, f, "buttons")).enumerated()
        .map { (i, item) -> TextSource in
          let bf = try object("\(path).buttons[\(i)]", item)
          return try reqTextSource("\(path).buttons[\(i)]", bf, "label")
        }
      return .buttonGroup(labels: labels)
    case .link: return .link
    case .pill: return .pill
    case .progress: return .progress
    case .custom: return .custom
    }
  }

  static func columnErased(_ path: String, _ j: JSON) throws -> ColumnErased {
    let f = try object(path, j)
    // Phase 460 — format/width omitted-when-default. Field aliases: type →
    // kind, header/title → label.
    try refuseNearMiss(
      path, f, [("readOnly", "editable: false (readOnly is its inverse)")])
    let formatV = try optCellFormatDefault(path, f, "format")
    let kindV = try cellKindErased("\(path).kind", try reqAliased(path, f, "kind", ["type"]))
    let labelV = try reqStringAliased(path, f, "label", ["header", "title"])
    let widthV = try optColumnWidthDefault(path, f, "width")
    let fieldV = try optString(path, f, "field")
    // Phase 2331 — the per-column narrowings of the grid's sort and edit
    // declarations. Absent defers to the grid, so they stay optional.
    let sortableV = try optBool(path, f, "sortable")
    let editableV = try optBool(path, f, "editable")
    return ColumnErased(
      field: fieldV,
      sortable: sortableV,
      editable: editableV,
      format: formatV,
      kind: kindV,
      label: labelV,
      value: optClosure(f, "value"),
      width: widthV)
  }

  /// The ENUMERATED near-miss refusal (WIRE_FORMAT 3.2 "Near-miss names are refused,
  /// not ignored").
  ///
  /// Rule 2 tolerates an unknown key, which is right for a field a future profile may
  /// add. It is wrong for a name that is a near miss of one that EXISTS: the tree then
  /// decodes, validates and renders while the declaration does nothing, so the emitter
  /// cannot tell a spelling mistake from a declaration that worked - a fake affordance
  /// arriving through a typo. `schema.json` forbids each with `not: { required: [...] }`,
  /// so the two artefacts agree.
  ///
  /// Refused rather than ALIASED, deliberately: these are not synonyms. `currentPage`
  /// carries a literal page number the vocabulary cannot express at all, and `readOnly`
  /// is the INVERSE of `editable` - an alias that inverts a boolean makes a read-only
  /// column editable when it guesses wrong.
  static func refuseNearMiss(
    _ path: String, _ f: [String: JSON], _ canonical: [(String, String)]
  ) throws {
    for (name, replacement) in canonical where f[name] != nil {
      throw wrongType(
        "\(path).\(name)",
        "the canonical form instead - '\(name)' is a near miss; use \(replacement)")
    }
  }

  /// An integer slot with a schema-pinned lower bound (`minimum`). Below it is WRONG_TYPE.
  static func intAtLeast(_ path: String, _ j: JSON, _ min: Int) throws -> Int {
    let n = try int(path, j)
    if n < min { throw wrongType(path, "an integer >= \(min), got \(n)") }
    return n
  }

  /// An initial sort. Both members are closed: `column` is a zero-based header INDEX
  /// (`minimum: 0`) and `direction` is the `asc | desc` pair, which default-denies.
  static func defaultSort(_ path: String, _ j: JSON) throws -> DefaultSort {
    let f = try object(path, j)
    return DefaultSort(
      column: try intAtLeast("\(path).column", try req(path, f, "column"), 0),
      direction: try bareEnum(
        "\(path).direction", try req(path, f, "direction"), "SortDirection"))
  }

  /// A standalone glyph. `size` and `tone` are omitted-when-default (§3.6), so an absent
  /// slot restores the language default rather than failing.
  static func iconSpec(_ path: String, _ j: JSON) throws -> IconSpec {
    let f = try object(path, j)
    var size: IconSize = .medium
    if let v = f["size"] { size = try bareEnum("\(path).size", v, "IconSize") }
    if let v = f["tone"] { _ = try toneVariant("\(path).tone", v) }
    return IconSpec(
      icon: try reqString(path, f, "icon"), size: size,
      label: try optString(path, f, "label"))
  }

  static func staticRows(_ path: String, _ j: JSON) throws -> StaticRows {
    let f = try object(path, j)
    let headers = try array("\(path).headers", try req(path, f, "headers")).enumerated()
      .map { try textSource("\(path).headers[\($0.0)]", $0.1) }
    let rows = try array("\(path).rows", try req(path, f, "rows")).enumerated()
      .map { (i, rowJ) -> [TextSource] in
        try array("\(path).rows[\(i)]", rowJ).enumerated()
          .map { try textSource("\(path).rows[\(i)][\($0.0)]", $0.1) }
      }
    var sortV: DefaultSort? = nil
    if let v = f["defaultSort"] { sortV = try defaultSort("\(path).defaultSort", v) }
    let citations = try tableCitations(path, f["citations"], rows: rows)
    return StaticRows(
      citations: citations, defaultSort: sortV, headers: headers, rows: rows,
      sortable: try optBool(path, f, "sortable"))
  }

  static func gridSpec(_ path: String, _ j: JSON) throws -> GridSpec {
    let f = try object(path, j)
    let pageCanonical = "pageStateKey (the position lives in State as a {\"page\": N} slot)"
    try refuseNearMiss(
      path, f,
      [
        ("currentPage", pageCanonical),
        ("page", pageCanonical),
        ("pageIndex", pageCanonical),
        (
          "sortable",
          "sortStateKey + a per-column `sortable` (grid-wide `sortable` is the staticRows spelling)"
        ),
        ("onEdit", "editStateKey"),
        ("behaviour", "the sibling behaviour fields; grid behaviour is not a nested record"),
        ("behavior", "the sibling behaviour fields; grid behaviour is not a nested record"),
        ("export", "exportable — the grid's export affordance is a boolean named exportable"),
        (
          "exportable_csv",
          "exportable — the format is the renderer's, not the document's; the flag names the affordance only"
        ),
        (
          "downloadable",
          "exportable — the grid's export affordance is a boolean named exportable"
        ),
      ])
    let columns = try array("\(path).columns", try req(path, f, "columns")).enumerated()
      .map { try columnErased("\(path).columns[\($0.0)]", $0.1) }
    var staticRowsV: StaticRows? = nil
    if let v = f["staticRows"] { staticRowsV = try staticRows("\(path).staticRows", v) }
    var gridSortV: DefaultSort? = nil
    if let v = f["defaultSort"] { gridSortV = try defaultSort("\(path).defaultSort", v) }
    var pageSizeV: Int? = nil
    // `minimum: 1` - a page size of zero paginates nothing, so it is malformed rather
    // than a degenerate configuration the renderer should try to honour.
    if let v = f["pageSize"] { pageSizeV = try intAtLeast("\(path).pageSize", v, 1) }
    // 0.2.0 — omitted-when-default (false).
    let editableV = try optBool(path, f, "editable") ?? false
    // Field aliases: data / rows → source.
    let sourceV = try reqBindingAliased(path, f, "source", ["data", "rows"])
    let rowKeyFieldV = try optString(path, f, "rowKeyField")
    let sortStateKeyV = try optString(path, f, "sortStateKey")
    let pageStateKeyV = try optString(path, f, "pageStateKey")
    let editStateKeyV = try optString(path, f, "editStateKey")
    let editOpKeyV = try optString(path, f, "editOpKey")
    // Phase 1473 — the paginated-media pair, on Box's terms.
    let keepRowsTogetherV = try optBool(path, f, "keepRowsTogether") ?? false
    let repeatHeaderV = try optBool(path, f, "repeatHeader") ?? false
    // Phase 1123 — a bool, omitted at `false`, never truthiness-coerced: the
    // slot decides whether a whole affordance exists.
    let exportableV = try optBool(path, f, "exportable") ?? false
    // Phase 1125 — separate decoder arms, so a wrong type on either is
    // reported at its own path.
    let transferInKeyV = try optString(path, f, "transferInKey")
    let transferOutKeyV = try optString(path, f, "transferOutKey")
    // Phase 2331 — row reordering (a bool omitted at `false`, read strictly like
    // the other affordance slots) and the grid window protocol's two members:
    // the State slot naming the window, and the declared total row count. All
    // carried; docs/RENDER-PROJECTION.md lists what the grid arm does not act on.
    let reorderableV = try optBool(path, f, "reorderable") ?? false
    let windowStateKeyV = try optString(path, f, "windowStateKey")
    let rowTotalV = try optBindingSlot(path, f, "rowTotal", .int)
    return GridSpec(
      columns: columns,
      editable: editableV,
      rowKey: optClosure(f, "rowKey"),
      rowKeyField: rowKeyFieldV,
      sortStateKey: sortStateKeyV,
      pageSize: pageSizeV,
      pageStateKey: pageStateKeyV,
      defaultSort: gridSortV,
      editStateKey: editStateKeyV,
      editOpKey: editOpKeyV,
      reorderable: reorderableV,
      transferInKey: transferInKeyV,
      transferOutKey: transferOutKeyV,
      keepRowsTogether: keepRowsTogetherV,
      repeatHeader: repeatHeaderV,
      exportable: exportableV,
      windowStateKey: windowStateKeyV,
      rowTotal: rowTotalV,
      source: sourceV,
      staticRows: staticRowsV,
      onRowClick: optClosure(f, "onRowClick"))
  }

  /// `true` when `text` is a canonical ISO-8601 date the temporal axis can
  /// place — `YYYY-MM-DD`, optionally followed by `T…` whose time-of-day is
  /// discarded.
  ///
  /// STRICT by shape AND by calendar: four digits, two, two, both hyphens, a
  /// month in 1–12 and a day the month actually has. A locale spelling
  /// (`15/01/2026`) and an impossible day (`2026-13-05`) are both refused,
  /// because an unreadable date is not a date drawn slightly wrong — it is one
  /// drawn at the epoch, dragging the axis back with it.
  static func isCanonicalIsoDay(_ text: String) -> Bool {
    let u = Array(text.utf8)
    guard u.count >= 10 else { return false }
    if u.count > 10 && u[10] != UInt8(ascii: "T") { return false }
    guard u[4] == UInt8(ascii: "-"), u[7] == UInt8(ascii: "-") else { return false }
    func digits(_ lo: Int, _ hi: Int) -> Int? {
      var n = 0
      for k in lo..<hi {
        let c = u[k]
        guard c >= 48, c <= 57 else { return nil }
        n = n * 10 + Int(c - 48)
      }
      return n
    }
    guard let year = digits(0, 4), let month = digits(5, 7), let day = digits(8, 10) else {
      return false
    }
    guard month >= 1, month <= 12, day >= 1 else { return false }
    let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    let lengths = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    return day <= lengths[month - 1]
  }

  /// Phase 1491 (§4l) — an annotation's x address.
  static func chartAnnotationX(_ path: String, _ j: JSON) throws -> ChartAnnotationX {
    let f = try object(path, j)
    switch try unionTag(path, try disc(path, f), ChartAnnotationXTag.self) {
    case .category: return .category(key: try reqString(path, f, "key"))
    case .date:
      let iso = try reqString(path, f, "iso")
      guard isCanonicalIsoDay(iso) else {
        throw wrongType(
          "\(path).iso",
          "a canonical ISO-8601 date (YYYY-MM-DD, optionally followed by a time) naming a real "
            + "calendar day — an event marker's date is the address it is drawn at, and an "
            + "unreadable one would place the marker at 1970-01-01 and drag the axis back with it")
      }
      return .date(iso: iso)
    }
  }

  /// Phase 1492 (§4l) — a range band's PAIR.
  ///
  /// TWO REFUSALS, and they are the pair rules the WIRE can decide by itself. A
  /// non-finite endpoint is the reference line's narrowing at two slots instead
  /// of one, for its reason exactly: §4l rule 3 has both ends enter the value
  /// domain, so a NaN takes the nice-domain, every gridline and every mark with
  /// it. An UNORDERED pair is refused at the PAIR's own slot — the defect is the
  /// pair's, not either end's — rather than silently swapped, because a band
  /// written backwards is an author's mistake about their own data and swapping
  /// the ends would draw a picture they did not describe.
  ///
  /// A CATEGORY pair's order is NOT decided here: the order of two band keys is
  /// the ROWS' order, a cross-reference rather than a local property of the
  /// address.
  static func chartAnnotationRange(_ path: String, _ j: JSON) throws -> ChartAnnotationRange {
    let f = try object(path, j)
    switch try unionTag(path, try disc(path, f), ChartAnnotationRangeTag.self) {
    case .valueRange:
      let from = try reqFloat(path, f, "from")
      let to = try reqFloat(path, f, "to")
      for (slot, v) in [("from", from), ("to", to)] where !v.isFinite {
        throw wrongType(
          "\(path).\(slot)",
          "a FINITE JSON number — a range band's end names a place on the value axis, and NaN / "
            + "Infinity names none; give the value in the axis's own units, or drop the annotation")
      }
      if from > to {
        throw wrongType(
          path,
          "an ORDERED pair — a range band runs from its lower value to its upper one, and this "
            + "pair runs backwards; swapping the ends silently would draw a band the author did "
            + "not describe")
      }
      return .valueRange(from: from, to: to)
    case .xRange:
      let from = try chartAnnotationX("\(path).from", try req(path, f, "from"))
      let to = try chartAnnotationX("\(path).to", try req(path, f, "to"))
      // Both dates are already known canonical and calendar-valid (the address
      // decoder refused anything else), and a canonical `YYYY-MM-DD` sorts
      // lexicographically exactly as it sorts chronologically — so no calendar
      // arithmetic is needed here.
      if case .date(let a) = from, case .date(let b) = to, a > b {
        throw wrongType(
          path,
          "an ORDERED pair — a range band runs from its earlier date to its later one, and this "
            + "pair runs backwards; swapping the ends silently would draw a band the author did "
            + "not describe")
      }
      return .xRange(from: from, to: to)
    }
  }

  /// Phase 1490 (§4l) — a chart's data-addressed annotation.
  ///
  /// THE REFERENCE LINE'S VALUE MUST BE FINITE, and that is a slot-specific
  /// NARROWING of §7 rather than a disagreement with it. §7 admits the quoted
  /// `"NaN"` / `"Infinity"` / `"-Infinity"` sentinels at every float slot and
  /// the float reader honours them — that widening is deliberate and stays. But
  /// a reference line addresses a place on the VALUE AXIS, and a non-finite
  /// value names no such place: it would enter the domain computation and put
  /// every gridline, tick and mark at a NaN coordinate. The picture is not
  /// merely wrong at the annotation, it is wrong everywhere.
  static func chartAnnotation(_ path: String, _ j: JSON) throws -> ChartAnnotation {
    let f = try object(path, j)
    let label = try optTextSource(path, f, "label")
    switch try unionTag(path, try disc(path, f), ChartAnnotationTag.self) {
    case .referenceLine:
      let value = try reqFloat(path, f, "value")
      guard value.isFinite else {
        throw wrongType(
          "\(path).value",
          "a FINITE JSON number — a reference line names a place on the value axis, and NaN / "
            + "Infinity names none; give the value in the axis's own units, or drop the annotation")
      }
      return .referenceLine(value: value, label: label)
    case .eventMarker:
      return .eventMarker(
        at: try chartAnnotationX("\(path).at", try req(path, f, "at")), label: label)
    case .rangeBand:
      return .rangeBand(
        range: try chartAnnotationRange("\(path).range", try req(path, f, "range")), label: label)
    case .referenceLineX:
      let value = try reqFloat(path, f, "value")
      guard value.isFinite else {
        throw wrongType(
          "\(path).value",
          "a FINITE JSON number — a vertical reference line names a place on the x axis, and NaN / Infinity names none"
        )
      }
      return .referenceLineX(value: value, label: label)
    }
  }

  static func chartSpec(_ path: String, _ j: JSON) throws -> ChartSpec {
    let f = try object(path, j)
    let yFields = try array("\(path).yFields", try req(path, f, "yFields")).enumerated()
      .map { try string("\(path).yFields[\($0.0)]", $0.1) }
    var annotationsV: [ChartAnnotation]? = nil
    if let v = f["annotations"] {
      annotationsV = try array("\(path).annotations", v).enumerated()
        .map { try chartAnnotation("\(path).annotations[\($0.0)]", $0.1) }
    }
    return ChartSpec(
      kind: try bareEnum("\(path).kind", try req(path, f, "kind"), "ChartKind"),
      // Field alias: data → source.
      source: try reqBindingAliased(path, f, "source", ["data"]),
      stacked: (try optBool(path, f, "stacked")) ?? false,
      xField: try reqString(path, f, "xField"),
      yFields: yFields,
      title: try optTextSource(path, f, "title"),
      valueFormat: try f["valueFormat"].map { try format("\(path).valueFormat", $0) },
      xTitle: try optTextSource(path, f, "xTitle"),
      yTitle: try optTextSource(path, f, "yTitle"),
      subtitle: try optTextSource(path, f, "subtitle"),
      legendPosition: try f["legendPosition"].map {
        try bareEnum("\(path).legendPosition", $0, "ChartLegendPosition")
      },
      dataLabels: try f["dataLabels"].map {
        try bareEnum("\(path).dataLabels", $0, "ChartDataLabels")
      },
      xScale: try f["xScale"].map { try bareEnum("\(path).xScale", $0, "ChartXScale") },
      annotations: annotationsV,
      scale: try f["scale"].map { try chartScale("\(path).scale", $0) },
      withheldField: try optString(path, f, "withheldField"),
      interval: try f["interval"].map { try chartInterval("\(path).interval", $0) },
      sizeField: try optString(path, f, "sizeField"),
      sortBy: try f["sortBy"].map { try chartSort("\(path).sortBy", $0) },
      pathField: try optString(path, f, "pathField"),
      onPointClick: optClosure(f, "onPointClick"))
  }

  static func mapSpec(_ path: String, _ j: JSON) throws -> MapSpec {
    let f = try object(path, j)
    return MapSpec(
      centreLatitude: try reqFloat(path, f, "centreLatitude"),
      centreLongitude: try reqFloat(path, f, "centreLongitude"),
      // Field aliases: data / markers → source.
      source: try reqBindingSlotAliased(path, f, "source", ["data", "markers"], .markers),
      zoom: try reqInt(path, f, "zoom"),
      onMarkerClick: optClosure(f, "onMarkerClick"))
  }

  // ── Layout specs ───────────────────────────────────────────────────────────

  static func children(_ path: String, _ f: [String: JSON], _ walk: WireWalkState) throws -> [Node] {
    try array("\(path).children", try req(path, f, "children")).enumerated()
      .map { try node("\(path).children[\($0.0)]", $0.1, walk) }
  }

  static func boxLayout(_ path: String, _ j: JSON) throws -> BoxLayout {
    let f = try object(path, j)
    switch try unionTag(path, try disc(path, f), BoxLayoutTag.self) {
    case .flex:
      return .flex(
        direction: try orientation("\(path).direction", try req(path, f, "direction")),
        gap: try optInt(path, f, "gap"), wrap: try optBool(path, f, "wrap") ?? false)
    case .grid:
      // Field alias: columns → cols. Lenient (§3.6): absent `cols` with no
      // `templateColumns` reads as `Auto`; absent `cols` WITH a template reads
      // `cols: 1` (the template carries the real shape).
      let colsJ = getAliased(f, "cols", ["columns"])
      let templateColumns = try optString(path, f, "templateColumns")
      if colsJ == nil, templateColumns == nil { return .auto }
      let cols: Int
      if let v = colsJ { cols = try int("\(path).cols", v) } else { cols = 1 }
      return .grid(
        cols: cols, gap: try optInt(path, f, "gap"), templateColumns: templateColumns)
    case .masonry:
      // WIRE_FORMAT §3.6.7 — column-fill. `cols` is REQUIRED and POSITIVE, on
      // the §3.6.4 srcSet width-floor pattern: `column-count: 0` is invalid
      // CSS, so a container declaring it would fall back to whatever the host
      // stylesheet last said and the wire would be carrying a host-defined
      // layout.
      //
      // No auto-column leniency here, unlike `Grid` above, and the asymmetry is
      // deliberate rather than an omission: `Grid` canonicalises a column-less
      // spec to `Auto` because the language already owns that concept, whereas
      // `Auto` is a ROW-fill mode — rewriting a masonry into it would discard
      // the author's intent rather than recover it.
      guard let colsJ = getAliased(f, "cols", ["columns"]) else {
        throw Decode.missing(path, "cols")
      }
      let masonryCols = try int("\(path).cols", colsJ)
      guard masonryCols > 0 else {
        throw Decode.wrongType(
          "\(path).cols", "JSON number (positive integer column count)")
      }
      return .masonry(cols: masonryCols, gap: try optInt(path, f, "gap"))
    case .auto: return .auto
    }
  }

  static func boxSpecOrLowered(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> NodeKind {
    let f = try object(path, j)
    let rawRole = try optString(path, f, "role")
    let role: BoxRole
    if let rawRole {
      if rawRole == "Card" || rawRole == "Dashboard" || rawRole == "Separator" {
        role = .section
      } else {
        guard let r = BoxRole(rawValue: rawRole) else {
          throw unknownEnumCase(
            "\(path).role", rawRole, "Group | Section | Main | Navigation | Aside | Header | Footer")
        }
        role = r
      }
    } else {
      role = .group
    }
    let childrenV = try children(path, f, walk)
    let headingV = try optTextSourceAliased(path, f, "heading", ["title"])
    let layoutV = try boxLayout("\(path).layout", try req(path, f, "layout"))
    let breakBeforeV = try optBool(path, f, "breakBefore") ?? false
    let keepTogetherV = try optBool(path, f, "keepTogether") ?? false
    let themeScopeV = try f["themeScope"].map { try themeScope("\(path).themeScope", $0) }
    let keyBindingsV = try f["keyBindings"].map { try keyBindings("\(path).keyBindings", $0) } ?? []
    switch rawRole {
    case "Separator":
      guard childrenV.isEmpty else {
        throw wrongType(
          "\(path).children",
          "empty children list when lowering legacy BoxRole.Separator to NodeKind.Divider")
      }
      let orient: Orientation
      if case .flex(direction: .vertical, _, _) = layoutV {
        orient = .vertical
      } else {
        orient = .horizontal
      }
      return .divider(DividerSpec(label: headingV, orientation: orient))
    case "Dashboard":
      return .box(
        BoxSpec(
          children: childrenV,
          heading: headingV,
          layout: .auto,
          role: .section,
          keepTogether: keepTogetherV,
          breakBefore: breakBeforeV,
          themeScope: themeScopeV,
          keyBindings: keyBindingsV))
    default:
      return .box(
        BoxSpec(
          children: childrenV,
          heading: headingV,
          layout: layoutV,
          role: role,
          keepTogether: keepTogetherV,
          breakBefore: breakBeforeV,
          themeScope: themeScopeV,
          keyBindings: keyBindingsV))
    }
  }

  static func legacyDashboard(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> BoxSpec {
    let f = try object(path, j)
    return BoxSpec(
      children: try children(path, f, walk), heading: nil, layout: .auto, role: .section,
      keepTogether: false, breakBefore: false, themeScope: nil, keyBindings: [])
  }

  static func legacyStack(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> BoxSpec {
    let f = try object(path, j)
    let direction: Orientation = try orientation(
      "\(path).orientation", try req(path, f, "orientation"))
    return BoxSpec(
      children: try children(path, f, walk), heading: nil,
      layout: .flex(direction: direction, gap: nil, wrap: try optBool(path, f, "wrap") ?? false),
      role: .group, keepTogether: false, breakBefore: false, themeScope: nil, keyBindings: [])
  }

  static func legacyGridLayout(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> BoxSpec {
    let f = try object(path, j)
    return BoxSpec(
      children: try children(path, f, walk), heading: nil,
      layout: .grid(
        cols: try reqInt(path, f, "cols"), gap: nil,
        templateColumns: try optString(path, f, "templateColumns")),
      role: .group, keepTogether: false, breakBefore: false, themeScope: nil, keyBindings: [])
  }

  static func legacyCard(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> BoxSpec {
    let f = try object(path, j)
    return BoxSpec(
      children: try children(path, f, walk), heading: try optTextSource(path, f, "heading"),
      layout: .flex(direction: .vertical, gap: nil, wrap: false), role: .section,
      keepTogether: false, breakBefore: false, themeScope: nil, keyBindings: [])
  }

  static func splitPanelSpec(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> SplitPanelSpec {
    let f = try object(path, j)
    return SplitPanelSpec(children: try children(path, f, walk), weight: try reqFloat(path, f, "weight"))
  }

  static func tabHeader(_ path: String, _ j: JSON) throws -> TabHeader {
    let f = try object(path, j)
    return TabHeader(
      label: try reqTextSource(path, f, "label"),
      icon: try optString(path, f, "icon"),
      disabled: try optBindingSlot(path, f, "disabled", .bool))
  }

  static func tabsSpec(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> TabsSpec {
    let f = try object(path, j)
    var tabHeaders: [TabHeader]? = nil
    if let v = f["tabHeaders"] {
      tabHeaders = try array("\(path).tabHeaders", v).enumerated()
        .map { try tabHeader("\(path).tabHeaders[\($0.0)]", $0.1) }
    }
    var tabTags: [String]? = nil
    if let v = f["tabTags"] {
      tabTags = try array("\(path).tabTags", v).enumerated()
        .map { try string("\(path).tabTags[\($0.0)]", $0.1) }
    }
    let activeIndex: Binding
    if let v = f["activeIndex"] {
      activeIndex = try bindingSlot("\(path).activeIndex", v, .int)
    } else {
      activeIndex = .staticValue(.ast(.number(0)))
    }
    // 0.2.0 — omitted-when-default (Horizontal), encoder-symmetric.
    let orient: Orientation
    if let v = f["orientation"] {
      orient = try orientation("\(path).orientation", v)
    } else {
      orient = .horizontal
    }
    let childrenV = try children(path, f, walk)
    let activeTagV = try optBindingSlot(path, f, "activeTag", .str)
    return TabsSpec(
      activeIndex: activeIndex,
      children: childrenV,
      orientation: orient,
      onSelect: optClosure(f, "onSelect"),
      onSelectTag: optClosure(f, "onSelectTag"),
      tabHeaders: tabHeaders,
      tabTags: tabTags,
      activeTag: activeTagV)
  }

  static func stepperSpec(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> StepperSpec {
    let f = try object(path, j)
    return StepperSpec(
      // Phase 2300 rule 1 — omitted at its declared default, `Static 0` (the Tabs.activeIndex shape).
      activeStep: try f["activeStep"].map { try bindingSlot("\(path).activeStep", $0, .int) }
        ?? .staticValue(.ast(.number(0))),
      children: try children(path, f, walk),
      onSelect: optClosure(f, "onSelect"))
  }

  static func summaryListSpec(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> SummaryListSpec {
    let f = try object(path, j)
    return SummaryListSpec(
      children: try children(path, f, walk),
      // Field alias: title → heading.
      heading: try optTextSourceAliased(path, f, "heading", ["title"]))
  }

  static func disclosureSpec(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> DisclosureSpec {
    let f = try object(path, j)
    let childrenV = try children(path, f, walk)
    let defaultOpenV = try reqBool(path, f, "defaultOpen")
    // Field alias: title → heading.
    let headingV = try reqTextSourceAliased(path, f, "heading", ["title"])
    let openV = try reqBindingSlot(path, f, "open", .bool)
    return DisclosureSpec(
      children: childrenV,
      defaultOpen: defaultOpenV,
      heading: headingV,
      onToggle: optClosure(f, "onToggle"),
      open: openV)
  }

  static func modalSpec(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> ModalSpec {
    let f = try object(path, j)
    var onDismiss: Action? = nil
    if let v = f["onDismiss"] { onDismiss = try action("\(path).onDismiss", v) }
    return ModalSpec(
      children: try children(path, f, walk),
      dismissable: try optBool(path, f, "dismissable") ?? true,
      onDismiss: onDismiss,
      open: try reqBindingSlot(path, f, "open", .bool),
      // Field alias: title → heading.
      heading: try optTextSourceAliased(path, f, "heading", ["title"]),
      // §3.6.11 — omitted at `Modal`, the blocking modality every pre-modality
      // document meant. Neither a non-string nor an unrecognised token falls
      // back: a document asking for a popover and getting a blocking modal has
      // been answered with a different affordance.
      modality: try f["modality"].map {
        try bareEnum("\(path).modality", $0, "ModalityKind")
      } ?? .modal,
      // Phase 2331 — the id of the node a popover attaches to; carried, not
      // resolved (docs/RENDER-PROJECTION.md lists the render absence).
      anchor: try optString(path, f, "anchor"))
  }

  static func scrollAreaSpec(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> ScrollAreaSpec {
    let f = try object(path, j)
    return ScrollAreaSpec(
      children: try children(path, f, walk),
      orientation: try bareEnum(
        "\(path).orientation", try req(path, f, "orientation"), "ScrollOrientation"),
      maxHeight: try optInt(path, f, "maxHeight"),
      maxWidth: try optInt(path, f, "maxWidth"),
      followEnd: try optBool(path, f, "followEnd") ?? false)
  }

  // ── Structural ─────────────────────────────────────────────────────────────

  static func contentHash(_ path: String, _ j: JSON) throws -> ContentHash {
    let f = try object(path, j)
    let strictnessStr = try reqString(path, f, "strictness")
    guard let strictness = HashStrictness(rawValue: strictnessStr) else {
      throw unknownEnumCase(
        "\(path).strictness", strictnessStr, "StrictReplay | AdvisoryWarning | Enforced")
    }
    return ContentHash(
      algorithm: try reqString(path, f, "algorithm"), hash: try reqString(path, f, "hash"),
      strictness: strictness)
  }

  static func holeValueSpace(_ path: String, _ j: JSON) throws -> HoleValueSpace {
    let f = try object(path, j)
    switch try unionTag(path, try disc(path, f), HoleValueSpaceTag.self) {
    case .intRange:
      return .intRange(min: try reqInt(path, f, "min"), max: try reqInt(path, f, "max"))
    case .floatRange:
      return .floatRange(min: try reqFloat(path, f, "min"), max: try reqFloat(path, f, "max"))
    case .stringLen:
      return .stringLen(
        minLen: try reqInt(path, f, "minLen"), maxLen: try reqInt(path, f, "maxLen"))
    case .enumChoices:
      let choices = try array("\(path).choices", try req(path, f, "choices")).enumerated()
        .map { try string("\(path).choices[\($0.0)]", $0.1) }
      return .enumChoices(choices: choices)
    case .anyString: return .anyString
    }
  }

  static func fragmentScalar(_ path: String, _ j: JSON) throws -> FragmentScalar {
    let f = try object(path, j)
    switch try unionTag(path, try disc(path, f), FragmentScalarTag.self) {
    case .int: return .int(try reqInt(path, f, "value"))
    case .float: return .float(try reqFloat(path, f, "value"))
    case .bool: return .bool(try reqBool(path, f, "value"))
    case .str: return .str(try reqString(path, f, "value"))
    }
  }

  static func holeDecl(_ path: String, _ j: JSON) throws -> HoleDecl {
    let f = try object(path, j)
    switch try unionTag(path, try disc(path, f), HoleDeclTag.self) {
    case .value:
      var def: FragmentScalar? = nil
      if let v = f["default"] { def = try fragmentScalar("\(path).default", v) }
      return .value(
        name: try reqString(path, f, "name"),
        space: try holeValueSpace("\(path).space", try req(path, f, "space")),
        default: def)
    case .slot:
      return .slot(
        name: try reqString(path, f, "name"),
        kindConstraint: try optString(path, f, "kindConstraint"))
    case .repeatHole:
      return .repeatHole(
        name: try reqString(path, f, "name"),
        countSpace: try holeValueSpace("\(path).countSpace", try req(path, f, "countSpace")))
    }
  }

  static func effectClass(_ path: String, _ j: JSON) throws -> EffectClass {
    let f = try object(path, j)
    let hostStr = try reqString(path, f, "hostEffect")
    guard let host = HostEffect(rawValue: hostStr) else {
      throw unknownEnumCase("\(path).hostEffect", hostStr, "Pure | ReadsHost | WritesHost")
    }
    let detStr = try reqString(path, f, "determinism")
    guard let det = DeterminismSource(rawValue: detStr) else {
      throw unknownEnumCase(
        "\(path).determinism", detStr, "Deterministic | Clock | Random | Network")
    }
    return EffectClass(determinism: det, hostEffect: host)
  }

  static func fragmentArg(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> FragmentArg {
    let f = try object(path, j)
    // The hand-written model folds the four scalar cases into `value`; the
    // dispatch is still over the IDL's whole case set.
    switch try unionTag(path, try disc(path, f), FragmentArgTag.self) {
    case .slotArg: return .slot(tree: try node("\(path).tree", try req(path, f, "tree"), walk))
    case .int, .float, .bool, .str: return .value(try fragmentScalar(path, j))
    }
  }

  static func fragmentArgs(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> [FragmentArgEntry] {
    let f = try object(path, j)
    // Sorted by name — see the `I18n.args` arm and `jvalMap`: dictionary iteration
    // order is not a property of the document, and this slot (`FragmentRef.args`,
    // `Mount.inputs`) decoded in a different order, and refused at a different
    // entry when two were invalid, on every call before it was sorted.
    return try f.sorted(by: { $0.key < $1.key }).map {
      FragmentArgEntry(name: $0.key, arg: try fragmentArg("\(path).\($0.key)", $0.value, walk))
    }
  }

  // ── NodeKind dispatch ──────────────────────────────────────────────────────

  static func nodeKind(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> NodeKind {
    let f = try object(path, j)
    let typeName = try disc(path, f)
    // The legacy decode-upgrade tags: spellings older documents carry, each
    // folded into the kind that replaced it. None is a kind of the vocabulary.
    switch typeName {
    case "Dashboard": return .box(try legacyDashboard(path, j, walk))
    case "Stack": return .box(try legacyStack(path, j, walk))
    case "GridLayout": return .box(try legacyGridLayout(path, j, walk))
    case "Card": return .box(try legacyCard(path, j, walk))
    case "Table":
      // Legacy: a `Table` tag folds into a read-only static-rows grid.
      let rows = try staticRows(path, j)
      // Every other slot takes its declared default.
      return .dataGrid(
        GridSpec(columns: [], source: .staticValue(.ast(.string(OPAQUE))), staticRows: rows))
    default: break
    }
    guard let tag = NodeKindTag(rawValue: typeName) else {
      throw err(.wrongNodeKind, "\(path).$type", "unknown NodeKind discriminator '\(typeName)'")
    }
    // Exhaustive over the GENERATED kind set (`NodeKindTag`), with no `default`
    // arm: a kind the IDL gains arrives by regeneration and is a build error
    // here until its arm is written.
    switch tag {
    // Layout.
    case .box: return try boxSpecOrLowered(path, j, walk)
    case .divider:
      let orient: Orientation
      if let o = f["orientation"] {
        orient = try orientation("\(path).orientation", o)
      } else {
        orient = .horizontal
      }
      return .divider(
        DividerSpec(label: try optTextSourceAliased(path, f, "label", ["title"]), orientation: orient))
    case .splitPanel: return .splitPanel(try splitPanelSpec(path, j, walk))
    case .tabs: return .tabs(try tabsSpec(path, j, walk))
    case .stepper: return .stepper(try stepperSpec(path, j, walk))
    case .summaryList: return .summaryList(try summaryListSpec(path, j, walk))
    case .disclosure: return .disclosure(try disclosureSpec(path, j, walk))
    case .modal: return .modal(try modalSpec(path, j, walk))
    case .scrollArea: return .scrollArea(try scrollAreaSpec(path, j, walk))
    // Display.
    case .heading: return .heading(try headingSpec(path, j))
    case .text: return .text(TextSpec(text: try reqTextSource(path, f, "text")))
    case .markdown: return .markdown(try markdownSpec(path, j))
    case .metric: return .metric(try metricSpec(path, j))
    case .badge: return .badge(try badgeSpec(path, j))
    case .sparkline: return .sparkline(try sparklineSpec(path, j))
    case .callout: return .callout(try calloutSpec(path, j))
    case .progress: return .progress(try progressSpec(path, j))
    case .skeleton: return .skeleton(try skeletonSpec(path, j))
    case .fact: return .fact(try factSpec(path, j))
    case .labelValueRow: return .labelValueRow(try labelValueRowSpec(path, j))
    case .icon: return .icon(try iconSpec(path, j))
    case .link: return .link(try linkSpec(path, j))
    case .image: return .image(try imageSpec(path, j))
    case .media: return .media(try mediaSpec(path, j))
    case .embed: return .embed(try embedSpec(path, j))
    case .tree: return .tree(try treeSpec(path, j, walk))
    case .list: return .list(try listSpec(path, j))
    case .toast: return .toast(try toastSpec(path, j))
    case .codeBlock: return .codeBlock(try codeBlockSpec(path, j))
    case .math: return .math(try mathSpec(path, j))
    case .drawing: return .drawing(try drawingSpec(path, j))
    // Input.
    case .form: return .form(try formSpec(path, j))
    case .filters:
      let specs = try array("\(path).items", try req(path, f, "items")).enumerated()
        .map { try filterSpec("\(path).items[\($0.0)]", $0.1) }
      return .filters(specs)
    case .button: return .button(try buttonSpec(path, j))
    case .fileUpload: return .fileUpload(try fileUploadSpec(path, j))
    case .select: return .select(try selectSpec(path, j))
    // Visualisation.
    case .dataGrid: return .dataGrid(try gridSpec(path, j))
    case .chart: return .chart(try chartSpec(path, j))
    case .map: return .map(try mapSpec(path, j))
    // Structural.
    case .custom:
      var contentHashV: ContentHash? = nil
      if let v = f["contentHash"] { contentHashV = try contentHash("\(path).contentHash", v) }
      var exposed: [String] = []
      if let v = f["exposedNodeIds"] {
        exposed = try array("\(path).exposedNodeIds", v).enumerated()
          .map { try string("\(path).exposedNodeIds[\($0.0)]", $0.1) }
      }
      return .custom(
        CustomSpec(
          moduleId: try reqString(path, f, "moduleId"),
          componentId: try reqString(path, f, "componentId"),
          props: try jvalMap("\(path).props", try req(path, f, "props")),
          contentHash: contentHashV,
          exposedNodeIds: exposed))
    case .errorBoundary:
      return .errorBoundary(
        ErrorBoundarySpec(
          child: try node("\(path).child", try req(path, f, "child"), walk),
          fallback: try node("\(path).fallback", try req(path, f, "fallback"), walk)))
    case .switchKind:
      let cases = try array("\(path).cases", try req(path, f, "cases")).enumerated()
        .map { (i, item) -> SwitchCase in
          let cp = "\(path).cases[\(i)]"
          let cf = try object(cp, item)
          // Phase 1535 — EXACTLY ONE of `match` and `when`. "Both" is refused
          // rather than resolved by precedence (a precedence rule would have to
          // be specified, agreed on every host and remembered by every author,
          // for a document nobody meant to write); "neither" keeps the pre-1535
          // MISSING_FIELD at `.match`, which is what the corpus pins — a case
          // naming no condition is not one that never matches, and skipping it
          // silently is the class of silence the predicate form was added to
          // remove.
          let condition: SwitchCondition
          if cf["match"] != nil && cf["when"] != nil {
            throw wrongType(
              "\(cp).when",
              "exactly one of 'match' and 'when' — a precedence rule between them would have to "
                + "be agreed on every host for a document nobody meant to write")
          } else if let w = cf["when"] {
            condition = .when(try bindingSlot("\(cp).when", w, .bool))
          } else {
            condition = .match(try reqString(cp, cf, "match"))
          }
          return SwitchCase(
            condition: condition,
            child: try node("\(cp).child", try req(cp, cf, "child"), walk))
        }
      // The selector widened: `on` takes any Binding (a `Selection` makes the branch
      // follow the clicked row), so `stateKey` is no longer required on its own. The
      // schema states it as `anyOf: [required stateKey, required on]` - at least one, and
      // the refusal below is what makes a Switch carrying NEITHER a decode error rather
      // than a node that silently always renders its default.
      let switchKey = try optString(path, f, "stateKey")
      var switchOn: Binding? = nil
      if let v = f["on"] { switchOn = try binding("\(path).on", v) }
      if switchKey == nil && switchOn == nil { throw missing(path, "stateKey") }
      // Phase 1122 — a POSITIVE INTEGER count of milliseconds. Non-positive is
      // refused rather than canonicalised: `0` is what an emitter reaches for
      // to mean "off" and absence is already that spelling, so rewriting it
      // would make two document shapes mean one thing and tell the emitter
      // nothing about its misreading. Fractional is refused separately — the
      // slot is an integer count, and a decoder truncating where another
      // rounded would leave two hosts disagreeing about a document neither
      // refused. Both fall out of the strict integer reader plus the bound.
      var advanceV: Int? = nil
      if let v = f["autoAdvanceMs"] {
        let ms = try int("\(path).autoAdvanceMs", v)
        if ms < 1 {
          throw wrongType(
            "\(path).autoAdvanceMs",
            "a positive millisecond interval — an absent key is already the spelling for off")
        }
        advanceV = ms
      }
      return .switchKind(
        SwitchSpec(
          autoAdvanceMs: advanceV,
          cases: cases,
          defaultChild: try node("\(path).default", try req(path, f, "default"), walk),
          on: switchOn,
          stateKey: switchKey))
    case .fragmentDecl:
      var holes: [HoleDecl] = []
      if let v = f["holes"] {
        holes = try array("\(path).holes", v).enumerated()
          .map { try holeDecl("\(path).holes[\($0.0)]", $0.1) }
      }
      let effect: EffectClass =
        try f["effect"].map { try effectClass("\(path).effect", $0) } ?? .pureDeterministic
      let nameV = try reqString(path, f, "name")
      let bodyV = try node("\(path).body", try req(path, f, "body"), walk)
      return .fragmentDecl(
        FragmentDeclSpec(
          body: bodyV,
          name: nameV,
          holes: holes, effect: effect))
    case .fragmentRef:
      let args: [FragmentArgEntry] =
        try f["args"].map { try fragmentArgs("\(path).args", $0, walk) } ?? []
      return .fragmentRef(FragmentRefSpec(name: try reqString(path, f, "name"), args: args))
    case .mount:
      let channelObj = try object("\(path).channel", try req(path, f, "channel"))
      let dirStr = try reqString("\(path).channel", channelObj, "direction")
      guard let direction = ChannelDirection(rawValue: dirStr) else {
        throw unknownEnumCase("\(path).channel.direction", dirStr, "OutOnly | TwoWay")
      }
      let caps = try array("\(path).capabilities", try req(path, f, "capabilities")).enumerated()
        .map { try string("\(path).capabilities[\($0.0)]", $0.1) }
      let inputs: [FragmentArgEntry] =
        try f["inputs"].map { try fragmentArgs("\(path).inputs", $0, walk) } ?? []
      let scopeIdV = try reqString(path, f, "scopeId")
      let channelV = MountChannel(
        direction: direction,
        messageShape: try optString("\(path).channel", channelObj, "messageShape"))
      return .mount(
        MountSpec(
          capabilities: caps,
          channel: channelV,
          inputs: inputs,
          onBubble: optClosure(f, "onBubble"),
          scopeId: scopeIdV))
    }
  }

  // ── Node envelope ──────────────────────────────────────────────────────────

  static func stateBehaviour(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> StateBehaviour {
    let f = try object(path, j)
    var onLoading: NodeRef? = nil
    if let v = f["onLoading"] { onLoading = NodeRef(try node("\(path).onLoading", v, walk)) }
    var onEmpty: NodeRef? = nil
    if let v = f["onEmpty"] { onEmpty = NodeRef(try node("\(path).onEmpty", v, walk)) }
    return StateBehaviour(onLoading: onLoading, onEmpty: onEmpty, onError: optClosure(f, "onError"))
  }

  static func semanticStyle(_ path: String, _ j: JSON) throws -> SemanticStyle {
    let f = try object(path, j)
    let appearance: Appearance =
      try f["appearance"].map { try bareEnum("\(path).appearance", $0, "Appearance") } ?? .auto
    let role: StyleRole =
      try f["role"].map { try bareEnum("\(path).role", $0, "StyleRole") } ?? .none
    let surface: SurfaceRole =
      try f["surface"].map { try bareEnum("\(path).surface", $0, "SurfaceRole") } ?? .auto
    let voice: FontVoice =
      try f["voice"].map { try bareEnum("\(path).voice", $0, "FontVoice") } ?? .default
    let direction: TextDirection =
      try f["direction"].map { try bareEnum("\(path).direction", $0, "TextDirection") } ?? .auto
    return SemanticStyle(
      appearance: appearance,
      direction: direction,
      emphasis: try optEmphasisDefault(path, f, "emphasis"),
      role: role,
      surface: surface,
      tone: try optToneDefault(path, f, "tone"),
      voice: voice,
      weight: try optWeightDefault(path, f, "weight"))
  }

  /// The `Accessibility` trait's near-miss set (WIRE_FORMAT 3.1 "Near-miss slot names
  /// are refused, not ignored") — the 3.2 grid narrowing at the position where its cost
  /// is highest.
  ///
  /// This trait has NO VISIBLE OUTPUT. A mislabelled column is on screen; an ignored
  /// `ariaLabel` looks identical to an honoured one from every side, so the refusal is
  /// the only feedback that can ever arrive.
  ///
  /// Refused rather than ALIASED, and note the argument differs from the grid's. There
  /// the names were not synonyms; here `ariaLabel` IS one, so admission turns on the
  /// other half of the lenient profile's rule - a shorthand earns its place by being a
  /// genuine assist to the emitting model, and a six-character key rename is not one.
  /// `live` settles it: the HTML idiom it comes from also spells a BOOLEAN, so an alias
  /// would bind a possibly-boolean prior onto a closed three-token set.
  ///
  /// Three families, grouped by the slot each points at: the ARIA attribute name, its
  /// camelCase spelling, and the un-prefixed or un-cased slot name. Declaration order is
  /// identical in every host, so which defect surfaces first is deterministic.
  static let accessibilityNearMisses: [(String, String)] = [
    ("aria-label", "label"),
    ("ariaLabel", "label"),
    ("aria-labelledby", "labelledBy"),
    ("ariaLabelledBy", "labelledBy"),
    ("labelledby", "labelledBy"),
    ("aria-describedby", "describedBy"),
    ("ariaDescribedBy", "describedBy"),
    ("describedby", "describedBy"),
    ("aria-role", "role"),
    ("ariaRole", "role"),
    ("aria-live", "liveRegion"),
    ("ariaLive", "liveRegion"),
    ("live", "liveRegion"),
    ("liveregion", "liveRegion"),
    ("aria-hidden", "hidden"),
    ("ariaHidden", "hidden"),
  ]

  static func accessibility(_ path: String, _ j: JSON) throws -> Accessibility {
    let f = try object(path, j)
    // The near-miss check runs BEFORE the slot reads, matching the FormField
    // ordering, so a trait carrying both `ariaLabel` and a well-formed `label`
    // still names the ignored key rather than decoding half the intent silently.
    try refuseNearMiss(path, f, accessibilityNearMisses)
    let liveRegion: LiveRegionKind? =
      try f["liveRegion"].map { try bareEnum("\(path).liveRegion", $0, "LiveRegionKind") }
    return Accessibility(
      label: try optBindingSlot(path, f, "label", .str),
      labelledBy: try optString(path, f, "labelledBy"),
      describedBy: try optString(path, f, "describedBy"),
      role: try optString(path, f, "role"),
      liveRegion: liveRegion,
      hidden: try optBindingSlot(path, f, "hidden", .bool),
      // Phase 1812 — the spoken rendering, an ordinary `TextSource` slot like
      // `tooltip`; inert to the visual projection.
      speak: try optTextSource(path, f, "speak"))
  }

  /// The single funnel for NODE recursion — every child, every nested slot and the root
  /// all arrive here, which is what makes one `enterNode` call bound the whole node axis.
  /// The counter is entered BEFORE the shape check below, so a document past the limit is
  /// refused for being too deep rather than for whatever the over-deep value happens to
  /// look like.
  static func node(_ path: String, _ j: JSON, _ walk: WireWalkState) throws -> Node {
    try walk.enterNode(path)
    defer { walk.exitNode() }
    let f = try object(path, j)
    let id = try string("\(path).id", try req(path, f, "id"))
    if id.isEmpty {
      throw err(.emptyNodeId, "\(path).id", "Node id is empty")
    }
    let kindValue = try req(path, f, "kind")
    let kind = try nodeKind("\(path).kind", kindValue, walk)
    let state: StateBehaviour =
      try f["state"].map { try stateBehaviour("\(path).state", $0, walk) } ?? .empty
    var style: SemanticStyle =
      try f["style"].map { try semanticStyle("\(path).style", $0) } ?? .default
    liftLegacyKindStyle(kindValue, into: &style)
    let accessibilityV: Accessibility? =
      try f["accessibility"].map { try accessibility("\(path).accessibility", $0) }
    // §3.1 (Phase 1112) — the tooltip trait, on the ENVELOPE beside
    // `accessibility` rather than inside any `kind`. A `TextSource`, so the
    // bare-string shorthand and the `I18n` form both land, and a non-text value
    // is `WRONG_TYPE` at `$.tooltip` (`reject-tooltip-nonstring`). Until this
    // change the slot was an unknown key: rule 2 tolerated it, three node
    // fixtures round-tripped with the hint silently on the floor, and the reject
    // vector decoded — the quiet half of the same defect.
    let tooltipV: TextSource? = try optTextSource(path, f, "tooltip")
    // Phase 1812 — the author-declared fallback: a full node, walked by the same
    // decoder as any nested node, preserved and never rendered by a reader that
    // decodes the kind.
    let fallbackV: NodeRef? =
      try f["fallback"].map { NodeRef(try node("\(path).fallback", $0, walk)) }
    return Node(
      id: id, kind: kind, state: state, style: style, accessibility: accessibilityV,
      tooltip: tooltipV, fallback: fallbackV)
  }

  private static func metricComparison(_ path: String, _ j: JSON) throws -> MetricComparison {
    let f = try object(path, j)
    return MetricComparison(
      label: try reqTextSource(path, f, "label"),
      value: try reqBindingSlot(path, f, "value", .float),
      format: try optCellFormatDefault(path, f, "format"),
      polarity: try optTrendPolarityDefault(path, f, "polarity"))
  }

  private static func affordance(_ path: String, _ j: JSON, set: Bool) throws -> Affordance {
    let f = try object(path, j)
    func slotCount(_ pattern: String) -> Int? {
      let stripped = pattern.replacingOccurrences(of: "{value}", with: "")
      if stripped.contains("{") || stripped.contains("}") { return nil }
      return (pattern.count - stripped.count) / "{value}".count
    }
    var patterns: [String] = []
    if let pVal = f["patterns"] {
      patterns = try array("\(path).patterns", pVal).enumerated().map { (i, item) in
        let p = try string("\(path).patterns[\(i)]", item)
        let want = set ? 1 : 0
        guard !p.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, slotCount(p) == want else {
          throw wrongType(
            "\(path).patterns[\(i)]",
            set ? "a set pattern naming exactly one {value} slot" : "a click pattern naming no slot")
        }
        return p
      }
    }
    var readPatterns: [String] = []
    if let rpVal = f["readPatterns"] {
      readPatterns = try array("\(path).readPatterns", rpVal).enumerated().map { (i, item) in
        let p = try string("\(path).readPatterns[\(i)]", item)
        guard !p.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, slotCount(p) == 0 else {
          throw wrongType("\(path).readPatterns[\(i)]", "a read pattern naming no slot")
        }
        return p
      }
    }
    var aliases: [AffordanceAlias] = []
    if let aVal = f["aliases"] {
      aliases = try array("\(path).aliases", aVal).enumerated().map { (i, item) in
        let ap = "\(path).aliases[\(i)]"
        let ao = try object(ap, item)
        return AffordanceAlias(
          alias: try reqString(ap, ao, "alias"),
          value: try reqString(ap, ao, "value"))
      }
    }
    return Affordance(
      patterns: patterns,
      readPatterns: readPatterns,
      aliases: aliases,
      description: try optString(path, f, "description"),
      clearable: try optBool(path, f, "clearable") ?? false,
      neverControllable: try optBool(path, f, "neverControllable") ?? false)
  }

  private static func selectOptionGroup(_ path: String, _ j: JSON) throws -> SelectOptionGroup {
    let f = try object(path, j)
    let values = try array("\(path).values", try req(path, f, "values")).enumerated().map {
      try string("\(path).values[\($0.0)]", $0.1)
    }
    return SelectOptionGroup(label: try reqString(path, f, "label"), values: values)
  }

  private static func checkSelectGroups(
    _ path: String, source: Binding, groups: [SelectOptionGroup]
  ) throws {
    if groups.isEmpty { return }
    let known: Set<String>?
    if case .staticValue(.options(let opts)) = source,
      !opts.contains(where: { $0.value == OPAQUE })
    {
      known = Set(opts.map(\.value))
    } else {
      known = nil
    }
    var seen: [String: (Int, String)] = [:]
    for (gi, group) in groups.enumerated() {
      for (vi, v) in group.values.enumerated() {
        let at = "\(path).groups[\(gi)].values[\(vi)]"
        if let first = seen[v] {
          throw wrongType(
            at, "a unique option value ('\(v)' is already named by group \(first.0) ('\(first.1)'))")
        }
        if let known, !known.contains(v) {
          throw wrongType(at, "an option value carried by this Select ('\(v)' is not an option)")
        }
        seen[v] = (gi, group.label)
      }
    }
  }

  private static func markdownCitations(_ path: String, _ raw: JSON?) throws -> [MarkdownCitation] {
    guard let raw else { return [] }
    let items = try array("\(path).citations", raw)
    guard !items.isEmpty else {
      throw wrongType("\(path).citations", "a non-empty citation list, or no member at all")
    }
    var seenNames: Set<String> = []
    return try items.enumerated().map { (i, item) in
      let cp = "\(path).citations[\(i)]"
      let o = try object(cp, item)
      let name = try reqString(cp, o, "name")
      let isToken = !name.isEmpty && name.unicodeScalars.allSatisfy { s in
        (s.value >= 65 && s.value <= 90) || (s.value >= 97 && s.value <= 122)
          || (s.value >= 48 && s.value <= 57) || s == "-" || s == "_"
      }
      guard isToken else {
        throw wrongType("\(cp).name", "a citation name of letters, digits, '-' and '_'")
      }
      guard seenNames.insert(name).inserted else {
        throw wrongType("\(cp).name", "a citation name no other citation in this list uses")
      }
      let reference = try reqString(cp, o, "reference")
      let label = try optTextSource(cp, o, "label")
      return MarkdownCitation(label: label, name: name, reference: reference)
    }
  }

  private static func tableCitations(
    _ path: String, _ raw: JSON?, rows: [[TextSource]]
  ) throws -> [TableCitation] {
    guard let raw else { return [] }
    let items = try array("\(path).citations", raw)
    guard !items.isEmpty else {
      throw wrongType("\(path).citations", "a non-empty citation list, or no member at all")
    }
    struct CellKey: Hashable {
      let row: Int
      let col: Int
    }
    var seenCells: Set<CellKey> = []
    return try items.enumerated().map { (i, item) in
      let cp = "\(path).citations[\(i)]"
      let o = try object(cp, item)
      let row = try reqInt(cp, o, "row")
      let column = try reqInt(cp, o, "column")
      let reference = try reqString(cp, o, "reference")
      let label = try optTextSource(cp, o, "label")
      guard row >= 0 && row < rows.count else {
        throw wrongType("\(cp).row", "a row index this table has")
      }
      guard column >= 0 && column < rows[row].count else {
        throw wrongType("\(cp).column", "a column index the cited row has")
      }
      guard seenCells.insert(CellKey(row: row, col: column)).inserted else {
        throw wrongType(cp, "a cell no other citation in this list names")
      }
      return TableCitation(column: column, label: label, reference: reference, row: row)
    }
  }

  private static func chartScale(_ path: String, _ j: JSON) throws -> ChartScale {
    let f = try object(path, j)
    switch try unionTag(path, try disc(path, f), ChartScaleTag.self) {
    case .sequential:
      return .sequential(min: try optFloat(path, f, "min"), max: try optFloat(path, f, "max"))
    case .diverging:
      return .diverging(
        midpoint: try optFloat(path, f, "midpoint"),
        min: try optFloat(path, f, "min"),
        max: try optFloat(path, f, "max"))
    }
  }

  private static func chartInterval(_ path: String, _ j: JSON) throws -> ChartInterval {
    let f = try object(path, j)
    return ChartInterval(low: try reqString(path, f, "low"), high: try reqString(path, f, "high"))
  }

  private static func chartSort(_ path: String, _ j: JSON) throws -> ChartSort {
    let f = try object(path, j)
    return ChartSort(
      field: try reqString(path, f, "field"),
      direction: try bareEnum("\(path).direction", try req(path, f, "direction"), "SortDirection"))
  }

  private static func rangePair(_ path: String, _ j: JSON) throws -> RangePair {
    let f = try object(path, j)
    return RangePair(max: try reqFloat(path, f, "max"), min: try reqFloat(path, f, "min"))
  }

  private static func curveScale(_ path: String, _ j: JSON) throws -> RangePair {
    let pair = try rangePair(path, j)
    guard pair.min.isFinite && pair.max.isFinite && pair.min < pair.max else {
      throw wrongType(path, "a scale {max, min} with finite ends and min below max")
    }
    return pair
  }

  private static func validateCurveKnots(_ path: String, _ raw: JSON) throws {
    let items = try array(path, raw)
    var knots: [(Double, Double)] = []
    knots.reserveCapacity(items.count)
    for (k, item) in items.enumerated() {
      guard case .array(let pair) = item, pair.count == 2 else {
        throw wrongType(path, "knot \(k) is not an [x, y] pair of numbers")
      }
      do {
        let x = try float(path, pair[0])
        let y = try float(path, pair[1])
        knots.append((x, y))
      } catch {
        throw wrongType(path, "knot \(k) is not an [x, y] pair of numbers")
      }
    }
    guard knots.count >= 2 else {
      throw wrongType(path, "\(knots.count) knot(s); a curve needs at least two")
    }
    for k in 0..<knots.count {
      let (x, y) = knots[k]
      guard x.isFinite && y.isFinite else {
        throw wrongType(path, "knot \(k) is not finite")
      }
      if k > 0 {
        let (px, py) = knots[k - 1]
        guard x > px else {
          throw wrongType(path, "knot \(k)'s x does not strictly increase on knot \(k - 1)'s")
        }
        let dx = x - px
        let dy = y - py
        guard dx.isFinite && dy.isFinite && (dy / dx).isFinite else {
          throw wrongType(path, "segment from knot \(k - 1) to knot \(k) overflows")
        }
      }
    }
  }

  private static func drawingAxisBinding(
    _ path: String, _ j: JSON, isZoom: Bool
  ) throws -> DrawingAxisBinding {
    let f = try object(path, j)
    let stateKey = try reqString(path, f, "stateKey")
    guard !stateKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw wrongType("\(path).stateKey", "a non-empty stateKey string")
    }
    guard !stateKey.hasPrefix("host.") else {
      throw wrongType("\(path).stateKey", "a stateKey outside the host-reserved 'host.' prefix")
    }
    let initial = try optFloat(path, f, "initial")
    if let initial, !initial.isFinite {
      throw wrongType("\(path).initial", "a finite JSON number")
    }
    let min = try optFloat(path, f, "min")
    if let min, !min.isFinite {
      throw wrongType("\(path).min", "a finite JSON number")
    }
    let max = try optFloat(path, f, "max")
    if let max, !max.isFinite {
      throw wrongType("\(path).max", "a finite JSON number")
    }
    let sensitivity = try optFloat(path, f, "sensitivity")
    if let sensitivity {
      guard sensitivity.isFinite && sensitivity != 0 else {
        throw wrongType("\(path).sensitivity", "a finite non-zero sensitivity factor")
      }
    }
    let step = try optFloat(path, f, "step")
    if let step {
      guard step.isFinite && step > 0 else {
        throw wrongType("\(path).step", "a finite strictly-positive step (> 0)")
      }
    }
    if isZoom {
      if let min, min <= 0 {
        throw wrongType("\(path).min", "a strictly-positive zoom minimum (> 0)")
      }
      if let max, max <= 0 {
        throw wrongType("\(path).max", "a strictly-positive zoom maximum (> 0)")
      }
      let effMin = min ?? 0.25
      let effMax = max ?? 4.0
      guard effMin <= effMax else {
        throw wrongType(path, "ordered effective zoom bounds (min <= max)")
      }
      if let initial, initial < effMin || initial > effMax {
        throw wrongType("\(path).initial", "a zoom initial value inside effective bounds")
      }
    } else {
      if let min, let max, min > max {
        throw wrongType(path, "ordered bounds (min <= max)")
      }
      if let initial {
        if let min, initial < min {
          throw wrongType("\(path).initial", "an initial value within declared [min, max] bounds")
        }
        if let max, initial > max {
          throw wrongType("\(path).initial", "an initial value within declared [min, max] bounds")
        }
      }
    }
    return DrawingAxisBinding(
      initial: initial, max: max, min: min, sensitivity: sensitivity, stateKey: stateKey, step: step)
  }

  private static func drawingManipulation(_ path: String, _ j: JSON) throws -> DrawingManipulation {
    let f = try object(path, j)
    let x = try f["x"].map { try drawingAxisBinding("\(path).x", $0, isZoom: false) }
    let y = try f["y"].map { try drawingAxisBinding("\(path).y", $0, isZoom: false) }
    let panX = try f["panX"].map { try drawingAxisBinding("\(path).panX", $0, isZoom: false) }
    let panY = try f["panY"].map { try drawingAxisBinding("\(path).panY", $0, isZoom: false) }
    let zoom = try f["zoom"].map { try drawingAxisBinding("\(path).zoom", $0, isZoom: true) }
    let reset = try optBool(path, f, "reset") ?? false
    let channels: [(String, DrawingAxisBinding)] = [
      x.map { ("x", $0) }, y.map { ("y", $0) }, panX.map { ("panX", $0) },
      panY.map { ("panY", $0) }, zoom.map { ("zoom", $0) },
    ].compactMap { $0 }
    guard !channels.isEmpty else {
      throw wrongType(path, "at least one manipulation channel ('x', 'y', 'panX', 'panY', or 'zoom')")
    }
    var seen: [String: String] = [:]
    for (ch, b) in channels {
      if let first = seen[b.stateKey] {
        throw wrongType(
          "\(path).\(ch).stateKey",
          "a unique stateKey across manipulation channels ('\(b.stateKey)' is already bound by '\(first)')")
      }
      seen[b.stateKey] = ch
    }
    return DrawingManipulation(panX: panX, panY: panY, reset: reset, x: x, y: y, zoom: zoom)
  }

  private static func drawingHandles(_ path: String, _ raw: JSON?) throws -> [DrawingHandle] {
    guard let raw else { return [] }
    let items = try array(path, raw)
    guard items.count <= 64 else {
      throw wrongType(path, "at most 64 handles (got \(items.count))")
    }
    let handles: [DrawingHandle] = try items.enumerated().map { (i, item) in
      let hp = "\(path)[\(i)]"
      let f = try object(hp, item)
      let id = try reqString(hp, f, "id")
      guard !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw wrongType("\(hp).id", "a non-empty handle id string")
      }
      let label = try reqTextSource(hp, f, "label")
      let xStateKey = try optString(hp, f, "xStateKey")
      if let xk = xStateKey {
        guard !xk.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
          throw wrongType("\(hp).xStateKey", "a non-empty stateKey string")
        }
        guard !xk.hasPrefix("host.") else {
          throw wrongType("\(hp).xStateKey", "a stateKey outside 'host.'")
        }
      }
      let yStateKey = try optString(hp, f, "yStateKey")
      if let yk = yStateKey {
        guard !yk.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
          throw wrongType("\(hp).yStateKey", "a non-empty stateKey string")
        }
        guard !yk.hasPrefix("host.") else {
          throw wrongType("\(hp).yStateKey", "a stateKey outside 'host.'")
        }
      }
      guard xStateKey != nil || yStateKey != nil else {
        throw wrongType(hp, "at least one bound axis ('xStateKey' or 'yStateKey')")
      }
      if let xk = xStateKey, let yk = yStateKey, xk == yk {
        throw wrongType("\(hp).yStateKey", "a distinct yStateKey from xStateKey")
      }
      func readCoord(_ coordName: String, _ boundsName: String) throws -> (Double?, RangePair?) {
        let c = try optFloat(hp, f, coordName)
        if let c, !c.isFinite {
          throw wrongType("\(hp).\(coordName)", "a finite JSON number")
        }
        var b: RangePair? = nil
        if let bv = f[boundsName] {
          let bp = "\(hp).\(boundsName)"
          let bo = try object(bp, bv)
          let lo = try reqFloat(bp, bo, "min")
          guard lo.isFinite else { throw wrongType("\(bp).min", "a finite JSON number") }
          let hi = try reqFloat(bp, bo, "max")
          guard hi.isFinite else { throw wrongType("\(bp).max", "a finite JSON number") }
          guard lo <= hi else { throw wrongType(bp, "ordered bounds (min <= max)") }
          if let c, c < lo || c > hi {
            throw wrongType("\(hp).\(coordName)", "a coordinate inside declared \(boundsName)")
          }
          b = RangePair(max: hi, min: lo)
        }
        return (c, b)
      }
      let (x, xBounds) = try readCoord("x", "xBounds")
      let (y, yBounds) = try readCoord("y", "yBounds")
      let step = try optFloat(hp, f, "step")
      if let step, !step.isFinite || step <= 0 {
        throw wrongType("\(hp).step", "a finite strictly-positive step (> 0)")
      }
      let hitRadius = try optFloat(hp, f, "hitRadius")
      if let hitRadius, !hitRadius.isFinite || hitRadius <= 0 {
        throw wrongType("\(hp).hitRadius", "a finite strictly-positive hitRadius (> 0)")
      }
      return DrawingHandle(
        hitRadius: hitRadius, id: id, label: label, step: step,
        x: x, xBounds: xBounds, xStateKey: xStateKey,
        y: y, yBounds: yBounds, yStateKey: yStateKey)
    }
    var seenIds: Set<String> = []
    var seenKeys: [String: String] = [:]
    for (idx, h) in handles.enumerated() {
      guard seenIds.insert(h.id).inserted else {
        throw wrongType("\(path)[\(idx)].id", "a unique handle id")
      }
      for (field, key) in [("xStateKey", h.xStateKey), ("yStateKey", h.yStateKey)] {
        if let key {
          if let owner = seenKeys[key] {
            throw wrongType(
              "\(path)[\(idx)].\(field)",
              "a unique stateKey across handles (already bound by '\(owner)')")
          }
          seenKeys[key] = "handles[\(idx)].\(field)"
        }
      }
    }
    return handles
  }

  private static func checkDrawingCrossSlot(
    _ path: String, handles: [DrawingHandle], manipulation: DrawingManipulation?
  ) throws {
    guard !handles.isEmpty, let m = manipulation else { return }
    var manipKeys: [String: String] = [:]
    if let b = m.x { manipKeys[b.stateKey] = "manipulation.x" }
    if let b = m.y { manipKeys[b.stateKey] = "manipulation.y" }
    if let b = m.panX { manipKeys[b.stateKey] = "manipulation.panX" }
    if let b = m.panY { manipKeys[b.stateKey] = "manipulation.panY" }
    if let b = m.zoom { manipKeys[b.stateKey] = "manipulation.zoom" }
    for (idx, h) in handles.enumerated() {
      for (field, key) in [("xStateKey", h.xStateKey), ("yStateKey", h.yStateKey)] {
        if let key, let owner = manipKeys[key] {
          throw wrongType(
            "\(path).handles[\(idx)].\(field)",
            "a unique stateKey across manipulation and handles ('\(key)' is already bound by '\(owner)')")
        }
      }
    }
  }

  private static func themeScope(_ path: String, _ j: JSON) throws -> [String: String] {
    let f = try object(path, j)
    var out: [String: String] = [:]
    for (k, raw) in f.sorted(by: { $0.key < $1.key }) {
      let entryPath = "\(path).\(k)"
      let v = try string(entryPath, raw)
      guard isFuaranCustomPropertyName(k) else {
        throw wrongType(entryPath, "themeScope property name matching '^--fuaran-[a-z0-9-]+$'")
      }
      if v.unicodeScalars.count > WireLimits.maxStringLength {
        throw err(
          .limitExceeded, entryPath,
          "themeScope value for '\(k)' exceeds maxStringLength (\(WireLimits.maxStringLength))")
      }
      guard isSafeThemeScopeValue(v) else {
        throw wrongType(entryPath, "non-empty safe CSS custom property value")
      }
      out[k] = v
    }
    return out
  }

  private static func isFuaranCustomPropertyName(_ name: String) -> Bool {
    guard name.hasPrefix("--fuaran-") else { return false }
    let rest = name.dropFirst("--fuaran-".count)
    return !rest.isEmpty && rest.unicodeScalars.allSatisfy { s in
      (s.value >= 97 && s.value <= 122) || (s.value >= 48 && s.value <= 57) || s == "-"
    }
  }

  private static func isSafeThemeScopeValue(_ value: String) -> Bool {
    guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
    var stack: [Character] = []
    for ch in value {
      if ch == ";" || ch == "{" || ch == "}" || ch == "\\" || ch == "<" || ch == ">" {
        return false
      }
      for scalar in ch.unicodeScalars {
        if scalar.value < 0x20 || scalar.value == 0x7f { return false }
      }
      switch ch {
      case "(": stack.append(")")
      case "[": stack.append("]")
      case "{": stack.append("}")
      case ")", "]", "}":
        guard let expected = stack.popLast(), expected == ch else { return false }
      default: break
      }
    }
    guard stack.isEmpty, !value.contains("/*") else { return false }
    let squashed = String(value.filter { !$0.isWhitespace }).lowercased()
    for fnName in ["url(", "expression(", "image-set(", "src(", "cross-fade("] {
      if squashed.contains(fnName) { return false }
    }
    return true
  }

  private static func keyBindings(_ path: String, _ j: JSON) throws -> [KeyBinding] {
    let items = try array(path, j)
    var seen: Set<BoxKey> = []
    return try items.enumerated().map { (i, item) in
      let kp = "\(path)[\(i)]"
      let o = try object(kp, item)
      let key: BoxKey = try bareEnum("\(kp).key", try req(kp, o, "key"), "BoxKey")
      guard seen.insert(key).inserted else {
        throw wrongType("\(kp).key", "unique BoxKey entries across Box.keyBindings")
      }
      return KeyBinding(action: try reqAction(kp, o, "action"), key: key)
    }
  }

  private static func liftLegacyKindStyle(_ kindValue: JSON, into style: inout SemanticStyle) {
    guard case .object(let k) = kindValue, case .string(let tag)? = k["$type"] else { return }
    func liftTone(_ t: ToneVariant) {
      if style.tone == .default && t != .default { style.tone = t }
    }
    func liftAppearance(_ a: Appearance) {
      if style.appearance == .auto && a != .auto { style.appearance = a }
    }
    let isCardBox = (tag == "Card") || (tag == "Box" && k["role"] == .string("Card"))
    if isCardBox {
      if style.surface == .auto { style.surface = .region }
      if style.appearance == .auto { style.appearance = .outline }
      return
    }
    switch tag {
    case "Badge":
      if let raw = k["variant"], let t = try? legacyBadgeVariant("$.kind.variant", raw) {
        liftTone(t)
      }
    case "Button":
      if let raw = k["variant"], let (t, a) = try? legacyButtonVariant("$.kind.variant", raw) {
        liftTone(t)
        liftAppearance(a)
      }
    case "Heading":
      if let raw = k["variant"], let r = try? legacyHeadingVariant("$.kind.variant", raw),
        style.role == .none && r != .none
      {
        style.role = r
      }
    case "Callout", "Progress", "Toast", "Icon":
      if let raw = k["tone"], let t = try? toneVariant("$.kind.tone", raw) {
        liftTone(t)
      }
    case "Metric":
      if let raw = k["tone"], let t = try? toneVariant("$.kind.tone", raw) { liftTone(t) }
      if let raw = k["weight"],
        let w: StyleWeight = try? bareEnum("$.kind.weight", raw, "StyleWeight"),
        style.weight == .standard && w != .standard
      {
        style.weight = w
      }
      if let raw = k["emphasis"], let e = try? emphasisEnum("$.kind.emphasis", raw),
        style.emphasis == .normal && e != .normal
      {
        style.emphasis = e
      }
    case "Fact":
      if let raw = k["tone"], let t = try? toneVariant("$.kind.tone", raw) { liftTone(t) }
      if let raw = k["emphasis"], (try? emphasisFlag("$.kind.emphasis", raw)) == true,
        style.emphasis == .normal
      {
        style.emphasis = .loud
      }
    case "LabelValueRow":
      if let raw = k["emphasis"], (try? emphasisFlag("$.kind.emphasis", raw)) == true,
        style.emphasis == .normal
      {
        style.emphasis = .loud
      }
    default: break
    }
  }
}
