# Compact menu bar, provider marks, plain language — design

2026-07-28. Settled requirements from the captain; this records the choices
made inside them and the alternatives that were rejected, so the next session
does not reopen them.

## 1. The app mark: retire the vessel

The vessel read as a half-full / half-empty drinking glass, which is both the
wrong emotional register for an allowance and a metaphor the captain rejected.

Alternatives weighed:

| Candidate | Why not |
| --- | --- |
| Three descending rails | At 16 px it is indistinguishable from a list or hamburger glyph. |
| Pie / wedge | Still a "portion of a container" reading, and pie charts date badly. |
| Battery | A borrowed system metaphor that means power, not allowance. |
| `L` monogram | Crisp, but says nothing about what is left. |

**Chosen: an open ring gauge.** One shape — a thick arc with round caps
sweeping `LeftMark.remainingSweep` (0.72) clockwise from twelve o'clock, with
the remaining quarter left open. It is the Apple-native language for "how much
of this is still yours" (Activity, Storage, Battery rings), it survives the
16 px downsample because a thick arc has no thin features, and it carries shape
purely in alpha so the template recolours in any menu bar.

The sweep is a constant, for the same reason the vessel's level was: the mark
is identity, the numbers beside it are data. A mark that animated with the real
allowance would have to invent a sweep whenever the providers are unreadable.
The status item no longer carries this mark at all (see §2), so it is never
mistaken for a live gauge; it appears in the app icon and the popover header.

## 2. The status item becomes the readout

Previously: `[vessel] Claude 84% · GPT 88%`. The vessel earned no information
and the provider names cost width.

Now the status item is a single **template image** built by `MenuBarStatus`:

```
[cloud] 84%  ·  [hex] 88%
```

Why one composed image rather than an `NSAttributedString` with attachments:
attachment images in a button's attributed title are not treated as templates,
so they would not invert on a light menu bar or on click-highlight. Drawing the
glyphs *and* the digits into one image's alpha channel makes macOS responsible
for every appearance — light, dark, and highlighted — which is exactly what the
"template behaviour in both menu bars" requirement asks for. `NSImage(size:
flipped:drawingHandler:)` re-renders per backing scale, so the digits stay
crisp on Retina.

Width is roughly 96 pt for two providers, comparable to the system clock.

Accessibility: the image is decorative to VoiceOver, so the button carries an
explicit accessibility label and tooltip in words —
`Claude 84% left · GPT 88% left` — never a bare unlabelled percentage.

## 3. Provider marks

- **Claude → a cloud.** Requested by the captain and, usefully, it steers well
  clear of Anthropic's radiating asterisk, which we have no licence to redraw.
- **GPT / Codex → a thick rounded hexagonal ring.** OpenAI's mark reads at
  small sizes as a hexagonal knot around a hexagonal void; this is our own
  simplified glyph in that family, not a reproduction of the trademark, and it
  stays legible at 11 px where an interlaced knot turns to mush.

A radiating six-spoke burst was rejected for GPT: that silhouette belongs to
Anthropic, and using it for OpenAI would be worse than a generic shape.

The two silhouettes are deliberately opposite — one soft and horizontal, one
hard and radially symmetric — so they are told apart at 11 px in monochrome,
with no colour doing the work.

## 4. Plain language

Upstream `quota-axi` reasons are engineering strings. They are no longer
printed verbatim; `PlainLanguage` translates the ones we recognise and drops
the ones we do not, and the raw text moves to `ProviderPresentation
.technicalDetail`, which surfaces only as the row's tooltip. The visible line
always leads with the last successful reading and its age:

```
Last good reading 12m ago · macOS blocked access
```

Badges follow: `LIVE`, `12m OLD`, `SIGN IN`, `WAITING`, `NO DATA`, `FAILED`.
No `endpoint`, no `rate limit`, no snake_case.

This keeps the 2026-07-27 regression fixed — a frozen reading still says *why*
it is frozen — while saying it in words the captain can act on.

## 5. The surface hugs its content

`PopoverLayout.height` was a fixed 478 with 145 pt of void under the last
Codex row. It is now `PopoverLayout.surfaceHeight(sections:showsGlobalBanner:)`
— header + dividers + sections + footer, and nothing else. The demo fixture
renders at 340 × 333. The worst realistic case (two notices plus a global
banner) is 413, so nothing scrolls and no case needs a scroll view.

Row metrics moved to a 2 pt rhythm and tightened (`windowRowHeight` 27 → 24,
`providerHeaderHeight` 26 → 22), and the label column grew to 130 pt so the
long model labels the providers actually emit stop truncating early. The rail
keeps 83 pt, still continuous rather than segmented.

`AppDelegate` recomputes `popover.contentSize` whenever the presentation
changes, so the surface tracks a provider gaining or losing a window.
