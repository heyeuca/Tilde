# Xcode-Device Verification Checklist

Everything below needs the machine with Xcode (this dev Mac has only
Command Line Tools — code is verified here via swiftc typechecks, CLI test
runners, and the unsigned smoke bundle).

## Build

- [ ] `xcodebuild -project Tilde.xcodeproj -scheme Tilde build` succeeds
      (code already typechecks with `-default-isolation MainActor`; failures
      here would be project-config issues, not code)
- [ ] Asset catalog compiles — AppIcon renders in Dock, Finder, and ⌘Tab
- [ ] No warnings (the former `NSTextStorage`-Sendable one is resolved:
      `TextDocument` is explicitly `nonisolated` to match SwiftUI's
      background save path, with `nonisolated(unsafe)` narrowed to the
      main-thread-only text storage — see the comment in TextDocument.swift)

## Sandbox (the smoke bundle runs unsandboxed — these are UNVERIFIED)

- [ ] Open a file via Finder double-click → edit → ⌘S saves
- [ ] Save As (⌘⇧S) to a new location works
- [ ] Open via drag onto Dock icon and drag into an open window
- [ ] Reopen recent files via File → Open Recent

## File associations (Info.plist UTIs)

- [ ] `.md` / `.markdown` show Tilde in Finder's Open With
- [ ] `.txt` shows Tilde in Open With
- [ ] `.json` / `.log` / `.yml` open via Open With (plain text mode)
- [ ] "Get Info → Change All" association sticks
- [ ] `.toml` opens as text and shows key highlighting (needs the imported
      `io.toml.toml` UTI to register — verify on a clean install, since
      LaunchServices caches the dynamic type)
- [ ] `id_ed25519`, `id_ed25519.pub`, `.gitignore`, `.env`, `Dockerfile`
      open via Open With, the open panel, and a Dock drag, as plain text
      (no Markdown styling or key highlighting). Test on a clean install or
      after `lsregister -f`, since LaunchServices caches document types.
      LaunchServices doesn't offer an app that lives under `/tmp` in Open
      With, so copy a build from a temporary DerivedData path elsewhere first
- [ ] Edit and save `id_ed25519`: the name stays the same and permissions
      stay `-rw-------` (ssh refuses a group/world-readable private key)
- [ ] The save panel's format menu for a new document gains no
      "Other Text File" / data entry
- [ ] Save As and Duplicate → ⌘S on `data.json` propose `data.json` /
      `data copy.json` with File Format "JSON"; the menu still offers
      Plain Text and Markdown (#39; checked on the smoke bundle)
- [ ] Duplicate → ⌘S of `id_ed25519` (`-rw-------`) saves a
      `-rw-------` copy; of a `-rwxr-xr-x` script, an executable copy
      (#39; checked on the smoke bundle — re-check under the sandbox)
- [ ] A PNG or PDF picked in the open panel shows the "isn't a text file"
      alert
- [ ] Tilde does not become the default app for any file type it wasn't
      before (Finder Get Info on a `.png`, `.zip`)

## Document behavior

- [ ] Save As an untitled document with Format "Markdown Document" →
      typography, Markdown styling, and the title-bar Reader toggle appear
      immediately (no reopen). Same live switch for `.json`/`.yaml`/`.toml`
      key highlighting via Save As. (Not automatable on the dev machine —
      the save panel's format picker needs a human.)
- [ ] Launching the app without a document opens a blank Untitled window,
      not the open panel (`NSShowAppCentricOpenPanelInsteadOfUntitledFile`
      registered false)

- [ ] Autosave: edit, wait, force-quit → relaunch restores content
- [ ] Versions: File → Revert To shows history and restores
- [ ] Window tabs (Window → Merge All Windows) behave
- [ ] Dirty-close on an untitled document prompts to save;
      existing documents close silently (autosave-in-place)
- [ ] Lossy-encoding file (e.g. EUC-KR, or BOM-less UTF-16 Korean): opens
      read-only with the notice bar, typing does nothing, and no save path
      (⌘S, autosave, Versions) writes the file (verified via CLI tests +
      smoke bundle on the dev machine; re-check under the sandbox)
- [ ] Mixed line endings (e.g. `a\r\nb\r\nc\r\nd\ne\r\n`): edit line 1 and
      ⌘S — only that line's ending changes (`d` keeps its LF); autosave,
      Save As and Duplicate without edits are byte-identical
      (regression-tested by CLI tests + `Tests/ui_smoke.sh`)
- [ ] Focus: ⌘N then type immediately — text lands in the body; Reader →
      Esc then type — same (regression-tested by `Tests/ui_smoke.sh` on
      the dev machine)

## Quit and relaunch (#44)

Tilde registers `NSQuitAlwaysKeepsWindows` true, so quitting keeps windows
even with the system setting "Close windows when quitting an application" at
its default. Checked on an ad-hoc signed, sandboxed Debug build; re-check on
a release build.

- [ ] ⌘Q with an untitled window that has text: no alert; relaunch brings it
      back with its text, still "Untitled", still edited (⌘W asks to save)
      (regression-tested by `Tests/ui_smoke.sh`)
- [ ] Untitled windows that are blank, never typed in or emptied, don't come
      back, and a launch that restores something adds no blank window. A
      launch that restores nothing opens one blank Untitled window
- [ ] Typing text into an untitled window, deleting all of it (Delete key,
      or ⌘A then Delete), then ⌘W: closes without asking. Undo back to the
      empty text: same
- [ ] File-backed document with recent edits: edits are on disk at quit, and
      the window reopens to the same file
- [ ] Force quit: text autosaved before the kill comes back. Text typed in
      the last few seconds can be lost: macOS hasn't autosaved it yet, as
      without #44
- [ ] "Close windows when quitting an application" turned on explicitly
      (toggled off and on in System Settings, which writes a global
      `NSQuitAlwaysKeepsWindows` false; or `-NSQuitAlwaysKeepsWindows NO`):
      ⌘Q shows "You have N untitled Tilde documents…" with Review Changes… /
      Delete and Quit, as before #44. Untouched, the key is absent and
      Tilde's registered default applies
- [ ] "Ask to keep changes when closing documents" on: ⌘Q still keeps
      windows without an alert; ⌘W keeps its prompt
- [ ] Launch with ⌥ held (`-ApplePersistenceIgnoreState YES`): one blank
      window. That session doesn't overwrite the saved state, so the next
      normal launch brings the untitled text back
- [ ] Reader on at quit: the window comes back in the editor, not Reader
- [ ] Logout and restart: same as ⌘Q (UNVERIFIED)
- [ ] Sparkle Install Update relaunch: untitled text comes back (UNVERIFIED)

## External changes (#32)

Another app writes a file open in Tilde. Checked on an ad-hoc signed,
sandboxed Debug build; re-check on a release build.

- [ ] Clean window, `printf … > file`: the new text shows within ~1 s
      (regression-tested by `Tests/ui_smoke.sh`)
- [ ] Clean window, temp file + `mv` over the original, twice in a row:
      both show (regression-tested by `Tests/ui_smoke.sh`)
- [ ] Clean window, a write that keeps the modification date: shows
      (regression-tested by `Tests/ui_smoke.sh`)
- [ ] Clean window, `NSFileCoordinator` write: shows, and the next ⌘S
      saves without a conflict sheet (regression-tested by
      `Tests/ui_smoke.sh`)
- [ ] A write 0 s and 0.4 s after Tilde's own ⌘S: shows within ~2 s
      (regression-tested by `Tests/ui_smoke.sh`); the same after an
      autosave (check by script)
- [ ] Reader on: re-renders with the new content
- [ ] A burst (a write every 0.1 s for 2 s): the window updates during the
      burst, about once a second, and ends on the last write
- [ ] Edit, ⌘S, then ⌘Z: the undo still works (own saves don't reload;
      regression-tested by `Tests/ui_smoke.sh`)
- [ ] Unsaved edits, then a plain or `NSFileCoordinator` write: the window
      keeps the edits and the file keeps the other app's text
      (regression-tested by `Tests/ui_smoke.sh`); the next save shows
      "changed by another application" (check by hand)
- [ ] `touch file` on a clean window: no reload, undo kept, and the next
      edit autosaves without a conflict sheet
- [ ] Korean or Japanese input mid-composition when a write lands: the
      composition isn't lost (UNVERIFIED)
- [ ] An agent (Claude Code, Codex) rewriting `PLAN.md` while it's open in
      Reader (UNVERIFIED)
- [ ] Only the changed characters get a yellow mark (a replaced word, a
      ticked `x`); added lines are marked to their last character, not to
      the window edge; removed words leave a thin vertical mark, removed
      lines a thin line between lines. The marks hold ~1.5 s and fade over
      ~1.5 s. Same in Reader, where ticking a checkbox, making a word bold
      or changing a heading level counts as a change
- [ ] Typing while the marks show removes them at once
- [ ] Replacing most of the file (more than half the lines): every line is marked
- [ ] Reduce Motion on: the marks hold ~3 s and disappears without fading
      (UNVERIFIED)
- [ ] Dark mode: the marks are visible but quiet
      (UNVERIFIED)
- [ ] A 400-line file scrolled to ~60 %: after a reload the editor stays
      near the same spot and Reader moves a little (0.60 → 0.54), neither
      jumps to the top. Where the caret lands is UNVERIFIED; keeping the
      exact position is a follow-up

## Performance (targets from PRODUCT.md §28)

- [ ] Cold launch < 500 ms perceived (smoke bundle measured ~225 ms
      including LaunchServices overhead)
- [ ] 4 MB markdown opens in ~1 s, typing stays smooth

## Markdown Reader (⌘⇧R)

- [ ] ⌘⇧R toggles Reader; Esc returns to editor (and focus returns to the
      editor — typing works without a click)
- [ ] Command disabled for plain-text (.txt) documents
- [ ] Headings, lists, quotes, code blocks, HR, links, inline styles render
- [ ] Frontmatter: a post with `title:`, more than six other keys, and a
      long `description:` shows the title as the top H1, aligned key–value
      rows, a hairline, then the body. "+N more" and a value's "more"
      unfold in place, each on its own; hovering them shows the pointing
      hand while the text stays gray, and VoiceOver reads them as links.
      The editor shows the same block with dim fences and no Markdown
      styling inside (header layout and the unfolded rebuild are covered
      by `RendererTests`; the click path, real hover, and VoiceOver are
      not)
- [ ] A document that opens with a `---` rule and uses later `---` rules as
      chapter breaks renders every chapter, with no header
- [ ] Relative links: clicking `[x](other.md)` opens the file in Tilde
      **under the sandbox** (expected to work only for already-readable
      paths — on denial the click just beeps); `#fragment` links scroll to
      the matching heading
- [ ] Tables render with borders and column alignment
- [ ] Task lists: `- [ ]` / `- [x]` show an empty / checked box in place of
      the bullet, done items gray, in light and dark mode and across a live
      appearance switch while Reader is open; the boxes don't react to
      clicks. Check what VoiceOver says for a box — each carries "Done" /
      "Not done" as its image description, but an in-process accessibility
      probe found NSTextView doesn't expose attachments as elements, so it
      may read nothing useful (layout, colors, and boundaries are covered
      by `RendererTests` / `StylerTests`; the live switch and VoiceOver are
      not)
- [ ] Copying task lists: select a few task items in Reader, ⌘C, and paste
      as plain text (Terminal, or `pbpaste`): each box comes out as `☐` /
      `☑︎`, not a placeholder character, and a ⌘-drag multiple selection
      pastes one piece per line. Paste into TextEdit: the boxes come back as
      images (the plain-text swap is covered by `RendererTests`; the real ⌘C
      and the pastes are not)
- [ ] **Sandbox image behavior** (unverifiable on the unsandboxed smoke
      bundle): a sibling `./image.png` is blocked by the sandbox and should
      show the alt-text fallback, NOT the image. Decide whether to add a
      security-scoped folder grant (product call) if this matters.
- [ ] Large document (~1 MB+) Reader does not freeze the UI (async render)

### Translation in Reader (#61)

Checked on macOS 27.2 only (2026-12): the button and menu, switching
language, View Original, translating again, no jump while blocks off screen
are replaced, VoiceOver reading the Korean result. Still to do:

- [ ] **macOS 14**: no translate button, no View → Translation item, Reader
      otherwise unchanged (never run; the framework is weak-linked)
- [ ] **macOS 15–26.3**: a document translates as plain text per block;
      note what happens to inline code (never run)
- [ ] **Download prompt**: with a target language removed in System Settings
      → General → Language & Region → Translation Languages, choosing it
      shows the system's download sheet; cancelling leaves the original
- [ ] A document in a preferred language shows no translate button, and
      View → Translation is disabled
- [ ] A document in Arabic or Hebrew shows no translate button
- [ ] Translate, View Original, translate into the same language again
- [ ] Switching language quickly, twice in a row, ends in the last one
      chosen

## In-app updates (DMG build only, #27)

Needs two signed, notarized DMG builds with different `CURRENT_PROJECT_VERSION`
values (e.g. from Actions → Release → Run workflow), and a test appcast that
points at the newer one.

Already exercised end to end on the dev machine (2026-10-02) with
`scripts/build_direct.sh` copies under a test bundle ID: ad-hoc signed,
sandboxed (with the `-spks`/`-spki` exception), a throwaway EdDSA key, and
a localhost feed. Menu placement, no request at launch, the dialog, sandboxed
download + install + relaunch, and "up to date" all worked. Not covered
there: the hardened runtime (ad-hoc signatures fail its library validation,
so the copies ran without it), Developer ID signing, notarization, and
Gatekeeper on the downloaded update.

- [ ] Tilde menu shows **Check for Updates…** right below About Tilde; the
      App Store / plain Xcode build has no such item
- [ ] Fresh defaults: launching and idling makes no network requests (no
      automatic check, no "check automatically?" prompt on the second
      launch), and Settings → Automatically Check for Updates is off
- [ ] With the newest version installed: Check for Updates… says you're up
      to date
- [ ] With the older version installed: the dialog shows the release notes
      (Markdown rendered) and Install Update / Skip This Version, with no
      "install automatically" checkbox (Sparkle drops Remind Me Later while
      automatic checks are off; closing the window does the same)
- [ ] Install Update **under the sandbox**: downloads, quits, replaces
      `/Applications/Tilde.app`, relaunches as the new version; open
      documents and unsaved edits come back (autosave)
- [ ] A DMG whose signature doesn't match the appcast's `edSignature` is
      refused
- [ ] Localized menu item in ko / ja / zh-Hans

Automatic checks (#77), all UNVERIFIED on a signed build:

- [ ] Settings shows an **Updates** section with Automatically Check for
      Updates; the App Store / plain Xcode build has no such section and
      no empty space where it would be
- [ ] Turning it on writes `SUEnableAutomaticChecks` to Tilde's defaults
      and survives a relaunch; updating to a newer version keeps the choice
- [ ] On, with an update in the feed (lower the interval with
      `defaults write co.euca.Tilde SUScheduledCheckInterval 3600`): the update dialog appears without the menu
      item, now with Remind Me Later, and nothing installs until Install
      Update is clicked
- [ ] On, with no update or with the network off: no dialog and no error
- [ ] On, while typing in a document: the dialog doesn't take the keyboard
      focus mid-sentence
- [ ] Turning it off: no more requests after the next launch
- [ ] Localized section in ko / ja / zh-Hans

## Icon

- [ ] Regenerate if needed: `swift scripts/gen_icon.swift <outdir>` then
      copy sizes into `Tilde/Assets.xcassets/AppIcon.appiconset/`
