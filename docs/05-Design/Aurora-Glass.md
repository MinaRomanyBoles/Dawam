# Aurora Glass · UI/UX Design System

[Visual direction](#1-visual-direction) · [Color Palette](#2-color-palette) · [Typography Colors](#3-typography-colors) · [Design Tokens](#4-design-tokens) · [UI/UX Design System](#5-uiux-design-system)

## 1. Visual direction

Aurora Glass is a light, mobile-first design system. Pale blue and lavender fields sit behind frosted white surfaces, deep navy text and a single indigo-to-violet focal area. Soft shadows, delicate white edges and generous spacing keep the content legible. The color and geometry values are visual estimates from the reference. Contrast ratios in this document use opaque backgrounds.

### Reference composition

The baseline canvas is 390 × 844 logical pixels with system safe areas, 20 px side margins and a scrollable column. Design previews show the screen straight on, edge to edge, without phone frames, mockup lighting or simulated system bars.

| Area | Layout and behavior |
|---|---|
| Header | A short greeting, a personalized heading and up to two lines of supporting copy. Search and notifications occupy the trailing edge when available. An optional avatar over a blue-violet halo can shrink or disappear to protect text space. |
| Summary | Up to three equal-width glass cards in one row. A gradient icon disc, value and label align to the leading edge. Large type and long values trigger reflow. |
| Featured card | One full-width gradient card with a small label, headline, concise detail and one trailing action. Optional abstract shapes stay behind the illustration. Progress bars include a measurable value. Text has a solid backing when contrast requires it. |
| Detail list | A section heading with an optional view-all action, followed by translucent rows. Icons, metadata and menus have distinct hit areas and accessible names. The final row remains reachable. |
| Navigation | Three to five real destinations with visible labels. A filled icon and soft tint identify the active tab. A raised central action is reserved for frequent creation, separate from the destinations. Each tab retains its state. |

Forms use grouped fields, compact headings and one primary action. Reports emphasize filters and readable results. The [Dawam screen map](Screen-Map.md) defines the actual screens, permissions and handling of employee data.

### Accessibility and visual review

Arabic uses RTL flow and English uses LTR flow. Direction-sensitive navigation mirrors with the language, while identifiers and timestamps retain their reading order. Touch targets measure at least 48 × 48 logical pixels. The design supports keyboard focus, screen readers, reduced motion and more opaque fallbacks.

Contrast targets are 4.5:1 for ordinary text, 3:1 for large text and 3:1 for essential component boundaries and indicators. Checks cover the rendered background and the lightest region of each gradient. Shared design tokens, states and responsive checks appear in sections 2–5.

## 2. Color Palette

Use semantic names in components. The visual balance starts at roughly 60% pale background, 30% light surfaces and 10% saturated accents. Give the most important action or summary the strongest color.

### Brand and accent colors

| Token | HEX | Role |
|---|---|---|
| `primary` | `#6667F5` | Selected controls, brand marks, progress |
| `primary.light` | `#8589FF` | Gradient highlights |
| `primary.dark` | `#4D50D9` | Solid primary button, active labels, focus ring |
| `primary.soft` | `#E3E5FF` | Selected item tint |
| `primary.container` | `#EEF0FF` | Secondary button surface |
| `secondary` | `#9880F5` | Violet accents |
| `secondary.light` | `#BDA8FF` | Halo highlights |
| `secondary.dark` | `#7954DB` | Dark violet accent |
| `secondary.soft` | `#F0E9FF` | Lavender chips |
| `accent.sky` / `accent.blue` | `#6DA7FF` / `#91BBFF` | Time and activity icons |
| `accent.lavender` / `accent.purple` | `#B69AF9` / `#C8B5FF` | Summary illustrations |
| `accent.pink` / `accent.coral` | `#FFADBC` / `#FF8F8F` | Warm highlights |
| `accent.peach` / `accent.mint` | `#FFD0B8` / `#71D6B2` | Celebration and completion details |

### Background and surface colors

| Token | Value | Role |
|---|---|---|
| `background.base` | `#F3F5FF` | Default canvas and flat fallback |
| `background.light` | `#F8F9FF` | Quiet content areas |
| `background.blue` / `background.lavender` | `#E0EBFF` / `#ECE5FF` | Ambient color fields |
| `background.purple` / `background.pink` | `#E4DEFF` / `#F7EEFF` | Optional soft accents |
| `surface.base` | `#FFFFFF` | Opaque cards and fields |
| `surface.secondary` | `#F7F8FF` | Grouped content |
| `surface.elevated` | `#FCFCFF` | Menus and dialogs |
| `glass.light` / `glass.base` / `glass.strong` | White at 35% / 55% / 75% | Decoration, cards and raised surfaces |
| `glass.border` | White at 65% | Decorative highlight |
| `border.light` / `border.default` | `#E6E9F5` / `#D8DDEE` | Subtle decorative boundaries |
| `divider` | `#E9EBF5` | Optional separation |
| `border.control` | `#686F85` | Essential outlines on light surfaces |

### Semantic colors

| State | Accent | Surface | Text on surface | Example |
|---|---|---|---|---|
| Success | `#16815B` | `#E3F8EF` | `#106747` | Saved |
| Warning | `#925A0C` | `#FFF3DF` | `#925A0C` | Review required |
| Error | `#C53E54` | `#FFE9ED` | `#AC3046` | Couldn’t save |
| Information | `#3066BD` | `#E6F0FF` | `#3066BD` | Pending sync |

Pair every state with a label or recognizable symbol. The darker success and error text colors improve contrast on their tinted surfaces.

### Gradient recipes

Blend the following stops in order from top left to bottom right. Keep the colored halo behind the avatar and the warm icon accents separate from status messages.

| Token | Stops | Placement |
|---|---|---|
| `gradient.canvas` | `#EEF4FF` → `#E8EBFF` → `#F4F0FF` | Full screen |
| `gradient.brand` | `#7795FF` → `#5968F1` → `#8A6CF5` | Icon discs, decorative progress |
| `gradient.feature` | `#86A1FF` → `#5269EB` → `#9569F5` → `#C59AF8` | Featured card |
| `gradient.action` | `#4D50D9` → `#6650C4` | White-labeled primary action |
| `gradient.purple` | `#D1B5FF` → `#9A73F5` | Metric icon |
| `gradient.blue` | `#93C7FF` → `#5488F8` | Time icon |
| `gradient.coral` | `#FFD0BB` → `#FF8FA7` | Warm accent |
| `gradient.green` | `#9CE8D0` → `#42C99D` | Completion illustration |

Layer broad radial washes over the canvas. Fade blue `#BBD8FF` at 35% in the upper left, violet `#C6B5FF` at 30% at center right, and lavender `#D9CCFF` at 25% in the lower left to transparent. Start with radii around 60% of the viewport width. Keep the background stationary while content scrolls.

## 3. Typography Colors

The ratios below use the specified opaque foreground and background. Recheck translucent layers against the rendered pixels, especially where the background changes as the page scrolls.

| Text token | Foreground | Example background | Contrast | Use |
|---|---|---|---|---|
| `text.heading` | `#101322` | `#F3F5FF` | 16.97:1 | Titles and metrics |
| `text.primary` | `#181B2D` | `#FFFFFF` | 17.02:1 | Body and input values |
| `text.secondary` | `#53596F` | `#F3F5FF` | 6.38:1 | Supporting text |
| `text.tertiary` | `#686F85` | `#FFFFFF` | 5.00:1 | Captions and dates |
| `text.link` | `#484BC9` | `#F3F5FF` | 6.18:1 | Underlined links |
| `text.selected` | `#4D50D9` | `#EEF0FF` | 5.35:1 | Active destination and secondary action |
| `text.inverse` | `#FFFFFF` | `#4D50D9` | 6.06:1 | Filled button |
| `text.disabled` | `#969CB0` | `#FFFFFF` | Inactive only | Unavailable controls |

**Contrast decision.** White on the original brand indigo `#6667F5` gives 4.35:1. Use `primary.dark` for small white labels. On the featured card, place a dark indigo layer behind text and fade it toward the illustration. If the resulting contrast varies too much, use an opaque block of `primary.dark` beneath the copy. Keep required instructions readable even when the associated control is disabled.

## 4. Design Tokens

Use logical pixels in Flutter and CSS pixels at default zoom on the web. Dimensions describe starting values. Containers grow with their content. Use the semantic roles in sections 2 and 3 for colors.

### Type scale

Use **Inter** for Latin and **IBM Plex Sans Arabic** for Arabic. Load weights 400, 500, 600 and 700. Allow line height to expand for Arabic diacritics and mixed-script labels. Keep Arabic tracking at its natural spacing.

| Token | Size / line height | Weight | Purpose |
|---|---|---|---|
| `display.lg` | 36 / 44 | 700 | Spacious welcome screen |
| `display.md` | 32 / 40 | 700 | Main greeting |
| `heading.1` | 28 / 36 | 700 | Page title |
| `heading.2` | 24 / 32 | 600 | Featured headline |
| `heading.3` | 20 / 28 | 600 | Section title |
| `title.card` | 18 / 26 | 600 | Card heading |
| `metric` | 24 / 32 | 700 | Tabular numerals for aligned values |
| `body.lg` | 16 / 24 | 400 | Body, input and list title |
| `body.md` | 14 / 22 | 400 | Supporting detail |
| `label` | 14 / 20 | 500 | Controls and chips |
| `caption` | 12 / 18 | 400 | Short secondary labels |
| `button` | 16 / 24 | 600 | Primary and secondary actions |

### Space, shape and controls

| Token family | Values in logical px | Default application |
|---|---|---|
| `space.xxs / xs / sm / md` | 4 / 8 / 12 / 16 | Title gap, icon gap, card gap, internal padding |
| `space.lg / xl / xxl` | 20 / 24 / 32 | Screen margin, sections, large groups |
| `space.3xl / 4xl / 5xl` | 40 / 48 / 64 | Spacious layouts |
| `radius.xs / sm / md` | 8 / 12 / 16 | Small surfaces, tags, inputs |
| `radius.button / lg / xl` | 18 / 20 / 24 | Buttons, compact cards, standard cards |
| `radius.2xl / 3xl` | 28 / 32 | Dialogs and floating navigation |
| `radius.pill / circle` | Half the height / half the diameter | Chips and round controls |
| `size.button / field / touchMin` | 54 / 56 / 48 | Minimum heights and hit area |
| `size.icon / iconDisc / fab` | 24 / 40 / 64 | Glyph, icon background, central action |
| `size.nav / progress` | 80 / 10 | Excludes device insets |
| `stroke.hairline / icon / focus` | 1 / 2 / 2 | Card edge, outline glyph, focus ring |

### Glass and elevation

Use a cool shadow color of `#505896` with the specified alpha. Shadow coordinates are horizontal offset, vertical offset and blur radius. Use zero spread.

| Surface | White fill | Backdrop blur | Radius | Shadow | Alpha |
|---|---|---|---|---|---|
| Compact row | 55% | 0 | 20 | 0, 2, 8 | 4% |
| Metric | 55% | 16 | 20 | 0, 4, 16 | 6% |
| Glass card | 55% | 24 | 24 | 0, 8, 24 | 8% |
| Featured card | Gradient | 0 | 24 | 0, 12, 32 | 12% |
| Floating navigation | 78% | 32 | 32 | 0, 8, 30 | 10% |
| Dialog | 96% | 24 | 28 | 0, 16, 48 | 16% |

Use `glass.border` for the upper edge of translucent cards. For the central action, use a colored shadow of `#6667F5` at 25% with offsets `0, 8` and blur `24`. When transparency is reduced, switch to `surface.base` or `surface.elevated` and remove blur.

### Motion

| Token | Time | Behavior |
|---|---|---|
| `motion.feedback` | 100 ms | Check, tint or focus feedback |
| `motion.press` | 150 ms | Button scale to 0.97, card scale to 0.985 |
| `motion.change` | 220 ms | Selected state or progress change |
| `motion.route` | 300 ms | Page or bottom sheet transition |

Use an ease-out curve such as `cubic-bezier(0.2, 0, 0, 1)`. Reduced motion removes travel and scale. Keep an immediate color, text or icon change so the result remains clear.

## 5. UI/UX Design System

### Layout by available width

| Width | Layout | Navigation |
|---|---|---|
| 320–359 | 16 px margins, one column, wrap metrics early | Compact bottom bar |
| 360–599 | 20 px margins, three metrics when labels fit | Floating bottom bar |
| 600–839 | 24 px margins, one or two content columns | Bottom bar or rail |
| 840–1199 | 32 px margins, separate summary and detail when useful | Navigation rail |
| 1200 and above | Center content up to 1200 px, cap forms at 640 px | Labeled sidebar |

**Worked layout.** At 390 px, two 20 px margins leave 350 px. Two 12 px gaps leave 326 px for three metric cards, about 109 px each. If a value, translated label or enlarged text needs more room, use two columns or stacked rows. Preserve the whole value and its unit.

### Component contracts

| Component | Appearance | Interaction and content |
|---|---|---|
| App header | Two-level type hierarchy and optional trailing avatar | Use a compact title and back action on secondary screens. Hide decorative artwork from screen readers. |
| Metric card | 16 px padding, 40 px icon disc, value, then label | Show units next to values. Expose a single spoken label and value. Make it tappable only if details exist. |
| Featured card | 20 px padding, 24 px radius, gradient and circular trailing control | Use one action. When the card and arrow lead to the same place, expose a single focus target. |
| Progress | 10 px pill track and a visible value | Announce current value and total. Keep unknown progress indeterminate. |
| List row | 16 px side padding, 12 px vertical padding, optional metadata | Separate selection, details and overflow actions. Give each a descriptive accessible label. |
| Primary button | 54 px minimum height, dark indigo or action gradient, white label | Use a specific verb. Keep the width stable while saving and block repeated submissions. |
| Secondary action | Soft indigo surface and dark label | Use for alternatives. Underline inline links in running text. |
| Icon button | 24 px glyph inside a 40 px circle | Expand the hit area to 48 px without overlapping adjacent controls. Add a tooltip on desktop. |
| Input | Persistent label, 56 px minimum height, 16 px inset, opaque background | Use the appropriate keyboard, visible focus ring, clear validation and preserved input. |
| Checkbox, radio, switch | Distinct checked, selected and off shapes | Use checkboxes for multiple choices, radios for a single choice and switches for immediate settings. |
| Status badge | Soft semantic fill with dark label and optional symbol | State the meaning in words. Keep passive badges visually distinct from filters. |
| Bottom navigation | 80 px content height, active icon and label, optional 64 px central action | Preserve each tab’s scroll position. Pad scrollable content by the bar height, bottom gap, inset and any overlap. |
| Dialog | Nearly opaque raised surface, 24 px padding | Move focus inside, support cancellation when safe and return focus to the trigger. |
| Bottom sheet | Rounded top, drag handle and explicit dismissal control | Use for short filters or actions. Keep the final action visible above the keyboard. |
| Snackbar | Brief confirmation with optional Undo | Announce the result. Keep critical recovery instructions visible on the screen. |

Use a single rounded icon family such as Lucide. Keep stroke weight consistent. For an avatar, use soft lighting, matte materials and a simple silhouette. Use a real profile photo when available. Provide initials as a lightweight fallback.

### Interaction states and recovery

| State | Expected behavior |
|---|---|
| Default | Show the main action and relevant context immediately. |
| Hover / focus | Add a slight tint for pointer hover and a visible, unobscured focus ring for keyboard users. |
| Pressed | Give instant feedback without moving adjacent content. |
| Disabled | Explain what is needed to enable the action when the reason is unclear. |
| Loading | Reserve the final layout. Use a skeleton for initial content or a labeled spinner for an action. |
| Empty | Explain the empty state and offer one relevant next step. Distinguish a first visit from zero search results. |
| Error | Explain what failed, preserve inputs and offer a safe retry. Focus the first invalid field after submission. |
| Offline | Identify stale data and available actions. Show a queued state only if the product actually supports queuing. |
| Permission denied | Explain the affected feature and provide an available recovery path. Respect the current role. |
| Success | Confirm the result after the operation succeeds. Provide Undo when the operation supports reversal. |

### Arabic and English behavior

- Use start and end alignment for layout, padding and navigation. Mirror directional arrows in RTL. Keep clocks, checkmarks, brand marks and other fixed symbols in their natural orientation.
- Isolate mixed-direction text such as `EMP-1042` inside an Arabic sentence. Keep identifiers intact and localize dates, times and units according to product settings.
- Match the visual order to keyboard and screen-reader order. Test long names, Arabic diacritics, plural forms and 200% text scaling.
- Write labels that name the action. Use `حفظ التغييرات` / `Save changes`, `إعادة المحاولة` / `Try again` and `مسح الفلاتر` / `Clear filters` where relevant.

### Optional dark theme

The reference defines the light theme. If the product supports dark mode, retain spacing, hierarchy and geometry, then remap the semantic surfaces and verify contrast again.

| Role | Dark value |
|---|---|
| Background / soft background | `#101322` / `#161A2E` |
| Surface / elevated surface | `#1D2238` / `#252B44` |
| Primary / secondary | `#999AFF` / `#B69AF9` |
| Primary / secondary text | `#F5F6FF` / `#B1B8D0` |
| Text on light brand fills | `#101322` |
| Glass / highlight | `rgba(38,44,73,0.70)` / white at 10% |
| Divider | `#323950` |

### Flutter implementation notes

- Map core roles to `ThemeData`, `ColorScheme` and `TextTheme`. Put the custom glass, gradients, spacing, radii and motion values in typed `ThemeExtension` objects or the project's shared token layer.
- Build reusable background, glass card, metric, feature, field, button, list row and navigation widgets. Preserve the existing state management, routes, API integrations and permissions.
- Use `LayoutBuilder` for available width, `SafeArea` for system insets and `EdgeInsetsDirectional` for RTL. Respect the system text scaler. Use `Semantics` to describe icon actions and progress values.
- Clip `BackdropFilter` to the intended surface. For long lists, share a background and use simple translucent fills on rows. Profile scrolling on a representative device before adding more filters.
- Run formatting, `flutter analyze` and `flutter test`. Add widget tests for focus, validation, duplicate submission and navigation. Use visual regression tests for representative screen sizes where available.

### Acceptance checklist

- [ ] Compare a straight-on screen with the reference. Check the soft background, metric rhythm, single featured card and floating navigation.
- [ ] Verify that every visible control performs an authorized action and all original workflows remain available.
- [ ] Check 320, 390, 768 and 1280 px layouts in Arabic and English with normal and enlarged text.
- [ ] Confirm touch targets, visible focus, screen-reader names, keyboard traversal and safe areas.
- [ ] Measure contrast over real glass and gradient backgrounds in each supported theme.
- [ ] Verify that navigation and the keyboard never cover the final row or form action.
- [ ] Exercise loading, empty, populated, offline, denied, failed and successful flows where applicable.
- [ ] Check reduced motion and opaque fallbacks. Profile long scrolling lists.
- [ ] Record test results and any remaining limitations before release.
