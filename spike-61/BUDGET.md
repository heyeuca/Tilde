# Spike #61 budget

Written 2026-12-02, before any document-scale measurement. One thing was
already seen by then: a three-sentence command-line batch (en→ko, en→ja,
en→ar) returned its first sentence after about 0.6–1.6 s and then one
sentence every 0.3–0.4 s. The numbers below are what the feature needs to
feel like Safari's, not a guess at what the framework does.

| What | Budget |
|---|---|
| First translated block on screen after choosing a language | ≤ 1 s |
| Everything in view translated (about 15 blocks) | ≤ 3 s |
| 50 KB document, whole | ≤ 30 s |
| 500 KB document, whole | ≤ 5 min, and what's in view still ≤ 3 s |
| Main thread per block swap | ≤ 8 ms (half a frame) |
| Scroll position while blocks are replaced | The top line in view stays within 1 pt |
| Memory added while translating a 500 KB document | ≤ 100 MB |
| App size and build time | No change (system framework, no package) |
