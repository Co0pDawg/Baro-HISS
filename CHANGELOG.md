# Changelog

## 1.1.1

Fixes a freeze while a level loads when a crew member wears an item in a health interface slot. The item is now
equipped on the first frame of the round instead of during loading.

## 1.1.0

The second slot is added in code instead of by replacing `Human.xml`, so the mod no longer conflicts over that
file with mods that change the human. In multiplayer every player now needs Lua For Barotrauma with client-side Lua.

## 1.0.0

First release, for Barotrauma 1.15.38.1: a second health interface slot for every human, so two implants can
be worn at once (for example Prosthetics Plus eyes and a chest implant). Needs Lua For Barotrauma: a small script
lets each health interface slot hold its own item, since the game alone puts one item in both slots or refuses the
second slot while the first is in use. An item that an earlier test build saved into both slots reloads into
both; drag it out and back in once.
