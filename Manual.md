# Manual

How to use Rattleamp. [README.md](README.md) says what it is and how to install it.

The shortcut on the desktop opens `~/music` inside Linux, which is where `copy music.cmd` puts your songs. If you built Rattleamp yourself, `build/rattleamp "path/to/music"` opens a folder of MP3s, or a playlist. Double click a song to play it, and the rest of the folder follows. The eject key, a triangle over a line, goes to another folder inside the one that it was started with, never above it. Pressed again, it goes back to the songs. Up, Down and Enter work there too: Enter does what a click on that row does. Given one MP3 instead, it plays that.

The keys:

| Key | What it does |
|---|---|
| J | Opens a window for finding a song |
| Q | Puts the selected songs in the queue, to play next, or takes them out again |
| Left, Right | 5 seconds back or on |
| Up, Down | Volume. If the playlist was clicked last, selects the song above or below, and Enter plays it. In the menu, the folders, the playlists and the skins, moves the choice |
| Page Up, Page Down, Home, End | Scrolls the playlist. In the menu, the folders, the playlists and the skins, moves the choice |
| Z, X, C, V, B | Previous, play, pause, stop, next |
| S, R | Shuffle, repeat |
| E | Even volume, on or off |
| Shift and Left, Shift and Right | Moves the sound to one side |
| Space | Play or pause |
| Ctrl and V | Stops after this song |
| Ctrl and J | Jumps to a time in the song: type 90 or 1:30 |
| Alt and 3 | About this song: album, year, bitrate, and where its file is |
| Ctrl and W | Mini mode: the player shrinks to a bar and the playlist goes away, and back |
| Ctrl and Shift and W | Shrinks the playlist to a bar, and back |
| Alt and E | Hides the playlist, or shows it |
| Ctrl and Shift and D | Docks the playlist beside the player, or under it again |
| M | Everything that can be done, with the keys for it. So does the key at the top left. |
| K | The skins: Up and Down change the look at once, Enter goes back to the songs. |
| Ctrl and D | A skin in another size |

Songs in the queue have another color behind them, and their turn at the end, such as [1]. A right click does the same as Q. The mouse wheel turns the volume if the player was clicked last, and scrolls the playlist if that was. While the wheel or a key changes the volume, the player says how loud it is, except in mini mode. A click on the clock shows the time that is left. A click on the moving bars shows the sound as a wave, then nothing, then the bars again.

In the window for finding a song, type parts of its title, artist or file name, in any order. A click or Up and Down choose one of the songs it finds. Its keys work on that one:

| Key | Also |
|---|---|
| Queue file | Alt and Q, or Shift and Enter |
| Move after current: it plays next | Alt and M, or Ctrl and Enter |
| Jump to file: plays it, and shows it in the playlist | Alt and J, Enter, or a double click |
| Close | Alt and C, or Escape |

Ctrl and A selects all that was typed there, and the next letter replaces it. While that window is open, the keys are for whichever window was clicked last. J brings them back to it.

The eject key can also play a folder with everything in the folders inside it. A click on **+ Add**, at the right end of that row, adds the songs to the end of the list instead.

The keys under the list open more keys above them:

- **Add:** a folder, or a single file. This only ever adds to the list.
- **Remove:** the selected songs, all, or all but the selected ones (crop). *Misc* removes songs whose files are gone, and songs that are in the list twice.
- **Select:** all, none, or the others instead (invert).
- **Misc:** sorts the list, tells about a song, or shows everything that can be done (*More*).
- **List:** a new list, or saves or loads a playlist.

A click selects a song. Ctrl and click adds one to those, and Shift and click all of them in between. Drag a song up or down to move it, and all that are selected with it. Above or below the list, the mouse scrolls it. When a song ends, the list goes along to the next one, but not within 10 seconds after you scrolled or clicked in it. None of this ever changes or deletes a music file, or the song that is on: taken out of the list, it plays to its end, and then what took its place follows.

| Key | What it does to the list |
|---|---|
| Delete | Removes the selected songs. Their files stay, and a song that is on plays to its end. |
| Ctrl and N | Removes all songs |
| Ctrl and Delete | Removes all but the selected songs |
| Alt and Delete | Removes the songs whose files are gone |
| Shift and Delete | Leaves one of each song. The one that is on stays. |
| Ctrl and A, Escape, Ctrl and I | Selects all, none, or the others instead |
| Enter | Plays the selected song |
| Alt and Up, Alt and Down | Moves the selected songs |
| Ctrl and Shift and 1, 2 | Sorts by title, by file name |
| Ctrl and R, Ctrl and Shift and R | Turns the order around, mixes it |

A song shows the artist and title from its tag, or its file name if it has none. The list is in the order of the file names, so that "Track 2" comes before "Track 10". Links to other places are left out.

**Even volume** is on at the start: all songs play about equally loud. The player measures each song just before it plays, the same way that streaming services do. Loud ones are turned down, and quiet ones up, but never so far that they distort. So new music plays more quietly than with it off, and your speakers can be turned up. Songs that run into each other, as on a live album, keep one level. Of a very long file only the first ten minutes are measured. A damaged song can't always be measured, and is then turned down by half.

Songs follow each other without a gap. MP3s have a little silence added at both ends, and that is left out when the file says how long it is. Two songs only join like this if they have the same sample rate, and are both stereo or both mono.

The window has no Windows frame. Drag its title bar to move it.

## The playlist's window

The playlist is docked under the player at first, and moves along with it. Drag it by its title bar and it comes off as a window of its own. Drop it with an edge within about half an inch of the player's bottom, left or right edge, and at least half of the shorter one along the other, and it docks there: it goes to the exact place by itself, and both windows get a golden edge for a moment. While it is being pulled off the player, it already does that before you let go, but not back under the player until it has been further away. Dragged later, it can only do so once you let go, as WSL doesn't tell of a drag before its end. At a side the tops are level. **PL** on the player hides the playlist and shows it again.

The dark corner at the bottom right makes the playlist taller, and wider while it is not under the player. It never gets taller than the screen. The two keys at its top right shrink it to a bar and hide it.

Closing the player, or minimizing it with its own key, does the same to the playlist. (Minimized from the taskbar, a playlist in a window of its own stays: WSL never tells.) Mini mode hides it, and it comes back as it was.

## Playlists

Ctrl and S saves the list as a playlist, and Ctrl and O shows the playlists that there are. They are `.m3u8` files in `~/playlists` inside Linux; `.m3u` files that are put there work too. Nothing is saved unless you ask.

A playlist only holds where the songs are. One that was made in Windows works if its songs are named from where the playlist is (such as `Band\Song.mp3`) and lie there in Linux too, but not if it says `C:\`. Open the folders here and save a new one instead.

## Skins

Rattleamp can wear classic `.wsz` skins (the newer `.wal` kind doesn't work). Put them in `~/skins` inside Linux, or on Windows run `copy skins.cmd`, and press K. A `.zip` with a skin in it works too, but `copy skins.cmd` only copies `.wsz` files, so put it in `~/skins` yourself. Each start has Rattleamp's own look again, unless you start it by hand inside Linux with `--skin "NAME OF THE SKIN"`.

- Every pixel of a skin becomes an even block of 3 by 3, so it is sharp but large. The songs' names are written smoothly.
- If a skin has an odd outline, its corners show.
- The menu key at the top left opens the skins. ADD, REM, SEL, MISC and LIST open the skin's own keys for the same things as in our look. PL hides the playlist and shows it. There is no equalizer: its switch, EQ, turns even volume on and off.
- What a skin lacks comes from a plain one that `assets/plain skin.py` draws.
