---
name: Cadence AI
colors:
  surface: '#13121c'
  surface-dim: '#13121c'
  surface-bright: '#393843'
  surface-container-lowest: '#0d0d16'
  surface-container-low: '#1b1b24'
  surface-container: '#1f1f28'
  surface-container-high: '#292933'
  surface-container-highest: '#34343e'
  on-surface: '#e4e1ee'
  on-surface-variant: '#cbc3d7'
  inverse-surface: '#e4e1ee'
  inverse-on-surface: '#302f3a'
  outline: '#958ea0'
  outline-variant: '#494454'
  surface-tint: '#d0bcff'
  primary: '#d0bcff'
  on-primary: '#3c0091'
  primary-container: '#a078ff'
  on-primary-container: '#340080'
  inverse-primary: '#6d3bd7'
  secondary: '#adc6ff'
  on-secondary: '#002e6a'
  secondary-container: '#0566d9'
  on-secondary-container: '#e6ecff'
  tertiary: '#4ae176'
  on-tertiary: '#003915'
  tertiary-container: '#00a74b'
  on-tertiary-container: '#003111'
  error: '#ffb4ab'
  on-error: '#690005'
  error-container: '#93000a'
  on-error-container: '#ffdad6'
  primary-fixed: '#e9ddff'
  primary-fixed-dim: '#d0bcff'
  on-primary-fixed: '#23005c'
  on-primary-fixed-variant: '#5516be'
  secondary-fixed: '#d8e2ff'
  secondary-fixed-dim: '#adc6ff'
  on-secondary-fixed: '#001a42'
  on-secondary-fixed-variant: '#004395'
  tertiary-fixed: '#6bff8f'
  tertiary-fixed-dim: '#4ae176'
  on-tertiary-fixed: '#002109'
  on-tertiary-fixed-variant: '#005321'
  background: '#13121c'
  on-background: '#e4e1ee'
  surface-variant: '#34343e'
typography:
  headline-xl:
    fontFamily: Source Serif 4
    fontSize: 36px
    fontWeight: '700'
    lineHeight: 44px
    letterSpacing: -0.02em
  headline-xl-mobile:
    fontFamily: Source Serif 4
    fontSize: 28px
    fontWeight: '700'
    lineHeight: 36px
    letterSpacing: -0.015em
  headline-lg:
    fontFamily: Source Serif 4
    fontSize: 28px
    fontWeight: '600'
    lineHeight: 36px
    letterSpacing: -0.01em
  headline-lg-mobile:
    fontFamily: Source Serif 4
    fontSize: 24px
    fontWeight: '600'
    lineHeight: 32px
    letterSpacing: -0.01em
  headline-md:
    fontFamily: Source Serif 4
    fontSize: 20px
    fontWeight: '600'
    lineHeight: 28px
    letterSpacing: 0em
  title-md:
    fontFamily: Inter
    fontSize: 16px
    fontWeight: '600'
    lineHeight: 22px
    letterSpacing: -0.005em
  body-lg:
    fontFamily: Inter
    fontSize: 16px
    fontWeight: '400'
    lineHeight: 24px
    letterSpacing: 0em
  body-md:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '400'
    lineHeight: 20px
    letterSpacing: 0em
  body-sm:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 16px
    letterSpacing: 0.01em
  label-md:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '600'
    lineHeight: 16px
    letterSpacing: 0.04em
  label-sm:
    fontFamily: Inter
    fontSize: 10px
    fontWeight: '700'
    lineHeight: 14px
    letterSpacing: 0.06em
rounded:
  sm: 0.25rem
  DEFAULT: 0.5rem
  md: 0.75rem
  lg: 1rem
  xl: 1.5rem
  full: 9999px
spacing:
  gutter: 1rem
  gutter-sm: 0.75rem
  margin: 1rem
  margin-expanded: 1.5rem
  space-xs: 0.25rem
  space-sm: 0.5rem
  space-md: 1rem
  space-lg: 1.5rem
  space-xl: 2rem
---

## Brand & Style

This design system targets discerning audiophiles, curators, and modern mobile listeners who expect intelligent acoustic curation without the visual noise of hyper-gamified streaming apps. The brand personality balances algorithmic precision with editorial warmth: intelligent, nocturnal, tactile, and deeply atmospheric. 

The aesthetic is grounded in a refined, dark-mode-first editorial style. Rather than relying on loud neon blurs or chaotic glassmorphic overlays, the visual language prioritizes deep nocturnal slate foundations, precise structural rhythm, hairline metallic separation, and deliberate typographic contrast between expressive serifs and crisp functional grotesques. Every element conveys depth through disciplined tonal layering and physical, tactile responsiveness calibrated specifically for one-handed mobile playback.

## Colors

The palette establishes an immersive, low-light acoustic canvas designed to conserve battery on high-density OLED mobile displays while foregrounding vibrant dynamic album art.

- **Foundations:** 
  - Main Background (`#0B0B14`): The foundational canvas for edge-to-edge mobile screens and system-level backdrops.
  - Secondary Background (`#151525`): Used for grouped lists, bottom sheets, sticky app bars, and scrollable underlays.
  - Card & Elevated Surface (`#1C1C2E`): Dedicated to interactive album tiles, AI playlist generation cards, and persistent floating components.
  - Structural Divider (`#28283F`): Subdued 1px hairline borders for clear component hierarchy and zone separation.
- **Accents:** 
  - Primary Accent (`#8B5CF6`): Royal Violet driving primary actions, scrubber heads, current track highlights, and generative AI features.
  - Secondary Accent (`#3B82F6`): Precision Blue reserved for audio quality badges (Hi-Res Lossless, Spatial Audio), frequency visualizers, and secondary toggles.
- **Feedback & Content:**
  - Primary Content (`#FFFFFF`): Track titles, prominent metrics, and high-emphasis controls.
  - Secondary Content (`#A7A7B8`): Artist names, timestamps, metadata labels, and inactive tab states.
  - Success (`#22C55E`): Downloaded status, offline synchronization, and positive confirmations.
  - Error (`#EF4444`): Connection timeouts, stream dropouts, and destructive actions.

## Typography

The typographic hierarchy pairs the literary presence of an editorial serif with the absolute legibility of a modern geometric grotesque. 

Headings employ **Source Serif 4** to anchor the feeling of an authoritative music publication—delivering weight, soul, and distinction to album titles, playlist introductions, and AI generation narratives. Body copy, navigation, playback timers, track lists, and technical metadata are rendered in **Inter** to ensure micro-legibility at arm's length on standard 393px-wide mobile displays. 

All technical badges (e.g., sample rates, format indicators, tags) utilize uppercase tracking in `label-sm` to maintain balance alongside dense track metadata.

## Layout & Spacing

The layout is built around the canonical Android mobile viewport (393x852) using a 4-column fluid mobile grid anchored by consistent 16px (`1rem`) outer canvas margins. 

- **Grid & Content Rhythm:**
  - Carousels and horizontal content trays use `gutter-sm` (12px) separation, extending past the right margin edge to signal horizontal scrollability.
  - Vertical list items adhere strictly to 8px-incremented padding blocks to ensure natural touch targets (minimum 48x48px).
- **Safe Area Insets & Bottom Stack Architecture:**
  - Bottom navigation height is fixed at 64px, seated above the system navigation bar (Android gesture bar padding: 16px).
  - The persistent Mini-Player docks immediately above the bottom navigation bar at an elevation offset of 64px + 8px gap.
  - Primary scroll areas must apply an artificial bottom inset of 144px (`space-xl` * 4.5 equivalent) to prevent content occlusion behind the combined mini-player and navigation dock.

## Elevation & Depth

Visual hierarchy does not use diffuse, colorful drop shadows; it relies entirely on structured tonal surface shifting paired with structural 1px hairline dividers (`#28283F`).

- **Surface Level 0 (Canvas):** Pure `#0B0B14` for screen backgrounds and master page containers.
- **Surface Level 1 (Recessed/Sections):** `#151525` used for track list wrappers, filter sections, and secondary groupings.
- **Surface Level 2 (Interactive Cards):** `#1C1C2E` paired with a 1px solid border (`#28283F`) for album cards, curated prompts, and modal containers.
- **Surface Level 3 (Persistent Floating Chrome):** The mini-player and bottom navigation bar utilize `#1C1C2E` with an ultra-subtle directional ambient shadow (`0 -4px 16px rgba(0, 0, 0, 0.45)`) and a continuous top border of 1px `#28283F`.
- **Active Tactile Depths:** Interactive player controls convey depth via inset state changes rather than extrusion: active states introduce a micro scale-down (0.96x) and an internal luminance bump of +8%.

## Shapes

The design system enforces a controlled roundedness scale (`roundedness: 2`) focused on 12px and 16px corners to preserve a precise, engineered hardware feel.

- **Album Art & Primary Content Cards:** Rounded at 12px to maintain geometric integrity without softening into informal bubbles.
- **Persistent Overlay Components:** Floating mini-player container and bottom sheets employ 16px (`rounded-lg`) corner radii on external edges.
- **Interactive Micro-Components:** Tag chips, transport pills, and secondary play buttons employ full continuous pills (height/2 radius) to distinguish dynamic click targets from structural content cards.
- **Focus & Selection:** Selected items maintain sharp structural outlines rather than variable corner shifts.

## Components

### Buttons & Transport Controls
- **Primary Play Action:** 56x56px circular action button coated in Primary Accent (`#8B5CF6`) with crisp white interior iconography. On press: brief 0.94x transform scale with zero shadow spread.
- **Secondary Action Buttons:** Outlined buttons with 1px `#28283F` border, `#1C1C2E` fill, and `#FFFFFF` text. Radius: 12px.
- **Tactile Scrubbers:** Dynamic timeline track with 4px height in `#28283F`, filled progress in `#8B5CF6`, and a 12px circular handle visible during active scrub gestures.

### Persistent Mini-Player Overlay
- **Layout & Structure:** Fixed floating element positioned directly above bottom navigation. Measures 100% width minus 16px lateral padding (361px width), 64px height.
- **Surface:** `#1C1C2E` background, 12px border radius, enclosed by a 1px border (`#28283F`).
- **Elements:** 48x48px square album thumbnail (8px radius), track title (`title-md`) and artist name (`body-sm`), accompanied by tactile Play/Pause and Next-Track icon targets (48x48px hit areas). A hairline 2px progress bar anchors to the bottom edge of the mini-player.

### Bottom Navigation Bar
- **Surface:** `#151525` base, docked to the screen bottom with 1px top border in `#28283F`.
- **States:** Inactive tabs display `#A7A7B8` icons with 10px labels (`label-sm`). Active state shifts icon and label to `#8B5CF6` accompanied by a micro 4px pill indicator.

### List Items & Track Rows
- **Dimensions:** 64px row height.
- **Hierarchy:** Monospaced 2-digit track index (`#A7A7B8`), followed by 40x40px album thumbnail, vertically stacked title (`#FFFFFF`) and artist (`#A7A7B8`), terminating in a trailing contextual overflow menu button (40x40px touch zone).
- **Dividers:** Optional inset hairline divider (`#28283F`) starting at the label baseline.

### Input Fields & AI Curators
- **Prompt Inputs:** `#151525` surface with 1px `#28283F` boundary, 12px radius, and `#FFFFFF` text entry. Focus state replaces boundary with a sharp 1px `#8B5CF6` ring.
- **Contextual Filter Chips:** Height 32px, pill-shaped. Unselected: `#151525` with `#28283F` outline. Selected: `#8B5CF6` fill with `#FFFFFF` text.