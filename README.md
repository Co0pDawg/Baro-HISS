# Baro-HISS: Health Interface Second Slot

A Barotrauma mod that gives every human a second health interface slot, the slot implants and eye prosthetics
go in, so a character can wear two at once. Made for
[Prosthetics Plus](https://steamcommunity.com/sharedfiles/filedetails/?id=3853019943), whose eyes and chest
implants share that slot.

- Game: Barotrauma 1.15.38.1. No LuaCs.
- Package: `HealthInterfaceSecondSlot/`, named **Health Interface Second Slot**.

## What it changes

`HealthInterfaceSecondSlot/Characters/Human/Human.xml` is an `<Override>` of the vanilla human
(`Content/Characters/Human/Human.xml`) with two changes:

1. One more `HealthInterface` entry at the end of the inventory `Slots` list.
2. The ragdoll and animation folders named in full (`Content/Characters/Human/Ragdolls/` and `.../Animations/`),
   since `default` would point into this mod's folder.

Any other mod that overrides the human conflicts with it; the one higher in the Mods list wins.

## Install for development

Copy `HealthInterfaceSecondSlot/` to `<Barotrauma>/LocalMods/HealthInterfaceSecondSlot` and enable it.

## After a game update

Check whether the game changed `Content/Characters/Human/Human.xml`
(`git diff --no-index "<Barotrauma>/Content/Characters/Human/Human.xml" HealthInterfaceSecondSlot/Characters/Human/Human.xml`
should show only the two changes above plus the `<Override>` wrapper and header comment). If it did, copy the new
vanilla file and make the two changes again.

## Workshop

Page `docs/workshop/description.bbcode`, preview `docs/workshop/preview.png` (redraw with
`python docs/workshop/make_preview.py docs/workshop/preview.png`, needs Pillow). Tags: Item, QOL.

Publish from LocalMods: the game writes the `steamworkshopid` into the LocalMods filelist. Copy it into
`HealthInterfaceSecondSlot/filelist.xml` here, so a later copy to LocalMods updates the same Workshop item.

## License

MIT for the code and docs. `Human.xml` is derived from the game's own file.
