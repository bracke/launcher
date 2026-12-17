with Ada.Containers;
with Ada.Strings.Unbounded;

with Guikit.Error_Log;
with Launcher.Icon_Margins;
with Launcher.Messages;
with Hostkit.Fs;
with Hostkit.Shell_Icons;

with Interfaces;

with Imagelib;

package body Launcher.Icons is

   --  An icon file decoded to RGBA, fitted to Size x Size with its aspect
   --  kept, by imagelib (PNG, SVG, XPM and the rest, in Ada): an SVG drawn
   --  at that size, a raster scaled to it -- up as well as down, as an
   --  icon theme's 16-pixel PNG still fills a 48-pixel row.
   function Decode (Path : String; Size : Positive) return Loaded_Icon is
      use type Imagelib.Outcome;
      Decoded : Imagelib.Image;
      Status  : Imagelib.Outcome;
      Rgba    : Guikit.Shared_Bytes.Byte_Vectors.Vector;
   begin
      Imagelib.Decode_File (Path, Decoded, Status, Max_Side => Size, Upscale => True);
      if Status /= Imagelib.Decoded or else Decoded.Width = 0 or else Decoded.Height = 0 then
         return (Width => 0, Height => 0, Pixels => Guikit.Shared_Bytes.Empty);
      end if;
      Rgba.Set_Length (Decoded.Pixels.Length);
      for I in 0 .. Natural (Decoded.Pixels.Length) - 1 loop
         Rgba.Replace_Element (I + 1, Interfaces.Unsigned_8 (Decoded.Pixels.Element (I)));
      end loop;
      return (Width => Decoded.Width, Height => Decoded.Height, Pixels => Guikit.Shared_Bytes.To_Shared (Rgba));
   end Decode;

   --  The icon the host's shell shows for File, fitted to Size x Size with
   --  its aspect kept, its picture inset by the margin theme icons have
   --  (Launcher.Icon_Margins).
   function Shell_Icon (File : String; Size : Positive) return Loaded_Icon is
      Width, Height : Natural;
      Pixels        : Hostkit.Shell_Icons.Byte_Vectors.Vector;
      Picture       : Imagelib.Image;
      Fit_W, Fit_H  : Positive;
      Rgba          : Guikit.Shared_Bytes.Byte_Vectors.Vector;
   begin
      Hostkit.Shell_Icons.Icon_Of (File, Size, Width, Height, Pixels);
      if Width = 0 or else Height = 0 then
         return (Width => 0, Height => 0, Pixels => Guikit.Shared_Bytes.Empty);
      end if;
      Picture.Width := Width;
      Picture.Height := Height;
      Picture.Pixels.Set_Length (Pixels.Length);
      for I in 0 .. Natural (Pixels.Length) - 1 loop
         Picture.Pixels.Replace_Element (I, Imagelib.Byte (Pixels.Element (I)));
      end loop;
      Imagelib.Fit (Width, Height, Size, Fit_W, Fit_H);
      Picture := Launcher.Icon_Margins.With_Margin (Imagelib.Scale (Picture, Fit_W, Fit_H), Size);
      Rgba.Set_Length (Picture.Pixels.Length);
      for I in 0 .. Natural (Picture.Pixels.Length) - 1 loop
         Rgba.Replace_Element (I + 1, Interfaces.Unsigned_8 (Picture.Pixels.Element (I)));
      end loop;
      return (Width => Picture.Width, Height => Picture.Height, Pixels => Guikit.Shared_Bytes.To_Shared (Rgba));
   end Shell_Icon;

   procedure Open_Themes (Themes : in out Guikit.Icon_Themes.Resolver) is
      Data : Guikit.Icon_Themes.Path_List;
   begin
      for Folder of Hostkit.Fs.Application_Data_Directories loop
         Data.Append (Ada.Strings.Unbounded.To_String (Folder));
      end loop;
      Guikit.Icon_Themes.Open
        (Themes,
         Theme            => Guikit.Icon_Themes.Default_Theme_Name,
         Base_Directories => Guikit.Icon_Themes.Base_Directories (Hostkit.Fs.Home_Directory, Data));
   end Open_Themes;

   --  Icon looked up in the icon theme and decoded.
   function Load_Themed
     (Themes : in out Guikit.Icon_Themes.Resolver;
      Icon   : String;
      Size   : Positive)
      return Loaded_Icon
   is
      Path : constant String := Themes.Find (Icon, Size);
   begin
      if Path = "" then
         return (Width => 0, Height => 0, Pixels => Guikit.Shared_Bytes.Empty);
      end if;
      return Decode (Path, Size);
   end Load_Themed;

   function Load
     (Themes : in out Guikit.Icon_Themes.Resolver;
      Icon   : String;
      Size   : Positive)
      return Loaded_Icon
   is
   begin
      if Hostkit.Shell_Icons.Supported then
         return Shell_Icon (Icon, Size);
      end if;
      return Load_Themed (Themes, Icon, Size);
   end Load;

   package Loaded_Pairs is
      type Pair is record
         Index : Positive;
         Icon  : Loaded_Icon;
      end record;
      package Pair_Vectors is new Ada.Containers.Vectors (Positive, Pair);
   end Loaded_Pairs;

   --  What the worker hands over, and whether it is running or told to stop.
   --  The pixels cross between the tasks in Guikit.Shared_Bytes buffers,
   --  whose counts are atomic.
   protected Results is
      procedure Begin_Run;
      procedure Put (Index : Positive; Icon : Loaded_Icon);
      procedure Take (Index : out Positive; Icon : out Loaded_Icon; Taken : out Boolean);
      procedure Request_Stop;
      function Stopping return Boolean;
      procedure End_Run;
      entry Wait_Finished;
   private
      Queue    : Loaded_Pairs.Pair_Vectors.Vector;
      Stop     : Boolean := False;
      --  True while no run is going on: nothing to wait for.
      Finished : Boolean := True;
   end Results;

   protected body Results is
      procedure Begin_Run is
      begin
         Queue.Clear;
         Stop := False;
         Finished := False;
      end Begin_Run;

      procedure Put (Index : Positive; Icon : Loaded_Icon) is
      begin
         Queue.Append (Loaded_Pairs.Pair'(Index => Index, Icon => Icon));
      end Put;

      procedure Take (Index : out Positive; Icon : out Loaded_Icon; Taken : out Boolean) is
      begin
         Taken := not Queue.Is_Empty;
         if Taken then
            Index := Queue.First_Element.Index;
            Icon := Queue.First_Element.Icon;
            Queue.Delete_First;
         else
            Index := 1;
            Icon := (Width => 0, Height => 0, Pixels => Guikit.Shared_Bytes.Empty);
         end if;
      end Take;

      procedure Request_Stop is
      begin
         Stop := True;
      end Request_Stop;

      function Stopping return Boolean is (Stop);

      procedure End_Run is
      begin
         Finished := True;
      end End_Run;

      entry Wait_Finished when Finished is
      begin
         null;
      end Wait_Finished;
   end Results;

   --  The one background loader. Idle between runs, and gone once the
   --  program ends (the terminate alternative), so it never holds an exit up.
   task Worker is
      entry Start (Requests : Request_Vectors.Vector; Size : Positive);
   end Worker;

   task body Worker is
      Work       : Request_Vectors.Vector;
      Pixel_Size : Positive := 1;
   begin
      loop
         select
            accept Start (Requests : Request_Vectors.Vector; Size : Positive) do
               Work := Requests;
               Pixel_Size := Size;
            end Start;
         or
            terminate;
         end select;

         declare
            Themes : Guikit.Icon_Themes.Resolver;
         begin
            Open_Themes (Themes);
            for Request of Work loop
               exit when Results.Stopping;
               declare
                  Icon : constant Loaded_Icon :=
                    Load (Themes, Ada.Strings.Unbounded.To_String (Request.Icon), Pixel_Size);
               begin
                  if Icon.Width > 0 then
                     Results.Put (Request.Index, Icon);
                  end if;
               end;
            end loop;
         exception
            when Error : others =>
               --  An icon is decoration: a run that fails ends with the icons
               --  it found, and the applications stay listed without the rest.
               --  Logged, since nothing on screen says why the rest are missing.
               Guikit.Error_Log.Write_Exception (Error, Launcher.Messages.Text ("log.icons_stopped"));
         end;
         Work.Clear;
         Results.End_Run;
      end loop;
   end Worker;

   procedure Start_Loading (Requests : Request_Vectors.Vector; Size : Positive) is
   begin
      Results.Wait_Finished;
      Results.Begin_Run;
      Worker.Start (Requests, Size);
   end Start_Loading;

   procedure Take_Loaded (Index : out Positive; Icon : out Loaded_Icon; Taken : out Boolean) is
   begin
      Results.Take (Index, Icon, Taken);
   end Take_Loaded;

   procedure Wait_Until_Loaded is
   begin
      Results.Wait_Finished;
   end Wait_Until_Loaded;

   procedure Stop_Loading is
   begin
      Results.Request_Stop;
      Results.Wait_Finished;
   end Stop_Loading;

end Launcher.Icons;
