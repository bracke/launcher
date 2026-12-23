with Ada.Command_Line;
with Ada.Strings.Unbounded;
with Ada.Text_IO;

with A11y.Hosts;

with Glfw;
with Glfw.Input.Keys;
with Glfw.Input.Keys.Codes;
with Glfw.Input.Mouse;
with Glfw.Windows;
with Glfw.Windows.Clipboard;
with Glfw.Windows.Content_Scale;
with Glfw.Windows.Full_Screen;
with Glfw.Windows.Native;

with Guikit.Settings_File;
with Guikit.Settings_Panel;
with Guikit.Font_Setting;
with Guikit.Accessibility;
with Guikit.Accessibility.Session;
with Guikit.Command_Palette;
with Guikit.Display_Scale;
with Guikit.Draw;
with Guikit.Error_Log;
with Guikit.Input.Pending;
with Guikit.Layout;
with Guikit.Startup_Report;
with Guikit.Text;
with Guikit.Utf8;
with Guikit.Vulkan;

with Hostkit.Console;
with Hostkit.Fs;

with Launcher.Applications;
with Launcher.Folding;
with Launcher.Fonts;
with Launcher.Icons;
with Launcher.Messages;
with Launcher.Model;
with Launcher.Options;
with Launcher.View;
with Launcher.Window_Icon;
with Launcher_Config;

procedure Launcher.Main is
   use Ada.Strings.Unbounded;

   --  The row height and window size in window pixels; drawn at the display's
   --  scale (Guikit.Display_Scale), so a 200% display gets 52-pixel rows
   --  with text made at that size, not 26-pixel ones stretched.
   Base_Line_Height : constant Positive := 26;
   Base_Width       : constant Positive := 900;
   Base_Height      : constant Positive := 560;

   --  The scale drawn at, and the row height at it (framebuffer pixels).
   Scale       : Float := 1.0;
   Line_Height : Positive := Base_Line_Height;
   --  The size the icons are being decoded at (Guikit.Command_Palette.Icon_Size).
   Icons_Size  : Positive := 1;

   --  The window keeps its input in one ordered queue (Guikit.Input.Pending),
   --  which the main loop drains once per frame; its callbacks guard against
   --  an exception unwinding into GLFW's C code, and drop a left press that
   --  bounces. Its dirty flag starts set so the first frame draws, and the
   --  loop redraws only when it is set (or on resize), so an idle launcher
   --  stops re-presenting the same frame.
   --
   --  It also notes when it loses the keyboard after having had it: a
   --  launcher is dismissed by clicking elsewhere, as by Escape.
   type Launcher_Window is new Guikit.Input.Pending.Pending_Window with record
      Had_Focus  : Boolean := False;
      Lost_Focus : Boolean := False;
      --  Where the window was before F11 made it full screen.
      Windowed   : Glfw.Windows.Full_Screen.Windowed_Place;
   end record;

   overriding procedure Focus_Changed (Object : not null access Launcher_Window; Focused : Boolean);

   --  Draw the window when the window system asks for it. A resize by
   --  dragging runs inside the wait for events on Windows and macOS, so the
   --  loop draws nothing until the drag ends and the system stretches the
   --  last frame meanwhile; drawing here keeps the content at its size.
   overriding procedure Refresh (Object : not null access Launcher_Window);

   overriding procedure Focus_Changed (Object : not null access Launcher_Window; Focused : Boolean) is
   begin
      if Focused then
         Object.Had_Focus := True;
      elsif Object.Had_Focus then
         Object.Lost_Focus := True;
      end if;
   end Focus_Changed;

   type Window_Access is access all Launcher_Window;

   function As_Window (Handle : Window_Access) return Glfw.Windows.Window_Reference is
     (Glfw.Windows.Window_Reference (Handle));

   Handle       : constant Window_Access := new Launcher_Window;
   Vulkan       : Guikit.Vulkan.Vulkan_Renderer;
   Text         : Guikit.Text.Renderer;
   M            : Launcher.Model.State;
   Palette      : Guikit.Command_Palette.Palette;
   Ignore_Ts    : Guikit.Draw.Text_Render_Status;
   --  Track the framebuffer size so a resize (not delivered through the input
   --  callbacks) still forces a redraw under the dirty gate.
   Last_Frame_W : Glfw.Size := 0;
   Last_Frame_H : Glfw.Size := 0;
   pragma Unreferenced (Ignore_Ts);

   --  Present-grace window: keep drawing every frame for a short spell after the
   --  last change (input or resize) instead of stopping the instant the dirty
   --  flag clears. Presenting every frame keeps us on the compositor's frame
   --  clock, which paces input at the display rate; once we stop, the first
   --  interaction after an idle gap stalls. ~24 frames is ~0.4s at 60fps; normal
   --  typing refills it, and a truly idle launcher still drops to no presenting.
   Present_Grace_Frames : constant := 24;
   Present_Grace : Natural := 0;

   --  What the input asked for, carried from draining it to acting on it
   --  after the frame is drawn.
   Pending_Escape : Boolean := False;
   Pending_Enter  : Boolean := False;
   Pending_Click  : Boolean := False;
   --  Whether the loop is inside its wait for events: the only time
   --  Refresh may draw.
   Waiting        : Boolean := False;
   Click_X        : Integer := -1;
   Click_Y        : Integer := -1;

   --  The content scale, read again only when the window system reports a
   --  change (Glfw.Windows.Content_Scale.Changes).
   Content_Scale      : Float := 1.0;
   Scale_Changes_Seen : Natural := Natural'Last;

   --  The palette's configuration, its row height and its title following
   --  the scale and the last launch: a failed one is said in the title row
   --  until the next key.
   Showing_Failure : Boolean := False;
   Failure_Text    : Unbounded_String;

   --  The settings window: Ctrl+comma shows it in the launcher's window in
   --  place of the list (a second window would take the focus, and a
   --  launcher goes away when it loses it), Escape goes back.
   --  The font chosen ("" for automatic), kept with Guikit.Settings_File.
   Font_Choice   : Unbounded_String :=
     To_Unbounded_String (Guikit.Settings_File.Value ("launcher", Guikit.Font_Setting.Key));
   Settings_Open : Boolean := False;
   Panel         : Guikit.Settings_Panel.Panel;

   --  Fill the settings panel from Settings, keeping its focus.
   procedure Fill_Settings_Panel is
      Fields : Guikit.Settings_Panel.Field_Vectors.Vector;
   begin
      Guikit.Settings_Panel.Set_Configuration
        (Panel,
         (Line_Height     => Line_Height,
          Title           => To_Unbounded_String (Launcher.Messages.Text ("settings.title")),
          Status          => To_Unbounded_String (""),
          Status_Is_Error => False,
          Switch_Tooltip  => To_Unbounded_String (""),
          Close_Label     => To_Unbounded_String (Launcher.Messages.Text ("settings.close")),
          Bare            => False));
      Fields.Append
        (Guikit.Settings_Panel.Field'
           (Key    => To_Unbounded_String ("appearance"),
            Label  => To_Unbounded_String (Launcher.Messages.Text ("settings.section.appearance")),
            Kind   => Guikit.Settings_Panel.Section,
            others => <>));
      Fields.Append
        (Guikit.Font_Setting.Field
           (Chosen    => To_String (Font_Choice),
            Label     => Launcher.Messages.Text ("settings.font"),
            Automatic => Launcher.Messages.Text ("settings.font.automatic"),
            Help      => Launcher.Messages.Text ("settings.help.font")));
      declare
         Focus : constant String := Guikit.Settings_Panel.Focused_Key (Panel);
      begin
         Guikit.Settings_Panel.Set_Fields (Panel, Fields);
         for Step in 1 .. Natural (Fields.Length) loop
            exit when Focus = "" or else Guikit.Settings_Panel.Focused_Key (Panel) = Focus;
            Guikit.Settings_Panel.Move_Focus (Panel, 1);
         end loop;
      end;
   end Fill_Settings_Panel;

   procedure Configure (Pal : in out Guikit.Command_Palette.Palette; Title : String := "") is
   begin
      Launcher.View.Configure (Pal, Line_Height, Title);
   end Configure;

   --  The launcher's one window, as the screen reader knows it
   --  (Guikit.Accessibility.Session).
   Window_Id : constant Guikit.Accessibility.Window_Id := 1;

   --  One pass of the screen reader's side of the main loop: answer its
   --  queries, say whether the window has the keyboard, and carry out what
   --  it asked as the click it stands for -- highlighting a row, or
   --  starting its application as Enter does (Pending_Enter).
   procedure Serve_Screen_Reader (Win : Window_Access; Pal : in out Guikit.Command_Palette.Palette);

   --  Load the fonts at Line_Height. False when there is no font to draw
   --  text with.
   function Load_Fonts (Txt : in out Guikit.Text.Renderer) return Boolean is
      Primary : constant String :=
        Guikit.Font_Setting.Font_For (To_String (Font_Choice), Launcher.Fonts.Primary);
   begin
      if Primary = "" then
         return False;
      end if;
      Ignore_Ts :=
        Guikit.Text.Initialize
          (Txt, Primary, Launcher.Fonts.Fallbacks,
           --  Sized from the line height, as files does: the font at four
           --  fifths of it, the cell at the advance guikit's widgets measure
           --  labels and carets with.
           Pixel_Size   => Line_Height * 4 / 5,
           Cell_Width   => Guikit.Layout.Caret_Advance_Width (Line_Height),
           Cell_Height  => Line_Height,
           Atlas_Width  => 1024,
           Atlas_Height => 1024);
      return True;
   end Load_Fonts;

   --  Follow the display's scale: on a change the rows, the fonts and the
   --  palette are made again at the new size. True when anything changed.
   function Follow_Scale
     (Win : Window_Access;
      Txt : in out Guikit.Text.Renderer;
      Pal : in out Guikit.Command_Palette.Palette)
      return Boolean
   is
      Window_W, Window_H : Glfw.Size;
      Frame_W,  Frame_H  : Glfw.Size;
   begin
      if Glfw.Windows.Content_Scale.Changes /= Scale_Changes_Seen then
         declare
            X_Scale, Y_Scale : Float;
         begin
            Scale_Changes_Seen := Glfw.Windows.Content_Scale.Changes;
            Glfw.Windows.Content_Scale.Get (As_Window (Win), X_Scale, Y_Scale);
            Content_Scale := Float'Max (X_Scale, Y_Scale);
         end;
      end if;
      Glfw.Windows.Get_Size (As_Window (Win), Window_W, Window_H);
      Glfw.Windows.Get_Framebuffer_Size (As_Window (Win), Frame_W, Frame_H);
      declare
         New_Scale : constant Float :=
           Guikit.Display_Scale.Display_Scale (Natural (Frame_W), Natural (Window_W), Content_Scale, Scale);
      begin
         if New_Scale = Scale then
            return False;
         end if;
         Scale := New_Scale;
         Line_Height := Guikit.Display_Scale.Scaled (Base_Line_Height, Scale);
         if Load_Fonts (Txt) then
            null;  --  the fonts were there at start, and are again
         end if;
         Configure (Pal, Title => (if Showing_Failure then To_String (Failure_Text) else ""));
         return True;
      end;
   end Follow_Scale;

   --  A pointer position in framebuffer pixels, which the frame is drawn in:
   --  GLFW reports window pixels, fewer where the framebuffer is larger.
   function To_Frame (Win : Window_Access; Coordinate : Integer) return Integer is
      Window_W, Window_H : Glfw.Size;
      Frame_W,  Frame_H  : Glfw.Size;
   begin
      Glfw.Windows.Get_Size (As_Window (Win), Window_W, Window_H);
      Glfw.Windows.Get_Framebuffer_Size (As_Window (Win), Frame_W, Frame_H);
      return Integer
        (Float (Coordinate) * Guikit.Display_Scale.Pixel_Ratio (Natural (Frame_W), Natural (Window_W), 1.0));
   end To_Frame;

   --  The next key or character takes a failed launch's message away.
   --  Carry out the settings panel's change: saved at once, and a new font
   --  loaded, so the window shows it straight away.
   procedure Apply_Settings_Change is
      use type Guikit.Settings_Panel.Change_Kind;
      Change : constant Guikit.Settings_Panel.Change := Guikit.Settings_Panel.Take_Change (Panel);
      Loaded : Boolean;
   begin
      if Change.Kind /= Guikit.Settings_Panel.Value_Changed then
         return;
      end if;
      if To_String (Change.Key) = Guikit.Font_Setting.Key then
         Font_Choice := Change.Value;
         Guikit.Settings_File.Set ("launcher", Guikit.Font_Setting.Key, To_String (Font_Choice));
         Loaded := Load_Fonts (Text);
         pragma Unreferenced (Loaded);
      end if;
      Fill_Settings_Panel;
   end Apply_Settings_Change;

   procedure Clear_Failure is
   begin
      if Showing_Failure then
         Showing_Failure := False;
         Configure (Palette);
      end if;
   end Clear_Failure;

   procedure Serve_Screen_Reader (Win : Window_Access; Pal : in out Guikit.Command_Palette.Palette) is
      use type Launcher.View.Request_Outcome;
      Window : Guikit.Accessibility.Window_Id;
      Item   : A11y.Hosts.Request;
   begin
      Guikit.Accessibility.Session.Service;
      Guikit.Accessibility.Session.Set_Active
        (if Glfw.Windows.Focused (As_Window (Win)) then Window_Id else Guikit.Accessibility.No_Window);
      while Guikit.Accessibility.Session.Next_Request (Window, Item) loop
         if Settings_Open then
            if Guikit.Settings_Panel.Click
              (Panel, Guikit.Accessibility.Centre_X (Item), Guikit.Accessibility.Centre_Y (Item))
            then
               Apply_Settings_Change;
               Win.Mark_Dirty;
            end if;
         else
            declare
               Outcome : constant Launcher.View.Request_Outcome := Launcher.View.Perform (Pal, Item);
            begin
               if Outcome /= Launcher.View.No_Outcome then
                  Win.Mark_Dirty;
               end if;
               if Outcome = Launcher.View.Launch then
                  Pending_Enter := True;
               end if;
            end;
         end if;
      end loop;
   end Serve_Screen_Reader;

   --  Render one frame: bring the swapchain up, build and submit the palette,
   --  and present. The component owns the row layout (for click hit-testing).
   procedure Draw_Frame
     (Win : Window_Access;
      Vk  : in out Guikit.Vulkan.Vulkan_Renderer;
      Txt : in out Guikit.Text.Renderer;
      Pal : in out Guikit.Command_Palette.Palette)
   is
      Frame_W, Frame_H : Glfw.Size;
   begin
      Glfw.Windows.Get_Framebuffer_Size (As_Window (Win), Frame_W, Frame_H);
      Guikit.Vulkan.Ensure_Ready (Vk, As_Window (Win), Natural (Frame_W), Natural (Frame_H));
      if not Guikit.Vulkan.Swapchain_Ready (Vk) then
         Guikit.Startup_Report.Frame (Vk, Guikit.Vulkan.Diagnostics (Vk).Last_Status);
         return;
      end if;

      declare
         Rects  : Guikit.Draw.Rectangle_Command_Vectors.Vector;
         Texts  : Guikit.Draw.Text_Command_Vectors.Vector;
         Icons  : Guikit.Draw.Icon_Command_Vectors.Vector;
         Nodes  : Guikit.Draw.Accessibility_Node_Vectors.Vector;
         No_Tri        : Guikit.Draw.Triangle_Command_Vectors.Vector;
         No_Overlay    : Guikit.Draw.Rectangle_Command_Vectors.Vector;
         No_Overlay_Tx : Guikit.Draw.Text_Command_Vectors.Vector;
         Metrics : constant Guikit.Draw.Layout_Metrics :=
           (Width => Natural (Frame_W), Height => Natural (Frame_H), Line_Height => Line_Height, others => 0);
         Glyphs  : Guikit.Draw.Text_Render_Result;
         Batch   : Guikit.Vulkan.Submission_Batch;
      begin
         if Settings_Open then
            Guikit.Settings_Panel.Build_Frame
              (P             => Panel,
               Region_X      => 0,
               Region_Y      => 0,
               Region_Width  => Natural (Frame_W),
               Region_Height => Natural (Frame_H),
               Clip_Width    => Natural (Frame_W),
               Clip_Height   => Natural (Frame_H),
               Focused       => True,
               Hover_X       => To_Frame (Win, Win.Mouse_X),
               Hover_Y       => To_Frame (Win, Win.Mouse_Y),
               Rectangles    => Rects,
               Text          => Texts,
               Accessibility => Nodes);
         else
            Guikit.Command_Palette.Build_Frame
              (P             => Pal,
               Region_X      => 0,
               Region_Y      => 0,
               Region_Width  => Natural (Frame_W),
               Region_Height => Natural (Frame_H),
               Clip_Width    => Natural (Frame_W),
               Clip_Height   => Natural (Frame_H),
               Focused       => True,
               Hover_X       => To_Frame (Win, Win.Mouse_X),
               Hover_Y       => To_Frame (Win, Win.Mouse_Y),
               Rectangles    => Rects,
               Text          => Texts,
               Icons         => Icons,
               Accessibility => Nodes);
         end if;
         --  What the frame shows, for the screen reader: the palette's own
         --  nodes (Launcher.View says which).
         Guikit.Accessibility.Session.Publish (Window_Id, Nodes);
         Glyphs := Guikit.Text.Build_Glyphs (Txt, Texts, No_Overlay_Tx);
         Batch  :=
           Guikit.Vulkan.Build_Submission
             (Rects, No_Tri, Icons, No_Overlay, Metrics, Guikit.Draw.Theme_Dark, Glyphs);
         Guikit.Startup_Report.Frame
           (Vk, Guikit.Vulkan.Present_Frame (Vk, Batch, Natural (Frame_W), Natural (Frame_H)));
      end;
   end Draw_Frame;

   --  Headless render check: enable framebuffer readback, render a few frames of
   --  the full app list, and confirm the window, search box and results region
   --  each hold ink. Returns True when the frame rendered as expected.
   overriding procedure Refresh (Object : not null access Launcher_Window) is
      pragma Unreferenced (Object);
   begin
      if not Waiting then
         return;
      end if;
      --  Not re-entered: drawing may itself pump the window system.
      Waiting := False;
      Draw_Frame (Handle, Vulkan, Text, Palette);
      Waiting := True;
   exception
      when others =>
         Waiting := True;
   end Refresh;

   function Smoke_Passes
     (Win : Window_Access;
      Vk  : in out Guikit.Vulkan.Vulkan_Renderer;
      Txt : in out Guikit.Text.Renderer;
      Pal : in out Guikit.Command_Palette.Palette)
      return Boolean
   is
      Frame_W, Frame_H : Glfw.Size;
   begin
      Guikit.Vulkan.Set_Readback_Enabled (Vk, True);
      for I in 1 .. 6 loop
         Draw_Frame (Win, Vk, Txt, Pal);
      end loop;

      Glfw.Windows.Get_Framebuffer_Size (As_Window (Win), Frame_W, Frame_H);
      declare
         FW : constant Natural := Natural (Frame_W);
         FH : constant Natural := Natural (Frame_H);
         Overall : constant Boolean :=
           Guikit.Vulkan.Readback_Region_Has_Ink (Vk, 0, 0, FW, FH, 0.003);
         Search  : constant Boolean :=
           Guikit.Vulkan.Readback_Region_Has_Ink (Vk, 0, FH / 40, FW, FH / 8, 0.001);
         Results : constant Boolean :=
           Guikit.Vulkan.Readback_Region_Has_Ink (Vk, 0, FH / 4, FW, FH / 2, 0.001);
         --  Left icon gutter over the results: ink here means app icons drew.
         --  Required only when some application has an icon to draw: every
         --  host gives icons (themes on Linux, the shell's on Windows and
         --  macOS), but a fixture may hold none. Have_Icon is printed, so CI
         --  can require it where the host has applications with icons.
         Icon_Ink : constant Float :=
           Guikit.Vulkan.Readback_Region_Ink_Fraction (Vk, 2, FH / 4, 48, FH / 2);
         Have_Icon : constant Boolean := (for some Icon of M.Icons => Icon.Width > 0);
         Icons_Ok : constant Boolean := Icon_Ink > 0.001 or else not Have_Icon;
         --  Right edge below the search box: ink means the scrollbar's thumb
         --  (its track is the panel's own colour). The whole height is read,
         --  since a list at its top has its thumb at the top. Required when
         --  the applications' rows are taller than the whole window, so they
         --  must overflow the visible rows and a thumb must be present.
         Scroll_Ink : constant Float :=
           Guikit.Vulkan.Readback_Region_Ink_Fraction
             (Vk, (if FW > 14 then FW - 14 else 0), FH / 8, 14, FH - FH / 8);
         Overflows  : constant Boolean := Natural (M.Apps.Length) * Line_Height > FH;
         Scroll_Ok  : Boolean;
      begin
         Scroll_Ok := Scroll_Ink > 0.0005 or else not Overflows;
         Ada.Text_IO.Put_Line
           ("launcher smoke: overall=" & Boolean'Image (Overall)
            & " search=" & Boolean'Image (Search)
            & " results=" & Boolean'Image (Results)
            & " icons=" & Boolean'Image (Icons_Ok)
            --  Whether any application had an icon to draw: without one the
            --  icon check passes vacuously, and CI says where it must not.
            & " have_icon=" & Boolean'Image (Have_Icon)
            & " scrollbar=" & Boolean'Image (Scroll_Ok)
            & " (gutter" & Float'Image (Icon_Ink)
            & " scroll" & Float'Image (Scroll_Ink) & ")");
         return Overall and then Search and then Results and then Icons_Ok and then Scroll_Ok;
      end;
   end Smoke_Passes;

   Options : constant Launcher.Options.Parsed := Launcher.Options.Parse (Launcher.Options.Command_Line);

   use type Launcher.Options.Mode;

begin
   --  On Windows the launcher is linked for the GUI subsystem, so no console
   --  window opens beside it; this gives --help, --list and errors the console
   --  of the shell it was run from, when there is one.
   Hostkit.Console.Attach_To_Parent_Console;
   --  Started from a menu, standard error goes nowhere on Windows and macOS:
   --  what goes wrong is also written to the host's log folder, as
   --  launcher/launcher.log (made only when there is something to say).
   Guikit.Error_Log.Open (Hostkit.Fs.Log_Directory, "launcher");
   Launcher.Folding.Locate_Data;
   case Options.What is
      when Launcher.Options.Help =>
         Ada.Text_IO.Put_Line (Launcher.Messages.Text ("cli.usage"));
         Ada.Text_IO.Put_Line (Launcher.Messages.Text ("cli.help.intro"));
         Ada.Text_IO.Put_Line ("  " & Launcher.Messages.Text ("cli.help.list"));
         Ada.Text_IO.Put_Line ("  " & Launcher.Messages.Text ("cli.help.smoke"));
         Ada.Text_IO.Put_Line ("  " & Launcher.Messages.Text ("cli.help.help"));
         Ada.Text_IO.Put_Line ("  " & Launcher.Messages.Text ("cli.help.version"));
         return;
      when Launcher.Options.Version =>
         Ada.Text_IO.Put_Line ("launcher " & Launcher_Config.Crate_Version);
         return;
      when Launcher.Options.Invalid =>
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            Launcher.Messages.Text ("cli.unknown", "option", To_String (Options.Offending)));
         Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, Launcher.Messages.Text ("cli.hint"));
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
         return;
      when Launcher.Options.Run | Launcher.Options.List | Launcher.Options.Smoke =>
         null;
   end case;

   Launcher.Model.Load (M);
   Guikit.Startup_Report.Mark ("applications found");

   --  Headless diagnostic: print the discovered applications (with icon status)
   --  and exit.
   if Options.What = Launcher.Options.List then
      declare
         With_Icon : Natural := 0;
         Changed   : Boolean;
      begin
         --  Every icon, before printing: the listing reports which were found.
         Launcher.Model.Start_Icon_Loading (M, Guikit.Command_Palette.Icon_Size (Line_Height));
         Launcher.Icons.Wait_Until_Loaded;
         Launcher.Model.Take_Loaded_Icons (M, Palette, Changed);
         for I in M.Apps.First_Index .. M.Apps.Last_Index loop
            declare
               Icon_W : constant Natural := M.Icons.Element (I).Width;
               Tag    : constant String :=
                 (if Icon_W > 0 then "  [icon]" else "  [no icon]");
            begin
               if Icon_W > 0 then
                  With_Icon := With_Icon + 1;
               end if;
               Ada.Text_IO.Put_Line
                 (To_String (M.Apps.Element (I).Name) & "  ::  "
                  & To_String (M.Apps.Element (I).Exec) & Tag);
            end;
         end loop;
         Ada.Text_IO.Put_Line
           (Natural'Image (With_Icon) & " of" & Natural'Image (Natural (M.Apps.Length))
            & " applications have an icon");
      end;
      return;
   end if;

   --  Load the fonts.
   if not Load_Fonts (Text) then
      --  Nothing to draw text with: say so, and fail, rather than vanish --
      --  a --smoke run that exits 0 here would pass without rendering.
      Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, Launcher.Messages.Text ("error.no_font"));
      Guikit.Error_Log.Write (Launcher.Messages.Text ("log.no_font"));
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      return;
   end if;

   Guikit.Startup_Report.Mark ("fonts loaded");

   --  Configure the palette and load the application commands. The search
   --  folds case in every script, as files' does.
   Configure (Palette);
   Guikit.Command_Palette.Set_Folding (Palette, Launcher.Folding.Fold);
   Guikit.Command_Palette.Set_Commands (Palette, Launcher.Model.Commands (M));

   --  Create the window.
   Glfw.Init;
   Guikit.Vulkan.Configure_Window_Hints;
   Glfw.Windows.Init (As_Window (Handle), Glfw.Size (Base_Width), Glfw.Size (Base_Height), "launcher");
   Launcher.Window_Icon.Set (As_Window (Handle));
   Glfw.Windows.Content_Scale.Watch (As_Window (Handle));
   --  On a scaled display whose framebuffer is the window's size (Windows,
   --  X11 at 150%) the window is made larger by that scale, so the rows,
   --  drawn larger, still fit as many; where the framebuffer is larger
   --  (macOS, Wayland) the window system has scaled it already.
   declare
      X_Scale, Y_Scale : Float;
      Window_W, Window_H : Glfw.Size;
      Frame_W,  Frame_H  : Glfw.Size;
   begin
      Glfw.Windows.Content_Scale.Get (As_Window (Handle), X_Scale, Y_Scale);
      Glfw.Windows.Get_Size (As_Window (Handle), Window_W, Window_H);
      Glfw.Windows.Get_Framebuffer_Size (As_Window (Handle), Frame_W, Frame_H);
      if Float'Max (X_Scale, Y_Scale) > 1.0 and then Natural (Frame_W) <= Natural (Window_W) then
         Glfw.Windows.Set_Size
           (As_Window (Handle),
            Glfw.Size (Guikit.Display_Scale.Scaled (Base_Width, Float'Max (X_Scale, Y_Scale))),
            Glfw.Size (Guikit.Display_Scale.Scaled (Base_Height, Float'Max (X_Scale, Y_Scale))));
      end if;
   end;
   if Follow_Scale (Handle, Text, Palette) then
      null;  --  the first frame is drawn at it in any case
   end if;

   --  The icons load in the background from here on -- while the Vulkan
   --  device comes up, and after -- and the main loop puts each in its row as
   --  it arrives, so the list is shown without waiting for them. They are
   --  decoded at the size the rows draw them at the display's scale, known
   --  only once the window is open, so that a 150% display does not stretch
   --  icons decoded for 100%.
   Icons_Size := Guikit.Command_Palette.Icon_Size (Line_Height);
   Launcher.Model.Start_Icon_Loading (M, Icons_Size);
   Glfw.Windows.Enable_Callback (As_Window (Handle), Glfw.Windows.Callbacks.Focus);
   Glfw.Windows.Enable_Callback (As_Window (Handle), Glfw.Windows.Callbacks.Refresh);
   Glfw.Windows.Enable_Callback (As_Window (Handle), Glfw.Windows.Callbacks.Char);
   Glfw.Windows.Enable_Callback (As_Window (Handle), Glfw.Windows.Callbacks.Key);
   Glfw.Windows.Enable_Callback (As_Window (Handle), Glfw.Windows.Callbacks.Mouse_Button);
   Glfw.Windows.Enable_Callback (As_Window (Handle), Glfw.Windows.Callbacks.Mouse_Position);
   Glfw.Windows.Enable_Callback (As_Window (Handle), Glfw.Windows.Callbacks.Mouse_Scroll);
   --  Leaving the window clears the hover (Guikit.Input.Pending.Mouse_Entered).
   Glfw.Windows.Enable_Callback (As_Window (Handle), Glfw.Windows.Callbacks.Mouse_Enter);
   Glfw.Windows.Show (As_Window (Handle));
   Guikit.Startup_Report.Mark ("window shown");

   --  The screen reader's session, answered at the window itself where the
   --  host looks there; the first frame's tree registers the launcher.
   Guikit.Accessibility.Session.Start;
   Guikit.Accessibility.Session.Attach_Window (Window_Id, Glfw.Windows.Native.Handle (As_Window (Handle)));

   --  Headless render check: render a few frames and confirm the frame drew.
   if Options.What = Launcher.Options.Smoke then
      declare
         Changed : Boolean;
      begin
         --  Every icon in place first, so the icon gutter is checked against
         --  the picture the launcher settles on, not against how far the
         --  loading happened to get.
         Launcher.Icons.Wait_Until_Loaded;
         Launcher.Model.Take_Loaded_Icons (M, Palette, Changed);
      end;
      declare
         Passed : constant Boolean := Smoke_Passes (Handle, Vulkan, Text, Palette);
      begin
         --  Which GPU drew it: a host can list several, and a translated or
         --  software one draws slowly or not at all.
         Ada.Text_IO.Put_Line ("launcher smoke: device=" & Guikit.Vulkan.Device_Name (Vulkan));
         Ada.Text_IO.Put_Line ("launcher smoke: " & (if Passed then "PASS" else "FAIL"));
         if not Passed then
            Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
         end if;
      end;
      Guikit.Accessibility.Session.Stop;
      Guikit.Vulkan.Shutdown (Vulkan);
      Glfw.Shutdown;
      return;
   end if;

   --  Main loop.
   while not Glfw.Windows.Should_Close (As_Window (Handle)) loop
      --  Launcher is fully event-driven: no animation, no background task, and
      --  GLFW delivers key auto-repeat as events. The Dirty gate below already
      --  skips the build/submit/present path for unchanged frames, so idle CPU
      --  stays near zero. Wait only a frame's worth so input is always handled
      --  promptly -- a long block let keystrokes lag when the event did not wake
      --  Wait_For_Events immediately (once we stop presenting, the compositor
      --  stops waking us, so the block was real).
      Waiting := True;
      Guikit.Vulkan.Wait_For_Events (0.016);
      Guikit.Vulkan.Poll_Events;
      Waiting := False;
      Serve_Screen_Reader (Handle, Palette);

      --  The input in the order it came: a Backspace typed between two
      --  letters deletes the first of them, not the second.
      declare
         use type Glfw.Input.Keys.Key;
         use type Glfw.Input.Mouse.Button;
         Item  : Guikit.Input.Pending.Event;
         Taken : Boolean;
      begin
         loop
            Handle.Take (Item, Taken);
            exit when not Taken;
            case Item.Kind is
               when Guikit.Input.Pending.Character_Input =>
                  if Settings_Open then
                     --  A letter for the font list, when it is open.
                     Guikit.Settings_Panel.Type_Text (Panel, Guikit.Utf8.Encode (Item.Code));
                     Handle.Mark_Dirty;
                  else
                     Clear_Failure;
                     Guikit.Command_Palette.Insert (Palette, Guikit.Utf8.Encode (Item.Code));
                  end if;
               when Guikit.Input.Pending.Key_Input =>
                  Clear_Failure;
                  declare
                     use type Guikit.Input.Key_Code;
                     use type Guikit.Input.Modifier_Set;
                     Key       : constant Guikit.Input.Key_Code := Glfw.Input.Keys.Codes.To_Key_Code (Item.Key);
                     Modifiers : constant Guikit.Input.Modifier_Set :=
                       Glfw.Input.Keys.Codes.To_Modifiers (Item.Modifiers);
                     Shift_Only : constant Guikit.Input.Modifier_Set :=
                       [Guikit.Input.Shift_Key => True, others => False];
                  begin
                     if Key = Guikit.Input.Key_F11 and then Modifiers = Guikit.Input.No_Modifiers then
                        --  F11 shows the window over the whole screen, and again brings it back.
                        if not Item.Repeat then
                           if Glfw.Windows.Full_Screen.Is_Full_Screen (As_Window (Handle)) then
                              Glfw.Windows.Full_Screen.Leave (As_Window (Handle), Handle.Windowed);
                           else
                              Glfw.Windows.Full_Screen.Enter (As_Window (Handle), Handle.Windowed);
                           end if;
                        end if;
                     elsif Key = Guikit.Input.Key_Comma and then Guikit.Input.Control_Only (Modifiers) then
                        --  Ctrl+comma shows the settings, and again the list.
                        Settings_Open := not Settings_Open;
                        if Settings_Open then
                           Fill_Settings_Panel;
                        end if;
                        Handle.Mark_Dirty;
                     elsif Settings_Open then
                        if Item.Key = Glfw.Input.Keys.Escape
                          and then not Guikit.Settings_Panel.List_Is_Open (Panel)
                        then
                           Settings_Open := False;
                        elsif Guikit.Settings_Panel.Handle_Key (Panel, Key, Modifiers) then
                           Apply_Settings_Change;
                        end if;
                        Handle.Mark_Dirty;
                     elsif Item.Key = Glfw.Input.Keys.Escape then
                        Pending_Escape := True;
                     elsif Item.Key = Glfw.Input.Keys.Enter or else Item.Key = Glfw.Input.Keys.Numpad_Enter then
                        Pending_Enter := True;
                     elsif (Key = Guikit.Input.Key_V and then Guikit.Input.Control_Only (Modifiers))
                       or else (Key = Guikit.Input.Key_Insert and then Modifiers = Shift_Only)
                     then
                        Guikit.Command_Palette.Paste (Palette, Glfw.Windows.Clipboard.Get (As_Window (Handle)));
                     elsif Guikit.Command_Palette.Handle_Key (Palette, Key, Modifiers) then
                        null;  --  the palette's own: a move or a deletion
                     end if;
                  end;
               when Guikit.Input.Pending.Button_Input =>
                  --  Hit-tested after the frame is drawn, against its rows,
                  --  where the button went down.
                  if Item.Button = Glfw.Input.Mouse.Left_Button and then Item.Pressed then
                     Pending_Click := True;
                     Click_X := To_Frame (Handle, Integer (Glfw.Input.Mouse.Coordinate'Truncation (Item.X)));
                     Click_Y := To_Frame (Handle, Integer (Glfw.Input.Mouse.Coordinate'Truncation (Item.Y)));
                  end if;
               when Guikit.Input.Pending.Scroll_Input =>
                  --  Wheel: scroll up moves the selection up, down moves it down.
                  if Settings_Open then
                     Guikit.Settings_Panel.Scroll (Panel, -Item.Notches);
                     Handle.Mark_Dirty;
                  else
                     Guikit.Command_Palette.Move_Selection (Palette, -Item.Notches);
                  end if;
            end case;
         end loop;
      end;
      exit when Pending_Escape;
      --  Dismissed by clicking elsewhere, as by Escape.
      exit when Handle.Lost_Focus;

      if Follow_Scale (Handle, Text, Palette) then
         Handle.Mark_Dirty;
         if Settings_Open then
            Fill_Settings_Panel;
         end if;
         --  Moved to a display of a larger scale: the icons are decoded
         --  again at the size its rows draw them at. A smaller one only
         --  scales them down.
         if Guikit.Command_Palette.Icon_Size (Line_Height) > Icons_Size then
            Icons_Size := Guikit.Command_Palette.Icon_Size (Line_Height);
            Launcher.Model.Start_Icon_Loading (M, Icons_Size);
         end if;
      end if;

      --  Icons decoded since the last frame go into their rows.
      declare
         Changed : Boolean;
      begin
         Launcher.Model.Take_Loaded_Icons (M, Palette, Changed);
         if Changed then
            Handle.Mark_Dirty;
         end if;
      end;

      declare
         App : Launcher.Applications.Application;
         Frame_W, Frame_H : Glfw.Size;
      begin
         --  A resize is not delivered through the input callbacks, so detect it
         --  here and mark dirty; otherwise the resized window would not repaint.
         Glfw.Windows.Get_Framebuffer_Size (As_Window (Handle), Frame_W, Frame_H);
         if Natural (Frame_W) /= Natural (Last_Frame_W)
           or else Natural (Frame_H) /= Natural (Last_Frame_H)
         then
            Handle.Mark_Dirty;
            Last_Frame_W := Frame_W;
            Last_Frame_H := Frame_H;
         end if;

         --  A change opens the grace window; we then keep presenting every frame
         --  through it (see Present_Grace_Frames) so input stays paced to the
         --  display, and only stop once genuinely idle. The Readback_Enabled arm
         --  keeps the (separate) smoke loop presenting.
         if Handle.Dirty then
            Present_Grace := Present_Grace_Frames;
            Handle.Clear_Dirty;
         end if;
         if Present_Grace > 0 or else Guikit.Vulkan.Readback_Enabled (Vulkan) then
            Draw_Frame (Handle, Vulkan, Text, Palette);
            if Present_Grace > 0 then
               Present_Grace := Present_Grace - 1;
            end if;
         end if;

         if Pending_Click then
            Pending_Click := False;
            if Settings_Open then
               declare
                  Close : constant Guikit.Layout.Close_Button_Layout :=
                    Guikit.Layout.Panel_Close_Button (0, 0, Natural (Frame_W), Natural (Frame_H), Line_Height);
               begin
                  if Close.Visible and then not Guikit.Settings_Panel.List_Is_Open (Panel)
                    and then Click_X in Close.X .. Close.X + Close.Width
                    and then Click_Y in Close.Y .. Close.Y + Close.Height
                  then
                     Settings_Open := False;
                  elsif Guikit.Settings_Panel.Click (Panel, Click_X, Click_Y) then
                     Apply_Settings_Change;
                  end if;
               end;
               Handle.Mark_Dirty;
            elsif Guikit.Command_Palette.Click (Palette, Click_X, Click_Y) then
               Pending_Enter := True;
            end if;
         end if;

         if Pending_Enter then
            Pending_Enter := False;
            if Launcher.Model.Application_For
                 (M, Guikit.Command_Palette.Selected_Id (Palette), App)
            then
               --  Counted only once it has started: a launch that failed is not
               --  a use, and must not float the application up.
               if Launcher.Applications.Launch (App) then
                  Launcher.Model.Record_Launch (M, App);
                  exit;
               end if;
               --  Said where it was asked for, in the window, and on standard
               --  error for whoever started the launcher from a terminal.
               declare
                  Failure : constant String :=
                    Launcher.Messages.Text ("launch.failed", "app", To_String (App.Name));
               begin
                  Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "launcher: " & Failure);
                  Guikit.Error_Log.Write (Failure & " (" & To_String (App.Exec) & ")");
                  Configure (Palette, Title => Failure);
                  Showing_Failure := True;
                  Failure_Text    := To_Unbounded_String (Failure);
                  Handle.Mark_Dirty;
               end;
            end if;
         end if;
      end;
   end loop;

   --  An application launched or the launcher dismissed: icons nobody will
   --  see are not decoded.
   Launcher.Icons.Stop_Loading;
   Guikit.Accessibility.Session.Forget (Window_Id);
   Guikit.Accessibility.Session.Stop;
   Guikit.Vulkan.Shutdown (Vulkan);
   Glfw.Shutdown;
exception
   --  A crash: written to the log, where a launcher started from a menu can
   --  still be asked what happened, then raised on to end the program.
   when Error : others =>
      Guikit.Error_Log.Write_Exception (Error, Launcher.Messages.Text ("log.stopped"));
      Guikit.Accessibility.Session.Stop;
      raise;
end Launcher.Main;
