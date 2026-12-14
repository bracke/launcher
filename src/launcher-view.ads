with A11y.Hosts;

with Guikit.Command_Palette;

--  The search overlay as the launcher shows it: the palette's configuration
--  in the catalogue's words, and what a screen reader's request does in it.
--
--  A frame of it is what Guikit.Command_Palette.Build_Frame draws, and its
--  accessibility nodes are the palette's own: the dialog, the search field
--  (focused, named by the query), the list of applications (named
--  "palette.results") holding one item per visible row, named by the
--  application and marked selected on the highlighted one, and the empty
--  state when nothing matches. Launcher.Main publishes them through
--  Guikit.Accessibility.Session.
package Launcher.View is

   --  Configure the palette: rows at Line_Height with an icon gutter, the
   --  catalogue's placeholder, empty-state text and result list name, and
   --  Title in the heading row (empty: none).
   --
   --  @param Pal The palette.
   --  @param Line_Height The row height, in framebuffer pixels.
   --  @param Title The heading, such as a failed launch's message; empty for none.
   procedure Configure
     (Pal         : in out Guikit.Command_Palette.Palette;
      Line_Height : Positive;
      Title       : String := "");

   --  What a screen reader's request came to: nothing (it named no
   --  application's row), the row's application highlighted, or that
   --  application to be started, as Enter would.
   type Request_Outcome is (No_Outcome, Selected, Launch);

   --  Carry out a screen reader's request as the click it stands for: on an
   --  application's row a focus or select request highlights it, and an
   --  activate request highlights and starts it. The search field always
   --  holds the keyboard, so a request for it does nothing.
   --
   --  @param Pal The palette, as its last frame laid it out.
   --  @param Item The request, its node's rectangle in that frame's pixels.
   --  @return What the request came to.
   function Perform (Pal : in out Guikit.Command_Palette.Palette; Item : A11y.Hosts.Request) return Request_Outcome;

end Launcher.View;
