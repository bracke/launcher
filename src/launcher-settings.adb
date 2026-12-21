with Ada.Directories;
with Ada.Text_IO;

with Hostkit.Fs;

package body Launcher.Settings is

   use Ada.Strings.Unbounded;

   function Settings_Dir return String is
      Config : constant String := Hostkit.Fs.Config_Directory;
   begin
      return (if Config = "" then "" else Hostkit.Fs.Join (Config, "launcher"));
   end Settings_Dir;

   function Settings_File return String is
      Dir : constant String := Settings_Dir;
   begin
      return (if Dir = "" then "" else Hostkit.Fs.Join (Dir, "settings"));
   end Settings_File;

   function Parse (Text : String) return Settings_Model is
      Result : Settings_Model;
      First  : Natural := Text'First;
   begin
      while First <= Text'Last loop
         declare
            Last : Natural := First;
         begin
            while Last <= Text'Last and then Text (Last) not in ASCII.LF | ASCII.CR loop
               Last := Last + 1;
            end loop;
            declare
               Line : constant String := Text (First .. Last - 1);
            begin
               for Eq in Line'Range loop
                  if Line (Eq) = '=' then
                     if Line (Line'First .. Eq - 1) = "font" then
                        Result.Font_Path := To_Unbounded_String (Line (Eq + 1 .. Line'Last));
                     end if;
                     exit;
                  end if;
               end loop;
            end;
            First := Last + 1;
         end;
      end loop;
      return Result;
   end Parse;

   function Serialize (Settings : Settings_Model) return String is
     ("font=" & To_String (Settings.Font_Path) & ASCII.LF);

   function Load return Settings_Model is
      Path : constant String := Settings_File;
      File : Ada.Text_IO.File_Type;
      Text : Unbounded_String;
   begin
      if Path = "" or else not Ada.Directories.Exists (Path) then
         return (others => <>);
      end if;
      Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Path);
      while not Ada.Text_IO.End_Of_File (File) loop
         Append (Text, Ada.Text_IO.Get_Line (File) & ASCII.LF);
      end loop;
      Ada.Text_IO.Close (File);
      return Parse (To_String (Text));
   exception
      when others =>
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;
         return (others => <>);
   end Load;

   procedure Save (Settings : Settings_Model) is
      Path : constant String := Settings_File;
      Temp : constant String := Path & ".tmp";
      File : Ada.Text_IO.File_Type;
   begin
      if Path = "" then
         return;
      end if;
      Ada.Directories.Create_Path (Settings_Dir);
      Ada.Text_IO.Create (File, Ada.Text_IO.Out_File, Temp, Form => "shared=no");
      Ada.Text_IO.Put (File, Serialize (Settings));
      Ada.Text_IO.Close (File);
      if not Hostkit.Fs.Replace_File (Source => Temp, Target => Path)
        and then Ada.Directories.Exists (Temp)
      then
         Ada.Directories.Delete_File (Temp);
      end if;
   exception
      when others =>
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;
         begin
            if Ada.Directories.Exists (Temp) then
               Ada.Directories.Delete_File (Temp);
            end if;
         exception
            when others =>
               null;
         end;
   end Save;

end Launcher.Settings;
