# Modern Media Workspace

The library is the product. Give covers a stable frame, set the title on a readable surface, and keep status and progress beside the work. Use alignment and typography before adding another surface. An editor needs a legible form, a collection needs efficient scanning, and a chart needs comparable marks. None needs a marketing hero.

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
| Compact / standard / comfortable control minimum | 32 / 40 / 48 |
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

## Color and motion

Resolve the paired family and brightness, then surface and accent. Use `roles.text` on normal surfaces, `sideText` and `sideInk` in navigation, `onAccent` on primary fills, `link` for text, `input` for necessary edges and `ring` for focus. Use separate error, success, warning and information tones. Use c0–c4 with labels and patterns. A local detail action may opt into `detailAction`. A cover never recolors the app. Preserve saved list colors, provider identity and justified on-art scrims. Never assume white works on a custom accent. See [settings ownership](SETTINGS_OWNERSHIP.md).

Use `theme.motion(Workspace.quick)` for a 120 ms state transition and `Workspace.settle` for 180 ms entry with `Workspace.curve`. Swap whole color pairs immediately. Respect reduced motion, avoid idle animation, and keep image work out of scrolling builds. Dispose controllers and keep stable children outside animation builders. No decorative blur, heavy stacked shadows, gradients behind ordinary copy, emoji headings or generic dashboard cards.

## Review

Compare adjacent screens in light and dark, one independently tinted sidebar, custom black and white accents and Deep Black. Check English and Russian at 320, 390, 768, 1023, 1024 and 1440. Verify focus, actual target bounds, selected and disabled feedback, errors and overlays. Run shared theme and UI tests and architecture guards. Preserve exact historical golden exceptions. Document necessary deviations beside the component and obtain approval for intentional baseline changes.
