## Spike results: Translation framework in Reader

I built this on a local branch that won't be merged. Measured 2026-12-02/03 on an Apple M5 Pro, macOS 27.2.1, Xcode 27.2.

**Recommendation: adopt, with three changes to the proposal.**

1. **Translate from the view outward, and don't promise a finished document.** The default on-device model here does about 200 characters a second, one request at a time. A 7 KB README takes 29 s and a 50 KB document 5 min. Batching and parallel sessions don't help.
2. **Use single `translate(_:)` calls with attributed text, not `translate(batch:)`.** On macOS 26.4+ single calls keep bold, italic and links and leave inline code alone. The batch calls return no attributed text. Single calls cost about 5%.
3. **Detect the language per block.** One `NLLanguageRecognizer` pass called README.zh.md Japanese, because it opens with a row of language names.

### Before adopting

| Item | Result |
|---|---|
| Sandbox | ✅ Works in a sandboxed build (container confirmed at runtime) with no network entitlement |
| Context menu today | Not checked |
| Model download UX | Not checked. Every default-model pair was already installed |
| Quality | ⚠️ Sampled only, about ten sentences. Imperatives and product names go wrong (below) |
| Performance | ❌ against the budget with the default model, ✅ with the low-latency one. See below |
| RTL targets | Not checked |
| VoiceOver | Not checked |

The unchecked items need someone at the screen; it locked partway through my run.

### Performance

| Document | Model | First block | In view | Whole |
|---|---|---|---|---|
| README, 8 KB (zh→en) | default | 0.7–1.2 s | 1.3–5.5 s | 29 s |
| 50 KB (en→ko) | default | 2.5–2.8 s | 6.3–6.6 s | 303 s |
| 50 KB (en→ja) | low latency | 0.7 s | 1.2 s | 33 s |
| 500 KB (en→ja), from the top | low latency | 0.1 s | 1.0 s | 242 s |

- The low-latency model (macOS 26.4 `Strategy`) is about 11× faster, 2,150 characters a second. It's a separate download per pair: only en→ja was installed here.
- I don't know which model macOS 15–26.3 or Safari uses.
- Swapping a block costs 0.3–0.5 ms on the main thread on average and 3–6 ms at worst in most runs. One run with the screen locked had a 36 ms worst.
- The top line in view stays put (0.0 pt) once the scroll is corrected. Without the correction it moved up to 481 pt.
- View Original takes 10–78 ms and restores the text exactly.
- Memory at 500 KB: 237 MB after translating everything, against 187 MB with Reader open.
- 500 KB started from the middle of the document didn't finish in 13 min. The screen was locked (App Nap) and half the swaps were above the view; I didn't separate the two.

### Inline styling

- macOS 26.4+: kept, with inline code and raw HTML marked `skipsTranslation`.
- macOS 15–26.3: plain strings only. The block keeps its style and loses emphasis and links inside it.
- macOS 14: no API, so no button.

### What goes wrong

- "Freeze deploys with `make freeze`…" became "Freeze는 make freeze와 함께 배포하고…".
- "Tilde" became "틸드", "チルダ" or "ティルド" depending on the run.
- Korean drops the particle after skipped inline code.

### Open questions

- **§30:** the app needs no network entitlement. Translation runs in a system service, so the spike doesn't show where the text goes; on-device processing is Apple's documented behaviour, not something I measured. The decision is yours.
- **Leaving Reader:** given the speed, I'd keep the translation while the text is unchanged instead of dropping it.
- **Mixed languages:** per-block voting with a 0.6 threshold gave no button for a half-English, half-Korean file.

Full numbers, the probes and the prototype are in `spike-61/` on `spike/translate-61`.
