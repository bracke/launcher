# launcher

A minimal, keyboard-driven application launcher for Linux, built on the
[`guikit`](../guikit) toolkit. Type to fuzzy-filter your installed applications,
arrow keys (or the mouse wheel) to move the selection, **Home**/**End** to jump,
**Enter** to launch, **Escape** to quit. Each result shows the application's icon,
and the applications you launch most float to the top. **Ctrl+,** shows the
settings (the font) in the window, **Escape** goes back; **F11** fills the screen.

It exists mainly as a *second consumer* of guikit — proof that the reusable
pieces extracted from the `files` file manager (fuzzy search, palette layout,
list/input widgets, the Vulkan backend) actually compose into a different app
without re-implementing any of them.

## What it reuses from guikit

- **`Guikit.Command_Palette`** — the whole overlay: fuzzy search and ranking,
  the query field, the result rows with icons, scrolling, and click and wheel
  hit-testing.
- **`Guikit.Text`** — font loading and the glyph atlas (over `Textrender`).
- **`Guikit.Vulkan`** — window surface, swapchain, submission + present.
- **`Guikit.Layout`** / **`Guikit.Utf8`** — text metrics and UTF-8 encoding.

The app itself (this crate) supplies only the domain: finding the installed
applications (`Launcher.Applications`: freedesktop Desktop Entry files read per
the specification -- escapes, `Exec` quoting and field codes, `TryExec`,
`OnlyShowIn`/`NotShowIn`, `Terminal`, `Path`, subfolder ids -- plus the Start
Menu on Windows and the `.app` bundles on macOS (see "Windows and macOS" below),
each started by argument vector or by the host, never through a shell), decoding their icons
(`Launcher.Icons`: found in the user's icon theme by `Guikit.Icon_Themes`,
decoded in Ada by the sibling crate `imagelib`), the model + state (`Launcher.Model`),
launch counts that float your most-used applications up (`Launcher.Usage`),
font discovery (`Launcher.Fonts`), the message catalogue (`Launcher.Messages`),
the command line (`Launcher.Options`), the search's Unicode case folding
(`Launcher.Folding`), the search overlay as configured and as a screen reader
reads it -- a focused search field and a named list of the applications, the
highlighted one selected, published through guikit's
`Guikit.Accessibility.Session`, with a screen reader's select or activate
request carried out as the click on that row (`Launcher.View`) -- and the
window + main loop (`Launcher.Main`).

## Windows and macOS

On **Windows** the launcher lists what the per-user and the machine-wide Start
Menu folders hold, subfolders included, the per-user entry winning at the same
place: shell links (`.lnk`), Internet shortcuts (`.url` -- the URL of their
`[InternetShortcut]` section, which is how Steam and other stores install
games) and ClickOnce references (`.appref-ms`). Suffixes are matched without
case (`NOTEPAD.LNK` too). Each is started by the shell (`ShellExecuteW`): the
shortcut file itself, or the Internet shortcut's URL. Each shows the icon the
shell shows for its shortcut (hostkit's `Shell_Icons`, through the shell's
`IShellItemImageFactory`).

**Not listed on Windows: Microsoft Store (UWP/MSIX) applications.** They have
no file in the Start Menu folders. The shell lists them only in its virtual
`shell:AppsFolder`, which can be read through the shell's COM interfaces
(`IShellItem`/`IShellFolder`) or PowerShell's `Get-StartApps`; the launcher
uses neither, so a Store-only application (Calculator, Photos, and the like)
does not appear. This is a known gap, not a choice.

On **macOS** the launcher lists the application bundles (`.app`) in
`/Applications` and `~/Applications` -- and in the plain folders below them,
such as `Utilities` or a vendor's own folder, down to three folders deep, never
into a bundle or other package -- and in `/System/Applications` and its
`Utilities`. Each is started with `open`, and shows the icon the Finder shows
for it (`NSWorkspace`'s `iconForFile:`, through hostkit's `Shell_Icons`).

## Download

Ready-built packages for Linux (x86_64), Windows (x86_64) and macOS (Apple
silicon and Intel) are attached to each
[GitHub release](https://github.com/bracke/launcher/releases), and every CI run
on `main` leaves them as downloadable artifacts of that run:

- a `.deb` and an `.rpm` for Linux, which install to `/opt/launcher` and pull in
  GLFW and the Vulkan loader;
- a setup program for Windows (`-setup.exe`), with a Start menu entry and an
  uninstaller;
- a `.dmg` for macOS holding `Launcher.app`, which carries GLFW, the Vulkan
  loader and MoltenVK, so it needs nothing from Homebrew;
- a plain archive for each (`.tar.gz`, or `.zip` on Windows) holding
  `bin/launcher`, its `share/` data and `INSTALL.md`, which lists the libraries
  each system needs.

None is signed by a paid certificate, so Windows SmartScreen and macOS
Gatekeeper ask once before a downloaded copy runs; `INSTALL.md` says how to let
it. `tools/package_installers` builds the installers (on project_tools'
`Project_Tools.Packaging`); `packaging/` holds the desktop entry and the Inno
Setup script.

To publish a release, set `version` in `alire.toml` and push a matching tag,
such as `v0.1.0`; CI builds all four packages and publishes the release once
every platform has passed.

## Build & run

This repository must be built and validated with Alire GNAT 15. The root, tests,
tools, and release manifests pin `gnat_native = "=15.2.1"`. Confirm with:

```sh
alr exec -- gnatls --version
```

Do not run plain system `gnat*`, `gnatmake`, `gnatls`, `gnatprove`, or
`gprbuild` in this workspace. Use `alr exec -- ...` for compiler and builder
commands so PATH cannot select a different GNAT installation.

```sh
alr build
alr test
alr exec -- gprbuild -P tools/launcher_check.gpr
tools/bin/release_check
bin/launcher              # open the launcher window
bin/launcher --list       # print the discovered applications + icon status, then exit
bin/launcher --smoke      # render a few frames, verify via framebuffer readback, then exit
```

`--smoke` is a headless render gate (needs Vulkan + a display): it renders the app
list, reads back the framebuffer, and confirms the window, search box, results and
the icon gutter each hold ink, exiting non-zero if not.

Requires sibling checkouts of the crates `alire.toml` pins (`../guikit`,
`../imagelib` and the rest), a Vulkan driver and a display. Icons are decoded in
Ada by `imagelib` (PNG, SVG, XPM and more), so no image library is linked.

## License

MIT OR Apache-2.0 WITH LLVM-exception.
