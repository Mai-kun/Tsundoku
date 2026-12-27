# Modern Media Workspace

The library is the product. Give covers a stable frame, set the title on a readable surface, and keep status beside the work and progress editing on its detail page. Use alignment and typography before adding another surface. An editor needs a legible form, a collection needs efficient scanning, and a chart needs comparable marks. None needs a marketing hero.

## Shared decisions

Read this before changing a screen. Inspect neighboring callers and reuse their interaction, validation and dismissal owners. Fix shared defects once. An additional variant must express a different purpose or state. Appearance variants share widget structure. Do not fork by palette.

* **Usability.** Put related controls closer together than unrelated groups, share a leading keyline, keep the primary action visible, and describe failures where they can be resolved. Check time to find the next action, keyboard steps and errors. Pixel counts cannot establish usability.
* **Conventions.** [Material keylines](https://m1.material.io/layout/metrics-keylines.html), [Carbon spacing](https://www.carbondesignsystem.com/building-blocks/foundations/spacing/overview), [CMS spacing](https://design.cms.gov/foundation/spacing/) and [space and grids](https://www.designsystems.com/space-grids-and-layouts/) inform the 8 dp rhythm, 4 dp intermediate steps and shared insets. Specific radii, Graphite, compact desktop defaults and subdued decoration are product choices.
* **Evidence.** A [12-interface study with 62 participants](https://www.mdpi.com/2079-9292/15/15/3458) linked unrefined generated interfaces with extra effort in its scenarios. Image statistics explained only part of the observed differences. Avoid diagnosing authorship from a gradient, corner or grid. Review what the treatment does for the task.
* **Accessibility.** Apply [WCAG 2.2](https://www.w3.org/TR/WCAG22/) contrast, reflow, keyboard and focus principles. Check the final composited colors. Body text needs 4.5:1, large text and meaningful controls 3:1. Aim for 3:1 on disabled labels internally. A 48 dp touch target and two-pixel focus outline are product targets. Support 200% text and keyboard activation without bypassing validation or confirmation. Return focus to the trigger. Pair color with a label, icon, check, pattern or value.

## Geometry

Use `Workspace` and `TsundokuTheme.of(context)` in `lib/shared/theme/tsundoku_tokens.dart`. The available width belongs to the content region. Apply outer padding once. A toolbar, heading, content and footer should line up. Nested panes inherit their parent's inset.

| Purpose | Logical pixels |
|---|---|
| Zero, optical adjustment, close label, related actions | 0, 2, 4, 8 |
| Fields, panel interior, group, section | 12, 16, 24, 32 |
| Touch floor, generous separation | 48, 64 |
| Page margin below 1024, 1024–1439, 1440 and above | 16, 24, 32 |
| Compact / standard / comfortable control minimum | 36 / 40 / 48 |
| Corresponding pointer row, panel inset, related gap | 36 / 44 / 52, 12 / 16 / 24, 8 / 12 / 16 |
| Badge, field or button, independent panel or dialog radius | 6, 8, 12 |
| Hairline, visible focus, inline / action / navigation icon | 1, 2, 16 / 20 / 24 |

Keep touch targets at least 48 square, generally 8 apart. Never shrink text to enforce a height. Stack or wrap actions before truncating a label. A dense pointer toolbar may reduce interior whitespace. Media aspect ratios, progress tracks, circular avatars and toggles, bounded reading widths, caret and optical corrections, chart coordinates, native frames, safe areas and keyboard insets have their own geometry. Avoid arbitrary offsets on ordinary content.

## Component inventory

| Task | Canonical owner and variants | Review callers for |
|---|---|---|
| Primary, secondary, text, destructive and icon actions | Material filled, outlined, text and icon themes. Use `TsundokuButton` for loading, hold feedback, danger or local detail ink. | One primary next step. No local styleFrom for ordinary actions. Keep visible labels and icon tooltips. Use selected and disabled semantics. |
| Exclusive options, tabs and chips | `TsundokuSegmentedControl` for one choice, TabBar for navigation, FilterChip for independent filters | Preserve check marks, keyboard traversal and a vertical fallback for long options. Badges convey status without acting as filters. |
| Fields, search, numeric and dates | `TsundokuTextField` for compact input, themed TextField or TextFormField for decorated validation. Reuse existing search and date picker behavior. | Label above field, 12 horizontal padding, helper and error below. No repeated label as hint. Preserve formatter, draft, IME and focus. |
| Dropdowns, checks, radios, switches and sliders | Material themes. CheckboxListTile for a tappable preference row. | Use radios for exclusive choices, switches for a setting and sliders for ranges. Keep keyboard focus clear of selected fill. |
| Card, panel, list, table | Media card for one work. `TsundokuPanel` for a distinct group. Material ListTile and tables for records. | Flat canvas for related information, single panel border, ordinary elevation zero. Avoid panels around already grouped panels. Align numeric columns. |
| Toolbar and headings | AppShell and Header own page chrome. `TsundokuSectionHeader` preserves sentence case. | Omit decorative icons and repeated introductions. Keep navigation actions, search, jobs and profile reachable. |
| Dialog, popover, menu and tooltip | `TsundokuModal`, existing anchored popover, ContextMenu, Tooltip and ConfirmModal. | Opaque elevated surface, 16–24 inset, related actions at end. Cancel initially focused on destructive prompts. Back or Escape dismisses the top interaction first. |
| Progress, loading, empty, retry and notification | Material progress themes, inline state in the owning view, existing ToastContainer and job center. | Keep loaded rows in partial failure. Show empty only after a successful load. Distinguish cancellation, unknown outcome and confirmed completion. No redundant summary cards. |

Use the packaged Inter family and system fallback. Page titles use headline styles, section and subsection titles use titleLarge and titleMedium, work titles use titleSmall, prose uses bodyLarge or bodyMedium, metadata and captions use bodySmall or labelSmall, and control labels use labelLarge. Secondary copy uses muted ink. Numeric values use tabular figures where alignment matters. Maintain roughly 1.25 heading and 1.4 body line height. Prefer the existing Lucide family, allowing platform icons and provider marks when meaningful.

```dart
final theme = TsundokuTheme.of(context);
return Padding(
  padding: EdgeInsets.all(theme.padding),
  child: Wrap(
    spacing: theme.gap,
    runSpacing: Workspace.related,
    children: [
      TextButton(onPressed: cancel, child: Text(cancelLabel)),
      TsundokuButton(
        variant: ButtonVariant.primary,
        loading: pending,
        onPressed: save,
        child: Text(saveLabel),
      ),
    ],
  ),
);
```

## Control hierarchy and content density

- Let artwork, titles and values lead. Reserve a filled action for the main next step. Use transparent icon buttons for history, language, Activity Center and power. Let secondary actions share a neutral surface. Use the quiet line for the edge of a field when its boundary would be unclear. Keep functional input contrast where the boundary itself identifies the field. Disabled icons lose emphasis and hover feedback. Preserve the target and a distinct keyboard ring.
- Use the selected surface with strong text and a check or indicator for persistent choices. Hover must leave that state recognizable. Keep navigation on its sidebar roles. Destructive operations retain their confirmation or hold behavior inside menus too.
- Use a stable 2:3 poster, two scaled title lines and a smaller creator or metadata line on every ordinary grid. Truncate longer titles with a full-name tooltip. Keep ratings and status visible through hover and selection. Leave progress editing and numerical progress to details. Reserve no grid space for steppers. Use a neutral translucent status disk with a meaningful glyph, a full target and an explicit focus state. A detail cover reveals its action on hover or keyboard focus. Touch users need an always available control.
- Let synopsis, characteristics and deadline rows take their natural height. Align related leading edges. Avoid forcing short content to fill a neighboring panel. In a long backlog, preview imminent items and provide the total and an accessible toggle for the full list.
- Use `SelectionTileGroup` and `SelectionTile` for small sets of described choices. The tallest item determines its row. Reflow as available width shrinks or text grows. A trailing exclusive indicator or a leading checkbox communicates the selection model. Keep a single focusable target per option. Use segmented controls for short peer labels.
- Reorderable rows keep handle, rank, title and movement controls on shared keylines. Provide keyboard and touch moves at the same boundaries as drag. Keep priority inside its category and show availability separately. Group provider identity and supported categories with its enabled state. Put authentication, connection tests, proxy and configuration next to each other. Reflow actions as a group when width is limited. Localize descriptions while retaining provider names.

### Desktop controls and boundaries

- Center the field, sort, filter, selection and view actions on one line when space permits. Compact pointer actions start at 36 dp. Use a 20 dp action icon, an 18 dp field icon and smaller glyphs for disclosure and metadata. Increase the target for touch and let labels expand it at larger text scales. Keep compact list rows at their existing height when the target already fits.
- Group actions by purpose. Prefer gaps between groups and a shared surface within each group. History and shell actions use transparent buttons. A secondary control needs no outline simply because it is clickable. Menu edges separate layers, input edges identify editable regions, and a focus ring or error line identifies a specific state. Draw these without shifting the label. Avoid tracing each child of an already bounded panel.
- Put the title and characteristics along a shared top inset. A heading belongs with its content. Let each panel end after its last item. Place tabs after the tallest content without reserving a blank row for an equivalent Back action. Keep local navigation when the shell cannot perform the same action.
- Group the ring and editable count with a stable adjustment cluster. At a limit, disable an unavailable step in place. Keep the start action for untouched works. Unknown totals have no percentage. Put time, pace and estimates on a second reading level. Separate an interactive track, milestones or a member distribution from the ring by a visible gap. Never use a second passive bar just to repeat the fraction.
- Keep the ring stroke inside its bounds. Animate actual progress changes only when the route and ticker are active and motion is allowed. Keep vertical scrolling independent of horizontal scrubbing. Use aligned, tabular counts in member rows. Wrap details below the title before squeezing actions.
- Give notes readable line spacing and preserve paragraph breaks. Attribute personal content within a group. Use a quiet divider between entries and a single leading rule for a quotation. Keep edit and menu actions reachable by keyboard and touch.
- Use a full-row `DisclosureButton` for expandable settings. The label and chevron share one focus target and announce expansion. Identify the active source and effective accent separately from any stored input. Opening an editor alone must not write a preference.
- A persistent selection has an indicator and a surface that survives pointer movement. Hover alone must never add a check. Make the whole described choice a single accessible target and let its text wrap. Put the consequence in the dialog confirmation label. Keep an optional persistent preference separate from a one-time action.

### Library, progress and personal history

- On a desktop, trim space between sidebar entries before reducing their hit areas. Keep local search compact (up to 288 logical pixels), leaving room for filters and selection. Cap expanded global search at 432 logical pixels and keep it aligned to the adjacent actions. Keep touch spacing on phones.
- In library selection mode, keep the poster and caption readable through hover, press and focus. Use one check target per eligible card and a lock for consolidated franchise cards. Scope checkboxes reflect all eligible filtered titles before the row limit. A mixed check selects the remaining matches. Clearing a scope leaves unrelated selections intact.
- Share the two-line title allowance and secondary baseline across a grid row. Hold the caption in place during hover. Give an unknown total a localized current unit and omit the fraction. Avoid guessing a unit from the first member of a mixed group.
- Use `ProgressLayout` to pair a completion summary with the controls, estimates or member distribution. Stack these regions when text scaling or window width leaves insufficient space for the controls. Keep the ring and seek target separate.
- Present reading format as an inline, editable history value. Keep the disclosure visible, the focus ring clear and saved values intact when opening the menu.
- Identify the current or most recent consumption by number and status. Separate earlier entries, localize the recorded calendar day and scope each edit to its entry. On removal, name the affected repeat and focus the safe action.
- For a custom choice use `SelectionSurface` with an explicit indicator and selection semantics. Reserve the stronger outline for keyboard focus. A segment without a check may use a short underline.

## Color and motion

Resolve the paired family and brightness, then surface and accent. Use `roles.text` on normal surfaces, `sideText` and `sideInk` in navigation, `onAccent` on primary fills, `link` for text, `input` for necessary edges and `ring` for focus. Use separate error, success, warning and information tones. Use c0–c4 with labels and patterns. A local detail action may opt into `detailAction`. A cover never recolors the app. Preserve saved list colors, provider identity and justified on-art scrims. Never assume white works on a custom accent. See [settings ownership](SETTINGS_OWNERSHIP.md).

Resolve palette, system, custom and artwork seeds in OKLab. Limit lightness and chroma for each role and brightness, map to display gamut, then fit contrast against real backings. Preserve the input preference. Primary fills, links, focus rings, ordinary icons, progress and selection edges have separate limits. Use a quieter wash for navigation, selection and hover. Verify text over composited state layers and status glyphs over both extremes of artwork. Keep success, warning and error independent of accent hue.

For a known total, a determinate ring may animate the change in value. Start at the current value and stop at the new one. Use the numeric label once, retain direct controls and seeking, and put pace and estimates below the current value. Unknown totals have no completion fraction. Avoid idle tickers and suppress motion on inactive routes, with disabled tickers and when reduced motion is requested.

Use `theme.motion(Workspace.quick)` for a 120 ms state transition and `Workspace.settle` for 180 ms entry with `Workspace.curve`. Swap whole color pairs immediately. Respect reduced motion, avoid idle animation, and keep image work out of scrolling builds. Dispose controllers and keep stable children outside animation builders. No decorative blur, heavy stacked shadows, gradients behind ordinary copy, emoji headings or generic dashboard cards.

## Review

Compare adjacent screens in light and dark, one independently tinted sidebar, custom black and white accents and Deep Black. Check English and Russian at 320, 390, 768, 1023, 1024 and 1440. Verify focus, actual target bounds, selected and disabled feedback, errors and overlays. Run shared theme and UI tests and architecture guards. Keep the golden exception inventory empty. Document necessary deviations beside the component and obtain approval for intentional baseline changes.

## Interaction checks for desktop refinements

- Ordinary hover and selection use a surface change or a restrained tint. Keep focus rings and functional field boundaries. Never double a radio highlight with a row highlight. Use the existing motion tokens and honor reduced motion. Check an intermediate frame, dismissal and rapid reopening.
- Settings use page title, section heading, label and supporting copy in that order. Keep groups closer inside than between sections. Equalize choice heights per responsive row while allowing text to wrap. A proxy routing toggle changes routing. A configuration link navigates.
- Keep the active search preview on pointer exit. Late provider responses must preserve the chosen item. Keep the ink tint stable while the active surface animates. Exercise pointer travel into the independently scrollable inspector, then arrow navigation.
- Arrange ten quick ratings in two rows of five when space permits. Fit expanded criteria to the available side of the anchor and keep the last action scrollable. Verify rating changes by moving a mouse from the anchor across the gap, making a selection and checking the saved value after reopening. Verify clearing keeps the loaded detail fields. Check keyboard dismissal and focus return. Keep repeat state distinct from historical progress.
- Place the existing resizable notes and quotations pair on one shared surface with a visible divider on roomy new desktops. Preserve explicit preferences and use a single readable column on narrow displays.
- Render the idle field boundary as a baseline when the surface already identifies the field. Keep text geometry stable when focus and validation rings appear. Preserve the icon, message and severity of notifications without a bright frame.
- Keep session estimates off browsing cards, including hover and time filtering. Exercise the mounted grid. A standalone card with progress enabled covers a different configuration.
- Open a populated series from its detail tabs before capturing episodes. Verify an idle row writes its season, a pending write blocks competing actions and the next input works after completion.
- A screenshot documents a visual state. For controls, record the action and its expected state or request, including cancellation, persistence and failure recovery where applicable.
