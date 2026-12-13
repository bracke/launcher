with Glfw.Windows;

--  The launcher's window icon, drawn from the SVG the packages install.
--  Where the window system takes the icon from elsewhere (Wayland and the
--  Linux menu entry, macOS and the .app, Windows and launcher.exe's own
--  resource) GLFW ignores it; X11 shows it.
package Launcher.Window_Icon is

   --  Give Window the launcher's icon, if its drawing is found and draws.
   --
   --  @param Window GLFW window receiving the icon.
   procedure Set (Window : not null access Glfw.Windows.Window);

end Launcher.Window_Icon;
