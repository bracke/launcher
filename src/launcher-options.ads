--  The command line: what the launcher is asked to do.
--
--  No argument opens the window. --list prints the applications found and
--  --smoke renders a few frames and checks them (both headless diagnostics),
--  --help and --version say what the program is. Anything else is refused,
--  with the help's pointer, rather than opening the window as if it had not
--  been typed.
package Launcher.Options is

   type Mode is (Run, List, Smoke, Help, Version, Invalid);

   type Argument_List is array (Positive range <>) of UString;

   type Parsed is record
      What      : Mode := Run;
      --  For Invalid: the argument refused.
      Offending : UString;
   end record;

   --  What the arguments ask for. One argument at most: a second one is
   --  refused, so a typo after a flag is not silently dropped. -h is --help.
   --
   --  @param Arguments The program's arguments, without its name.
   --  @return The mode, and for Invalid the argument refused.
   function Parse (Arguments : Argument_List) return Parsed;

   --  The program's own arguments (Ada.Command_Line).
   --
   --  @return Them, in order.
   function Command_Line return Argument_List;

end Launcher.Options;
