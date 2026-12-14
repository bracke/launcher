with Ada.Command_Line;
with Ada.Containers.Indefinite_Ordered_Maps;
with Ada.Directories;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Ada.Text_IO;

with Project_Tools.Alire_Manifests;
with Imagelib;
with Launcher_Icons;
with Project_Tools.Files;
with Project_Tools.Release_Checks;
with Project_Tools.Text;

--  Release-readiness checker for the launcher crate. Validates, using the shared
--  project_tools release helpers, that the project can be published: the
--  pin-free release manifest is publishable and in sync with the pinned
--  development manifest, the project files reach their dependencies only
--  through Alire, and the required release artifacts exist. Run via
--  tools/bin/release_check.
--
--  The development manifest is the reference. The dependencies, pins, metadata
--  and actions to compare are read out of it, not listed here, so a dependency
--  added to alire.toml and forgotten in alire.release.toml fails this check
--  instead of passing it -- as hostkit, messages and i18n once did.
procedure Release_Check is
   use Ada.Text_IO;
   use Ada.Strings.Unbounded;

   function Project_Root return String is
      Here : constant String := Ada.Directories.Current_Directory;
   begin
      if Ada.Directories.Exists (Here & "/launcher.gpr") then
         return Here;
      elsif Ada.Directories.Exists (Here & "/../launcher.gpr") then
         return Ada.Directories.Full_Name (Here & "/..");
      else
         return Here;
      end if;
   end Project_Root;

   package String_Maps is new Ada.Containers.Indefinite_Ordered_Maps
     (Key_Type => String, Element_Type => String);

   --  What a manifest says, by section: the top-level keys with their values as
   --  written, each [[depends-on]] crate with its version constraint, each
   --  [[pins]] crate with its pin, and the command of each [[actions]] entry,
   --  a conditional one ([[actions.'case(os)'.windows]]) included (keyed by
   --  its table, type and command, so two manifests compare as sets).
   type Manifest is record
      Top_Level    : String_Maps.Map;
      Dependencies : String_Maps.Map;
      Pins         : String_Maps.Map;
      Actions      : String_Maps.Map;
   end record;

   function Trimmed (Item : String) return String is
     (Ada.Strings.Fixed.Trim (Item, Ada.Strings.Both));

   --  Read the manifest at Path. Not a TOML parser: it reads the one-line
   --  `key = value` entries Alire manifests are written in, which is all
   --  these manifests hold. A line that is not one is ignored.
   --
   --  @param Path The manifest to read.
   --  @return Its entries, by section.
   function Read_Manifest (Path : String) return Manifest is
      Result      : Manifest;
      Section     : Unbounded_String;
      Action_Type : Unbounded_String;

      procedure Visit (Raw : String; Number : Positive) is
         pragma Unreferenced (Number);
         Line   : constant String := Trimmed (Raw);
         Equals : constant Natural := Ada.Strings.Fixed.Index (Line, "=");
      begin
         if Line = "" or else Line (Line'First) = '#' then
            return;
         elsif Line (Line'First) = '[' then
            Section := To_Unbounded_String (Line);
            Action_Type := Null_Unbounded_String;
            return;
         elsif Equals = 0 then
            return;
         end if;

         declare
            Key   : constant String := Trimmed (Line (Line'First .. Equals - 1));
            Value : constant String := Trimmed (Line (Equals + 1 .. Line'Last));
         begin
            if Section = "" then
               Result.Top_Level.Include (Key, Value);
            elsif Section = "[[depends-on]]" then
               Result.Dependencies.Include (Key, Value);
            elsif Section = "[[pins]]" then
               Result.Pins.Include (Key, Value);
            elsif Ada.Strings.Fixed.Index (To_String (Section), "[[actions") = 1 then
               if Key = "type" then
                  Action_Type := To_Unbounded_String (Value);
               elsif Key = "command" then
                  Result.Actions.Include (To_String (Section) & " " & To_String (Action_Type) & " " & Value, Value);
               end if;
            end if;
         end;
      end Visit;
   begin
      Project_Tools.Text.For_Each_Line
        (To_String (Project_Tools.Text.Read_Text_File (Path)), Visit'Access);
      return Result;
   end Read_Manifest;

   Root         : constant String := Project_Root;
   Checker      : constant Project_Tools.Release_Checks.Checker :=
     Project_Tools.Release_Checks.Create (Root);
   Dev_Manifest : constant String := Root & "/alire.toml";
   Rel_Manifest : constant String := Root & "/alire.release.toml";

   --  Mismatches found by the comparisons below. Each is reported as it is
   --  found, so one run names all of them, and the check fails once at the end.
   Mismatches : Natural := 0;

   procedure Mismatch (Message : String) is
   begin
      Put_Line (Standard_Error, "release_check: " & Message);
      Mismatches := Mismatches + 1;
   end Mismatch;

   procedure Require_Text (Path : String; Text : String) is
   begin
      Project_Tools.Files.Require_Contains
        (Path,
         Text,
         "missing required text in " & Path & ": " & Text,
         Quiet => False);
   end Require_Text;

   procedure Require_Alire_GNAT_15 is
   begin
      Require_Text (Root & "/alire.toml", "gnat_native = ""=15.2.1""");
      Require_Text (Root & "/alire.release.toml", "gnat_native = ""=15.2.1""");
      Require_Text (Root & "/tests/alire.toml", "gnat_native = ""=15.2.1""");
      Require_Text (Root & "/tools/alire.toml", "gnat_native = ""=15.2.1""");
      Require_Text (Root & "/alire/alire.lock", "gnat=15.2.1");
      Require_Text (Root & "/alire/alire.lock", "version = ""15.2.1""");
      Require_Text (Root & "/tools/alire/alire.lock", "gnat=15.2.1");
      Require_Text (Root & "/tools/alire/alire.lock", "version = ""15.2.1""");
   end Require_Alire_GNAT_15;

   --  The metadata both manifests must give alike. [build-profiles] is left
   --  out on purpose: it is a workspace setting (guikit shared with files at
   --  one profile), not something a published crate imposes on its users.
   type Key_Access is access constant String;
   Metadata_Keys : constant array (Positive range <>) of Key_Access :=
     [new String'("name"), new String'("description"), new String'("version"),
      new String'("authors"), new String'("maintainers"), new String'("maintainers-logins"),
      new String'("licenses"), new String'("website"), new String'("long-description"),
      new String'("tags"), new String'("executables")];

   --  The release manifest must say what the development one says: the same
   --  metadata, every dependency with the same constraint and no other, and
   --  the same actions -- the post-build actions bundle share/i18n, without
   --  which a published launcher cannot render its catalogue.
   procedure Require_Manifests_In_Sync is
      Dev : constant Manifest := Read_Manifest (Dev_Manifest);
      Rel : constant Manifest := Read_Manifest (Rel_Manifest);

      --  Every entry of Left must be in Right with the same value, and -- when
      --  Both_Ways -- Right must hold nothing else.
      --  An action's key already holds its command, so its value is not shown
      --  again (Show_Value False).
      procedure Compare
        (What       : String;
         Left       : String_Maps.Map;
         Right      : String_Maps.Map;
         Both_Ways  : Boolean := True;
         Show_Value : Boolean := True) is
      begin
         for C in Left.Iterate loop
            declare
               Key : constant String := String_Maps.Key (C);
            begin
               if not Right.Contains (Key) then
                  Mismatch ("alire.release.toml is missing the " & What & " " & Key
                            & (if Show_Value then " (alire.toml: " & String_Maps.Element (C) & ")" else ""));
               elsif Right.Element (Key) /= String_Maps.Element (C) then
                  Mismatch ("alire.release.toml " & What & " " & Key & " is " & Right.Element (Key)
                            & ", alire.toml has " & String_Maps.Element (C));
               end if;
            end;
         end loop;
         if Both_Ways then
            for C in Right.Iterate loop
               if not Left.Contains (String_Maps.Key (C)) then
                  Mismatch ("alire.release.toml has the " & What & " " & String_Maps.Key (C)
                            & ", which alire.toml does not");
               end if;
            end loop;
         end if;
      end Compare;

      Dev_Metadata : String_Maps.Map;
   begin
      for Key of Metadata_Keys loop
         if Dev.Top_Level.Contains (Key.all) then
            Dev_Metadata.Include (Key.all, Dev.Top_Level.Element (Key.all));
         else
            Mismatch ("alire.toml has no " & Key.all);
         end if;
      end loop;
      Compare ("field", Dev_Metadata, Rel.Top_Level, Both_Ways => False);

      if Dev.Top_Level.Contains ("website") and then Dev.Top_Level.Element ("website") = """""" then
         Mismatch ("alire.toml has an empty website");
      end if;

      Compare ("dependency", Dev.Dependencies, Rel.Dependencies);
      Compare ("action", Dev.Actions, Rel.Actions, Show_Value => False);

      --  Each pin of the development manifest is the sibling checkout of a crate,
      --  and a pinned crate it depends on is the published crate, unconstrained,
      --  in the release manifest -- which Require_No_Local_Pins keeps pin-free.
      --  A pin of a crate it does not depend on is a dependency's dependency
      --  (imagelib's zlib): Alire takes pins from the root only, so the root
      --  pins it too, and the published crate reaches it through imagelib.
      for C in Dev.Pins.Iterate loop
         declare
            Crate    : constant String := String_Maps.Key (C);
            --  The a11y crate's repository keeps its old name, a11ykit.
            Checkout : constant String := (if Crate = "a11y" then "a11ykit" else Crate);
            Expected : constant String := "{ path = ""../" & Checkout & """ }";
         begin
            if String_Maps.Element (C) /= Expected then
               Mismatch ("alire.toml pins " & Crate & " to " & String_Maps.Element (C) & ", not " & Expected);
            end if;
            if Dev.Dependencies.Contains (Crate)
              and then Rel.Dependencies.Contains (Crate) and then Rel.Dependencies.Element (Crate) /= """*"""
            then
               Mismatch ("alire.release.toml constrains the pinned crate " & Crate & " to "
                         & Rel.Dependencies.Element (Crate) & ", not ""*""");
            end if;
         end;
      end loop;
   end Require_Manifests_In_Sync;

   --  A project file reaches its dependencies through the project files Alire
   --  generates (config/*_config.gpr), never by a path to a sibling checkout:
   --  that path exists in this workspace and nowhere a published crate is built.
   procedure Require_No_Relative_Withs (Relative_Path : String) is
      Path : constant String := Root & "/" & Relative_Path;

      procedure Visit (Raw : String; Number : Positive) is
         Line : constant String := Trimmed (Raw);
      begin
         if Project_Tools.Text.Starts_With (Line, "with ")
           and then (Project_Tools.Text.Contains (Line, """../")
                     or else Project_Tools.Text.Contains (Line, """/"))
         then
            Mismatch (Relative_Path & ":" & Ada.Strings.Fixed.Trim (Positive'Image (Number), Ada.Strings.Left)
                      & ": project imported by path; Alire's generated config already withs it: " & Line);
         end if;
      end Visit;
   begin
      Project_Tools.Release_Checks.Require_File (Checker, Relative_Path);
      Project_Tools.Text.For_Each_Line (To_String (Project_Tools.Text.Read_Text_File (Path)), Visit'Access);
   end Require_No_Relative_Withs;
begin
   if not Project_Tools.Files.File_Exists (Root & "/launcher.gpr") then
      Put_Line
        (Standard_Error,
         "release_check must be run from the launcher project root or tools directory");
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      return;
   end if;

   --  Required release artifacts. share/ is installed beside bin/ (launcher.gpr's
   --  Install package): the catalogue, and the i18n data the post-build actions
   --  bundle into it, which the search folds with at run time.
   Project_Tools.Release_Checks.Require_File (Checker, "alire.toml");
   Project_Tools.Release_Checks.Require_File (Checker, "alire.release.toml");
   Project_Tools.Release_Checks.Require_File (Checker, "README.md");
   Project_Tools.Release_Checks.Require_File (Checker, "docs/release-notes.md");
   Project_Tools.Release_Checks.Require_File (Checker, "share/launcher.catalog");
   Project_Tools.Release_Checks.Require_Directory (Checker, "share/i18n");
   --  The one data set launcher reads (NFC for its search); the bundler
   --  copies only that, so a missing file means the bundle step failed.
   Project_Tools.Release_Checks.Require_File (Checker, "share/i18n/normalization.i18ndata");
   Require_Alire_GNAT_15;

   --  The release manifest must be publishable: pin-free, named "launcher",
   --  declaring a license, and in step with the development manifest.
   Project_Tools.Alire_Manifests.Require_Pin_Free_Crate_Manifest (Rel_Manifest, "launcher");
   Project_Tools.Alire_Manifests.Require_No_Local_Pins (Rel_Manifest);
   Project_Tools.Release_Checks.Require_Text (Checker, "alire.release.toml", "licenses =");
   Require_Manifests_In_Sync;

   Require_No_Relative_Withs ("launcher.gpr");
   Require_No_Relative_Withs ("tests/launcher_tests.gpr");

   --  The icons the packages ship must be what the drawing gives: an edit to
   --  the SVG without tools/bin/make_icons would ship the old picture on
   --  Windows and macOS only.
   Project_Tools.Release_Checks.Require_File (Checker, Launcher_Icons.Drawing);
   declare
      use type Imagelib.Byte_Array;
   begin
      if Launcher_Icons.Read (Root & "/" & Launcher_Icons.Windows_File) /= Launcher_Icons.Windows_Icon (Root)
      then
         Mismatch (Launcher_Icons.Windows_File & " is not what " & Launcher_Icons.Drawing
                   & " gives; run tools/bin/make_icons");
      end if;
      if Launcher_Icons.Read (Root & "/" & Launcher_Icons.Mac_File) /= Launcher_Icons.Mac_Icon (Root) then
         Mismatch (Launcher_Icons.Mac_File & " is not what " & Launcher_Icons.Drawing
                   & " gives; run tools/bin/make_icons");
      end if;
   end;

   if Mismatches > 0 then
      Project_Tools.Release_Checks.Fail
        (Ada.Strings.Fixed.Trim (Natural'Image (Mismatches), Ada.Strings.Left)
         & " release problem(s) found; see above");
   end if;

   --  Release notes must be a maintained changelog with an Unreleased section.
   Project_Tools.Release_Checks.Require_Text
     (Checker, "docs/release-notes.md", "## [Unreleased]");

   Put_Line ("launcher release checks passed");
exception
   when others =>
      --  The project_tools Require_*/Fail helpers print a diagnostic and set the
      --  failure exit status before raising; swallow the propagated raise so the
      --  tool exits with that status and no Ada traceback.
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
end Release_Check;
