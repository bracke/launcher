--  Bundle the part of the i18n dependency's generated locale data (share/i18n)
--  that launcher reads into this crate's share tree, so a deployed bin/launcher
--  finds it at Exe/../share/i18n. i18n ships no committed data (its own
--  pre-build action regenerates share/i18n from the pinned CLDR subset), so
--  this copies the freshly generated files from wherever Alire resolved i18n to.
--
--  launcher reads one data set: normalization, for the NFC its search folds
--  with (Launcher.Folding). Its catalogue formats only plain text arguments,
--  so none of the formatting data (calendars, units, currencies, zones...) is
--  ever opened; the whole tree is about 313 MB, normalization 110 KB. i18n
--  resolves each data set on its own, so the others' absence costs nothing.
--  Add a name to Needed when launcher starts using another data set.
--
--  Its own standalone project (tools/i18n_bundle/bundle_i18n_data.gpr) so it
--  builds with plain gprbuild and stays out of the app's bin; the launcher
--  post-build actions build then run it (see alire.toml). It runs from the
--  launcher crate root, so the relative paths below resolve there. Idempotent: it
--  re-copies only when the source is newer. When no source is found it warns
--  and leaves the tree alone; the release check (tools/release_check) then
--  fails the release if share/i18n is absent, so a broken package cannot ship
--  silently.

with Ada.Calendar;             use type Ada.Calendar.Time;
with Ada.Directories;          use Ada.Directories;
with Ada.Environment_Variables;
with Ada.Text_IO;              use Ada.Text_IO;

with GNAT.OS_Lib;

procedure Bundle_I18n_Data is

   Dest   : constant String := "share/i18n";
   --  Present in every generated tree: how a source tree is recognised.
   Marker : constant String := "formats.i18ndata";

   --  The data sets launcher reads, as i18n names its files.
   type Name_Access is access constant String;
   Normalization : aliased constant String := "normalization.i18ndata";
   Needed : constant array (Positive range <>) of Name_Access := [Normalization'Access];

   function File_Present (Path : String) return Boolean is
     (Exists (Path) and then Kind (Path) = Ordinary_File);

   function Env (Name : String) return String is
     (if Ada.Environment_Variables.Exists (Name)
      then Ada.Environment_Variables.Value (Name)
      else "");

   --  The i18n crate root -- the directory carrying i18n.gpr -- is on
   --  GPR_PROJECT_PATH during the build, whether i18n is a workspace pin or a
   --  published crate in the Alire build cache. Its data is the sibling
   --  <i18n-root>/share/i18n. Return that directory if Dir qualifies.
   function Dependency_Data (Dir : String) return String is
   begin
      if Dir /= ""
        and then File_Present (Dir & "/i18n.gpr")
        and then File_Present (Dir & "/" & Dest & "/" & Marker)
      then
         return Dir & "/" & Dest;
      end if;
      return "";
   end Dependency_Data;

   --  The generated data directory to copy from, or "" when none is found.
   function Find_Source return String is
      Override : constant String := Env ("I18N_DATA_DIR");
      Path     : constant String := Env ("GPR_PROJECT_PATH");
      Sep      : constant Character := GNAT.OS_Lib.Path_Separator;
      First    : Positive := Path'First;
   begin
      --  1. Explicit override pointing straight at a share/i18n tree.
      if Override /= "" and then File_Present (Override & "/" & Marker) then
         return Override;
      end if;

      --  2. The resolved i18n dependency on GPR_PROJECT_PATH.
      if Path /= "" then
         for Index in Path'Range loop
            if Path (Index) = Sep then
               declare
                  Hit : constant String :=
                    Dependency_Data (Path (First .. Index - 1));
               begin
                  if Hit /= "" then
                     return Hit;
                  end if;
               end;
               First := Index + 1;
            end if;
         end loop;

         declare
            Hit : constant String := Dependency_Data (Path (First .. Path'Last));
         begin
            if Hit /= "" then
               return Hit;
            end if;
         end;
      end if;

      --  3. Workspace sibling, for running the tool outside a build.
      if File_Present ("../i18n/" & Dest & "/" & Marker) then
         return "../i18n/" & Dest;
      elsif File_Present ("../../i18n/" & Dest & "/" & Marker) then
         return "../../i18n/" & Dest;
      end if;

      return "";
   end Find_Source;

   --  How many entries Dir holds, "." and ".." aside.
   function Entry_Count (Dir : String) return Natural is
      Search : Search_Type;
      Item   : Directory_Entry_Type;
      Count  : Natural := 0;
   begin
      Start_Search (Search, Dir, "");
      while More_Entries (Search) loop
         Get_Next_Entry (Search, Item);
         if Simple_Name (Item) /= "." and then Simple_Name (Item) /= ".." then
            Count := Count + 1;
         end if;
      end loop;
      End_Search (Search);
      return Count;
   end Entry_Count;

   --  Whether Dest already holds exactly the Needed files, each at least as
   --  new as its source; an older, whole-tree bundle does not qualify.
   function Up_To_Date (Source : String) return Boolean is
   begin
      if not Exists (Dest) or else Kind (Dest) /= Directory or else Entry_Count (Dest) /= Needed'Length then
         return False;
      end if;
      for Name of Needed loop
         if not File_Present (Dest & "/" & Name.all)
           or else Modification_Time (Source & "/" & Name.all) > Modification_Time (Dest & "/" & Name.all)
         then
            return False;
         end if;
      end loop;
      return True;
   end Up_To_Date;

   Source : constant String := Find_Source;

begin
   if Source = "" then
      Put_Line
        (Standard_Error,
         "bundle_i18n_data: i18n share/i18n not found (I18N_DATA_DIR, the i18n");
      Put_Line
        (Standard_Error,
         "  dependency on GPR_PROJECT_PATH, or a workspace sibling); locale data");
      Put_Line
        (Standard_Error,
         "  NOT bundled. release_check enforces its presence before a release.");
      return;
   end if;

   for Name of Needed loop
      if not File_Present (Source & "/" & Name.all) then
         Put_Line
           (Standard_Error, "bundle_i18n_data: " & Source & "/" & Name.all & " not found; locale data NOT bundled");
         return;
      end if;
   end loop;

   --  Idempotent: nothing to do when the bundle is already current.
   if Up_To_Date (Source) then
      return;
   end if;

   if Exists (Dest) then
      Delete_Tree (Dest);
   end if;
   Create_Path (Dest);
   for Name of Needed loop
      Copy_File (Source & "/" & Name.all, Dest & "/" & Name.all);
   end loop;
   Put_Line ("bundle_i18n_data: bundled" & Needed'Length'Image & " data set(s) from " & Source & " -> " & Dest);
end Bundle_I18n_Data;
