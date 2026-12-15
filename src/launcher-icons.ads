with Ada.Containers.Vectors;

with Guikit.Icon_Themes;
with Guikit.Shared_Bytes;

--  Application-icon loading for the launcher: resolve a freedesktop `.desktop`
--  Icon= value (an icon name or an absolute path) to a file in the user's icon
--  theme (Guikit.Icon_Themes), and decode it (PNG/SVG/XPM and the rest, in Ada,
--  through imagelib) into an RGBA pixel buffer fitted to a square size. The buffer is in the
--  layout the guikit icon atlas expects (row-major RGBA, 4 bytes/pixel).
--  Where the host's shell gives icons (Windows: Hostkit.Shell_Icons), an
--  application's Icon is the file whose icon the shell shows -- its Start
--  Menu shortcut -- and the shell's picture is used, fitted the same way.
package Launcher.Icons is

   type Loaded_Icon is record
      Width  : Natural := 0;
      Height : Natural := 0;
      --  Shared, so the palette's command list rebuilt from it does not
      --  copy every icon.
      Pixels : Guikit.Shared_Bytes.Bytes;
   end record;
   --  Width = 0 means "no icon" (not found, empty, or failed to decode).

   package Loaded_Icon_Vectors is new Ada.Containers.Vectors
     (Index_Type   => Positive,
      Element_Type => Loaded_Icon);

   --  Make Themes look icons up the way this desktop does: in the user's icon
   --  theme (Guikit.Icon_Themes.Default_Theme_Name), under the icon folders of
   --  the host's data directories (Hostkit.Fs.Application_Data_Directories,
   --  which name a Flatpak's or a Snap's exports too).
   --
   --  @param Themes The resolver to open.
   procedure Open_Themes (Themes : in out Guikit.Icon_Themes.Resolver);

   --  Resolve and load an application's icon, scaled to Size x Size.
   --
   --  @param Themes Where icon names are looked up (Open_Themes).
   --  @param Icon A .desktop Icon= value: an icon name or an absolute path;
   --    where the shell gives icons, the file whose icon it shows.
   --  @param Size The desired square icon size in pixels.
   --  @return The decoded RGBA icon, or an unloaded icon (Width = 0) on failure.
   function Load
     (Themes : in out Guikit.Icon_Themes.Resolver;
      Icon   : String;
      Size   : Positive)
      return Loaded_Icon;

   --  One icon to load in the background: the application's place in the
   --  caller's list, and its Icon= value.
   type Icon_Request is record
      Index : Positive;
      Icon  : UString;
   end record;

   package Request_Vectors is new Ada.Containers.Vectors
     (Index_Type   => Positive,
      Element_Type => Icon_Request);

   --  Resolve and decode the Requests' icons on a background task, in the
   --  order given (the caller's first rows first), so the window can open
   --  while they load: finding an icon in a theme of thousands and rendering
   --  an SVG cost more than scanning the applications. Each icon becomes
   --  available to Take_Loaded as soon as it is decoded; one that is not
   --  found or does not decode never does. Waits for a run already started
   --  to finish first.
   --
   --  @param Requests The icons to load.
   --  @param Size The square size to decode them at.
   procedure Start_Loading (Requests : Request_Vectors.Vector; Size : Positive);

   --  The next decoded icon, without waiting for one.
   --
   --  @param Index Its request's Index (valid when Taken).
   --  @param Icon The decoded icon (valid when Taken).
   --  @param Taken False when no decoded icon is waiting.
   procedure Take_Loaded (Index : out Positive; Icon : out Loaded_Icon; Taken : out Boolean);

   --  Block until the loading started last has finished (at once when none
   --  was started), so every icon it found can be taken.
   procedure Wait_Until_Loaded;

   --  Stop loading after the icon being decoded now, and wait for that: an
   --  exiting launcher does not decode icons nobody will see.
   procedure Stop_Loading;

end Launcher.Icons;
