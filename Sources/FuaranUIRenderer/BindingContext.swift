// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Diametrical Ltd.
//
// The render-side `Binding` resolver — the "BindingContext mirror sufficient for
// rendering" Phase 540 calls for. It resolves a static-or-state-backed value to
// a display string; the full state round-trip (write-back, live queries,
// transforms) is Phase 541. Reactive, closure-bearing, and host-owned sources
// (`query` / `filter` / `selection` / `computed` / `transform` / `invoke`) have
// no wire-surviving value here, so they resolve to empty — a deliberate
// render-only floor, not a silent drop.
//
// Pure (no SwiftUI): compiles on every platform. The `switch`es over the sealed
// `Binding` / `TextSource` / `StaticValue` hierarchies are exhaustive with no
// `default`, so a new wire case is a build error until its arm lands.

import Foundation
import FuaranUI

/// The ambient render context: seed state for `State`-backed bindings plus the
/// optional coverage sink threaded to every projected node.
public struct BindingContext: Sendable {
  /// State-key -> current value, seeding `State`-backed bindings for the render.
  public var state: [String: JSON]
  /// Node id -> the resolved rows of that row-bearing node, seeded by the host
  /// from `FuaranTreeSession.resolvedRows(nodeId:)`.
  ///
  /// Rows arrive through this channel rather than out of the tree because a
  /// COMPUTED feed cannot ride the tree: a row-context `Transform` resolves to
  /// a collection, which the wire's `Static` slot erases to `"<opaque>"`
  /// (§2 rule 11). The core evaluates and the host seeds; this stays pure,
  /// exactly as `state` does — no FFI crosses into the renderer.
  ///
  /// fuaran#665 narrowed *which* feeds that argument covers, and did not retire
  /// it: an AUTHORED rows feed (`Static` / `State`) is now typed on the wire and
  /// does ride the tree, while a `Transform`- or `Query`-sourced feed still
  /// resolves only through the core. The seam is unchanged and still needed —
  /// the host seeds both through this one channel, so the renderer needs no
  /// per-source knowledge.
  ///
  /// An **absent** entry is not an empty grid. It means nothing has been seeded
  /// for that node, which reads as `.notResolved` at the render site: a loading
  /// surface. Only an explicit `.rows([])` asserts emptiness.
  public var rows: [String: ResolvedRows]
  /// The render-coverage sink, or nil in production (no tracking).
  public var coverage: RenderCoverage?

  public init(
    state: [String: JSON] = [:],
    rows: [String: ResolvedRows] = [:],
    coverage: RenderCoverage? = nil
  ) {
    self.state = state
    self.rows = rows
    self.coverage = coverage
  }

  /// The resolved rows seeded for `nodeId`, or `.notResolved` when nothing has
  /// been seeded — the one place that default is decided, so no render arm has
  /// to remember it.
  public func rows(for nodeId: String) -> ResolvedRows {
    rows[nodeId] ?? .notResolved
  }

  public static let empty = BindingContext()

  /// Return the raw JSON value backing a static or state-bound source when available locally.
  public func resolveJSON(_ binding: Binding) -> JSON? {
    switch binding {
    case .staticValue(.ast(let j)): return j
    case .state(let key, let defaultValue):
      if let v = state[key] { return v }
      if case .ast(let j) = defaultValue { return j }
      return nil
    default: return nil
    }
  }

  /// Resolve a `Select.source` binding to its ordered option items when locally available.
  public func resolveSelectOptions(_ binding: Binding) -> [SelectOptionItem] {
    switch binding {
    case .staticValue(let sv): return selectOptionsFromStatic(sv)
    case .state(let key, let defaultValue):
      if let v = state[key] { return selectOptionsFromJSON(v) }
      return selectOptionsFromStatic(defaultValue)
    default: return []
    }
  }

  private func selectOptionsFromStatic(_ value: StaticValue) -> [SelectOptionItem] {
    switch value {
    case .options(let opts):
      return opts.filter { $0.value != "<opaque>" }.map {
        SelectOptionItem(value: $0.value, label: resolveText($0.label))
      }
    case .stringList(let xs):
      return xs.filter { $0 != "<opaque>" }.map { SelectOptionItem(value: $0, label: $0) }
    case .ast(let j): return selectOptionsFromJSON(j)
    default: return []
    }
  }

  private func selectOptionsFromJSON(_ value: JSON) -> [SelectOptionItem] {
    guard case .array(let arr) = value else { return [] }
    var items: [SelectOptionItem] = []
    for item in arr {
      switch item {
      case .string(let s):
        if s != "<opaque>" { items.append(SelectOptionItem(value: s, label: s)) }
      case .object(let obj):
        guard case .string(let v)? = obj["value"], v != "<opaque>" else { continue }
        let label: String
        if case .string(let l)? = obj["label"] {
          label = l
        } else {
          label = v
        }
        items.append(SelectOptionItem(value: v, label: label))
      default: break
      }
    }
    return items
  }

  /// Resolve a `Binding` to a display string. Exhaustive over the sealed DU.
  public func resolve(_ binding: Binding) -> String {
    switch binding {
    case .staticValue(let v): return flatten(v)
    case .state(let key, let defaultValue):
      return state[key].map(jsonScalar) ?? flatten(defaultValue)
    case .query: return ""
    // A declared defaultValue is the render floor's static seed for the
    // host-owned filter / selection stores (0.2.x).
    case .filter(_, let defaultValue): return defaultValue.map(flatten) ?? ""
    case .selection(_, let defaultValue, _): return defaultValue.map(flatten) ?? ""
    case .computed: return ""
    // The host clock supplies the instant. The render floor has no clock seam of its own
    // (that is host work, like `format`'s number/date rendering below), so it resolves
    // empty rather than inventing a time that would then differ from the host's.
    case .now: return ""
    case .i18n(let key, _): return key
    case .local(_, _, _, let initialFrom, _): return resolve(initialFrom)
    case .format(_, _, let source):
      // Render floor: show the underlying value; number/date formatting is
      // applied by the host in Phase 541.
      return resolve(source)
    // A DERIVED value this floor cannot compute is ABSENT, not empty: the host
    // owns the evaluator, so answering anything else would invent a figure.
    // Phase 1534 — `expr` joins `transform` on exactly those terms.
    case .transform, .expr: return ""
    case .invoke: return ""
    }
  }

  /// Resolve a `TextSource` to a display string. Exhaustive over the sealed DU.
  public func resolveText(_ text: TextSource) -> String {
    switch text {
    case .literal(let s): return s
    case .bound(let b): return resolve(b)
    case .i18n(let key, _): return key
    }
  }

  public func resolveInt(_ binding: Binding, _ fallback: Int) -> Int {
    Int(resolve(binding).trimmingCharacters(in: .whitespaces)) ?? fallback
  }

  public func resolveFloat(_ binding: Binding, _ fallback: Double) -> Double {
    Double(resolve(binding).trimmingCharacters(in: .whitespaces)) ?? fallback
  }

  public func resolveBool(_ binding: Binding?) -> Bool {
    guard let binding else { return false }
    return resolve(binding).trimmingCharacters(in: .whitespaces).lowercased() == "true"
  }

  /// Resolve a numeric-sequence slot to the series it carries (Phase 1099).
  ///
  /// The other `resolve*` helpers go through the display string and parse back,
  /// which is right for a scalar and wrong for a series: the string form joins
  /// with `", "` and prints each element through `numberString`, so a round trip
  /// through it would lose a non-finite element to the very formatting the
  /// sparkline goldens exist to pin. This reads the typed payload instead, and
  /// returns an EMPTY series where there is none — the caller's `nil` case is
  /// "nothing to draw", which an empty series already says.
  public func resolveNumbers(_ binding: Binding) -> [Double] {
    switch binding {
    case .staticValue(let v): return numbers(v)
    case .state(let key, let defaultValue):
      if let value = state[key] { return jsonNumbers(value) }
      return numbers(defaultValue)
    case .filter(_, let defaultValue), .selection(_, let defaultValue, _):
      return defaultValue.map(numbers) ?? []
    case .local(_, _, _, let initialFrom, _): return resolveNumbers(initialFrom)
    case .format(_, _, let source): return resolveNumbers(source)
    // A series this floor cannot resolve is an ABSENT series, not a zero-length
    // reading of one: the host owns queries, compute and the clock, so answering
    // anything else would be inventing data.
    case .query, .computed, .now, .i18n, .transform, .expr, .invoke: return []
    }
  }

  private func numbers(_ value: StaticValue) -> [Double] {
    switch value {
    case .floatSeq(let ns): return ns
    case .ast(let j): return jsonNumbers(j)
    case .options, .stringOpt, .stringList, .markers, .floatPair, .stringPair: return []
    }
  }

  /// A raw JSON array read as a series — **one reading per element**
  /// (WIRE_FORMAT.md §24.7).
  ///
  /// A value the host wrote is not a wire document: the decode path at a
  /// float-sequence slot TYPES its elements and refuses a foreign one outright,
  /// so the only place a foreign element can exist is a host store, and this is
  /// where it arrives. §24.7 says what happens to it, and the rule is the
  /// element rule: **a host MUST NOT drop such an element, truncate the sequence
  /// at it, or abandon the whole sequence because of it.**
  ///
  /// A `compactMap` here — which is what this read was until the obligation
  /// landed — does the first of the three, and it is the most misleading of
  /// them: a series index IS a position, so dropping element 1 does not leave a
  /// gap at 1, it slides every later reading one place left. The chart is then
  /// not missing a point, it is showing the wrong points at the wrong places,
  /// and it looks entirely plausible doing it. The sentinel says "there is no
  /// number here" in the position where the number is not, which is the only
  /// answer that neither invents data nor destroys it.
  ///
  /// A value that is not an array at all reads as NO series rather than as a
  /// one-element one. That is the ordinary unresolved case §24.1 leaves open —
  /// the host holds something that is not a sequence, so no element is read and
  /// none is dropped — and it is distinct from the case this rule governs.
  private func jsonNumbers(_ value: JSON) -> [Double] {
    guard case .array(let items) = value else { return [] }
    return items.map(floatSeqElement)
  }

  /// One element of a float sequence, read by §7's rule for a float.
  ///
  /// **The accept set is CLOSED**: a JSON number, or one of the three quoted
  /// sentinel spellings `"NaN"` / `"Infinity"` / `"-Infinity"`, exactly as the
  /// decoder's float reader admits them. Anything else reads as NaN.
  ///
  /// A decimal string such as `"3.5"` is therefore NOT a number here, and the
  /// temptation to admit it is the whole reason the claim is written down.
  /// Accepting any string this runtime's own `Double(_:)` accepts would make
  /// the accept set SWIFT's rather than the format's — it takes `"0x1p-2"`,
  /// `"1_0"`, `"inf"` and `"+1"`, none of which any other host's parser takes
  /// the same way — so one store would draw different pictures on two
  /// conformant surfaces. It would also contradict the DECODE path at this same
  /// slot, which refuses `[1,"3.5",3]` outright, so a document could not carry
  /// the value this resolver would accept and the two halves of one slot would
  /// disagree about what a number is.
  ///
  /// Exhaustive with no `default`, so a new `JSON` case is a build error here
  /// rather than silently joining the sentinel branch.
  private func floatSeqElement(_ item: JSON) -> Double {
    switch item {
    case .number(let n): return n
    case .string("NaN"): return Double.nan
    case .string("Infinity"): return Double.infinity
    case .string("-Infinity"): return -Double.infinity
    case .null, .bool, .string, .array, .object: return Double.nan
    }
  }

  /// Flatten a typed `Static` payload slot to a display string. Exhaustive.
  func flatten(_ value: StaticValue) -> String {
    switch value {
    case .ast(let j): return jsonScalar(j)
    case .options(let opts): return opts.map { resolveText($0.label) }.joined(separator: ", ")
    case .stringOpt(let s): return s ?? ""
    case .stringList(let xs): return xs.joined(separator: ", ")
    case .floatSeq(let ns): return ns.map(numberString).joined(separator: ", ")
    case .markers(let ms): return ms.map { resolveText($0.label) }.joined(separator: ", ")
    case .floatPair(let a, let b): return "\(numberString(a)) – \(numberString(b))"
    // 0.7.0 — the DateRange ISO pair. Same en-dash join as the numeric pair; the
    // ends are already ISO-8601 display strings, so no formatting is owed.
    case .stringPair(let from, let to): return "\(from) – \(to)"
    }
  }
}

/// Flatten a raw `JSON` value to a human display string (render-only).
/// Exhaustive over `JSON`.
func jsonScalar(_ value: JSON) -> String {
  switch value {
  case .null: return ""
  case .bool(let b): return b ? "true" : "false"
  case .number(let n): return numberString(n)
  case .string(let s): return s
  case .array(let items): return items.map(jsonScalar).joined(separator: ", ")
  case .object(let members):
    return members.sorted { $0.key < $1.key }
      .map { "\($0.key): \(jsonScalar($0.value))" }.joined(separator: ", ")
  }
}

/// Print an integral `Double` without a trailing `.0` (the wire carries all
/// numbers as `Double`, but a level / count reads better as `3` than `3.0`).
func numberString(_ d: Double) -> String {
  if d.isFinite, d == d.rounded(), abs(d) < 1e15 { return String(Int(d)) }
  return String(d)
}

// ── Grid-cell lowering (Phase 752) ───────────────────────────────────────────
//
// Pure functions, deliberately OUTSIDE the SwiftUI-gated renderer file. They carry
// the load-bearing semantics — most of all the tone lookup's unmapped fallback —
// and a helper that lives inside `#if canImport(SwiftUI)` can only ever be tested
// on macOS. Here they are exercised on every platform.

/// Project a row property to its display text. The canonical text of the
/// datum, not a formatted rendering — `CellFormat` is applied separately, and
/// only where the cell's own semantics call for it, because a tone map's keys
/// are the author's raw values and keying on a formatted string would not
/// match them.
func projectRowFieldString(_ row: JSON, _ field: String) -> String {
  guard case .object(let fields) = row, let value = fields[field] else { return "" }
  switch value {
  case .string(let s): return s
  case .bool(let b): return b ? "true" : "false"
  // Through the module's one number printer, not a second inline copy — a
  // private reader here is how a cell would come to spell `3` where the rest of
  // the renderer spells `3.0`, and a tone map keyed on the author's raw values
  // would then miss.
  case .number(let n): return numberString(n)
  case .null, .array, .object: return ""
  }
}

/// Apply a column's `CellFormat` to a projected value, for the cell kinds that
/// display a formatted datum. Unknown / structural formats fall through to the
/// canonical text rather than inventing a rendering.
/// Render an elapsed duration. `unit` says what the raw number counts; `style` picks the
/// spelling: `1h 5m` / `01:05:00` / `1 hour 5 minutes`.
func formatDuration(_ raw: Double, _ unit: DurationUnit, _ style: DurationStyle) -> String {
  let seconds: Double =
    switch unit {
    case .seconds: raw
    case .minutes: raw * 60
    case .hours: raw * 3600
    }
  let total = Int(seconds.rounded())
  let h = total / 3600
  let m = (total % 3600) / 60
  let s = total % 60
  switch style {
  case .clock:
    return String(format: "%02d:%02d:%02d", locale: nil, h, m, s)
  case .compact:
    var parts: [String] = []
    if h > 0 { parts.append("\(h)h") }
    if m > 0 { parts.append("\(m)m") }
    if s > 0 || parts.isEmpty { parts.append("\(s)s") }
    return parts.joined(separator: " ")
  case .long:
    func plural(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }
    var parts: [String] = []
    if h > 0 { parts.append(plural(h, "hour")) }
    if m > 0 { parts.append(plural(m, "minute")) }
    if s > 0 || parts.isEmpty { parts.append(plural(s, "second")) }
    return parts.joined(separator: " ")
  }
}

// **Every numeric rendering here passes `locale: nil` EXPLICITLY, and the
// explicitness is the point (Phase 1541).** A formatted datum crosses the wire
// as text and is compared, keyed and re-parsed downstream — a column's tone map
// is keyed on the author's raw value, a test's golden is a literal — so a
// decimal comma is not a presentation preference here, it is a different string.
// `String(format:)` is already non-localised when no locale is given, so this
// changes no output; what it changes is that the invariance is now STATED at the
// call site rather than resting on a default, and the obvious "improvement" —
// passing `Locale.current` so numbers look native — is now visibly a decision
// someone would have to make rather than an omission they could fall into. The
// sibling Kotlin surface has to spell the same intent as `Locale.ROOT`, where the
// default runs the other way and the omission is a live defect; the two now agree
// by construction. Localisation of a DISPLAYED number belongs to the wire's own
// `Format` binding with its declared locale, not to this floor.
func formatCellValue(_ text: String, _ format: CellFormat) -> String {
  guard let n = Double(text) else { return text }
  switch format {
  case .none, .dateTime, .custom: return text
  case .number(let decimals, _): return String(format: "%.\(decimals ?? 0)f", locale: nil, n)
  case .currency(let code, let decimals, _):
    return "\(code) \(String(format: "%.\(decimals ?? 2)f", locale: nil, n))"
  case .percent(let decimals, _):
    return String(format: "%.\(decimals ?? 0)f%%", locale: nil, n * 100)
  case .significantDigits(let digits): return String(format: "%.\(digits)g", locale: nil, n)
  case .duration(let unit, let style): return formatDuration(n, unit, style)
  // Relative time needs a REFERENCE instant to be relative to, which is host state
  // (`Binding.now`), not something this pure formatter holds. Rendering the raw count
  // with its unit is honest; inventing "3 minutes ago" against the render-floor clock
  // would disagree with the host the moment one exists.
  case .relativeTime(let unit): return "\(text) \(unit.rawValue.lowercased())"
  }
}

public struct SelectOptionItem: Equatable, Sendable {
  public let value: String
  public let label: String

  public init(value: String, label: String) {
    self.value = value
    self.label = label
  }
}

public struct SelectOptionSection: Equatable, Sendable {
  public let label: String?
  public let options: [SelectOptionItem]

  public init(label: String?, options: [SelectOptionItem]) {
    self.label = label
    self.options = options
  }
}

/// Partition decoded `Select` options into labelled sections in declared group order,
/// preserving `source` order within each group and placing ungrouped items last under
/// a `nil` section label (WIRE_FORMAT §3.6 / Phase 2574).
public func selectOptionSections(
  items: [SelectOptionItem], groups: [SelectOptionGroup]
) -> [SelectOptionSection] {
  if items.isEmpty { return [] }
  if groups.isEmpty { return [SelectOptionSection(label: nil, options: items)] }
  let groupedValues = Set(groups.flatMap { $0.values })
  var sections: [SelectOptionSection] = []
  for group in groups {
    let want = Set(group.values)
    let matched = items.filter { want.contains($0.value) }
    if !matched.isEmpty {
      sections.append(SelectOptionSection(label: group.label, options: matched))
    }
  }
  let ungrouped = items.filter { !groupedValues.contains($0.value) }
  if !ungrouped.isEmpty {
    sections.append(SelectOptionSection(label: nil, options: ungrouped))
  }
  return sections
}

public func selectOptionSections(
  sourceJSON: JSON?, groups: [SelectOptionGroup]
) -> [SelectOptionSection] {
  guard let sourceJSON else { return [] }
  let items = BindingContext.empty.resolveSelectOptions(.staticValue(.ast(sourceJSON)))
  return selectOptionSections(items: items, groups: groups)
}

/// Lower a `TonedPill` cell for one row: the named field's text IS the pill's
/// label, and its tone is the map's entry for that text, or `defaultTone` for
/// a value the map does not mention.
///
/// The whole of the declarative pill's semantics, in one function, because a
/// per-surface copy of a lookup-with-fallback is exactly how two hosts come to
/// disagree about an *unmapped* value — the case a parity test misses most
/// easily. Parity-locked with the reference hosts' `tonedPillOf`.
func tonedPillOf(
  _ row: JSON, _ field: String, _ map: [String: ToneVariant], _ defaultTone: ToneVariant
) -> (label: String, tone: ToneVariant) {
  let label = projectRowFieldString(row, field)
  return (label, map[label] ?? defaultTone)
}
