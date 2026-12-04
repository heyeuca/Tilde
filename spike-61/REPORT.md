# Spike #61: translate a document in Reader

Local branch `spike/translate-61`, not for merge. Measured 2026-12-02/03 on an
Apple M5 Pro (48 GB), macOS 27.2.1, Xcode 27.2. The budget in `BUDGET.md` was
written before the document-scale runs.

## Recommendation

**Adopt, but not as specified.** The integration works in the sandboxed app
with no new entitlement and no package. Three things in the issue need to
change first:

1. **Speed decides the design.** The system's default model on this Mac
   translates about 200 characters a second, one request at a time: 29 s for
   a 7 KB README and 5 min for 50 KB. Reader has to translate from the view
   outward and can't promise a finished document. The faster model is about
   11× quicker but is a separate download per language pair.
2. **Use single calls, not `translate(batch:)`.** The batch calls return no
   attributed text, so bold, links and inline code are lost. Single calls keep
   them and cost about 5% (20.6 s against 19.6 s for 50 KB with the fast
   model).
3. **Language detection must vote per block.** One pass over the text called
   our Chinese README Japanese.

Ten checks need a person at the screen and are still open (see the end).

## Results

| Check | Result |
|---|---|
| Sandbox, no network entitlement | ✅ Works in an ad-hoc signed sandboxed build (Debug and Release); the running app reports its container as home |
| App size, dependencies | ✅ System frameworks only, weak-linked; `minos` stays 14.0 |
| Existing tests | ✅ All 10 suites pass (RendererTests 255, LocalizationTests 384) |
| Inline styling | ✅ on macOS 26.4+ with single calls. ❌ with batch calls or plain strings |
| First block on screen (budget ≤ 1 s) | ⚠️ 0.5–2.8 s default model, 0.1–0.7 s fast model |
| Everything in view (budget ≤ 3 s) | ❌ 1.3–6.6 s default model. ✅ 0.9–1.2 s fast model |
| 50 KB whole (budget ≤ 30 s) | ❌ 303 s default model. ⚠️ 33 s fast model |
| 500 KB whole (budget ≤ 5 min) | ✅ 242 s with the fast model, read from the top. ❌ Not finished after 13 min when started mid-document (see Speed). Default model: about 45 min at its rate, not run |
| Main thread per swap (budget ≤ 8 ms) | ⚠️ avg 0.3–0.5 ms, worst 3–6 ms in most runs; one 50 KB run with the screen locked averaged 2.3 ms with a 36 ms worst |
| Top line stays put (budget ≤ 1 pt) | ✅ 0.0 pt after correction; up to 481 pt without it |
| View Original | ✅ 10–78 ms, text and attributes identical to before |
| Memory at 500 KB (budget ≤ +100 MB) | ✅ 237 MB after translating everything, against 187 MB with Reader open for 60 s and no translation |
| Language detection | ✅ after the per-block fix; 114 ms on the main thread for a 20k-character sample |

## What the SDK says

Read from `Translation.swiftinterface` in the macOS 27.2 SDK.

| API | Since |
|---|---|
| `TranslationSession`, `translate(batch:)`, `LanguageAvailability`, `.translationTask` | macOS 15.0 |
| `TranslationSession(installedSource:target:)`, `cancel()`, `isReady`, `TranslationError.notInstalled` | macOS 26.0 |
| `Request(sourceText: AttributedString)`, `attributedTargetText`, `skipsTranslation`, `Strategy` (`.highFidelity` / `.lowLatency`) | macOS 26.4 |

- macOS 26.0 lets a session be made without the SwiftUI hop, but only for
  installed languages (`canRequestDownloads` is false). The download prompt
  still needs `.translationTask`, so the prototype uses that everywhere.
- macOS 26.4 answers the issue's inline-styling question: attributed text
  comes back with bold, italic and links on the right words, and runs marked
  `skipsTranslation` are left alone.

## Speed

Command line, one session, prose paragraphs only (`probe/bench.swift`):

| Document | Pair, model | First result | Whole | Rate |
|---|---|---|---|---|
| README.md, 7 KB | en→ko, high fidelity | 0.6–1.4 s | 34–35 s | ~200 chars/s |
| README.ja.md, 10 KB | ja→ko, high fidelity | 0.8 s | 36 s | 132 chars/s |
| README.zh.md, 8 KB | zh→en, high fidelity | 0.8 s | 28 s | 137 chars/s |
| 50 KB | en→ko, high fidelity | 0.9 s | 240 s | 179 chars/s |
| README.md, 7 KB | en→ja, low latency | 0.1 s | 3.3 s | 2,155 chars/s |
| 50 KB | en→ja, low latency | 0.4 s | 20 s | 2,140 chars/s |

- **Batching buys nothing.** Chunks of 20 took the same 239.5 s as one batch
  of 423. Results arrive in request order.
- **Parallel sessions buy nothing.** 1, 2 and 4 sessions: 35.1, 35.0, 34.1 s.
- **Which model you get.** `LanguageAvailability().preferredStrategy` is
  `.highFidelity` here. Every pair reports `installed` for it. For low
  latency only en→ja is installed; ko, zh-Hans, ar and fr report `supported`
  (a download).
- **Not known:** what macOS 15–26.3 uses, and what Safari uses. I'd guess the
  older systems only have the fast models, but I couldn't run them.

In the sandboxed Release app (per-block single calls, view first):

| Document | Pair, model | First block | In view | Whole |
|---|---|---|---|---|
| zh README, 94 blocks | zh→en, high | 0.7–1.2 s | 1.3 s (3) / 5.5 s (11) | 29 s |
| AI plan, 30 blocks | en→ko, high | 1.0 s | 2.6 s (5) | 8.8 s |
| 50 KB, 678 blocks | en→ko, high | 2.5–2.8 s | 6.3–6.6 s (6) | 303 s |
| 50 KB, 678 blocks | en→ja, low | 0.7 s | 1.2 s (6) | 33 s |
| 500 KB, 6,780 blocks | en→ja, low, from the top | 0.1 s | 1.0 s (9) | 242 s |
| 500 KB, 6,780 blocks | en→ja, low, from the middle | 0.1–0.4 s | 0.9–1.2 s (10) | not done at 330 s and 780 s |
| 500 KB, 6,780 blocks | en→ko, high | 1.1 s | 4.5 s (9) | stopped at 60 s |

- **500 KB from the top** ran at a flat rate (500 blocks every 15–20 s) with
  App Nap off, against 190 s for the framework alone on the command line.
- **500 KB from the middle** didn't finish in 13 min. Two things differed
  from the run above and I didn't separate them: the screen was locked with
  App Nap on, and half the swaps were above the view, each one paying for
  layout, a resize and a scroll correction. The 36 ms swap and an earlier
  359 MB memory reading come from runs like that, and that reading also
  included a spike-only copy of the whole text.
- **Unit sizes differ.** The app's 678 blocks for 50 KB count list items and
  table cells; the command-line probe's 423 are paragraphs. So 33 s in the
  app against 20 s on the command line isn't a like-for-like comparison.

## Inline styling

`probe/attributed.swift`, en→ko, "Run `swift build` in the **project
folder**, then open [the app](https://example.com).":

| How it's asked | Bold | Link | Inline code |
|---|---|---|---|
| `translate(_: AttributedString)`, code marked `skipsTranslation` | kept | kept | kept as `swift build` |
| Same, code not marked | kept | kept | became "Swift 빌드를" |
| `translate(batch:)` or `translations(from:)` with attributed requests | `attributedTargetText` is nil | | "Swift 빌드를" |
| Plain string | lost | lost | lost |

- Both models behave the same way.
- Below macOS 26.4 only the plain path exists: a block keeps its own style
  (heading, list item, quote) and loses what's inside it, links included.

## What goes wrong in the translations

From a handful of samples, not a quality study:

- "Freeze deploys with `make freeze` and tell the on-call engineer." became
  "Freeze는 make freeze와 함께 배포하고…": the verb was read as a name.
- After skipped inline code, Korean drops the particle: "swift build 실행한".
- Bold lands on the word plus its particle ("**프로젝트 폴더에서**").
- The product name changes: "Tilde" became "틸드", "チルダ" and "ティルド" in
  different runs.
- Raw HTML sent as text gets its `alt` text translated. The prototype now
  leaves raw HTML alone (the parser marks it `.inlineHTML` / `.blockHTML`).
- With the wrong source language, some sentences come back untranslated and
  no error is thrown.

## Language detection

- `NLLanguageRecognizer` over the whole text gave `ja 0.74` for both
  README.ja.md and README.zh.md, with identical scores, and `en 0.34` for
  README.md. It appears to settle on the opening lines, which are raw HTML
  and a row of language names.
- Recognizing each block and weighting by UTF-8 size gives en 0.96, ko 0.96,
  ja 0.96, zh 0.87, and 0.54 / 0.45 for a half-English, half-Korean file.
  With a 0.6 threshold the mixed file gets no button.
- Cost: 2–33 ms for a README, 114 ms at the 20k-character cap. That should
  move off the main thread.

## What the prototype does

- `MarkdownRenderer` records each translatable block as a unit (runs, font,
  color) and tags its text with the unit's index. Code blocks, rules, raw
  HTML blocks and blocks holding an image aren't units.
- `ReaderLanguage.swift` detects the language. `ReaderTranslator.swift` is the
  only file importing Translation; everything in it is gated on macOS 15.
- Reader hands out four blocks at a time, from the top of the view down, then
  upward, so scrolling changes what comes next.
- A swapped block keeps its paragraph style, heading anchor and tag. Its
  original text is kept and put back by View Original.
- Results are dropped if the request changed or the document was rendered
  again.
- Title-bar button and View → Translation, with strings in en / ko / ja /
  zh-Hans.

Two things TextKit made harder than expected:

- **Scroll correction.** After text above the view is replaced, the first
  scroll call is sometimes undone (`scroll(to:)`, `setBoundsOrigin` and
  `NSView.scroll(_:)` alike); a second one takes. The prototype scrolls,
  checks and scrolls again. I didn't find the cause.
- **Restoring the original.** Rebuilding a block from its runs gave the same
  characters in a different fallback font (a Chinese character came back in a
  Korean typeface), because the text storage picks fallback fonts by context.
  Keeping the original attributed text fixes it.

## Not done in the spike

- Frontmatter values and image alt text aren't translated.
- A font-size change or an edit re-renders and drops the translation.
- No progress indicator on the button.
- `SPIKE` launch arguments and logging are still in the code.

## Not verified

The screen locked partway through the spike. Boxes ticked below were checked
afterwards on 2026-12-03 and 12-04 (the menu checks with the app in front,
scripted through System Events); the rest are open. Screenshots
taken before that show the translate button, in-place replacement and kept
styling for zh→en and en→ko.

- [ ] macOS 14: the button and menu are absent and Reader is unchanged
      (compile-time evidence only: weak linking, `#available`)
- [ ] macOS 15–26.3: the plain-string path, and which model it uses
- [ ] The download prompt from a document window, and cancelling it —
      **couldn't be triggered here**: every target from English reports
      `installed` on this Mac. `-SpikeLowLatency YES` to Korean also ran with
      no prompt, at the default model's speed (17 blocks in 3.1 s), so
      `preferredStrategy: .lowLatency` looks like it falls back quietly when
      that model is missing. Needs a Mac with a language removed.
- [x] View → Translation and the title-bar menu, driven through
      accessibility with the app in front (`shots/menu-ko.png`,
      `menu-ja.png`, `menu-original.png`): Translate to Korean, switch to
      Japanese, View Original all work from the View menu, and the title-bar
      button's menu translates too. The current language's item is disabled,
      View Original is enabled only while translated, and the button is
      tinted only while translated. While Tilde isn't the front app the
      View → Translation submenu is empty (the focused scene value is nil).
- [x] **Translate “…”** in Reader's context menu on a selection: present
      (`Look Up “run.sh”`, `Translate “run.sh”`) after double-clicking a
      word. The item was not clicked. The same menu also carries the
      system's **Summarize** and **Show Writing Tools**; not checked whether
      `main` shows them too, but it bears on §30.
- [x] Arabic or Hebrew target lays out right to left in lists, quotes, tables
      — **checked, and it doesn't** (`shots/rtl-ar.png`, `data/rtl-sample.md`
      en→ar, seen in a screenshot of the background window). Text inside a
      block runs right to left, but every block stays left-aligned; list
      bullets and numbers end up at the right end of the line instead of
      leading it; the quote bar stays on the left; table columns keep their
      left-to-right order and the third column is drawn on top of the second.
      One list item also shows a fragment of an Arabic word in a code box
      next to the real `Tests/run.sh`. Needs a writing direction per unit
      (paragraph style, list markers, table column order) before RTL targets
      can be offered.
- [x] VoiceOver reads replaced blocks in the new language: VoiceOver read
      the Korean translation of `data/rtl-sample.md` aloud and the
      maintainer, listening, reported no problem (user confirmed; one
      document, Korean only). The prototype sets no language on the replaced
      text, so this rests on VoiceOver's own language detection.
- [x] No visible jump while blocks above the view are replaced: 50 KB
      en→ko from the middle, window in front. 150 frames at 8 fps over the
      first 19 s changed only where the six blocks in view were swapped;
      400 more over the next 50 s were byte-identical while blocks outside
      the view kept being replaced (scroller went 0.50 → 0.74).
- [x] The DMG variant: `scripts/build_direct.sh CODE_SIGNING_ALLOWED=NO`
      builds, embeds Sparkle, and links Translation and `_Translation_SwiftUI`
      weakly (`otool -L`). Built only; that app was not launched.
- [x] Menu wording against Safari's in ko / ja / zh-Hans (Safari's strings
      are in `SafariShared.framework`). Two differ:

      | String | Ours | Safari |
      |---|---|---|
      | View Original (ko) | 원문 보기 | 원본 보기 |
      | Translate to %@ (zh-Hans) | 翻译为%@ | 翻译成%@ |

      Safari's zh-Hans "View Original" is 显示原始网页 ("show the original
      webpage"), which doesn't fit a document, so ours stays 显示原文. The
      rest match: Translate to %@ (ko, ja), View Original (ja), Preferred
      Languages…, Translation.

## Open questions from the issue

| Question | What the spike found |
|---|---|
| §30 "No AI features" | The app needs no network entitlement. Translation runs in a system service outside the app's sandbox, so the spike doesn't show where the text goes; on-device processing is what Apple documents, not something I measured. The default model on 26.4 is called "high fidelity". Your call. |
| Inline styling | Settled on 26.4+. Dropped on 15–26.3. |
| Leaving Reader | The prototype drops it, as proposed. At 200 chars/s, coming back means waiting again, which argues for keeping it while the text is unchanged. |
| Auto-translate | Not built. |
| Mixed-language documents | Per-block voting with a 0.6 threshold worked on one sample. |

## Files

- `run.sh`: build the sandboxed app, open a document in Reader, translate, print the log
- `probe/`: command-line probes (availability, bench, parallel, attributed, detection)
- `data/`: sample documents. `shots/`: screenshots
