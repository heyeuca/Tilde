Two more of the open checks, on the same spike build (macOS 27.2).

**VoiceOver** reads replaced blocks without trouble: it read the Korean translation of one sample document aloud and the maintainer listened. One document, Korean only. The prototype sets no language on the replaced text, so this rests on VoiceOver's own language detection.

**Menu wording against Safari's** (its strings are in `SafariShared.framework`). Two differ:

| String | Spike | Safari |
|---|---|---|
| View Original (ko) | 원문 보기 | 원본 보기 |
| Translate to %@ (zh-Hans) | 翻译为%@ | 翻译成%@ |

Safari's zh-Hans "View Original" is 显示原始网页 ("show the original webpage"), which doesn't fit a document, so the spike's 显示原文 stays. The rest match. Neither string has been changed yet.

**Still open**

- The download prompt and cancelling it: every language is installed on this Mac.
- macOS 14 and 15–26.3.
