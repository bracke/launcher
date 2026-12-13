with Guikit.Palette;

--  The search's case folding: full Unicode (Guikit.Unicode_Folding), so a
--  query in any script matches, with the i18n crate's NFC so a name stored
--  decomposed matches the composed letters a user types. The same folding
--  files searches with.
package Launcher.Folding is

   --  Text folded for a case-insensitive match (for comparing only).
   --
   --  @param Text UTF-8 text.
   --  @return The folded text.
   function Fold_Case (Text : String) return String;

   --  Fold_Case, as the palette takes it (Guikit.Command_Palette.Set_Folding).
   Fold : constant Guikit.Palette.Fold_Function;

   --  Tell i18n where this program's own copy of its data is: share/i18n
   --  found from the executable's real path. i18n otherwise looks beside
   --  the name the program was started by, which is a bare "launcher" when
   --  started through PATH and a symlink's folder when started through one
   --  (as a package's /usr/bin/launcher is). Call once, before any text is
   --  folded; without the data the text is folded as it is.
   procedure Locate_Data;

private

   Fold : constant Guikit.Palette.Fold_Function := Fold_Case'Access;

end Launcher.Folding;
