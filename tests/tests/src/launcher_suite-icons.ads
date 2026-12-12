with AUnit.Test_Suites;

package Launcher_Suite.Icons is

   --  Tests for Launcher.Icons' background loading: icons decoded off the
   --  main task arrive in request order, missing ones never do, and stopping
   --  or waiting with nothing running returns at once.
   --
   --  @return Test suite for Launcher.Icons.
   function Suite return AUnit.Test_Suites.Access_Test_Suite;

end Launcher_Suite.Icons;
