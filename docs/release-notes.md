# launcher release notes

All notable changes to the launcher are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/); versions track the Alire crate.

## [Unreleased]

### Added
- On Windows and macOS each application shows its icon: the one the shell
  shows for its Start Menu shortcut, or the Finder for its `.app` bundle.
  Until now the icon column stayed empty there.

### Changed
- The selected and the hovered row are quiet fills with the accent stripe,
  as lists in files are, so the description under a name stays readable.
- A name with no description under it sits in the middle of its row.
- The placeholder no longer ends in an ellipsis, and the caret is not drawn
  over its first letter.
- Text is set tighter: a letter's cell is half the line height where it was
  three fifths, which spaced every label out like a terminal.

### Fixed
- On Windows the applications' icons no longer look larger than the text
  beside them. The shell's icons fill their square edge to edge, so each is
  now inset to the margin an icon theme's icons leave, a twelfth on each side.
- Icons are decoded at the size the rows draw them at the display's scale,
  and again when the window moves to a display of a larger scale. They were
  decoded at 48 pixels, so a 150% display stretched them to 70.
- Text sits in the middle of its row in any font. On Windows (Consolas) it sat
  near the top of the search field and of every row.

## [0.1.2] - 2026-12-14

### Added
- Screen-reader support (Orca, Narrator, VoiceOver): the search field and the
  result list are announced, and a screen reader can select or launch a result.

### Fixed
- On a host with several Vulkan devices the launcher draws on the best GPU
  (a separate card, then built-in graphics), not the first one listed. On a
  Windows 11 machine whose first device was a Direct3D 12 translation, the
  window took minutes to open and then stayed empty. `--smoke` now prints the
  device it drew on.
- A display listing many colour formats (HDR, wide gamut) no longer leaves the
  window empty.
- On a Windows PC with an AMD Radeon graphics chip the launcher opened an empty
  window: it relied on a Vulkan 1.1 feature without asking for Vulkan 1.1.
- A start-up that draws its first frame late, or not at all, is described in
  the error log: the steps of start-up with their times, and the graphics
  device's state. The Windows installer adds a "Launcher error log" Start-menu
  entry that opens the log's folder.

## [0.1.1] - 2026-12-13

### Fixed
- Moving the pointer out of the window drops the hover highlight on the result
  rows. On Wayland the row last under the pointer stayed highlighted, since no
  motion is reported outside the window; guikit's window now forgets the
  pointer when the window system reports it left.

## [0.1.0] - 2026-12-13

- The catalogue code is guikit's `Guikit.Localization`, shared with files,
  archive and search, instead of `messages`' `Program_Catalog`. Nothing
  visible changes: `--help`, `--version` and an unknown option print the
  same bytes in eight locales, from the build tree and from an installed
  copy.
- The launcher has an icon: a magnifying glass over a grid of app tiles,
  one SVG (`share/icons/hicolor/scalable/apps/launcher.svg`). The Linux
  packages install it and the menu entry names it; `launcher.exe` carries
  it as a resource, so Explorer, the Start menu, the taskbar and the setup
  program show it; the macOS `.app` and its disk image show it in Finder,
  the Dock and Launchpad; under X11 the window shows it too. The `.ico`
  and `.icns` are drawn from the SVG by `tools/bin/make_icons` (imagelib),
  and `release_check` fails when they no longer match it -- and now also
  when the manifests' operating-system-specific actions differ.
- CI packages the release build for Linux, Windows and macOS (Apple silicon
  and Intel) on every push to `main`, and a `v*` tag matching `alire.toml`'s
  version publishes the packages as a GitHub release. On Windows GLFW and
  the other DLLs travel with the program; elsewhere `INSTALL.md` names the
  packages to install.
- Installers alongside the archives: a `.deb` and an `.rpm` (installing to
  `/opt/launcher`, with their dependencies read from the binary), a Windows
  setup program (Inno Setup) and a macOS `.dmg` whose `Launcher.app` carries
  GLFW, the Vulkan loader and MoltenVK. None is signed by a paid
  certificate. They are built by `tools/package_installers`, an Ada program
  on project_tools' `Project_Tools.Packaging`.
- The interface, the command-line help and the log speak fifteen languages
  besides English -- Arabic, Danish, Dutch, Finnish, French, German, Hebrew,
  Italian, Norwegian Bokmål, Persian, Portuguese, Spanish, Swedish, Urdu
  and Yiddish -- the ones Files is translated into; a regional locale falls
  back to its language (de-AT to de), anything else to English. The error
  texts that were written into the code are now in the catalogue too.
- What goes wrong is also written to a log file, since a launcher started
  from a menu has no visible standard error on Windows or macOS: an
  application that would not start, no usable font, icon loading that
  stopped, and a crash with its traceback (`Guikit.Error_Log`). The file is
  `launcher/launcher.log` in `~/.local/state` (or `$XDG_STATE_HOME`) on
  Linux, `~/Library/Logs` on macOS and `%LOCALAPPDATA%` on Windows
  (`Hostkit.Fs.Log_Directory`); it is made only when there is something to
  say, and moved aside to `launcher.old.log` past 1 MiB.
- On Windows the launcher is linked for the GUI subsystem, so starting it
  from the Start menu or a shortcut opens no console window beside its own,
  not even for a moment. Started from a shell, `--help`, `--list` and errors
  still print there (`Hostkit.Console.Attach_To_Parent_Console`), but cmd and
  PowerShell no longer wait for it: their prompt returns at once.
- The i18n data is found from the program's real location, so the launcher
  started through `PATH` or a symlink (as `/usr/bin/launcher` is) still has it.
- Only the i18n data the launcher reads is bundled into `share/i18n`:
  normalization, for the search's NFC (110 KB instead of the whole 313 MB
  tree). A package is now about 7 MB instead of 49 MB.
- Icons are decoded in Ada by the sibling crate `imagelib` (PNG, SVG and
  SVGZ, XPM, and more) instead of the system gdk-pixbuf library, which the
  launcher no longer links: nothing beyond Vulkan has to be installed to build
  or run it.
- Desktop entries are read as the Desktop Entry Specification has them:
  string escapes (`\s` `\n` `\t` `\r` `\\`) decoded, `Exec` split into an
  argument vector by its own quoting rules and started by that vector (no
  shell), field codes expanded (`%c` the name, `%i` `--icon <Icon>`, `%k` the
  file; file codes dropped), `TryExec`, `OnlyShowIn`/`NotShowIn` (against
  `XDG_CURRENT_DESKTOP`), `Terminal=true` (run inside the host's terminal, or
  not listed when its way of taking a command is unknown) and `Path=` honoured,
  and subfolders of `applications/` scanned under their desktop-file ids
  (`kde/konsole.desktop` is `kde-konsole.desktop`). The folders come from
  `Hostkit.Desktop_Entries.Application_Folders`.
- Launch counts are kept per application id (desktop-file id, Start Menu
  place, bundle path), not per display name, so two applications called
  "Terminal" no longer share one; counts from the old name-keyed file carry
  over. The file lives in the host's state place (the application-data folder
  on Windows and macOS, where it was never written before), is replaced
  atomically, and a launch is counted only once it has started.
- A Start Menu shortcut that Windows will not open is reported as a failed
  launch, rather than its path being handed unquoted to a shell.
- Windows: Start Menu shortcuts are matched without case (`NOTEPAD.LNK` was
  missed), and Internet shortcuts (`.url`, opened by their URL -- Steam games
  among them) and ClickOnce references (`.appref-ms`) are listed too. A Start
  Menu folder that cannot be read ends its directory search and is reported on
  standard error; the rest of the menu is still read. Microsoft Store
  (UWP/MSIX) applications are still not listed: they live only in the shell's
  COM-only AppsFolder (see README.md, "Windows and macOS").
- macOS: the plain folders under `/Applications` and `~/Applications`
  (`Utilities`, vendors' folders) are scanned for bundles, three folders deep,
  never into a bundle; an unreadable folder is reported on standard error.
- The catalogue renders in the host's own language on Windows and macOS when
  no `LANG`/`LC_*` is set (shared `Messages.Program_Catalog`).
- Touchpad scrolling: fractional wheel offsets accumulate into whole steps
  instead of being truncated away.
- A failure to read the host's font folders is reported on standard error,
  and a launcher with no usable font says so and exits non-zero.
- The release manifest builds: `alire.release.toml` now depends on hostkit,
  messages and i18n and carries the post-build actions that bundle
  `share/i18n`, and the project files no longer import messages by a sibling
  path. `tools/bin/release_check` reads the dependencies, pins, metadata and
  actions from `alire.toml` and requires `alire.release.toml` to match them,
  rather than checking a fixed list, and CI now runs it.
- Icons are found as the desktop finds them (`Guikit.Icon_Themes`): in the
  user's icon theme (GTK settings, or kdeglobals on KDE), the themes it
  inherits from and hicolor, under every XDG data directory -- so a Flatpak's
  exported icons are found -- by the theme's own index.theme sizes, then
  unthemed pixmaps. Each folder is listed once instead of probing a few
  hundred candidate paths per application, which also made `--list` faster.
- The window no longer waits for the icons: they are found and decoded on a
  background task, most-used first, while the window and Vulkan come up, and
  each appears in its row as it arrives (`Guikit.Command_Palette.Set_Icon`,
  which keeps the query and selection). The list is ready in about a sixth
  of the time it took; dismissing the launcher stops the decoding.
- CI runs the release check and the `--smoke` render gate on all three hosts
  (lavapipe software Vulkan, set up as files sets it up).
- Keys as files has them, through guikit (`Command_Palette.Handle_Key`):
  Page Up/Down page the list, Left/Right step it, Ctrl+Backspace deletes a
  word, and Ctrl+V / Shift+Insert paste the clipboard's first line into the
  query. A key with a modifier no longer acts as the bare key.
- Search folds case in every script (`Guikit.Unicode_Folding` over i18n's
  NFC, as files' does): a Cyrillic or Greek query matches regardless of case,
  and a name stored decomposed matches the composed letters typed.
- A launch that fails is said in the window ("Could not start Firefox") and
  on standard error, instead of nothing happening; the next key clears it.
- The launcher closes when it loses the keyboard after having had it, as by
  Escape.
- Drawn at the display's scale (`Guikit.Display_Scale`, files' rule): rows and
  text are made at 2x on a Retina or scaled Wayland display rather than
  stretched, and on a Windows or X11 display at 150% the window opens larger
  by that much.
- `--help` and `--version`; an unknown argument, or a second one, is refused
  with a pointer to `--help` and a non-zero exit instead of opening the
  window.
- Launch counts from two launchers open at once are both kept: the file is
  re-read and written under a lock (`Hostkit.Locks`). An id holding a tab, a
  line end or `%` is stored percent-encoded, so it cannot split its line.

- Initial launcher: a keyboard-driven application launcher built on the guikit
  toolkit. Fuzzy-filter installed XDG applications, navigate with the arrow keys,
  launch with Enter, quit with Escape.
- Reuses `Guikit.Palette` (search), `Guikit.Layout`, `Guikit.Widgets`,
  `Guikit.Text` and `Guikit.Vulkan`.
