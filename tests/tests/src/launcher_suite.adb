with Launcher_Suite.Applications;
with Launcher_Suite.Fonts;
with Launcher_Suite.Icons;
with Launcher_Suite.Model;
with Launcher_Suite.Native_Entries;
with Launcher_Suite.Options;
with Launcher_Suite.Usage;
with Launcher_Suite.View;

package body Launcher_Suite is

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite := new AUnit.Test_Suites.Test_Suite;
   begin
      Result.Add_Test (Launcher_Suite.Applications.Suite);
      Result.Add_Test (Launcher_Suite.Model.Suite);
      Result.Add_Test (Launcher_Suite.Native_Entries.Suite);
      Result.Add_Test (Launcher_Suite.Usage.Suite);
      Result.Add_Test (Launcher_Suite.Fonts.Suite);
      Result.Add_Test (Launcher_Suite.Icons.Suite);
      Result.Add_Test (Launcher_Suite.Options.Suite);
      Result.Add_Test (Launcher_Suite.View.Suite);
      return Result;
   end Suite;

end Launcher_Suite;
