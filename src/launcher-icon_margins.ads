with Imagelib;

--  The margin around an icon's picture. An icon theme's application icons
--  leave about a twelfth of their square empty on each side; the icons
--  Windows' shell hands out fill it edge to edge, and drawn in the same row
--  look larger than the rest beside the same text.
package Launcher.Icon_Margins is

   --  Picture with its visible part (the pixels not nearly transparent)
   --  taking at most five sixths of a Size x Size square, centred in it. A
   --  picture that already leaves that margin is returned as it is.
   --
   --  @param Picture An RGBA picture no larger than Size x Size.
   --  @param Size The side of the square it is drawn in.
   --  @return Picture, or a Size x Size picture with its visible part inset.
   function With_Margin (Picture : Imagelib.Image; Size : Positive) return Imagelib.Image;

end Launcher.Icon_Margins;
