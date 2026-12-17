with Ada.Directories;
with Ada.Streams.Stream_IO;
with Ada.Strings.Unbounded;

with AUnit;
with AUnit.Assertions;
with AUnit.Test_Cases;

with Guikit.Shared_Bytes;

with Imagelib;

with Launcher.Icon_Margins;
with Launcher.Icons;

--  Decodes a real PNG through imagelib on the loader task, so the test
--  covers the hand-over between the tasks and not just the queue.
package body Launcher_Suite.Icons is

   use AUnit.Assertions;
   use Ada.Strings.Unbounded;

   type Icons_Test_Case is new AUnit.Test_Cases.Test_Case with null record;

   overriding function Name (T : Icons_Test_Case) return AUnit.Message_String;
   overriding procedure Register_Tests (T : in out Icons_Test_Case);

   procedure Test_Background_Loading (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Idle_Loader (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Margin (T : in out AUnit.Test_Cases.Test_Case'Class);

   --  A 1x1 RGBA PNG: one opaque green pixel.
   Green_Pixel : constant String :=
     [Character'Val (16#89#), 'P', 'N', 'G', Character'Val (16#0D#), Character'Val (16#0A#),
      Character'Val (16#1A#), Character'Val (16#0A#),
      Character'Val (0), Character'Val (0), Character'Val (0), Character'Val (16#0D#), 'I', 'H', 'D', 'R',
      Character'Val (0), Character'Val (0), Character'Val (0), Character'Val (1),
      Character'Val (0), Character'Val (0), Character'Val (0), Character'Val (1),
      Character'Val (8), Character'Val (6), Character'Val (0), Character'Val (0), Character'Val (0),
      Character'Val (16#1F#), Character'Val (16#15#), Character'Val (16#C4#), Character'Val (16#89#),
      Character'Val (0), Character'Val (0), Character'Val (0), Character'Val (16#0D#), 'I', 'D', 'A', 'T',
      Character'Val (16#78#), Character'Val (16#9C#), Character'Val (16#63#), Character'Val (16#F8#),
      Character'Val (16#CF#), Character'Val (16#C0#), Character'Val (16#F0#), Character'Val (16#1F#),
      Character'Val (0), Character'Val (5), Character'Val (0), Character'Val (1), Character'Val (16#FF#),
      Character'Val (16#89#), Character'Val (16#99#), Character'Val (16#3D#), Character'Val (16#1D#),
      Character'Val (0), Character'Val (0), Character'Val (0), Character'Val (0), 'I', 'E', 'N', 'D',
      Character'Val (16#AE#), Character'Val (16#42#), Character'Val (16#60#), Character'Val (16#82#)];

   overriding function Name (T : Icons_Test_Case) return AUnit.Message_String is
      pragma Unreferenced (T);
   begin
      return AUnit.Format ("launcher icon loading");
   end Name;

   overriding procedure Register_Tests (T : in out Icons_Test_Case) is
   begin
      AUnit.Test_Cases.Registration.Register_Routine
        (T, Test_Background_Loading'Access,
         "icons decoded in the background arrive in request order; a missing one never does");
      AUnit.Test_Cases.Registration.Register_Routine
        (T, Test_Idle_Loader'Access, "waiting for or stopping a loader with nothing to do returns at once");
      AUnit.Test_Cases.Registration.Register_Routine
        (T, Test_Margin'Access,
         "an icon filling its square edge to edge is inset to a theme icon's margin; one with a margin is kept");
   end Register_Tests;

   procedure Test_Margin (T : in out AUnit.Test_Cases.Test_Case'Class) is
      pragma Unreferenced (T);
      use type Imagelib.Byte;
      use type Imagelib.Byte_Vectors.Vector;

      --  A Side x Side picture, opaque inside the square Inset pixels in from
      --  each edge and transparent around it.
      function Square (Side, Inset : Natural) return Imagelib.Image is
         Result : Imagelib.Image;
      begin
         Result.Width := Side;
         Result.Height := Side;
         for Y in 0 .. Side - 1 loop
            for X in 0 .. Side - 1 loop
               declare
                  Inside : constant Boolean :=
                    X >= Inset and then X < Side - Inset and then Y >= Inset and then Y < Side - Inset;
               begin
                  Result.Pixels.Append (200);
                  Result.Pixels.Append (100);
                  Result.Pixels.Append (50);
                  Result.Pixels.Append ((if Inside then 255 else 0));
               end;
            end loop;
         end loop;
         return Result;
      end Square;

      --  The opaque pixels' bounding box.
      procedure Visible (Picture : Imagelib.Image; Left, Top, Right, Bottom : out Natural) is
      begin
         Left := Picture.Width;
         Top := Picture.Height;
         Right := 0;
         Bottom := 0;
         for Y in 0 .. Picture.Height - 1 loop
            for X in 0 .. Picture.Width - 1 loop
               if Picture.Pixels.Element (4 * (Y * Picture.Width + X) + 3) > 16 then
                  Left := Natural'Min (Left, X);
                  Top := Natural'Min (Top, Y);
                  Right := Natural'Max (Right, X + 1);
                  Bottom := Natural'Max (Bottom, Y + 1);
               end if;
            end loop;
         end loop;
      end Visible;

      Full   : constant Imagelib.Image := Launcher.Icon_Margins.With_Margin (Square (48, 0), 48);
      Padded : constant Imagelib.Image := Square (48, 6);
      Kept   : constant Imagelib.Image := Launcher.Icon_Margins.With_Margin (Padded, 48);
      Left, Top, Right, Bottom : Natural;
   begin
      Assert (Full.Width = 48 and then Full.Height = 48, "an inset icon keeps its square");
      Visible (Full, Left, Top, Right, Bottom);
      Assert (Right - Left = 40 and then Bottom - Top = 40,
              "an edge-to-edge icon's picture is five sixths of the square:"
              & Left'Image & Top'Image & Right'Image & Bottom'Image);
      Assert (Left = 4 and then Top = 4, "the inset picture is centred");
      Assert (Kept.Width = 48 and then Kept.Pixels = Padded.Pixels, "an icon that has the margin is kept as it is");
   end Test_Margin;

   procedure Test_Background_Loading (T : in out AUnit.Test_Cases.Test_Case'Class) is
      pragma Unreferenced (T);
      Path     : constant String := Ada.Directories.Compose (Ada.Directories.Current_Directory, "green.png");
      File     : Ada.Streams.Stream_IO.File_Type;
      Requests : Launcher.Icons.Request_Vectors.Vector;
      Index    : Positive;
      Icon     : Launcher.Icons.Loaded_Icon;
      Taken    : Boolean;
   begin
      Ada.Streams.Stream_IO.Create (File, Ada.Streams.Stream_IO.Out_File, Path);
      String'Write (Ada.Streams.Stream_IO.Stream (File), Green_Pixel);
      Ada.Streams.Stream_IO.Close (File);

      Requests.Append (Launcher.Icons.Icon_Request'(Index => 4, Icon => To_Unbounded_String (Path)));
      Requests.Append
        (Launcher.Icons.Icon_Request'(Index => 7, Icon => To_Unbounded_String ("launcher-test-no-such-icon")));
      Requests.Append (Launcher.Icons.Icon_Request'(Index => 2, Icon => To_Unbounded_String (Path)));
      Launcher.Icons.Start_Loading (Requests, 16);
      Launcher.Icons.Wait_Until_Loaded;

      Launcher.Icons.Take_Loaded (Index, Icon, Taken);
      Assert (Taken and then Index = 4, "the first request's icon comes first");
      Assert (Icon.Width = 16 and then Icon.Height = 16, "decoded at the size asked for");
      Assert (Guikit.Shared_Bytes.Length (Icon.Pixels) = 16 * 16 * 4, "as RGBA");
      Launcher.Icons.Take_Loaded (Index, Icon, Taken);
      Assert (Taken and then Index = 2, "then the third's: the missing one never arrives");
      Launcher.Icons.Take_Loaded (Index, Icon, Taken);
      Assert (not Taken, "and nothing more");
      Ada.Directories.Delete_File (Path);
   exception
      when others =>
         --  A failed assertion must not leave the fixture behind.
         if Ada.Directories.Exists (Path) then
            Ada.Directories.Delete_File (Path);
         end if;
         raise;
   end Test_Background_Loading;

   procedure Test_Idle_Loader (T : in out AUnit.Test_Cases.Test_Case'Class) is
      pragma Unreferenced (T);
      Index : Positive;
      Icon  : Launcher.Icons.Loaded_Icon;
      Taken : Boolean;
   begin
      Launcher.Icons.Wait_Until_Loaded;
      Launcher.Icons.Stop_Loading;
      Launcher.Icons.Start_Loading (Launcher.Icons.Request_Vectors.Empty_Vector, 16);
      Launcher.Icons.Wait_Until_Loaded;
      Launcher.Icons.Take_Loaded (Index, Icon, Taken);
      Assert (not Taken, "an empty run hands nothing over");
      Launcher.Icons.Stop_Loading;
   end Test_Idle_Loader;

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite := new AUnit.Test_Suites.Test_Suite;
   begin
      Result.Add_Test (AUnit.Test_Cases.Test_Case_Access'(new Icons_Test_Case));
      return Result;
   end Suite;

end Launcher_Suite.Icons;
