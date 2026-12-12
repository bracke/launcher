with AUnit.Test_Suites;

package Launcher_Suite.Options is

   --  Tests for the command line (Launcher.Options) and the search's case
   --  folding (Launcher.Folding).
   --
   --  @return Test suite for them.
   function Suite return AUnit.Test_Suites.Access_Test_Suite;

end Launcher_Suite.Options;
