package Launcher.Messages is

   --  The localized text for a catalogue Key (for example
   --  "palette.placeholder" or "app.name"), rendered through the messages
   --  crate against share/launcher.catalog.
   --
   --  @param Key A catalogue key.
   --  @return The text, or Key itself when the catalogue has none.
   function Text (Key : String) return String;

   --  The localized text for a catalogue Key with one placeholder filled:
   --  "Could not start {app}" with Name "app".
   --
   --  @param Key A catalogue key.
   --  @param Name The placeholder's name, without its braces.
   --  @param Value What the placeholder stands for.
   --  @return The text, or Key itself when the catalogue has none.
   function Text (Key : String; Name : String; Value : String) return String;

end Launcher.Messages;
