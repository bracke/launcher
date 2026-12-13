with Ada.Command_Line;
with Ada.Exceptions;
with Ada.Strings.Unbounded;
with Ada.Text_IO;

with Project_Tools.Files;
with Project_Tools.Packaging;

--  The launcher's installers, built from the staged tree its archive is made
--  from (bin/launcher, share/, README.md, INSTALL.md):
--
--    package_installers linux   STAGED VERSION OUT
--    package_installers macos   STAGED VERSION OUT PLATFORM
--    package_installers windows STAGED VERSION OUT PLATFORM
--
--  writing launcher-VERSION-linux-x86_64.deb and .rpm, the .dmg, or
--  launcher-VERSION-PLATFORM-setup.exe to OUT. Run it from the repository
--  root: it reads alire.toml and packaging/. The mechanics are
--  Project_Tools.Packaging's; what is here is what the launcher's packages
--  say about it.
procedure Package_Installers is

   use Ada.Strings.Unbounded;

   package Packaging renames Project_Tools.Packaging;

   function "+" (Item : String) return Unbounded_String renames To_Unbounded_String;

   procedure Usage is
   begin
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error,
         "usage: package_installers linux STAGED VERSION OUT" & ASCII.LF
         & "       package_installers macos|windows STAGED VERSION OUT PLATFORM");
      Ada.Command_Line.Set_Exit_Status (2);
   end Usage;

   function Argument (Number : Positive) return String is (Ada.Command_Line.Argument (Number));

begin
   if Ada.Command_Line.Argument_Count < 4 then
      Usage;
      return;
   end if;

   declare
      Manifest : constant String := Project_Tools.Files.Read_Raw_File ("alire.toml");
      App      : constant Packaging.Application :=
        (Program      => +"launcher",
         Display_Name => +"Launcher",
         Identifier   => +"dk.bracke.launcher",
         Summary      => +"Keyboard-driven application launcher",
         Description  =>
           +("Type to filter the installed applications, use the arrow keys to choose" & ASCII.LF
             & "one and Enter to start it. It draws with Vulkan."),
         Maintainer   => +Packaging.Manifest_Value (Manifest, "maintainers"),
         Homepage     => +Packaging.Manifest_Value (Manifest, "website"),
         License      => +Packaging.Manifest_Value (Manifest, "licenses"),
         Deb_Section  => +"utils",
         Mac_Category => +"public.app-category.utilities",
         Mac_Icon     => +"packaging/macos/launcher.icns");
      Format  : constant String := Argument (1);
      Staged  : constant String := Argument (2);
      Version : constant String := Argument (3);
      Output  : constant String := Argument (4);
   begin
      if Format = "linux" and then Ada.Command_Line.Argument_Count = 4 then
         Packaging.Build_Linux_Packages
           (App, Staged, Version, Output,
            Extras =>
              [(Source      => +"packaging/linux/launcher.desktop",
                Destination => +"/usr/share/applications/launcher.desktop"),
               (Source      => +"share/icons/hicolor/scalable/apps/launcher.svg",
                Destination => +"/usr/share/icons/hicolor/scalable/apps/launcher.svg")]);
      elsif Format = "macos" and then Ada.Command_Line.Argument_Count = 5 then
         Packaging.Build_Mac_Disk_Image (App, Staged, Version, Output, Platform => Argument (5));
      elsif Format = "windows" and then Ada.Command_Line.Argument_Count = 5 then
         Packaging.Build_Windows_Installer
           (Script      => "packaging/windows/launcher.iss",
            Staged      => Staged,
            Version     => Version,
            Output_Dir  => Output,
            Output_Name => "launcher-" & Version & "-" & Argument (5) & "-setup");
      else
         Usage;
      end if;
   end;
exception
   when Error : Packaging.Packaging_Error =>
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error, "package_installers: " & Ada.Exceptions.Exception_Message (Error));
      Ada.Command_Line.Set_Exit_Status (1);
end Package_Installers;
