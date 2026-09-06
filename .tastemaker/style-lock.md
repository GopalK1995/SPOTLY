# Spotly style lock

Established 2026-09-06 from an 11 reference board (pet apps and collectible game apps)
plus `~/.tastemaker/profile.md`. Reuse these tokens. Do not re-derive.

## Mode

**Dark.** Decided 2026-09-06. Every card in the reference board sits on a ground darker or
more saturated than itself; on Spotly's mint background a pale card has nothing to push
against and the rarity colour fights the ground instead of reading against it.

The profile listed light versus dark as genuinely unresolved, so this resolves it for this
project only. It is not promoted to the personal profile.

## Colour contract

Measured with `check_contrast.py --matrix`, not eyeballed.

| Role | Hex |
|---|---|
| bg | `#0F1613` |
| surface | `#1B2320` |
| border | `#2C3833` |
| text | `#EAF3EC` |
| muted | `#93A79C` |
| primary | `#22C55E` |
| on-primary | `#04220F` |
| accent (rare) | `#A855F7` |

Rarity ladder, unchanged from Phase 0: common `#22C55E` · uncommon `#38BDF8` ·
rare `#A855F7` · epic `#EC4899` · legendary `#F59E0B`.
Observation: healthy `#22C55E` · attention `#FACC15` · injured `#EF4444` · unknown `#94A3B8`.

### Legal pairings

**Text-safe (>=4.5):** text/bg 16.19 · text/surface 14.17 · text/border 10.77 ·
bg/primary 8.05 · primary/on-primary 7.43 · surface/primary 7.05 · primary/border 5.36 ·
bg/accent 4.64 · muted/bg 6.86 · muted/surface 6.31

**UI-safe only (3.0 to 4.5):** accent/on-primary 4.28 · surface/accent 4.06 ·
text/accent 3.49 · accent/border 3.08

**Decorative (<3.0), never the only carrier of state:** text/primary 2.01 ·
primary/accent 1.74 · bg/border 1.50 · surface/border 1.32 · bg/surface 1.14

Two consequences: **accent on surface is not text-safe**, so rare purple may only carry
large text or icons on a panel. And **text on primary is decorative at 2.01**, so a green
fill always takes `on-primary`, never `text`.

## Type

Already in the project and kept. Neither family is on the avoid list.

- Display: **Fredoka** 500/600. Names, numerals, section heads.
- Body: **Nunito**. Everything else.
- Floor: **12px**, no exceptions. Anything at 12px clears 4.5:1 against its actual
  background, not its assumed one.
- Scale: 12 / 13 / 14 / 16 / 19 / 22 / 26 / 34. No half pixels.

## Shape

- Radii: **9, 12, 14, 22** only. Each does one job. Nothing is 999.
- Separation by colour block and hairline, not by drop shadow.
- Cards are permitted **only where the subject is a card**: an animal, a deck. Never as a
  generic container for a list of settings.

## Density, varied by zone

Never one padding value everywhere. Assign a zone before laying out a region.

| Zone | Padding |
|---|---|
| Identity / card face | tight, 22 to 24 |
| Hero object (the deck) | airy, owns its own space |
| Stat rows and pills | tight, 11 internal |
| Index strips | tightest, 4px gaps |
| Settings rows | tightest, 14 per row |

## Motion

Unparked 2026-09-06 when the user asked for it directly. Previously deferred.

- Holographic sweep across a card face, one pass per 6s, then rest. Paused off-route.
- Numerals count up once on entry.
- Index and deck entrances stagger at 22ms.
- Badge unlock: confetti plus haptic.
- Nothing else moves unless touched. `prefers-reduced-motion` disables all of it.
- Engine: `flutter_animate` for entrances, `rive` if a mascot arrives, `confetti` for unlock.
  three.js and GSAP cannot run here; this compiles to native Android.

## Assets

Species glyphs come from one icon set at a single stroke weight, fetched rather than
hand drawn. **Emoji as icons is banned** by the personal profile.

## Not extracted

The palette is derived from Spotly's own Phase 0 tokens carried onto a dark ground, not
extracted from the reference board. The 11 references arrived as chat attachments rather
than files, so `extract_palette.py` has not run. If they are saved to a folder, run it and
revisit this section.
