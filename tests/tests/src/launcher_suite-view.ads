with AUnit.Test_Suites;

package Launcher_Suite.View is

   --  Tests for the launcher's search overlay as a screen reader reads it:
   --  the frame's accessibility nodes (search field, list of applications,
   --  the highlighted one selected) and requests carried out as clicks.
   --
   --  @return Test suite for Launcher.View.
   function Suite return AUnit.Test_Suites.Access_Test_Suite;

end Launcher_Suite.View;
