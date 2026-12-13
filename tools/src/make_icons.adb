with Ada.Text_IO;

with Launcher_Icons;

--  Draw the launcher's icon into the .ico and .icns committed beside it.
--  Run from the repository root after changing the drawing; release_check
--  fails while they differ from what it gives.
procedure Make_Icons is
begin
   Launcher_Icons.Write (Launcher_Icons.Windows_File, Launcher_Icons.Windows_Icon ("."));
   Ada.Text_IO.Put_Line ("wrote " & Launcher_Icons.Windows_File);
   Launcher_Icons.Write (Launcher_Icons.Mac_File, Launcher_Icons.Mac_Icon ("."));
   Ada.Text_IO.Put_Line ("wrote " & Launcher_Icons.Mac_File);
end Make_Icons;
