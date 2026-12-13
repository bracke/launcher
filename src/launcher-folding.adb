with I18N.Data_Store;
with I18N.Normalization;

with Hostkit.Resources;

with Guikit.Unicode_Folding;

package body Launcher.Folding is

   --  NFC where the i18n data is installed (share/i18n, beside the
   --  program); without it the text is folded as it is.
   function Compose (Text : String) return String is
     (if I18N.Normalization.Available then I18N.Normalization.Normalize (Text, I18N.Normalization.NFC) else Text);

   package Unicode is new Guikit.Unicode_Folding (Compose);

   function Fold_Case (Text : String) return String renames Unicode.Fold_Case;

   procedure Locate_Data is
      Directory : constant String := Hostkit.Resources.Beside_Executable ("share/i18n");
   begin
      if Directory /= "" then
         I18N.Data_Store.Configure_Data_Dir (Directory);
      end if;
   end Locate_Data;

end Launcher.Folding;
