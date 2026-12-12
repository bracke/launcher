with Ada.Containers.Vectors;

with Guikit.Icon_Themes;
with Guikit.Shared_Bytes;

--  Application-icon loading for the launcher: resolve a freedesktop `.desktop`
--  Icon= value (an icon name or an absolute path) to a file in the user's icon
--  theme (Guikit.Icon_Themes), and decode it (PNG/SVG/XPM, through gdk_pixbuf)
--  into an RGBA pixel buffer scaled to a square size. The buffer is in the
--  layout the guikit icon atlas expects (row-major RGBA, 4 bytes/pixel).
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
   --  @param Icon A .desktop Icon= value: an icon name or an absolute path.
   --  @param Size The desired square icon size in pixels.
   --  @return The decoded RGBA icon, or an unloaded icon (Width = 0) on failure.
   function Load
     (Themes : in out Guikit.Icon_Themes.Resolver;
      Icon   : String;
      Size   : Positive)
      return Loaded_Icon;

end Launcher.Icons;
