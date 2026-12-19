# Keystone design system

Apple's look with one accent. Tokens live in `Sources/Keystone/UI/`; views use them, never raw colors, radii,
sizes or durations. The plan behind them is `docs/DESIGN.md` (feeling: calm and in order).

## Theme.swift — accent

- Brand: **Emerald** (`Theme.emerald`: light `#34D399`, base `#047857`, deep `#036046`), from the earlier app's
  `#059669`, one step deeper so white on a fill is 5.5:1.
- `ThemeStore.defaultID` stays `"system"`: the Mac's accent wins; Emerald shows while the Mac is set to
  Multicolor, and people can pick it (or any other) in Settings > Appearance.
- Fills and controls: `.tint` / `Palette.accent`. Accent-colored text: `Palette.accentText`. Text or symbols on
  an accent fill: `Palette.onAccent`, never `.white`.
- A place a drag is over (a sidebar place taking a drop): `Palette.dropTarget`, the accent at low opacity.
- Brand color sparingly: the icon, empty states, the Money tiles' headline on the Overview. Not on every control.
- Light and dark follow the Mac. No app appearance setting.

## Grid.swift — spacing

- `Space`: xs 4, sm 8, md 12, lg 16, xl 20, xxl 24, section 32; `margin` 20 for window and page edges.
- 8 between related controls, 20 between groups, 32 between page sections.
- Mark pages and cards with `.gridArea`, their first-column views with `.gridProbe`.

## Surfaces.swift — surfaces and tones

- `Surfaces.card` for dashboard cards and tiles; `Surfaces.cardHover` under the pointer; `Surfaces.hairline`
  for a line around a card. All are system fills, so they stay translucent and follow Increase Contrast.
- `Tone.income`: money in, always with "+". Money out stays `.primary` — a normal month must not look red.
- `Tone.negative`: below zero, overdue, "Critical", always with a minus sign or a word.
- `Tone.warning`: due soon, "Watch". Always with a word or icon.
- `Slices.colors`: the slices of a pie, in this order only (checked for color-blind eyes), `Slices.rest` for the small ones
  together. Always beside a list with names and amounts; never for status.
- Every custom color has light, dark and high-contrast values. Never copy a semantic color's value.
- Text is `.primary` / `.secondary` / `.tertiary`; never a fixed gray, white or black.

## Radius.swift — corners

- `xs 6` chips · `sm 8` small controls and swatches · `row 10` row hover and selection fills ·
  `md 12` cards and tiles · `lg 18` large containers · `xl 26` floating glass (not used yet).
- Always `.continuous`. Inner corners are concentric: inner = outer − inset (a tile with 4 pt inset inside a
  `md` card gets 8).

## Layout.swift — fixed sizes

- Window minimum 1080 × 640; sidebar 200–224; inspector 320–360–480.
- `contentMaxWidth` 1200: pages center their content beyond it.
- `tileMinWidth` 220 for adaptive grids of tiles; sheets 440, review sheets 640.

## Motion.swift — animation

- `hover` 0.12, `quick` 0.15, `select` 0.18, `appear` 0.22, `dismiss` 0.16, `ui` 0.25, `listChange` 0.22,
  `numberRoll` 0.3 (with `.contentTransition(.numericText())`; the "CHF" never animates).
- Smooth curves only, nothing bounces. Use `withMotion(.ui) { … }` or `Motion.animation(_:reduceMotion:)` so
  Reduce Motion turns everything off.
- Search results, tab switches and page switches don't animate: speed wins.
- Never animate a view's first layout.

## Components.swift — shared parts

- `.card()` wraps dashboard content in a card. Cards are content: never glass, never shadows.
- `.hoverFill()` for custom rows and tiles; hover never moves the selection.
- `GuideNote("…")` under every Swiss rule, ending "A guide, not advice."
- `Chip(text:tint:)` for a member, "Shared", "Recurring". One status chip per row.
- Buttons: system styles (`.bordered`, `.borderless`, `.borderedProminent` for at most one action per page or
  sheet). Style controls with `ButtonStyle`/`ToggleStyle`, never rebuilt from shapes.
- Money: monospaced digits (`.monospacedDigit()`), right-aligned in tables.

## Overlay.swift — not yet

The undo notice (S-006) adds it: one builder, one entrance (`Motion.appear`), one exit (`Motion.dismiss`).

## Check

```bash
grep -rnE 'cornerRadius: [0-9]{1,2}\b|duration: [0-9]|\.spring\(response|\.snappy\b|\.easeInOut|\.easeOut\(|Color\(hex:|Color\(red:' Sources/ \
  | grep -v 'Path(roundedRect' | grep -vE 'UI/(Theme|Motion)\.swift'
```

No hits outside the token files.
