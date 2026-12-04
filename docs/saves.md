# Game saves: where they are, backing them up, bringing them back

The layer gives a title one offline user. The program saves and loads through its
own menus as it would on the console; there is no separate "load" step in the
launcher. This page says where those saves end up on the PC and how to keep them.

## Where they are

Everything a title keeps lives in the **data folder**, never in the cache folder:

```
%LOCALAPPDATA%\rebar\data\<title id>\
    saves\      the program's game saves
    storage\    its persistent local storage (settings and the like; some titles keep progress here too)
    temp\       temporary files (safe to lose)
```

* `<title id>` is the program's id, eight hexadecimal digits (one folder per title).
* The data folder can be moved: set `REBAR_DATA_DIR` (launcher Folders, or a Windows
  environment variable). The folder named is the data folder itself, the one that
  holds the `<title id>` folders; copy them there first.
* The launcher's **Player (saves)** row gives players 2 to 4 data folders of their own, beside the first:
  `%LOCALAPPDATA%\rebar\data-profile2` to `data-profile4`, each with its own saves and settings (and the
  gamertag "Player 2" and so on via `REBAR_GAMERTAG`). Player 1 keeps `data`. Back up each folder you use.
* "Clear old" and changing the cache folder in the launcher never touch the data folders.

Inside `saves` there is one folder for the offline user (`0009000000000001`), in it one
folder per save configuration of the program, and in that one folder per save container:

```
saves\0009000000000001\<configuration>\<container>~<16 hex digits>\v<N>\
    manifest    the container's exact name, display name and blob names
    0, 1, ...   the blobs, in the manifest's order
```

Each save writes a complete new version (`v<N+1>`) and only then lets the old one go, so a
crash or power cut leaves either the old save or the new one, never a mix. Folders ending
in `.new` or `.gone` are such leftovers and are cleaned up on the next start.

## Backing up

Use the launcher's save backup option before a launch, or copy the whole data folder
(or a player-slot folder) while the game is closed. Restore by putting that copy back
as the active data folder for that player.
