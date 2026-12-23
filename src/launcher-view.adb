with Ada.Strings.Unbounded;

with Guikit.Accessibility;

with Launcher.Messages;

package body Launcher.View is

   use Ada.Strings.Unbounded;
   use type A11y.Hosts.Request_Kind;

   procedure Configure
     (Pal         : in out Guikit.Command_Palette.Palette;
      Line_Height : Positive;
      Title       : String := "") is
   begin
      Guikit.Command_Palette.Set_Configuration
        (Pal,
         (Line_Height    => Line_Height,
          Show_Icons     => True,
          Show_Shortcuts => False,
          Overlay        => False,
          Wrap_Selection => False,
          Filter         => True,
          Placeholder    => To_Unbounded_String (Launcher.Messages.Text ("palette.placeholder")),
          Empty_State    => To_Unbounded_String (Launcher.Messages.Text ("palette.empty")),
          Title          => To_Unbounded_String (Title),
          --  Not an overlay, so no close button is drawn to be named.
          Close_Label    => <>));
      Guikit.Command_Palette.Set_Results_Name (Pal, Launcher.Messages.Text ("palette.results"));
   end Configure;

   function Perform (Pal : in out Guikit.Command_Palette.Palette; Item : A11y.Hosts.Request) return Request_Outcome is
   begin
      --  At the node's centre, as a click there: only a result row is hit.
      if not Guikit.Command_Palette.Click
               (Pal, Guikit.Accessibility.Centre_X (Item), Guikit.Accessibility.Centre_Y (Item))
      then
         return No_Outcome;
      end if;
      return (if Item.Kind = A11y.Hosts.Activate_Request then Launch else Selected);
   end Perform;

end Launcher.View;
