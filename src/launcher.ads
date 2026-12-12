with Ada.Strings.Unbounded;

--  Root package for the launcher app: a keyboard-driven application launcher.
--
--  The launcher is, in essence, a searchable list of installed applications:
--  type to fuzzy-filter, arrow keys to move the selection, Enter to spawn the
--  highlighted application, Escape to quit. It is deliberately thin -- the
--  search overlay (query field, ranking, rows with icons, keys, scrolling)
--  is guikit's Guikit.Command_Palette, icon lookup Guikit.Icon_Themes, text
--  Guikit.Text; this crate supplies only the domain (which applications
--  exist, how to launch them, how often each was) and the window/main loop.
package Launcher is
   subtype UString is Ada.Strings.Unbounded.Unbounded_String;
end Launcher;
