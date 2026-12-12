with Ada.Strings.Unbounded;
with Ada.Strings.UTF_Encoding.Wide_Wide_Strings;

with AUnit;
with AUnit.Assertions;
with AUnit.Test_Cases;

with I18N.Normalization;

with Launcher.Folding;
with Launcher.Options;

package body Launcher_Suite.Options is

   use AUnit.Assertions;
   use type Launcher.Options.Mode;

   package O renames Launcher.Options;

   function "+" (Text : String) return Ada.Strings.Unbounded.Unbounded_String
     renames Ada.Strings.Unbounded.To_Unbounded_String;

   --  Text as UTF-8: the source's own literals are decoded by -gnatW8.
   function U (Text : Wide_Wide_String) return String is (Ada.Strings.UTF_Encoding.Wide_Wide_Strings.Encode (Text));

   type Options_Test_Case is new AUnit.Test_Cases.Test_Case with null record;

   overriding function Name (T : Options_Test_Case) return AUnit.Message_String;
   overriding procedure Register_Tests (T : in out Options_Test_Case);

   procedure Test_Parse (T : in out AUnit.Test_Cases.Test_Case'Class);
   procedure Test_Folding (T : in out AUnit.Test_Cases.Test_Case'Class);

   overriding function Name (T : Options_Test_Case) return AUnit.Message_String is
      pragma Unreferenced (T);
   begin
      return AUnit.Format ("launcher command line and search folding");
   end Name;

   overriding procedure Register_Tests (T : in out Options_Test_Case) is
   begin
      AUnit.Test_Cases.Registration.Register_Routine
        (T, Test_Parse'Access, "each option has its mode; anything else, or a second argument, is refused");
      AUnit.Test_Cases.Registration.Register_Routine
        (T, Test_Folding'Access, "the search folds case in every script, and composes a decomposed name");
   end Register_Tests;

   procedure Test_Parse (T : in out AUnit.Test_Cases.Test_Case'Class) is
      pragma Unreferenced (T);
      None : O.Argument_List (1 .. 0);
   begin
      Assert (O.Parse (None).What = O.Run, "no argument opens the window");
      Assert (O.Parse ([1 => +"--list"]).What = O.List, "--list");
      Assert (O.Parse ([1 => +"--smoke"]).What = O.Smoke, "--smoke");
      Assert (O.Parse ([1 => +"--help"]).What = O.Help, "--help");
      Assert (O.Parse ([1 => +"-h"]).What = O.Help, "-h");
      Assert (O.Parse ([1 => +"--version"]).What = O.Version, "--version");
      declare
         Bad : constant O.Parsed := O.Parse ([1 => +"--lsit"]);
      begin
         Assert (Bad.What = O.Invalid and then Ada.Strings.Unbounded.To_String (Bad.Offending) = "--lsit",
                 "a misspelt option is refused and named");
      end;
      declare
         Two : constant O.Parsed := O.Parse ([+"--list", +"extra"]);
      begin
         Assert (Two.What = O.Invalid and then Ada.Strings.Unbounded.To_String (Two.Offending) = "extra",
                 "a second argument is refused, not dropped");
      end;
   end Test_Parse;

   procedure Test_Folding (T : in out AUnit.Test_Cases.Test_Case'Class) is
      pragma Unreferenced (T);
      Acute : constant String := [Character'Val (16#CC#), Character'Val (16#81#)];  --  U+0301
   begin
      Assert (Launcher.Folding.Fold_Case ("FireFox") = "firefox", "ASCII");
      Assert (Launcher.Folding.Fold_Case (U ("ТЕЛЕГРАМ")) = U ("телеграм"), "Cyrillic, beyond Latin-1");
      if I18N.Normalization.Available then
         Assert (Launcher.Folding.Fold_Case ("Cafe" & Acute) = Launcher.Folding.Fold_Case (U ("CAFÉ")),
                 "a decomposed name matches the composed letters typed");
      end if;
   end Test_Folding;

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite := new AUnit.Test_Suites.Test_Suite;
   begin
      Result.Add_Test (AUnit.Test_Cases.Test_Case_Access'(new Options_Test_Case));
      return Result;
   end Suite;

end Launcher_Suite.Options;
