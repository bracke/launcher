with Ada.Containers;
with Ada.Strings.Unbounded;

with Hostkit.Fs;

with Interfaces;
with Interfaces.C;
with Interfaces.C.Strings;

with System;

package body Launcher.Icons is

   use type System.Address;

   function Gdk_Pixbuf_New_From_File_At_Size
     (Filename : Interfaces.C.Strings.chars_ptr;
      Width    : Interfaces.C.int;
      Height   : Interfaces.C.int;
      Error    : System.Address)
      return System.Address
     with Import, Convention => C, External_Name => "gdk_pixbuf_new_from_file_at_size";

   function Gdk_Pixbuf_Get_Width (P : System.Address) return Interfaces.C.int
     with Import, Convention => C, External_Name => "gdk_pixbuf_get_width";
   function Gdk_Pixbuf_Get_Height (P : System.Address) return Interfaces.C.int
     with Import, Convention => C, External_Name => "gdk_pixbuf_get_height";
   function Gdk_Pixbuf_Get_N_Channels (P : System.Address) return Interfaces.C.int
     with Import, Convention => C, External_Name => "gdk_pixbuf_get_n_channels";
   function Gdk_Pixbuf_Get_Rowstride (P : System.Address) return Interfaces.C.int
     with Import, Convention => C, External_Name => "gdk_pixbuf_get_rowstride";
   function Gdk_Pixbuf_Get_Pixels (P : System.Address) return System.Address
     with Import, Convention => C, External_Name => "gdk_pixbuf_get_pixels";
   procedure G_Object_Unref (O : System.Address)
     with Import, Convention => C, External_Name => "g_object_unref";

   function Load_Pixbuf (Path : String; Size : Positive) return Loaded_Icon is
      Result : Loaded_Icon;
      C_Path : Interfaces.C.Strings.chars_ptr := Interfaces.C.Strings.New_String (Path);
      Pixbuf : System.Address := System.Null_Address;
   begin
      Pixbuf :=
        Gdk_Pixbuf_New_From_File_At_Size
          (C_Path, Interfaces.C.int (Size), Interfaces.C.int (Size), System.Null_Address);
      Interfaces.C.Strings.Free (C_Path);

      if Pixbuf = System.Null_Address then
         return Result;
      end if;

      declare
         W      : constant Natural := Natural (Gdk_Pixbuf_Get_Width (Pixbuf));
         H      : constant Natural := Natural (Gdk_Pixbuf_Get_Height (Pixbuf));
         N      : constant Natural := Natural (Gdk_Pixbuf_Get_N_Channels (Pixbuf));
         Stride : constant Natural := Natural (Gdk_Pixbuf_Get_Rowstride (Pixbuf));
         Addr   : constant System.Address := Gdk_Pixbuf_Get_Pixels (Pixbuf);
         type Byte_Array is array (Natural range <>) of Interfaces.Unsigned_8;
         Src    : Byte_Array (0 .. (if H = 0 then 0 else H * Stride - 1))
           with Import, Address => Addr;
         Rgba   : Guikit.Shared_Bytes.Byte_Vectors.Vector;
      begin
         if W > 0 and then H > 0 and then N >= 3 and then Stride >= W * N then
            Rgba.Reserve_Capacity (Ada.Containers.Count_Type (W * H * 4));
            for Y in 0 .. H - 1 loop
               for X in 0 .. W - 1 loop
                  declare
                     Base : constant Natural := Y * Stride + X * N;
                  begin
                     Rgba.Append (Src (Base));
                     Rgba.Append (Src (Base + 1));
                     Rgba.Append (Src (Base + 2));
                     Rgba.Append (if N >= 4 then Src (Base + 3) else 255);
                  end;
               end loop;
            end loop;
            Result.Pixels := Guikit.Shared_Bytes.To_Shared (Rgba);
            Result.Width := W;
            Result.Height := H;
         end if;
      end;

      G_Object_Unref (Pixbuf);
      return Result;
   exception
      when others =>
         if Pixbuf /= System.Null_Address then
            G_Object_Unref (Pixbuf);
         end if;
         return (Width => 0, Height => 0, Pixels => Guikit.Shared_Bytes.Empty);
   end Load_Pixbuf;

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

   function Load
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
      return Load_Pixbuf (Path, Size);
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
            when others =>
               --  An icon is decoration: a run that fails ends with the icons
               --  it found, and the applications stay listed without the rest.
               null;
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
