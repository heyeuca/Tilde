Follow-up on the checks the first comment left open. Report: [`spike-61/REPORT.md`](https://github.com/heyeuca/Tilde/blob/spike/translate-61/spike-61/REPORT.md#not-verified) on `spike/translate-61`.

**Checked (macOS 27.2, spike build)**

- **View → Translation and the title-bar button** work: translate to Korean, switch to Japanese, View Original. The current language's item is disabled, View Original is enabled only while translated, and the button is tinted only while translated. Driven through accessibility scripting, not by hand.
- **Translate “…”** shows up in Reader's context menu on a selection. Not clicked.
- **No visible jump**: 50 KB en→ko started from the middle. 150 frames over the first 19 s changed only where the six blocks in view were swapped; 400 more over the next 50 s were byte-identical while blocks outside the view kept being replaced.
- **The DMG variant builds** (`scripts/build_direct.sh CODE_SIGNING_ALLOWED=NO`), with Translation weak-linked. Built only, not launched.

**Fails**

- **Right-to-left targets don't lay out right to left** ([screenshot](https://github.com/heyeuca/Tilde/blob/spike/translate-61/spike-61/shots/rtl-ar.png), en→ar). Text inside a block runs RTL, but blocks stay left-aligned, list bullets and numbers land at the right end of the line, the quote bar stays on the left, and table columns keep LTR order with the third column drawn over the second. Arabic and Hebrew need a writing direction per block before they can be offered.

**Noticed along the way**

- Reader's context menu also carries the system's **Summarize** and **Show Writing Tools**. I didn't check whether `main` shows them too; it bears on §30.
- View → Translation is empty while Tilde isn't the front app.
- `preferredStrategy: .lowLatency` to a pair without that model ran with no prompt at the default model's speed, so it looks like it falls back quietly.

**Still open**

- The download prompt and cancelling it: every target from English is installed on this Mac, so it couldn't be triggered.
- VoiceOver reading replaced blocks.
- Menu wording against Safari's in ko / ja / zh-Hans ("Translate" matches the system's; the other strings weren't found).
- macOS 14 and 15–26.3.
