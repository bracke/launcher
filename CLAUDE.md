# CLAUDE.md

Use Alire GNAT 15 only. The root, tests, tools, and release manifests pin
`gnat_native = "=15.2.1"`. Validate with `alr exec -- gnatls --version`.
Do not run plain system `gnat*`, `gnatmake`, `gnatls`, `gnatprove`, or
`gprbuild` in this workspace; use `alr exec -- ...` for compiler and builder
commands.

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

`launcher` is a small, keyboard-driven Linux application launcher for Ada 2022: fuzzy-filter installed XDG `.desktop` apps, arrow keys to move, Enter to launch, Escape to quit (`bin/launcher --list` prints discovered apps headlessly). It is the **second consumer** of the sibling `../guikit` toolkit — its reason for existing is partly to keep guikit honest by being a real, different app built on it. See `README.md` for the module tour.

## Build, test, verify

Built with Alire (`alr`).

- `alr build` — compile the app (`bin/launcher`). Style is checked at compile time.
- `alr test` — the AUnit suite in `tests/` (its own crate; compiles the launcher sources minus the GUI main so it can exercise the domain directly). This is pure logic — no GPU.
- `bin/launcher --smoke` — the render gate (needs Vulkan + a display): renders a few frames and confirms via `Guikit.Vulkan` framebuffer readback that the window, search box, results and icon gutter drew, exiting non-zero otherwise. Use this to verify rendering changes, since the AUnit suite can't.
- `tools/bin/release_check` — release-readiness checks (a `tools/` sub-crate built on `project_tools`); run `alr build` inside `tools/` first.

## Reuse guikit first

Most UI capability lives in `../guikit`, not here. Before adding rendering/input/layout code, check whether guikit already provides it: `Guikit.Command_Palette` (the whole search overlay: query field, ranked rows with icons, scrolling, click/wheel hit-testing), `Guikit.Palette` (fuzzy search), `Guikit.Layout` (geometry + text metrics), `Guikit.Widgets`, `Guikit.Text` (fonts + glyph atlas), `Guikit.Vulkan` (window hints, event pump, `Ensure_Ready`/`Present_Frame`), `Guikit.Utf8`, `Guikit.Icon_Themes` (icon-name lookup in the user's XDG icon theme), `Guikit.Input` (`Grid_Navigation_Of`/`List_Step`: the navigation-key mapping files shares; `Command_Palette.Handle_Key` applies it), `Guikit.Unicode_Folding` (full case folding; the app brings NFC), `Guikit.Display_Scale` (the scale a window draws at). This crate should only hold app-specific logic: `Launcher.Applications` (Desktop Entry scan per the spec + argv spawn; Start Menu / .app bundles via `Launcher.Applications.Platform`), `Launcher.Icons` (opens a `Guikit.Icon_Themes` resolver over hostkit's data directories + PNG/SVG/XPM decode in Ada via the sibling crate `imagelib`, on a background task the main loop drains each frame), `Launcher.Model` (state), `Launcher.Usage` (launch counts, keyed by application id, re-read and written under a lock), `Launcher.Fonts`, `Launcher.Messages` (catalogue), `Launcher.Options` (the command line), `Launcher.Folding` (`Guikit.Unicode_Folding` over i18n's NFC), `Launcher.View` (the palette's configuration and a screen reader's request carried out as a click; the nodes are the palette's own, published through `Guikit.Accessibility.Session`), `Launcher.Main` (GLFW window subclass + input callbacks + frame building + main loop).

If something is missing from guikit and is generic to GUI apps, **extract it into guikit** rather than implementing it here.

## Launcher gaps are unimplemented, not intentional

Where the launcher does less than `../files`, treat it as a feature **not yet built**, not a design decision to keep it simpler. Do not use "the launcher does it more simply" to justify leaving shared logic un-extracted or guikit thinner — bring the launcher **up** to files' behavior and share the logic through guikit. (Genuinely bespoke, app-specific overlays are the exception; "files has X, launcher doesn't" is not by itself evidence that X is bespoke.)

## Dependencies

`alire.toml` pins `hostkit`, `guikit`, `messages`, `i18n`, `textrender` and `imagelib` (with imagelib's own siblings `zlib`, `jpeglib` and `giflib`, and guikit's `humanize` and `a11y` (checked out as `../a11ykit`), since Alire takes pins only from the root) to sibling checkouts (`../<crate>`, not published crates); `df_vulkan` / `openglada_glfw` / `utilada` resolve from the Alire index. Builds fail unless those sibling checkouts exist. `alire.release.toml` is the published manifest: the same dependencies without the pins, and `tools/bin/release_check` fails when the two drift. No image library is linked: icons are decoded in Ada. UI text comes from `share/launcher.catalog` through `Guikit.Localization` (the catalogue code files, archive and search share), in the user's language; `i18n`'s data supplies the NFC the search folds with: the post-build action bundles only `normalization.i18ndata` into `share/i18n`, the one data set the launcher reads; add a name to `Needed` in `tools/i18n_bundle` if it starts using another.

## Code style (enforced by the compiler)

Ada 2022 (`-gnat2022`, `-gnatX`), 120-character max line (`-gnatyM120`), UTF-8 source (`-gnatW8`), unused-entity warnings (`-gnatwU`). Match the existing code: **3-space indentation** and **GNATdoc `@param`/`@return` before every new public declaration**. `config/` is Alire-generated — do not hand-edit it.
