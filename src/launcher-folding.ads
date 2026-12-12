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

private

   Fold : constant Guikit.Palette.Fold_Function := Fold_Case'Access;

end Launcher.Folding;
