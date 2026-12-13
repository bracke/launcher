with Hostkit.Resources;

with Guikit.Localization;

--  The catalogue code is guikit's (Guikit.Localization), shared with files,
--  archive and search: the locale comes from the host (so Windows and macOS
--  render in the user's language when no LANG is set), and a regional
--  locale falls back to its language, then to English. The launcher says
--  only where its catalogue is; share/launcher.catalog holds every language
--  in one file, so there are no locale shards.
package body Launcher.Messages is

   function Text (Key : String) return String is (Guikit.Localization.Text (Key));

   function Text (Key : String; Name : String; Value : String) return String is
     (Guikit.Localization.Text (Key, Name, Value));

begin
   --  share/launcher.catalog found from the program's own executable (beside
   --  it, or above an installed bin/ or a tests/bin/), never from the
   --  directory it was started in.
   Guikit.Localization.Configure (Hostkit.Resources.Beside_Executable ("share/launcher.catalog"));
end Launcher.Messages;
