with Ada.Strings.Unbounded;

--  The launcher's settings: what the user chose in its settings window,
--  kept as "key=value" lines in a file in the host's per-user configuration
--  folder (Hostkit.Fs.Config_Directory, then "launcher/settings").
package Launcher.Settings is

   type Settings_Model is record
      --  The font the text is drawn with: a font file (perhaps File#N, a
      --  face of a collection), or "" for the one the launcher finds itself.
      Font_Path : Ada.Strings.Unbounded.Unbounded_String;
   end record;

   --  Where the settings are kept.
   --
   --  @return The file's path, or "" where the host has no configuration folder.
   function Settings_File return String;

   --  The settings a file's text gives. Unknown keys and lines without "="
   --  are passed over.
   --
   --  @param Text The file's text.
   --  @return The settings.
   function Parse (Text : String) return Settings_Model;

   --  The text a settings file holds for Settings.
   --
   --  @param Settings The settings.
   --  @return The file's text.
   function Serialize (Settings : Settings_Model) return String;

   --  The saved settings, or the defaults when there are none or they
   --  cannot be read.
   --
   --  @return The settings.
   function Load return Settings_Model;

   --  Save the settings, replacing the file at once so that a crash leaves
   --  the old one. A folder that cannot be written is passed over.
   --
   --  @param Settings The settings.
   procedure Save (Settings : Settings_Model);

end Launcher.Settings;
