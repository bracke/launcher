with Ada.Command_Line;
with Ada.Strings.Unbounded;

package body Launcher.Options is
   use Ada.Strings.Unbounded;

   function Parse (Arguments : Argument_List) return Parsed is
   begin
      if Arguments'Length = 0 then
         return (What => Run, Offending => <>);
      elsif Arguments'Length > 1 then
         return (What => Invalid, Offending => Arguments (Arguments'First + 1));
      end if;
      declare
         Argument : constant String := To_String (Arguments (Arguments'First));
      begin
         if Argument = "--list" then
            return (What => List, Offending => <>);
         elsif Argument = "--smoke" then
            return (What => Smoke, Offending => <>);
         elsif Argument in "--help" | "-h" then
            return (What => Help, Offending => <>);
         elsif Argument = "--version" then
            return (What => Version, Offending => <>);
         end if;
         return (What => Invalid, Offending => Arguments (Arguments'First));
      end;
   end Parse;

   function Command_Line return Argument_List is
      Result : Argument_List (1 .. Ada.Command_Line.Argument_Count);
   begin
      for I in Result'Range loop
         Result (I) := To_Unbounded_String (Ada.Command_Line.Argument (I));
      end loop;
      return Result;
   end Command_Line;

end Launcher.Options;
