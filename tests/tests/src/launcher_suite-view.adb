with Ada.Strings.Unbounded;

with AUnit;
with AUnit.Assertions;
with AUnit.Test_Cases;

with A11y.Geometry;
with A11y.Hosts;
with A11y.Roles;
with A11y.States;

with Guikit.Accessibility;
with Guikit.Command_Palette;
with Guikit.Draw;

with Launcher.Applications;
with Launcher.Messages;
with Launcher.Model;
with Launcher.View;

--  The launcher's frame as a screen reader gets it: the palette's nodes, made
--  into the tree Guikit.Accessibility publishes, and a request carried out as
--  the click on its node would be.
package body Launcher_Suite.View is

   use AUnit.Assertions;
   use Ada.Strings.Unbounded;
   use type A11y.Roles.Role;
   use type Launcher.View.Request_Outcome;

   type View_Test_Case is new AUnit.Test_Cases.Test_Case with null record;

   overriding function Name (T : View_Test_Case) return AUnit.Message_String;
   overriding procedure Register_Tests (T : in out View_Test_Case);

   procedure Test_Frame_Nodes (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Requests (T : in out AUnit.Test_Cases.Test_Case'Class);

   Width  : constant := 900;
   Height : constant := 560;

   --  A palette configured as the launcher's, over three applications, with
   --  one frame built (so its rows are laid out); Nodes are that frame's.
   procedure Build
     (Pal   : in out Guikit.Command_Palette.Palette;
      Nodes : out Guikit.Draw.Accessibility_Node_Vectors.Vector)
   is
      M     : Launcher.Model.State;
      Rects : Guikit.Draw.Rectangle_Command_Vectors.Vector;
      Text  : Guikit.Draw.Text_Command_Vectors.Vector;
      Icons : Guikit.Draw.Icon_Command_Vectors.Vector;

      procedure Add (Name, Exec : String) is
         App : Launcher.Applications.Application;
      begin
         App.Id      := To_Unbounded_String (Exec & ".desktop");
         App.Name    := To_Unbounded_String (Name);
         App.Exec    := To_Unbounded_String (Exec);
         App.Program := To_Unbounded_String (Exec);
         M.Apps.Append (App);
      end Add;
   begin
      Add ("Firefox", "firefox");
      Add ("Files", "files");
      Add ("Calculator", "kcalc");
      Launcher.View.Configure (Pal, Line_Height => 26);
      Guikit.Command_Palette.Set_Commands (Pal, Launcher.Model.Commands (M));
      Guikit.Command_Palette.Build_Frame
        (Pal, 0, 0, Width, Height, Width, Height, True, -1, -1, Rects, Text, Icons, Nodes);
   end Build;

   --  The index of the first node of Role named Name in Tree, 0 when none.
   function Find (Tree : A11y.Hosts.Tree; Role : A11y.Roles.Role; Name : String := "") return Natural is
   begin
      for Index in Tree.Nodes.First_Index .. Tree.Nodes.Last_Index loop
         if Tree.Nodes (Index).Role = Role and then (Name = "" or else Tree.Nodes (Index).Name = Name) then
            return Index;
         end if;
      end loop;
      return 0;
   end Find;

   --  A request of Kind for the node at Index of Nodes, at its rectangle.
   function Request_For
     (Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector;
      Index : Positive;
      Kind  : A11y.Hosts.Request_Kind)
      return A11y.Hosts.Request is
     ((Kind => Kind, Node => Index, Bounds => Guikit.Accessibility.Bounds_Of (Nodes (Index))));

   overriding function Name (T : View_Test_Case) return AUnit.Message_String is
      pragma Unreferenced (T);
   begin
      return AUnit.Format ("launcher search overlay for a screen reader");
   end Name;

   overriding procedure Register_Tests (T : in out View_Test_Case) is
   begin
      AUnit.Test_Cases.Registration.Register_Routine
        (T, Test_Frame_Nodes'Access,
         "a frame shows a focused search field and a named list of the applications, the highlighted one selected");
      AUnit.Test_Cases.Registration.Register_Routine
        (T, Test_Requests'Access,
         "a select request highlights an application's row, an activate request starts it, the field takes none");
   end Register_Tests;

   procedure Test_Frame_Nodes (T : in out AUnit.Test_Cases.Test_Case'Class) is
      pragma Unreferenced (T);
      Pal   : Guikit.Command_Palette.Palette;
      Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector;
      Rects : Guikit.Draw.Rectangle_Command_Vectors.Vector;
      Text  : Guikit.Draw.Text_Command_Vectors.Vector;
      Icons : Guikit.Draw.Icon_Command_Vectors.Vector;
      Results_Name : constant String := Launcher.Messages.Text ("palette.results");
      type Name_List is array (Positive range <>) of Unbounded_String;
      Names : constant Name_List :=
        [To_Unbounded_String ("Firefox"), To_Unbounded_String ("Files"), To_Unbounded_String ("Calculator")];
   begin
      Assert (Results_Name /= "palette.results", "the catalogue names the list of applications");
      Build (Pal, Nodes);
      declare
         Tree  : constant A11y.Hosts.Tree := Guikit.Accessibility.Tree_Of (Nodes);
         Field : constant Natural := Find (Tree, A11y.Roles.Text_Field);
         List  : constant Natural := Find (Tree, A11y.Roles.List, Results_Name);
         First : constant Natural := Find (Tree, A11y.Roles.List_Item, "Firefox");
      begin
         Assert (Field /= 0 and then Tree.Focused = Field, "the search field holds the keyboard focus");
         Assert (List /= 0, "the applications are a list named from the catalogue");
         for Name of Names loop
            declare
               Item : constant Natural := Find (Tree, A11y.Roles.List_Item, To_String (Name));
            begin
               Assert (Item /= 0, To_String (Name) & " is a list item, named by the application");
               Assert (Tree.Nodes (Item).Parent = List, To_String (Name) & " is an item of the list");
               Assert (Tree.Nodes (Item).States (A11y.States.Selected) = (Item = First),
                       To_String (Name) & ": only the highlighted application is selected");
            end;
         end loop;
      end;

      --  The highlight moved: the next frame marks the new one.
      Guikit.Command_Palette.Move_Selection (Pal, 1);
      Guikit.Command_Palette.Build_Frame
        (Pal, 0, 0, Width, Height, Width, Height, True, -1, -1, Rects, Text, Icons, Nodes);
      declare
         Tree : constant A11y.Hosts.Tree := Guikit.Accessibility.Tree_Of (Nodes);
      begin
         Assert (Tree.Nodes (Find (Tree, A11y.Roles.List_Item, "Files")).States (A11y.States.Selected),
                 "the moved highlight is the selected item");
         Assert (not Tree.Nodes (Find (Tree, A11y.Roles.List_Item, "Firefox")).States (A11y.States.Selected),
                 "the old one is selected no longer");
      end;

      --  Nothing matches: the empty state says so, and there is no list.
      Guikit.Command_Palette.Set_Query (Pal, "zzzz");
      Guikit.Command_Palette.Build_Frame
        (Pal, 0, 0, Width, Height, Width, Height, True, -1, -1, Rects, Text, Icons, Nodes);
      declare
         Tree : constant A11y.Hosts.Tree := Guikit.Accessibility.Tree_Of (Nodes);
      begin
         Assert (Find (Tree, A11y.Roles.Status, Launcher.Messages.Text ("palette.empty")) /= 0,
                 "no match is said by the catalogue's empty state");
         Assert (Find (Tree, A11y.Roles.List) = 0, "no match, no list");
         Assert (Find (Tree, A11y.Roles.Text_Field, "zzzz") /= 0, "the field reads the query typed");
      end;
   end Test_Frame_Nodes;

   procedure Test_Requests (T : in out AUnit.Test_Cases.Test_Case'Class) is
      pragma Unreferenced (T);
      use type Guikit.Draw.Accessibility_Role;
      Pal   : Guikit.Command_Palette.Palette;
      Nodes : Guikit.Draw.Accessibility_Node_Vectors.Vector;
      Files : Natural := 0;
      Calc  : Natural := 0;
      Field : Natural := 0;
   begin
      Build (Pal, Nodes);
      for Index in Nodes.First_Index .. Nodes.Last_Index loop
         if Nodes (Index).Role = Guikit.Draw.Role_List_Item and then Nodes (Index).Name = "Files" then
            Files := Index;
         elsif Nodes (Index).Role = Guikit.Draw.Role_List_Item and then Nodes (Index).Name = "Calculator" then
            Calc := Index;
         elsif Nodes (Index).Role = Guikit.Draw.Role_Text_Input then
            Field := Index;
         end if;
      end loop;
      Assert (Files /= 0 and then Calc /= 0 and then Field /= 0, "the frame has the rows and the field");

      Assert (Launcher.View.Perform (Pal, Request_For (Nodes, Files, A11y.Hosts.Select_Request))
                = Launcher.View.Selected,
              "a select request on a row highlights it");
      Assert (Guikit.Command_Palette.Selected_Id (Pal) = 2, "Files is highlighted");
      Assert (Launcher.View.Perform (Pal, Request_For (Nodes, Calc, A11y.Hosts.Focus_Request))
                = Launcher.View.Selected,
              "a focus request on a row highlights it too");
      Assert (Guikit.Command_Palette.Selected_Id (Pal) = 3, "Calculator is highlighted");
      Assert (Launcher.View.Perform (Pal, Request_For (Nodes, Files, A11y.Hosts.Activate_Request))
                = Launcher.View.Launch,
              "an activate request on a row starts its application");
      Assert (Guikit.Command_Palette.Selected_Id (Pal) = 2, "the application started is the one highlighted");
      Assert (Launcher.View.Perform (Pal, Request_For (Nodes, Field, A11y.Hosts.Activate_Request))
                = Launcher.View.No_Outcome,
              "a request on the search field does nothing");
      Assert (Guikit.Command_Palette.Selected_Id (Pal) = 2, "and leaves the highlight");
      Assert (Launcher.View.Perform
                (Pal, (Kind => A11y.Hosts.Activate_Request, Node => 1, Bounds => A11y.Geometry.Empty_Rectangle))
                = Launcher.View.No_Outcome,
              "a request at the window's corner names no row");
   end Test_Requests;

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite := new AUnit.Test_Suites.Test_Suite;
   begin
      Result.Add_Test (AUnit.Test_Cases.Test_Case_Access'(new View_Test_Case));
      return Result;
   end Suite;

end Launcher_Suite.View;
