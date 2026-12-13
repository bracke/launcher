# Installing launcher

Each release offers installers as well as plain archives:

- **Linux:** `launcher-VERSION-linux-x86_64.deb` (Debian, Ubuntu) or `.rpm`
  (Fedora, openSUSE). Install it with your package manager, e.g.
  `sudo apt install ./launcher-VERSION-linux-x86_64.deb`; it pulls in GLFW and
  the Vulkan loader, puts the program in `/opt/launcher` with `launcher` on
  your PATH, and adds it to the applications menu.
- **Windows:** `launcher-VERSION-windows-x86_64-setup.exe` installs it, for
  you alone or for everyone, with a Start menu entry and an uninstaller.
- **macOS:** `launcher-VERSION-macos-arm64.dmg` (Apple silicon) or
  `macos-x86_64.dmg` (Intel). Drag Launcher to Applications. It carries every
  library it needs, so Homebrew is not required.

None of them is signed by a paid certificate, so Windows and macOS ask once
before running a downloaded copy: on Windows choose "More info", then "Run
anyway"; on macOS open it, then choose "Open Anyway" under System Settings,
Privacy & Security.

The rest of this file is about the plain archive, which this file comes in.
It holds a ready-built launcher:

- `bin/launcher` (`bin\launcher.exe` on Windows): the program.
- `share/`: its message catalogue and the Unicode data its search uses. Keep
  it next to `bin/`: the program looks for `share/` one level above its own
  folder.

Unpack the archive anywhere, for example `~/.local/opt/launcher` or
`C:\Program Files\launcher`, and start `bin/launcher`. Run
`bin/launcher --help` for the options.

launcher draws with Vulkan, so it needs a Vulkan driver for your graphics card.
Every other library it needs is listed below for each system.

## Linux (x86_64)

Built on Ubuntu 24.04, so it needs glibc 2.39 or newer. Install GLFW and the
Vulkan loader:

- Debian, Ubuntu: `sudo apt install libglfw3 libvulkan1 mesa-vulkan-drivers`
- Fedora: `sudo dnf install glfw vulkan-loader mesa-vulkan-drivers`
- Arch: `sudo pacman -S glfw vulkan-icd-loader` plus your card's Vulkan driver

To bind it to a key, point your desktop's keyboard shortcut at the full path of
`bin/launcher`.

## Windows (x86_64)

GLFW and the other DLLs it needs are in `bin\`. The Vulkan loader
(`vulkan-1.dll`) comes with the graphics driver from AMD, Intel or NVIDIA;
update the driver if launcher reports that Vulkan is missing.

## macOS (Apple silicon or Intel)

Install the libraries from Homebrew: `brew install glfw vulkan-loader molten-vk`.
The program is not signed by an Apple developer ID, so macOS blocks a
downloaded copy. Clear the quarantine flag once, in the unpacked folder:

    xattr -dr com.apple.quarantine .

The Apple silicon build needs Homebrew in `/opt/homebrew`, the Intel build in
`/usr/local`: their default places.

## When something goes wrong

Started from a menu, the launcher has no terminal to report to. What goes
wrong -- an application that would not start, missing fonts, a crash -- is
written to a log file, made only when there is something in it:

- Linux: `~/.local/state/launcher/launcher.log` (under `$XDG_STATE_HOME`
  when that is set)
- macOS: `~/Library/Logs/launcher/launcher.log`, also listed in Console.app
- Windows: `%LOCALAPPDATA%\launcher\launcher.log`

Past 1 MiB it is moved aside to `launcher.old.log`.
