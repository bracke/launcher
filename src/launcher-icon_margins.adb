with Ada.Containers;

package body Launcher.Icon_Margins is

   --  How much of its square an icon's visible picture may fill.
   Content_Share_Numerator   : constant := 5;
   Content_Share_Denominator : constant := 6;

   function With_Margin (Picture : Imagelib.Image; Size : Positive) return Imagelib.Image is
      use type Imagelib.Byte;
      Faint  : constant Imagelib.Byte := 16;
      Limit  : constant Positive :=
        Positive'Max (1, Size * Content_Share_Numerator / Content_Share_Denominator);
      Left   : Natural := Picture.Width;
      Top    : Natural := Picture.Height;
      Right  : Natural := 0;
      Bottom : Natural := 0;
   begin
      for Y in 0 .. Picture.Height - 1 loop
         for X in 0 .. Picture.Width - 1 loop
            if Picture.Pixels.Element (4 * (Y * Picture.Width + X) + 3) > Faint then
               Left := Natural'Min (Left, X);
               Top := Natural'Min (Top, Y);
               Right := Natural'Max (Right, X + 1);
               Bottom := Natural'Max (Bottom, Y + 1);
            end if;
         end loop;
      end loop;
      if Right <= Left or else Bottom <= Top
        or else Natural'Max (Right - Left, Bottom - Top) <= Limit
      then
         return Picture;
      end if;
      declare
         Visible       : Imagelib.Image;
         Fit_W, Fit_H  : Positive;
         Result        : Imagelib.Image;
      begin
         Visible.Width := Right - Left;
         Visible.Height := Bottom - Top;
         Visible.Pixels.Set_Length (Ada.Containers.Count_Type (4 * Visible.Width * Visible.Height));
         for Y in 0 .. Visible.Height - 1 loop
            for I in 0 .. 4 * Visible.Width - 1 loop
               Visible.Pixels.Replace_Element
                 (4 * Y * Visible.Width + I,
                  Picture.Pixels.Element (4 * ((Top + Y) * Picture.Width + Left) + I));
            end loop;
         end loop;
         Imagelib.Fit (Visible.Width, Visible.Height, Limit, Fit_W, Fit_H);
         Visible := Imagelib.Scale (Visible, Fit_W, Fit_H);
         Result.Width := Size;
         Result.Height := Size;
         Result.Pixels.Set_Length (Ada.Containers.Count_Type (4 * Size * Size));
         for I in 0 .. 4 * Size * Size - 1 loop
            Result.Pixels.Replace_Element (I, 0);
         end loop;
         declare
            X0 : constant Natural := (Size - Visible.Width) / 2;
            Y0 : constant Natural := (Size - Visible.Height) / 2;
         begin
            for Y in 0 .. Visible.Height - 1 loop
               for I in 0 .. 4 * Visible.Width - 1 loop
                  Result.Pixels.Replace_Element
                    (4 * ((Y0 + Y) * Size + X0) + I, Visible.Pixels.Element (4 * Y * Visible.Width + I));
               end loop;
            end loop;
         end;
         return Result;
      end;
   end With_Margin;

end Launcher.Icon_Margins;
