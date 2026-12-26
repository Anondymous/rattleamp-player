# QA checklist

Every feature of Rattleamp, to be tried by using it: real clicks and keys, on an imitation of WSL's desktop. Started 2026-12-24.

Results: `ok`, `fixed` (it was broken; what was wrong is under "Found"), `open` (still wrong or needs a decision), `-` (not tried yet).

## Player window

| # | Feature | How | Result |
|---|---|---|---|
| 1 | Previous, play, pause, stop, next | the five keys; Z X C V B; Space | ok |
| 2 | Play while playing starts the song again; while paused goes on | play key, X | ok |
| 3 | Seek by dragging or clicking the snake | mouse | ok |
| 4 | 5 seconds back or on, also held down | Left, Right | ok |
| 5 | Volume slider, keys, wheel; the player says how loud | mouse, Up, Down, wheel | ok |
| 6 | Balance slider, keys; snaps to the middle | mouse, Shift+Left, Shift+Right | fixed |
| 7 | Even volume and its lamp | EVEN key, E | ok |
| 8 | Shuffle, repeat and their lamps | keys, S, R | ok |
| 9 | Time gone or time left | click on the clock | ok |
| 10 | Bars, wave, nothing | click on the bars | ok |
| 11 | Long titles move while a song plays | look | fixed |
| 12 | Kilobits, kilohertz, mono, stereo | look | ok |
| 13 | Minimize, close | keys at the top right | ok |
| 14 | Mini mode: its eight keys, its clock, and back | key, Ctrl+W | ok |
| 15 | Drag the window by its title bar | mouse | ok |
| 16 | PL hides and shows the playlist | PL key, Alt+E | ok |

## Playlist

| # | Feature | How | Result |
|---|---|---|---|
| 17 | Click selects, Ctrl adds, Shift selects a range | mouse | ok |
| 18 | Double click or Enter plays the selected song | mouse, Enter | ok |
| 19 | Right click and Q queue; turns show; queue plays first | mouse, Q | ok |
| 20 | Scroll: wheel, bar, Page Up, Page Down, Home, End | mouse, keys | ok |
| 21 | Select all, none, invert | Ctrl+A, Escape, Ctrl+I, Select key | ok |
| 22 | Remove selected, all, crop, missing, duplicates | Delete and its combinations, Remove key | ok |
| 23 | Move selected songs | mouse, Alt+Up, Alt+Down | ok |
| 24 | Sort by title, by file name, turn around, mix | keys, Misc > Sort | ok |
| 25 | Stop after this song | Ctrl+V | ok |
| 26 | Jump to a time | Ctrl+J | fixed |
| 27 | About this song | Alt+3, Misc > Info | fixed |
| 28 | Popups: open, slide over, let go, close, side lists | the five keys under the list | fixed |
| 29 | Song count and total time, notes about what was done | look | fixed |
| 30 | Damaged songs are marked and skipped | look | ok |

## Folders, playlists, menu, skins

| # | Feature | How | Result |
|---|---|---|---|
| 31 | Eject: go through folders, play one, play all inside, + Add, up, never above the first | eject key | fixed |
| 32 | Add a folder, add a file | Add key | ok |
| 33 | Save a playlist, replace one, odd names | Ctrl+S, List > Save | ok |
| 34 | Open a playlist, + Add, missing songs | Ctrl+O, List > Load | ok |
| 35 | New list | List > New, Ctrl+N | ok |
| 36 | The menu: every row works by click and by Enter | menu key, M, Misc > More | fixed |
| 37 | Skins: choose, sizes, back, broken ones | K, Up, Down, Ctrl+D | ok |
| 38 | Everything above in a skin | mouse | ok |

## Finding a song

| # | Feature | How | Result |
|---|---|---|---|
| 39 | J opens it with the song that is on; typing finds by title, artist, file, in any order | J | ok |
| 40 | Up, Down, Page Up, Page Down, Home, End, wheel, bar | keys, mouse | ok |
| 41 | Queue, move after current, jump, close: by click, by Alt, by Enter | keys, mouse | ok |
| 42 | Ctrl+A, Backspace, Ctrl+Backspace | keys | ok |

## The playlist's own window

| # | Feature | How | Result |
|---|---|---|---|
| 43 | Pull off, drop anywhere, dock under, left, right | mouse | ok |
| 44 | Undock and dock with a key | Ctrl+Shift+D | ok |
| 45 | Resize by the corner, docked and apart | mouse | ok |
| 46 | Shrink to a bar, and back; close | keys on it, Ctrl+Shift+W | ok |
| 47 | Goes along when the player is dragged, minimized, or made mini | mouse | ok |

## Starting it, and the sound

| # | Feature | How | Result |
|---|---|---|---|
| 48 | Started with a folder, a song, a playlist, nothing, `--skin NAME`, something that isn't there | command line | ok |
| 49 | Songs follow without a gap; end of the list; repeat | listen to what is sent | fixed |
| 50 | `Rattleamp.exe` plays the sound | wine | ok |

## Found, and fixed

- **6:** just after the volume had changed, the title line still said "Volume" while the balance was moved.
- **11:** a long message about what went wrong was cut off, as titles only moved while a song played.
- **26:** jumping to a time while nothing plays said "No song is on", although one showed.
- **27:** about a song whose file is gone, it said "MP3, 0.0 MB".
- **28:** the popup stayed open when a title bar or the window for finding a song was clicked.
- **29:** in a skin, long notes under the list were cut off. They move now.
- **31:** the eject key only went back to the songs when the menu, the skins, the playlists or a song's info showed. It took two presses to get to the folders. The same after Add.
- **36:** Page Up, Page Down, Home and End scrolled the menu, the playlists and the skins, but Up and Down then went on from the old row.
- **49:** after the last song the clock and the snake stayed at its end, with the sign for stopped.

`tests/panels.sh` tries all of these but 29, which was looked at.

## Not found by this

- Nothing here ran on a real Windows PC. The desktop is an imitation of WSL's, and the sound of `Rattleamp.exe` was tried with Wine.
- Skins were the plain one and the ones that the tests draw, no downloaded ones.
- About 5600 random keys and clicks, in our look and in two skins, on up to 4000 songs, never made it quit.

## Added after it

Three things that Winamp does and this didn't, which the owner of this project asked for. `tests/reorder.sh` tries them.

- Enter plays the selected song.
- Songs can be dragged up and down in the playlist.
- Up, Down and Enter work in the list of folders.

## A second pass, over what is used most

An agent that knew nothing of this program listed the 25 things that somebody with a player like this does most often, and what tends to be wrong with them. All 25 were tried on 2026-12-24, on the imitation of WSL's desktop. Each song had a tone of its own, and what the player sent to the speakers was recorded, so this also checked what would be heard and for how long.

Opening and playing, songs that follow by themselves, pause, next, double click, volume, J, a song that ends meanwhile, seeking, shuffle, repeat, the queue, queueing from J, the player's keys in every window, previous and restart, browsing with the arrow keys, stop, Delete, dragging songs, selecting several, adding while listening, playlists, mini mode, the playlist's window, and skins.

Found, and fixed. `tests/reorder.sh` tries all four:

- **Let go outside the window, the mouse was not heard.** The seek bar went back to where it was, and a song or the scroll bar was still held. Sliders and songs also stopped following the mouse there. They follow it now.
- **When a song ended, the list went to the next one,** also while somebody was looking for something else in it. The next click then hit another song.
- **After Delete,** Shift and a click selected only one song. It goes on from the gap now, and so do the arrow keys.
- **Up and Down** select a song if the playlist was clicked last. They always changed the volume.

A song that is on and is taken out of the list now plays to its end, as the owner of this project decided. `tests/taken out.sh` tries that.
