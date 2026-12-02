# Tilde Product Specification

**A tiny, beautiful text editor for macOS.**

> `~` — home, plain text, and nothing more than you need.

## 1. Product Overview

### 1.1 Background

The way software is built has changed.

In the past, developers spent much of their time reading and editing code directly inside an IDE. With AI-assisted development, they need to inspect the code itself far less often. As a result, a general-purpose code editor feels unnecessarily heavy when all you need to do is check a single `.txt` or `.md` file.

Tilde fills that gap as an ultra-lightweight text editor for macOS.

The goal is not to make a smaller version of a full IDE.

The goal is to build an app that is **instant, quiet, and beautiful** — the best possible place to read and lightly edit plain text.

---

## 2. Product Vision

Tilde aims to make the editor itself disappear when a user opens a file.

Launch the app, read the file, change a few characters, and close it.

At no point should the user have to think about projects, workspaces, plugins, terminals, Git, sidebars, or session management.

### Core Values

**Instant**

Double-click a file and it opens almost immediately.

**Quiet**

The interface never draws more attention than the content.

**Native**

It behaves like a built-in macOS app.

**Beautiful**

Reading text is a pleasure in itself.

**Disposable**

There is almost nothing to configure or manage.

---

## 3. Target User

Tilde is primarily for:

- Developers who work with AI and spend less time in code editors
- People who frequently read Markdown documents
- People who want to briefly inspect a README, note, or configuration file
- People who do not want to launch a heavy editor just to open a plain-text file
- People who want a better plain-text experience without the complexity of a full editor

Tilde is not intended for:

- Developers who need an IDE
- People who need to navigate dozens of files at once
- People who need Git integration
- People who want a plugin ecosystem
- People who need a project-based development environment

---

## 4. Core Philosophy

### 4.1 Document First

Tilde has no concept of a project.

Its fundamental unit is always **one file**.

```text
Open File
   ↓
Read / Edit
   ↓
Save
   ↓
Close
```

There is no workspace model.

---

### 4.2 Content Over Chrome

The text is the most important thing on the screen.

Remove as much editor UI as possible.

The default window layout:

```text
┌──────────────────────────────────────────┐
│              README.md                   │
├──────────────────────────────────────────┤
│                                          │
│        # Hello                           │
│                                          │
│        This is some text.                │
│                                          │
│                                          │
│                                          │
└──────────────────────────────────────────┘
```

Keep the always-visible elements to a minimum:

- File name
- Document content

There is no status bar by default.

---

## 5. Primary User Scenarios

### Scenario A — Read Markdown

The user double-clicks `README.md` in Finder.

Tilde launches immediately.

Markdown syntax is presented for easy reading.

The user reads the document and closes the window with `⌘W`.

---

### Scenario B — Make a Small Edit

The user opens `notes.txt`.

They edit a few lines.

`⌘S`.

Done.

---

### Scenario C — Write New Text

The user launches Tilde.

A blank document appears.

They write some text.

`⌘S`.

They choose a name and location in the macOS save panel.

---

### Scenario D — Inspect an AI-Generated File

An AI coding agent creates files such as:

```text
README.md
SPEC.md
TODO.md
config.json
.env.example
```

The user opens one in Finder and quickly reviews it in Tilde.

If necessary, they change a line or two.

---

## 6. Supported Files

### MVP

Officially supported formats:

```text
.txt
.md
.markdown
```

In practice, Tilde should be able to open most UTF-based plain-text files.

Examples:

```text
.json
.yaml
.yml
.toml
.xml
.csv
.log
.env
.gitignore
```

Files with no extension, or one macOS doesn't know, open the same way as
long as their contents are text:

```text
id_ed25519
id_ed25519.pub
config
Dockerfile
```

They open as plain text, and saving keeps the name as is. A file whose
contents aren't text (an image, a PDF) is refused with a short alert.

Tilde does not provide dedicated IDE features for these formats.

They are all treated as **plain text**.

---

## 7. Editor Modes

Tilde provides two document representations.

### 7.1 Plain Text

A standard text editing view.

Every file, including Markdown, can be viewed as raw text.

---

### 7.2 Markdown Enhanced Editing

For Markdown files, Tilde provides **lightweight semantic styling**.

It is not a full WYSIWYG editor.

For example:

```markdown
# Hello
```

The `#` remains visible while the heading text is rendered slightly larger.

```markdown
**important**
```

The bold syntax remains visible while the enclosed text can also be rendered in bold.

The goal is not:

> To hide Markdown

It is:

> To make Markdown easier to read

#### Styled Elements

- Heading
- Bold
- Italic
- Strikethrough
- Inline code
- Code block
- Blockquote
- Link
- Bullet list
- Numbered list
- Horizontal rule

---

## 8. Markdown Reader

The MVP does not include a separate preview pane.

Tilde will not provide a split view like this:

```text
Editor │ Preview
```

Tilde is not a Markdown IDE.

Instead, the editor itself presents Markdown in a readable way.

If there is a demonstrated need later, a **Reader mode** could be added with a shortcut such as:

```text
⌘⇧R
```

---

## 9. Window Model

Tilde follows the macOS document-based app model.

### One File = One Window

```text
README.md → Window
TODO.md   → Window
notes.txt → Window
```

Opening multiple files creates multiple windows.

The system's standard window tab behavior remains available.

Tilde does not implement its own tab system.

---

## 10. Launch Behavior

### Opening a File from Finder

Display the file's contents immediately.

### Launching the App from the Dock

Create a new blank document, unless windows are restored (see below).

The MVP does not include a custom start screen with a list of recent files.

Use the standard macOS **File → Open Recent** menu instead.

### Quitting and Relaunching

By default, quitting keeps windows. An untitled window with text comes back
on the next launch with its text, still untitled, with no alert at quit.
Blank untitled windows don't come back. A launch that restores windows adds
no blank one.

A user who has explicitly chosen to close windows when quitting (System
Settings → Desktop & Dock, which stores `NSQuitAlwaysKeepsWindows` false)
keeps macOS's standard alert and gets no windows back.

Closing a window stays deliberate: ⌘W on an untitled window with text still
asks whether to save.

---

## 11. Editing Features

The MVP supports the following features.

### Basic Editing

- Undo / Redo
- Cut
- Copy
- Paste
- Select All
- Drag-and-drop text
- macOS spell checking
- macOS substitutions (smart quotes/dashes default OFF — they corrupt code
  and config files; re-enable per window via Edit ▸ Substitutions)
- Find
- Find & Replace

### Find

Keyboard shortcuts:

```text
⌘F     Find
⌘G     Find Next
⌘⇧G    Find Previous
⌥⌘F    Find & Replace
```

Use standard macOS behavior wherever possible.

---

## 12. Line Numbers

Default:

**Off**

Tilde is not a code editor.

Line numbers can be enabled in Settings.

```text
☐ Show Line Numbers
```

Even when line numbers are enabled, keep their UI as subtle as possible.

---

## 13. Word Wrap

Default:

**On**

Setting:

```text
View
 ├─ Word Wrap
 └─ Line Numbers
```

---

## 14. Font

Default font:

**SF Mono**

Alternatively, use the default macOS monospaced font.

Markdown Enhanced Editing may mix SF Pro and SF Mono according to context.

For example:

```text
Heading       → SF Pro
Paragraph     → SF Pro
Inline Code   → SF Mono
Code Block    → SF Mono
```

Plain Text mode uses SF Mono.

---

## 15. Typography

Typography is the most important part of Tilde's design.

Core principles:

- Generous line height
- Avoid excessively long lines
- Generous horizontal padding
- High text contrast
- Minimal UI chrome

Recommended defaults:

```text
Body Font Size    14–15pt
Line Height       1.5–1.6
Editor Padding    24–32pt
```

Even in a wide window, a Markdown document's content width may be constrained to keep lines from becoming too long.

For example:

```text
max content width ≈ 760–900pt
```

Plain text can use the full width of the window.

---

## 16. Appearance

Automatically support the following appearance options:

- Light
- Dark
- System

Tilde does not provide its own theme system.

Use macOS semantic colors wherever possible.

```swift
Color.primary
Color.secondary
Color(nsColor: .textBackgroundColor)
```

---

## 17. Window Design

Use the standard macOS window chrome wherever possible.

Avoid an overly customized title bar.

The toolbar is empty by default.

Only the file name appears in the title area.

For example:

```text
             README.md
```

Use the standard macOS document-edited indicator for unsaved changes.

---

## 18. Focus Mode

Tilde's default interface should already feel like a focus mode.

The MVP therefore does not include a separate Focus Mode feature.

If the interface needs a feature to hide it, the default interface is already too complex.

---

## 19. File Saving

Use the standard macOS document-saving behavior.

Supported shortcuts:

```text
⌘S       Save
⌘⇧S      Save As
```

When a modified document is closed, display the standard macOS save confirmation.

Use the macOS document architecture for autosave.

---

## 20. Encoding

Default:

```text
UTF-8
```

Candidate encodings:

```text
UTF-8
UTF-16
UTF-16 LE
UTF-16 BE
```

In the MVP, detect and handle encodings automatically wherever possible.

An encoding conversion interface is not required.

Complex, fine-grained encoding management is out of scope.

---

## 21. Line Endings

Readable formats:

```text
LF
CRLF
CR
```

Preserve the existing line endings when saving whenever possible.

Default for new documents:

```text
LF
```

The MVP does not include a separate line-ending selector.

---

## 22. Settings

Settings should be very small.

For example:

```text
General

Appearance
○ System
○ Light
○ Dark

Editor
Font                   SF Mono
Font Size              14
☑ Word Wrap
☐ Line Numbers

Markdown
☑ Enhanced Markdown Styling
```

All settings should fit on a single screen if possible.

---

## 23. Keyboard Shortcuts

Follow macOS conventions.

| Action | Shortcut |
| --- | --- |
| New | `⌘N` |
| Open | `⌘O` |
| Save | `⌘S` |
| Save As | `⌘⇧S` |
| Close | `⌘W` |
| Find | `⌘F` |
| Find Next | `⌘G` |
| Find Previous | `⌘⇧G` |
| Bold (Markdown) | `⌘B` |
| Italic (Markdown) | `⌘I` |
| Add Link (Markdown) | `⌘K` |
| Preferences | `⌘,` |
| Increase Font | `⌘+` |
| Decrease Font | `⌘-` |
| Reset Font | `⌘0` |

---

## 24. macOS Integration

Tilde should behave like a proper macOS app.

Support:

- Finder Open With
- Default app association
- Drag a file onto the Dock icon
- Drag a file into an app window
- Recent Documents
- macOS Autosave
- macOS Versions
- Full Screen
- Window Tabs
- Services
- Share
- A Quick Look-friendly file structure

Wherever possible, do not reimplement features that macOS already provides.

---

## 25. File Associations

After installation, users can associate Tilde with the following extensions.

Primary:

```text
.txt
.md
.markdown
```

Secondary:

Support plain-text UTIs so that other text files can also be opened through Open With.

---

## 26. Architecture

Technology stack:

```text
Swift
SwiftUI
AppKit
```

Use SwiftUI as the primary implementation technology wherever possible.

However, because AppKit's `NSTextView` is a mature text editor on macOS, wrap it for SwiftUI when needed.

For example:

```text
SwiftUI
   │
   ├── DocumentGroup
   │
   ├── EditorView
   │
   └── Settings
          │
          ▼
       NSTextView
```

### Recommended Structure

```text
Tilde
├── App
│   └── TildeApp.swift
│
├── Document
│   ├── TextDocument.swift
│   └── FileEncoding.swift
│
├── Editor
│   ├── EditorView.swift
│   ├── TextEditorView.swift
│   └── MarkdownStyler.swift
│
├── Settings
│   └── SettingsView.swift
│
└── Utilities
```

Do not use a large-scale architecture framework.

Redux, TCA, and similar frameworks are unnecessary.

---

## 27. Markdown Implementation

First, evaluate Apple's Markdown support in `AttributedString` for parsing.

Introduce a separate parser only if the built-in functionality is insufficient.

Principle:

> Do not build a Markdown editor just to support Markdown.

The Markdown parser should not become the center of the app's architecture.

---

## 28. Performance Goals

Performance is one of Tilde's most important competitive advantages.

### Launch

The app should become editable as quickly as possible after the user clicks its icon.

Targets:

```text
Cold Launch < 500ms perceived
Warm Launch ≈ instant
```

### File Opening

Typical text files under:

```text
< 1 MB
```

should open effectively instantly.

Tilde should also handle files several megabytes in size without difficulty.

---

## 29. Resource Usage

When the app is open and idle, its CPU usage should be effectively zero.

Do not run unnecessary:

- Background processes
- File indexing
- Sync
- Analytics workers
- Update polling

---

## 30. Privacy

By default, Tilde processes every document locally.

No server uploads.

No account.

No sign-in.

No cloud storage.

No AI features.

If telemetry is ever added, limit it to app usage statistics and never collect file contents.

If possible, do not include analytics at all in the initial release.

---

## 31. Explicit Non-Goals

Tilde does not include the following features.

### Development

- Terminal
- Git
- GitHub
- Debugger
- Build
- Run
- LSP
- IntelliSense
- Code Completion
- Refactoring
- Project Explorer

### Extensibility

- Extensions
- Plugins
- Marketplace

### Knowledge Management

- Notes database
- Tags
- Backlinks
- Vault
- Wiki
- Sync

### Collaboration

- Accounts
- Comments
- Shared workspaces
- Real-time collaboration

### AI

- AI completion
- AI chat
- AI rewrite
- AI agent

Do not add features that turn Tilde back into a full IDE.

---

## 32. MVP

### Version 1.0

Required features:

- [ ] Native macOS document app
- [ ] Open, edit, and save `.txt` files
- [ ] Open, edit, and save `.md` files
- [ ] New documents
- [ ] Undo / Redo
- [ ] Find / Replace
- [ ] Word Wrap
- [ ] Font size adjustment
- [ ] Light / Dark Mode
- [ ] Basic Markdown styling
- [ ] Finder file associations
- [ ] Drag & Drop
- [ ] macOS Autosave
- [ ] Basic Settings
- [ ] Fast launch

This is enough for Tilde 1.0.

---

## 33. Post-MVP Candidates

Add these only after real-world use demonstrates a genuine need.

### 1. Markdown Reader

A read-only rendered mode.

### 2. Syntax Highlighting

Very lightweight highlighting for JSON, YAML, Swift, and similar formats.

Do not expand it to IDE-level functionality.

### 3. Quick Open

A small command palette for opening recent documents quickly.

For example:

```text
⌘P
```

### 4. Character / Word Count

Information that appears only when needed.

### 5. Always on Top

This could be useful when referring to a short note or README.

---

## 34. Feature Admission Rule

Ask three questions before adding a new feature.

### Question 1

Does this feature improve the experience of **reading or making a small edit to a text file**?

### Question 2

Does macOS already provide this feature?

If so, do not implement it ourselves.

### Question 3

Does this feature require users to learn a new concept?

If so, avoid adding it whenever possible.

---

## 35. Design Touchstones

The qualities Tilde aims for.

### Reading & writing feel

- Careful typography
- Markdown readability
- Content-centric layout
- Visual calmness
- A pleasant writing experience

### Native reliability

- Native macOS behavior
- Fast launch
- Solid file handling
- Reliability
- Simple, focused editor functionality

### Immediacy

- Opens instantly
- Document-based interaction
- Standard macOS conventions

### What Tilde deliberately avoids

The complexity of a full IDE — almost all of it.

---

## 36. Product Identity

**Name**

Tilde

**Symbol**

```text
~
```

In Unix-like systems, the tilde represents the home directory.

```text
~
~/Documents
~/Desktop
```

It is familiar to developers while appearing as a simple symbol to everyone else.

It also fits the character of the app.

> A small, comfortable place to briefly open the file you need.

---

## 37. One-Sentence Definition

> **Tilde is a tiny, beautiful text editor for macOS.**

In more product-oriented language:

> **A quiet place for plain text.**

Or:

> **Just open the file.**

---

## 38. North Star

Tilde's success is not measured by its number of features.

When a user double-clicks an `.md` file in Finder, the goal is to make them feel:

> **“Ah, this is all I needed.”**

Tilde should not be an app where users spend all day.

It should be **the app they can open without thinking whenever they need it**.
# Tilde Technical Design

Companion to [PRODUCT.md](PRODUCT.md). PRODUCT.md defines *what*; this document defines *how*.

---

## 1. Settled Decisions

| Decision | Choice | Rationale |
| --- | --- | --- |
| Min. deployment target | **macOS 14 (Sonoma)** | Stable TextKit 2 + modern SwiftUI APIs, no legacy branches |
| Text engine | **TextKit 2** | Viewport-based layout → fast with multi-MB files |
| Document layer | **SwiftUI `DocumentGroup`** | SwiftUI-first; NSDocument-backed on macOS so Autosave/Versions/tabs come free. Fall back to `NSDocument` only if we hit a hard wall |
| Document type | **`ReferenceFileDocument`** (class) | Value-type `FileDocument` copies the whole string and re-evaluates SwiftUI on every keystroke; a reference type lets the editor own the text storage directly |
| Editor view | **`NSTextView`** wrapped in `NSViewRepresentable` | Undo, Find bar, spell check, IME, drag & drop all built in |
| Markdown display | **Syntax stays visible; attributes only** | Screen text == file text. No cursor mapping, no layout jumps. Markers rendered small/dim |
| Fully rendered Markdown | **Post-MVP read-only Reader mode (`⌘⇧R`)** | Read-only removes all cursor-mapping complexity; Apple's `AttributedString(markdown:)` fits perfectly there |
| Markdown parser | **Custom lightweight line-based styler, zero dependencies** | "The Markdown parser should not become the center of the app's architecture" (PRODUCT.md §27) |
| Settings storage | **`@AppStorage` / `UserDefaults`** | Settings are tiny (one screen); no config files |
| Buffer ownership | **Document owns `NSTextStorage`; view renders it directly** | Round-tripping the text through SwiftUI copied+compared the whole buffer per keystroke (janky at 4MB). Content becomes a `String` only at save-snapshot time |
| Line rhythm | **`lineSpacing`, not `lineHeightMultiple`** | A 1.5× line box makes the insertion caret 1.5× the text height |
| Fence tracking | **Incremental fence-line cache** (shift by edit delta + rescan edited paragraphs) | Rescanning the document per keystroke cost ~21ms at 4MB; incremental is ~1ms. Verified by a 400-edit fuzz test against full rescan |
| Gutter alignment | **Baseline + cap-height optical centering, per-line font** | Raw baseline sits low for the smaller gutter digits; line-box centering floats. Cap-center matching degrades to baseline alignment at equal sizes |

Known limit (post-MVP): the initial full styling pass is synchronous (~0.8s at 4MB, ~0.2s at 1MB). If large files matter more later, style the viewport first and the remainder in the background.

---

## 2. Architecture

```text
TildeApp (@main)
├── DocumentGroup(newDocument:) ─── macOS document system (open/save/autosave/tabs)
│      └── EditorView (SwiftUI) ─── settings, Reader state, title-bar toggle
│             ├── TextEditorView (NSViewRepresentable) ─── the editor
│             │      └── NSScrollView + EditorTextView (TextKit 2)
│             │             ├── MarkdownStyler / CodeSyntaxStyler ─── edited paragraphs only
│             │             └── LineNumberRulerView ─── optional gutter
│             └── ReaderView (NSViewRepresentable, ⌘⇧R) ─── read-only render
│                    └── NSScrollView + NSTextView (TextKit 1, for NSTextTable)
│                           └── MarkdownRenderer + CodeHighlighter
├── Settings ─── SettingsView
└── Commands ─── View menu (Reader, Word Wrap, Line Numbers, font size ⌘+/⌘-/⌘0)
                 + Format menu (Bold ⌘B, Italic ⌘I, Add Link… ⌘K; Markdown only)
                 + Check for Updates… (DMG build only, Sparkle)
```

### File layout

```text
Tilde
├── App
│   ├── TildeApp.swift             Scenes + menu commands
│   ├── FormatCommands.swift       Format menu (⌘B / ⌘I / ⌘K)
│   └── Updater.swift              Sparkle updater + menu item; compiled
│                                  only into the DMG build (RELEASING.md)
├── Document
│   ├── TextDocument.swift         ReferenceFileDocument; owns the storage,
│   │                              tracks encoding + line endings
│   ├── FileEncoding.swift         Encoding detection (BOM → UTF-16 → UTF-8)
│   └── LineEnding.swift           EOL detect / normalize / restore (per line if mixed)
├── Editor
│   ├── EditorView.swift           SwiftUI shell; settings + Reader toggle
│   ├── TextEditorView.swift       NSTextView wrapper + Coordinator
│   ├── EditorTextView.swift       NSTextView subclass; unified code-block fill
│   ├── EditorTextView+MarkdownEditing.swift
│   │                              Typed wrap, ⌘B / ⌘I / ⌘K
│   ├── MarkdownEditing.swift      Pure wrap / emphasis / link transforms
│   ├── MarkdownStyler.swift       Attribute-only Markdown styling rules
│   ├── CodeSyntaxStyler.swift     JSON/YAML/TOML keys-only highlighting
│   ├── LineNumberRulerView.swift  Adaptive-width gutter (off by default)
│   ├── LineIndex.swift            Incremental newline index for the gutter
│   └── EditorTheme.swift          Font/color tokens (semantic colors only)
├── Reader
│   ├── ReaderView.swift           Read-only rendered Markdown (⌘⇧R)
│   ├── MarkdownRenderer.swift     PresentationIntent → NSAttributedString
│   └── CodeHighlighter.swift      Generic lexer for fenced code blocks
├── Settings
│   ├── AppSettings.swift          @AppStorage keys in one place
│   └── SettingsView.swift         Single-screen settings
├── Localizable.xcstrings          UI strings — en source, ko / ja / zh-Hans
└── InfoPlist.xcstrings            Document type names shown by Finder
```

### Localization

Tilde ships in English, Korean, Japanese, and Simplified Chinese. The
mechanism is the standard one, chosen so there is nothing to maintain:

- **String Catalogs, not `.strings` files.** SwiftUI's `Text("…")`,
  `Button("…")`, `Toggle("…")`, `Section("…")`, `.help("…")` literals are
  `LocalizedStringKey`s already; the only code-side rule is that a string
  handed around as a plain `String` (e.g. `AppearanceSetting.label`, the
  Reader's `(image)` placeholder, error descriptions) goes through
  `String(localized:)`. Interpolations become printf keys — the Settings
  stepper's `"Font Size: \(Int(fontSize)) pt"` is the catalog entry
  `Font Size: %lld pt`.
- **Terminology follows Apple.** Where macOS already names a concept —
  Safari's Reader (읽기 도구 / リーダー / 阅读器), TextEdit's wrap, System
  Settings' appearance — Tilde uses the same words, so the app reads like
  a built-in one (PRODUCT.md §35). Font-size commands match the READMEs.
- **Standard menus come free.** File / Edit / Format / View / Window / Help
  and every system panel are localized by AppKit as soon as the bundle
  contains the matching `<lang>.lproj` folder; the catalogs only cover
  Tilde's own two dozen strings.
- **Adding a language**: add the translations to both catalogs (Xcode's
  catalog editor, or by hand — the file is JSON) and the region to
  `knownRegions` in `project.pbxproj`. `Tests/LocalizationTests` then
  enforces completeness for it once it is added to `shippedLanguages`.
- **Development without Xcode.** `xcodebuild` compiles the catalogs; the
  swiftc smoke bundle can't, so `scripts/compile_xcstrings.py` writes the
  equivalent `.lproj/*.strings` into the bundle. Try a language with
  `open Tilde.app --args -AppleLanguages '(ko)'`.

### Concurrency model

The target uses `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`: everything is
main-actor unless it says otherwise, which is right for a document editor.
Three kinds of code say otherwise, each for a reason the compiler can check
— the whole app type-checks with zero diagnostics in Swift 6 language mode
(`-swift-version 6`), which is how drift gets caught:

- **`TextDocument` is `nonisolated`.** `ReferenceFileDocument` is a
  `Sendable` protocol whose witnesses SwiftUI calls off the main thread
  (the snapshot is serialized on a background queue). Its metadata is
  immutable `let`s; the one main-thread-only member, the `NSTextStorage`
  shared with the text view, is `nonisolated(unsafe)` with the reasoning
  next to it. `FileEncoding`, `LineEnding`, and the `UTType` extension are
  `nonisolated` pure value code the save path can call.
- **The Reader's renderer is `nonisolated`.** `MarkdownRenderer`,
  `CodeHighlighter`, and `EditorTheme` (fonts and colors are `Sendable`)
  are pure functions of their input; `ReaderView` runs them on a global
  queue for documents over the sync threshold, and the isolation makes that
  hop legal rather than merely unchecked.
- **Stylers have isolated conformances.** `MarkdownStyler` and
  `CodeSyntaxStyler` mutate the live buffer from `NSTextStorageDelegate`
  callbacks AppKit delivers on the main thread, so they conform as
  `@MainActor SyntaxHighlighting` (the inheriting conformance has to agree
  with the delegate one).

---

## 3. Document Layer

### TextDocument (`ReferenceFileDocument`)

- Owns the `NSTextStorage` directly (the editor renders it in place — the
  buffer never round-trips through SwiftUI on a keystroke; it becomes a
  `String` only when a save snapshot is taken), plus metadata captured at load:
  - `encoding: FileEncoding` (default `.utf8` for new documents)
  - `lineEnding: LineEnding` (default `.lf` for new documents)
  - `mixedLineEndings: MixedLineEndings?` — for a file that mixes styles,
    the LF-normalized original text and each line's ending; `nil` for
    uniform files (and new documents), which pay nothing
  - `isLossy: Bool` — true when the bytes couldn't be decoded exactly
- **Read**: detect encoding → decode → detect dominant line ending (and,
  when styles are mixed, record every line's) → normalize buffer to LF.
- **Write (snapshot)**: restore original line endings → encode with original encoding.
  - Uniform file: the dominant ending after every line.
  - Mixed file: a line whose text is unchanged since load keeps its
    original ending; new, edited, and moved lines get the dominant one, so
    a save without edits is byte-identical and one edited line doesn't
    rewrite the others. Unchanged lines are found by trimming the common
    prefix and suffix, then diffing the middle (`CollectionDifference`
    over interned line IDs). A middle over `MixedLineEndings.diffLimit`
    (5,000) lines on either side skips the diff and takes the dominant
    ending, so a file-wide rewrite can't stall the save.
  - A last line without a newline never gains one.
- Registered content types: `public.plain-text`, `net.daringfireball.markdown`
  and `io.toml.toml` (both imported UTIs, see Info.plist), plus `public.text`
  so the broader family (JSON, XML, …) opens via "Open With".
- `public.data` at `Alternate` rank, last in `readableContentTypes`, for
  files macOS can't type from their name: no extension (`id_ed25519`,
  `.gitignore`, `Dockerfile` → `public.data`) or an unknown one
  (`.pub`, `.env` → `dyn.*`). A type declaration can only match an
  extension, so this is the only way in for them. Binary guard: when the
  opened type doesn't conform to `public.text` and the decoded text has a
  NUL in its first 8,000 characters (git's heuristic,
  `FileEncoding.looksBinary`), `init(configuration:)` throws a "not a text
  file" error. It decides on a decoded prefix first
  (`FileEncoding.binaryCheckPrefix`, 32 KB, cut so it decodes the way the
  whole file does), so a large binary is refused without decoding all of it,
  and checks the whole decode again before opening. Text-typed files skip
  the guard. `.data` is left out of
  `writableContentTypes` so the save panel's File Format menu doesn't gain
  an entry for it; a file opened as `public.data` still saves in place.
- Save As and Duplicate keep the file's extension and permissions (#39,
  `NSDocument+Copies.swift`). SwiftUI's document class is private, so
  three AppKit methods are exchanged once at launch:
  - `writableTypes(for:)` adds the document's own type when it isn't
    listed, so the save panel selects it (`data copy.json`, not
    `data copy.txt`). The panel picks a type by the name's extension
    (`.yaml` becomes the type's preferred `.yml`), so `public.data` and
    `dyn.*` documents (`id_ed25519`, `id_ed25519.pub`) are left out and
    still propose `.txt`; AppKit asserts when asked to select a `dyn.*`
    type it has no display name for.
  - `fileAttributesToWrite(…)` gives the file Save As or a duplicate's
    first save creates the source's permission bits (`-rw-------` stays
    private, `-rwxr-xr-x` stays executable). In-place saves and autosaves
    are untouched; they keep the file's own permissions.
  - `duplicate()` hands the new document the source's permissions, since
    the duplicate is read back from a copy AppKit writes as owner-only.
- Markdown-ness for styling/Reader follows the LIVE file URL
  (`TextDocument.isMarkdown(openedAsMarkdown:fileURL:)`): the current
  extension wins, so Save As between `.md` and `.txt`/`.json` switches
  modes without reopening; the open-time type only decides for
  extension-less files and untitled documents.

### Encoding detection order

1. BOM present → UTF-8 / UTF-16 BE / UTF-16 LE
2. UTF-16 without BOM via the NUL-alternation heuristic (must run before
   the UTF-8 pass — NUL bytes are valid UTF-8)
3. Try strict UTF-8 decode
4. Last resort: lossy UTF-8 (never fail to open a text file)

No encoding conversion UI. What comes in goes back out unchanged — except
the lossy last resort, which CANNOT round-trip (invalid UTF-8, BOM-less
UTF-16 CJK, legacy encodings like EUC-KR): those documents open
**read-only** with a one-line notice, and `fileWrapper` refuses to write
them as a backstop, so a plain open-and-save can never corrupt a file
Tilde couldn't fully read.

---

## 4. Editor Layer

### TextEditorView (the NSTextView wrapper)

- Creates `NSScrollView` + `NSTextView` with TextKit 2 (`NSTextLayoutManager`).
- `Coordinator` is the `NSTextViewDelegate` / `NSTextStorageDelegate`:
  - pushes text changes back to `TextDocument`
  - triggers `MarkdownStyler` on edits
- System features switched on, not built:
  - `usesFindBar = true`, `isIncrementalSearchingEnabled = true` (⌘F / ⌥⌘F)
  - `allowsUndo = true`, undo manager wired to the window's document undo manager
  - spell checking / substitutions follow macOS user settings
- Word wrap toggle = text container width tracking on/off + horizontal scroll.
- Line numbers (off by default): `NSRulerView`-based gutter, added only when
  enabled. Line counting is incremental (`LineIndex`, a sorted newline-offset
  array updated from `NSTextStorage` edit deltas) — no O(n) rescan per
  keystroke, so the gutter stays free on multi-MB documents.
- Keyboard focus: `EditorTextView.viewDidMoveToWindow` claims first
  responder when the window still holds it (a fresh document window parks
  focus on itself — typing went nowhere until a click); Reader exit hands
  focus back through `EditorScrollBridge.focusEditor`.
- Markdown editing (Markdown documents, editable, editor only — whatever
  the Markdown Styling setting): typing `*` `_` `` ` `` `~` `[` `(` `"`
  over a single-line selection wraps it (edge whitespace stays outside the
  markers, the inner text stays selected, so `**` nests); the Format menu's
  ⌘B / ⌘I toggle `**` / `*` (the `*` run length beside the selection says
  what is present, so they stack to `***x***`; a line prefix such as
  `* `, `1. `, `# ` or `> ` stays outside, so `* item` becomes
  `* **item**`); ⌘K makes `[text](url)` from the clipboard URL. ⌘V
  always pastes the clipboard as is. The transforms are pure
  (`MarkdownEditing`); each is applied as one ordinary, named undo step
  (`shouldChangeText` → `replaceCharacters` → `didChangeText`). Text
  committed through an input method never wraps.

### Layout (EditorView)

| | Plain text | Markdown |
| --- | --- | --- |
| Content width | full window width | max ≈ 760–900 pt, centered |
| Padding | 24–32 pt | 24–32 pt |
| Body font | SF Mono | SF Pro (SF Mono in code spans) |
| Line height | 1.5–1.6 | 1.5–1.6 |

Colors: semantic only (`.labelColor`, `.textBackgroundColor`, …). Light/Dark/System follows the system with zero custom theming.

### CJK and monospace

SF Mono has no CJK glyphs; Korean/Japanese/Chinese characters fall back to proportional system fonts (Apple SD Gothic Neo, Hiragino Sans, PingFang), breaking column alignment in plain-text mode. This is an industry-wide limitation shared by every major text editor.

If CJK column alignment becomes a requirement, candidate replacement: **Sarasa Gothic** (Iosevka + Source Han Sans, proper 2:1 duospacing across JP/KR/ZH). Would require bundling or user installation.

---

## 5. Markdown Styling

### Principle

Styling is **attributes only** — the character content of the buffer is never modified. Syntax markers stay visible but recede: rendered in `.tertiaryLabelColor` at slightly reduced size.

### Rules

| Element | Content style | Marker style |
| --- | --- | --- |
| Heading 1–3 | SF Pro bold, ~1.6× / 1.4× / 1.2× body | `#` dim |
| Heading 4–6 | SF Pro semibold, ~1.05× body | `#` dim |
| Bold | bold | `**` dim |
| Italic | italic | `*` `_` dim |
| Strikethrough | strikethrough | `~~` dim |
| Inline code | SF Mono, subtle background | `` ` `` dim |
| Code block | SF Mono, subtle background | ``` ``` ``` dim |
| Blockquote | `.secondaryLabelColor` | `>` dim |
| Link | link color; ⌘-click opens it with Reader's rules (`#fragment` scrolls to the heading), pointing hand while ⌘ is held over it | brackets/URL dim |
| List bullet / number | body | marker slightly emphasized |
| Task list item (`- [ ]` / `- [x]`, text after the box) | body; done items `.secondaryLabelColor` | `[ ]` `[x]` dim |
| Horizontal rule | — | `---` dim |
| Frontmatter (line 1 `---` … `---`/`...`, empty or with a top-level `key:` line) | `.secondaryLabelColor`, no Markdown rules inside | fences dim, never an HR |

### Algorithm

1. On `NSTextStorage.processEditing`, expand the edited range to paragraph boundaries.
2. Reset attributes in that range to body defaults, then apply line rules (heading, quote, list, HR) and inline rules (bold, italic, code, strikethrough, link) via scanner/regex.
3. **Fenced code blocks** and the **leading frontmatter block** are the only cross-line state: maintain a cheap fence map (scan lines starting with ```` ``` ````) refreshed when a fence line itself is edited, and the frontmatter range, rescanned only when an edit reaches into it or line 1 opens a block that has not closed yet. Paragraphs inside a fence get only the code-block style; frontmatter lines get only the frontmatter style.
4. Full-document pass runs once on open; afterwards only edited paragraphs are restyled.

Styling applies only to `.md` / `.markdown` documents with the setting enabled. Plain text mode applies body attributes only.

---

## 6. Settings

```text
Appearance      ○ System  ○ Light  ○ Dark
Font Size       14 (⌘+ / ⌘- / ⌘0)
☑ Word Wrap
☐ Line Numbers
☑ Enhanced Markdown Styling
```

All `@AppStorage`. Font family is fixed (SF Mono / SF Pro) in MVP.

---

## 7. Performance

| Target | Approach |
| --- | --- |
| Cold launch < 500 ms perceived | No work in `App.init`; no frameworks beyond SwiftUI/AppKit; styler built lazily |
| < 1 MB files open instantly | Single decode + one styling pass |
| Multi-MB files usable | TextKit 2 viewport layout; per-paragraph restyling; fence map instead of full reparse |
| Idle CPU ≈ 0 | No timers, no polling, no background work |

---

## 8. Milestones

1. **Skeleton** — DocumentGroup + TextDocument + unstyled NSTextView. Open → edit → save `.txt`/`.md` works end to end, undo/find/spell check via system.
2. **Typography** — fonts, line height, padding, content width, Light/Dark.
3. **Markdown styler** — rules table above, per-paragraph restyling, fence map.
4. **Settings & menus** — Settings scene, View menu, font size commands.
5. **macOS polish** — Info.plist file associations, Dock/window drag-in, Autosave/Versions verification, Open Recent.
6. **Performance pass** — measure cold launch, test multi-MB files, fix hot spots.

Each milestone ends in a state where the app builds, runs, and is demonstrably better than the previous one.

---

## 9. Out of Scope (v1)

- Markdown Reader mode (`⌘⇧R`) — first post-MVP candidate; read-only render via `AttributedString(markdown:)`
- Syntax highlighting for JSON/YAML/etc.
- Quick Open (`⌘P`), word count, always-on-top
- Everything in PRODUCT.md §31 (terminal, Git, plugins, AI, sync, collaboration)
# Markdown Reader (⌘⇧R) — Design

Post-MVP Phase 2 feature (see ROADMAP.md). Read-only rendered Markdown as a
**mode**, not a split view (PRODUCT.md §8). Decisions settled 2026-08-15:
full v1 scope (tables + local images + fenced-code highlighting), entered
via the title-bar toggle / ⌘⇧R, exited via the same or Esc.

---

## 1. Architecture

```text
document.textStorage.string
        │
        ▼
AttributedString(markdown:, interpretedSyntax: .full)   Apple parser, zero deps
        │   runs + PresentationIntent (block structure as metadata)
        ▼
MarkdownRenderer                                         intent → attributes
        │   NSAttributedString (EditorTheme tokens)
        ▼
ReaderTextView (read-only NSTextView)                   selection/copy/⌘F free
```

Key fact driving the design: Apple's parser identifies block structure
(header level, list ordinal, quote depth, code language, table geometry)
but applies **no visual styling** — `MarkdownRenderer` walks the runs'
`PresentationIntent` and builds the styled string. That walker is plain
logic → fully testable with the CLI runner on the no-Xcode machine.

### Files

```text
Tilde/Reader/
├── ReaderView.swift         NSViewRepresentable (read-only NSTextView)
├── MarkdownRenderer.swift   String → NSAttributedString
└── CodeHighlighter.swift    Generic lexer for fenced code blocks
```

Plus: `EditorView` gains the mode state, `TildeApp` the menu command.

## 2. Mode switching

- Per-window transient state: `@State var isReaderMode` in `EditorView`.
  Never persisted — a document always opens in the editor.
- **ZStack, not view swap**: the editor stays alive underneath (opacity 0,
  hit-testing off) so caret, scroll, and IME state survive the round trip.
  The Reader view is created lazily on first use.
- Three entry points, all driving the same `isReaderMode` binding:
  1. **Title-bar toggle** — a single `.toolbar` item (`Toggle` in
     `.button` style) beside the file name, shown only for Markdown
     documents. Window uses `.unifiedCompact` toolbar style so there is no
     separate toolbar row. Plain-text/config windows show no button but
     still carry the toolbar (an invisible flexible space): with no
     toolbar at all, AppKit gives those windows a shorter title bar and a
     permanently visible proxy icon, so `.md` and `.txt` windows looked
     subtly different and Save As between them made the title bar jump.
     Every window now shares one title-bar treatment — the proxy icon
     appears on hover, macOS-standard. The book icon fills/accents when
     Reader is active.
  2. **Menu**: View → “Show Reader” / “Hide Reader”, `⌘⇧R`, Safari-style
     dynamic label. Wiring: `focusedSceneValue` binding read by
     `ViewCommands` via `@FocusedValue`.
  3. **Esc** in Reader returns to the editor: `ReaderTextView` subclass
     overrides `cancelOperation(_:)`.
- No "Reader" window subtitle: the title-bar toggle's active state and the
  rendered content already signal the mode, and the title area shows only
  the file name (PRODUCT.md §17).

## 3. Rendering rules (EditorTheme continuity)

Same body size, content-width cap (820), padding, and semantic colors as
the editor — toggling should feel like the markers dissolve, not like a
different app.

| Block | Treatment |
| --- | --- |
| Paragraph | body font, lineSpacing rhythm, paragraphSpacing between blocks |
| Heading 1–6 | `EditorTheme.headingFont`, extra space above |
| Unordered list | inserted `•\t`, hanging indent via tab stop + headIndent |
| Ordered list | inserted `N.\t`, same indent scheme; ordinals from intent |
| Nested lists | indent per nesting depth from the intent stack |
| Task list item | `[ ] `, `[x] `, or `[X] ` opening a list item's own first paragraph (any list, any depth) becomes a checkbox in place of the bullet or number, before the same tab stop: SF Symbols `square` / `checkmark.square`, sized to the text and centered on its cap height so the line stays exactly as tall as a bullet's, and kept inside the marker column at large sizes. Apple's parser has no task-list extension and passes the marker through as text, so it must open a plain run — `` `[ ]` ``, `[link](url)`, `[ x]`, `[]`, `[x]` with no space, and brackets in a later paragraph stay text. Done items' box and text recede to quoteColor (links keep linkColor), no strikethrough. Read-only, not clickable. The box takes a palette color, not a template tint (TextKit 1 draws template attachments black). Copied as plain text it reads `☐` / `☑︎` (U+FE0E keeps ☑ a text glyph, not an emoji), the way a bullet reads `•`: the renderer marks the box with `copyTextKey`, and Reader's text view swaps that text in for the plain-text type only, so a rich-text copy keeps the image. Images and rules still copy as an attachment character. Its image carries "Done" / "Not done" as the accessibility description (whether VoiceOver reads it is unverified — VERIFY.md). The parser drops a backslash escape before the renderer sees it, so `\[ ]` shows a box too (GitHub shows text) |
| Blockquote | quoteColor + a quiet left bar (NSTextBlock border) |
| Code block | codeFont + one filled NSTextBlock, tokens tinted by `CodeHighlighter` (comments/strings/numbers/keywords) |
| Thematic break | hairline via 1-pt NSTextAttachment image spanning content width |
| Frontmatter | a leading `---` … `---`/`...` block that is empty or carries a top-level `key:` line is sliced off before parsing and shown where it stands, as a quiet header at the top — the editor's lines with the syntax dissolved: `title:` as an H1, then the other keys as rows (key, then value; keys in quoteColor, values in labelColor a point smaller), the closing fence a hairline rule. The body renders as written below it, its own H1 included; the `title:` H1 takes no `#fragment` anchor, so the body's headings keep their GitHub slugs. At most five rows, the rest folded into one "+N more" link, and each value cut to three lines or 240 characters — at a sentence end when one is near (no ellipsis), otherwise between words with "…" (trailing punctuation dropped, so a period never runs into it) — followed by a quiet "more". Clicking "+N more" shows the folded rows (their long values stay cut) and clicking a value's "more" shows that value whole — each on its own, for as long as Reader stays open. Reader swaps in a rebuilt header over the rendering's first `prefixLength` characters, so the body isn't parsed again. Multi-line values are one paragraph per line, indented to the value column, so copied text keeps its newlines. Lists (`[a, b]` / `- a`) join with commas and `\|` / `>` blocks keep their text; a value the small key reader can't flatten (nested map, anchor, flow map, multi-line quoted or flow value) stays in its row as written, in the code face. Keys without values are left out, and a block with nothing left is hidden; only a block with lines that belong to no key appears raw as a code listing. The editor keeps the block editable. An unclosed `---` on line 1, or a `---` rule followed by prose, stays a thematic break |
| Link | linkColor + underline + `.link` attribute (clickable; read-only view makes this safe). The styling lives in the text — the view's `linkTextAttributes` adds only the pointing hand, so the metadata header's "+N more" link can stay quiet. Relative paths resolve against the document's directory; `#fragment` links jump to the matching rendered heading (GitHub-style slugs, duplicates get `-1`/`-2`…); local files open as their own document windows (sandbox permitting); scheme'd URLs go to the system default |
| Inline bold/italic/code/strike | same tokens as the editor styler |
| Table | NSTextTable / NSTextTableBlock paragraph styles (see constraint A) |
| Image (local) | NSTextAttachment, scaled to fit content width (constraint B) |
| Image (remote) | never fetched — alt text styled as a link (privacy §30) |

### Constraint A — tables force TextKit 1 in the Reader view

`NSTextTable` is not supported by TextKit 2; NSTextView falls back to
TextKit 1 for content containing text blocks. Acceptable: the Reader is
read-only and rendered per-toggle, so TK1 performance characteristics
don't matter. The EDITOR stays TextKit 2 — only `ReaderTextView` is
affected. Note: construct the Reader NSTextView the classic way to avoid
mixed-mode surprises.

### Constraint B — sandbox blocks sibling images

Opening `doc.md` grants sandbox access to that file only, NOT to
`./images/foo.png` next to it. Behavior:

1. Resolve the image URL relative to the document's directory
2. Try to load; on success → attachment, scaled to `min(natural, content width)`
3. On denial/missing → render alt text in quoteColor with a small missing-image mark

The unsandboxed smoke bundle will always load images (dev machine);
Real sandbox behavior gets verified on the Xcode device. If real-world use
demands sibling images, revisit with a security-scoped folder grant —
that's a product decision (quiet app vs permission prompt), not v1.

## 4. Content, performance & scroll sync

- Render happens on: entering Reader, document instance change (Revert),
  font size change. NOT live-per-keystroke — there is no editing path
  while the editor is hidden. Exactly ONCE per entry: the file URL (for
  relative link/image resolution) is passed into `ReaderView` rather than
  read off the window, so nothing needs a second deferred render, and the
  render cache key includes content, font size, AND base URL.
- **Performance**: Apple's `AttributedString(markdown:)` parser dominates
  the cost and cannot be sped up (measured: ~90 ms at 50 KB, ~170 ms at
  100 KB, ~1.8 s at 1 MB, ~7.5 s at 4 MB). Documents ≤ 256 KB render
  synchronously (no flash); larger ones render on a background queue with a
  generation token so ⌘⇧R never freezes the UI. Verified with a size-sweep
  benchmark and a 500-input renderer fuzz (no crashes).
- Scroll position: Reader opens at the editor's reading position — the
  editor reports the fraction of characters above its viewport
  (`EditorScrollBridge.readFraction`) and Reader scrolls there after
  render. It's the approximate fractional mapping ROADMAP sketched, not
  live sync: positions are exchanged only at mode entry, and continuous
  editor↔Reader sync stays deferred (§7).

## 5. Failure policy

The renderer must never fail: `failurePolicy: .returnPartiallyParsedIfPossible`,
and if parsing throws entirely, fall back to plain body-styled text.
A fuzz test (random byte-noise + truncated markdown) asserts no crash.

## 6. Milestones

1. **Renderer core** — paragraphs, headings, lists, quotes, code blocks,
   HR, links, inline styles. CLI attribute tests (styler-test pattern)
2. **Mode plumbing** — ReaderView, ZStack toggle, ⌘⇧R/Esc, menu item,
   subtitle. Smoke-verify via osascript + screenshots
3. **Tables** — NSTextTable rendering, alignment from column intents
4. **Local images** — attachment loading, scaling, alt-text fallback
5. **Polish** — renderer fuzz + big-doc perf (async render above the size
   threshold). Scroll fraction sync deferred to v2.

Each milestone ends buildable + visually verified on the smoke bundle.

Status: milestones 1–5 implemented and verified on the smoke bundle
(renderer 75 CLI tests incl. fuzz, link resolution, and an entry-cost
timing bound; mode toggle, tables, and local images confirmed visually).
Post-review additions: relative/fragment link navigation, single-render
entry, and focus restore on every Reader exit (2026-08 app review). Remaining
before shipping: real-sandbox image behavior and the whole feature under
a full Xcode build (docs/VERIFY.md).

## 7. Explicitly not in v1

- CONTINUOUS scroll sync between editor and Reader (entry position IS
  restored via fractional offset — see §4; live two-way sync is v2)
- Live side-by-side or live-typing reader (mode only, §8)
- Remote images, raw HTML, footnotes (the parser doesn't emit them anyway)
- Toggling a task-list checkbox from Reader (it is read-only; checkboxes
  are edited as `[ ]` / `[x]` in the editor)
- Print/PDF export from Reader (could ride on the same attributed string later)
