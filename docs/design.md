# Design guidelines

Mnemosyne is monochrome and calm. Colour appears only for status roles, categories and content a user chose to colour. The desktop app has one token system: the Arc foundation in `apps/desktop/src/components/arc/foundation.css`, extended by `apps/desktop/src/index.css`. Arc components are not edited by hand, so changes go through tokens.

## Themes

Light and dark, chosen in settings and set as `data-theme` on `<html>`.

## Corner radius

| Token / class                         | Value  | Use                                                 |
| ------------------------------------- | ------ | --------------------------------------------------- |
| `--radius-control`, `rounded-control` | 9px    | Buttons, inputs, select trigger and list, menu rows |
| `--radius-panel`, `rounded-panel`     | 14px   | Popovers, dropdown menus, drawers, cards, panels    |
| `--radius-surface`                    | 14px   | Dialogs                                             |
| `--radius-pill`, `rounded-full`       | 9999px | Switches, handles, avatars, dots                    |
| `rounded-tab`                         | 6px    | Segments inside a toggle or tab bar                 |
| `rounded-sm`                          | 5px    | Select options, checkboxes, inline marks            |

`rounded-md` and `rounded-lg` resolve to 9px, `rounded-xl` and `rounded-2xl` to 14px.

## Colour

All neutrals have chroma 0. The app uses three surface levels: page, panel and the fill of a chosen or hovered item. Muted fills are for quiet chips and tiles inside a panel.

| Token              | Light     | Dark      | Use                            |
| ------------------ | --------- | --------- | ------------------------------ |
| `--page`           | 95.8%     | `#101010` | Window background              |
| `--background`     | 100%      | 21.5%     | Sidebar, panels                |
| `--surface`        | 100%      | 21.5%     | Cards, inputs                  |
| `--surface-raised` | 100%      | 24%       | Popovers, menus                |
| `--surface-muted`  | 95.8%     | 26%       | Tiles, quiet chips             |
| `--surface-hover`  | 92%       | 33%       | Hover, active rows, selections |
| `--foreground`     | 15%       | 96%       | Text                           |
| `--text-secondary` | 34%       | 77%       | Secondary text                 |
| `--text-muted`     | 46%       | 64%       | Labels, metadata               |
| `--border`         | 90%       | 29%       | Dividers                       |
| `--border-strong`  | 72%       | 40%       | Input outlines                 |
| `--accent`         | 33%       | 80%       | Primary actions                |
| `--accent-strong`  | 24%       | 91%       | Keyboard focus                 |
| `--accent-subtle`  | 33% / 12% | 80% / 13% | Selected fills                 |

Switchers (segmented controls, view and theme toggles) have no rail of their own: they sit on their panel, and the chosen option is the one `--surface-hover` fill. Arc's `SegmentedControl` gets this through the `quiet-switch` class.

Status roles come from the tone palette: `--success` green, `--warning` amber, `--danger` rose, `--info` sky. Tint them with `color-mix(in oklab, …)`, never in oklch. Charts use `--series-1` to `--series-4`; a neutral accent falls back to blue.

Surfaces separate by fill, not by outlines. Only form controls and explicit dividers draw a line.

## Typography

- Inter Variable, served locally through `@fontsource-variable/inter`; JetBrains Mono for code.
- Base size 13px, the default for interface text. Labels may use `text-xs` or `text-[11px]`.
- Scale from the Arc tokens: 12, 14, 16, 18, 22, 28, 36px. Avoid other fixed sizes.
- Body: tracking −0.01em, line height 1.4. Display (`h1`): tracking −0.03em, line height 1.1.
- Dialog titles `--text-lg` weight 500, field labels `--text-sm` weight 500.

## Spacing and sizes

- Spacing tokens: 4, 8, 12, 16, 20, 24, 32, 40, 48, 64, 80, 96px.
- Control heights: `sm` 32px, `md` 36px (default), `lg` 40px.
- Lucide icons, usually 14px or 16px.

## Shadows

| Token               | Use                               |
| ------------------- | --------------------------------- |
| `--shadow-resting`  | Hover, active tabs                |
| `--shadow-raised`   | Tooltips, the main card of a page |
| `--shadow-floating` | Dialogs, menus, popovers, drawers |

## Focus

Pointer focus draws no ring. Keyboard focus draws a 2px outline with 2px offset in `--accent-strong` at 72%. Text fields show focus through border and caret, menu items and options through their highlight.

## Motion

| Duration              | Value | Easing   | Curve                       |
| --------------------- | ----- | -------- | --------------------------- |
| `--duration-instant`  | 120ms | enter    | `cubic-bezier(.16,1,.3,1)`  |
| `--duration-fast`     | 160ms | standard | `cubic-bezier(.22,1,.36,1)` |
| exit (JS only)        | 180ms | exit     | `cubic-bezier(.7,0,.84,0)`  |
| `--duration-standard` | 240ms | in-out   | `cubic-bezier(.65,0,.35,1)` |

Springs live in `components/arc/motion-tokens.ts`: `snappy` for presses and toggles, `smooth` for panels and height changes, `morph` for shared highlights. Nothing overshoots (`bounce: 0`), total stagger stays under 0.4s, and blur stays small and brief.

## Card editing

Card fields show Markdown source: `**bold**` keeps its stars, and the preview shows the result. Underline, highlight and text colour are inline HTML, images are `![](file "width=60")`.
