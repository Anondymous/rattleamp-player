# Rattleamp

**A small, retro MP3 player whose Rattle code is proven memory safe.**

| Its own look | The same songs, with a skin on |
|---|---|
| ![The player and its playlist in Rattleamp's own look](docs/player.png) | ![The player and its playlist in a dark blue skin](docs/skinned.png) |

Rattleamp plays folders of MP3s on Windows and Linux. It looks like it's from the late nineties, is drawn sharp for a 4K screen, and **supports classic `.wsz` skins**.

The skin in the second picture was drawn for this page. No skins come with Rattleamp apart from a plain one that fills in what others lack.

It is written in [Rattle](https://github.com/anthropics/rattle), an experimental language from Anthropic that looks like Rust. In Rattle, a program can carry mathematical proofs about itself, and a checker goes through them. This project is an attempt to use that for an everyday program with windows, sound and untrusted files, not for a small example.

It is a hobby project. Rattle itself is a research preview that nobody maintains, so please don't build anything important on this.

## What it does

- Plays MP3s without a gap between songs, with all songs about equally loud
- Playlist with drag and drop, a queue, shuffle, repeat, sorting, and `.m3u` playlists
- Finds a song as you type (press J)
- Spectrum bars, a wave display, and a mini mode
- Playlist window that docks to the player or comes off
- **Skins:** put classic `.wsz` skins in a folder, press K, and go through them with the arrow keys
- Remembers nothing between runs, goes on no network, and never changes a music file

[Manual.md](Manual.md) has every key and window.

## More screenshots

**Finding a song as you type**

<img src="docs/search.png" width="480" alt="The search window, with three songs found for the letters c and o">

**Mini mode**

![The player as a thin bar with the time, the song and a few keys](docs/mini.png)

## What is verified

"Verified" can mean many things, so here is what it means here, from strongest to weakest.

| How sure | What | How |
|---|---|---|
| **Proven** | None of Rattleamp's own Rattle code (about 740 functions) reads or writes memory that it shouldn't, whatever the song, skin, click or key | Rattle's proof checker |
| **Proven** | Sound is handed on in whole pieces of exactly the right size, and counted right. It never believes that more was heard than was sent. | Rattle's proof checker |
| **Checked for every input** | No bytes from Linux can make the part of the Windows program that decodes each message touch memory outside its own | [CBMC](https://www.cprover.org/cbmc/), which works out all inputs at once |
| **Tested** | The right songs play in the right order, every key and window does its job, and what reaches the speakers matches the song sample for sample | Automatic tests that click, type and listen, on an imitation of Windows' side |
| **Assumed** | 52 promises about the C code that Rattleamp calls, such as the library that draws its windows | Read closely and tried, but not proven |

**What is not verified:**

- That the program never stops with an error. When something is badly wrong, it stops on purpose instead of going on with bad data.
- The MP3 decoder, which is C. It is locked in a process of its own instead (see below).
- The rest of our own C: about 290 lines inside Linux, and 350 that talk to Windows. They were read and tried, but no tool checked them.
- The finished program file. The proofs are about the source code, and the fast way of building it checks no proofs.
- That sound always arrives in time.
- Rattle itself, whose authors list known mistakes in it.

To see that the check really notices mistakes, a test plants fourteen of them, one at a time, and each has to be refused. [What is proven.md](What%20is%20proven.md) has the full story, with the place in the code for each claim.

## How it works

```mermaid
flowchart LR
  file["MP3 or skin<br>(not trusted)"] --> decoder
  subgraph linux["Linux, inside Windows (WSL2)"]
    decoder["Decoder<br>C, locked down<br>not proven"] -->|"plain sound<br>and pictures"| player["Player<br>Rattle<br>proven memory safe"]
  end
  player -->|sound| exe["Rattleamp.exe<br>C, its message decoding<br>checked for every input"]
  exe --> speakers["Speakers"]
  exe -->|"what was heard"| player
```

- **The player** (`src/`, Rattle) is the windows, the playlist and all the logic. It never looks inside a music file.
- **The decoder** (`decoder/`, C) turns an MP3 into plain sound. It is started anew for each song and locks itself down: it can only read that one file, send sound back, and exit. A damaged or hostile file should at worst spoil that song. Skins are read the same way.
- **`Rattleamp.exe`** (`windows/`, C) plays the sound, because sound that takes WSL's own path can crackle. It starts the player in Linux and tells it 50 times a second what was heard. It opens no files and no network. On a Linux PC it isn't needed: there, the player gives the sound to SDL, the library that also shows its windows.

That is about 12,000 lines of Rattle and 2,000 lines of C, besides the libraries under [Credits](#credits).

The look is in one place: colors, sizes, fonts and positions in `src/look.rt`, the shapes of the keys in `src/art.rt`, and skins in `src/classic.rt`.

## Install on Windows

You need a PC with an Intel or AMD processor, Windows 11 (or a Windows 10 that can show Linux windows), and Ubuntu 24.04 inside it. Rattleamp has not been tried on other versions of Ubuntu, or on many PCs. If you get stuck, open an issue.

1. **Get Ubuntu 24.04.** Open Terminal and run the line below. Restart if it asks you to, and choose a name and password for Linux.

   ```
   wsl --install Ubuntu-24.04 --name Ubuntu
   ```

   The name matters: the installer looks for a Linux called `Ubuntu`. A plain `wsl --install` gives you a newer version. If you already have one called `Ubuntu`, `wsl -d Ubuntu -e cat /etc/os-release` shows its version. Another version may work, but hasn't been tried.

   If it doesn't know `--name`, run `wsl --update` and try again. If WSL isn't there at all, run `wsl --install --no-distribution` first, and restart.
2. **Get Rattleamp.** Download the newest zip from this repo's **Releases** and unpack it. Keep its files together.
3. **Run `install.cmd`.** It installs two standard Linux packages and Rattleamp, and puts a shortcut on your desktop. Windows may say that it protected your PC, because the program has no paid signature. If you trust this repo, click **More info** and then **Run anyway**. On a PC with Smart App Control on, Windows may block it without that choice. Then Rattleamp can't run there.
4. **Run `copy music.cmd`** to copy a folder of MP3s into Linux. Your originals stay as they are. Run it again whenever there is new music. `copy skins.cmd` does the same for skins.
5. Start **Rattleamp** from the desktop.

To update, download the newer zip and run `install.cmd` again.

**If no window shows,** Linux windows may be turned off: look for `guiApplications=false` in the file `.wslconfig` in your user folder. That setting is for the whole Ubuntu: while it is on, every program in it can also use the Windows clipboard and the microphone.

## Install on Linux

You need a PC with an Intel or AMD processor. These steps were tried on Ubuntu 24.04. Other versions need glibc 2.34 or newer, and haven't been tried.

1. **Get SDL,** the library that shows the windows and plays the sound:

   ```
   sudo apt install libsdl2-2.0-0 libsdl2-ttf-2.0-0
   ```

   Outside Ubuntu and Debian, look for the packages of SDL2 and SDL2_ttf.
2. **Get Rattleamp.** Download the zip with the highest build number from this repo's **Releases**. Only `rattleamp.tar` in it is for Linux. In the folder where the zip is, with its own name in the first line:

   ```
   unzip Rattleamp.build.34.2026-12-26.zip rattleamp.tar
   mkdir -p ~/rattleamp
   tar -xf rattleamp.tar -C ~/rattleamp
   ```
3. **Start it** with a folder of MP3s:

   ```
   ~/rattleamp/rattleamp ~/Music
   ```

Skins go in the folder `~/skins`, and playlists that you save go in `~/playlists`. To update, do step 2 again. To remove it, delete `~/rattleamp`.

## Get the compiler

Rattle has no ready-made compiler, so it has to be built once. On Windows, with Ubuntu in WSL2:

1. Install a C compiler: `wsl -u root apt-get install -y build-essential`
2. Give WSL at least 32 GB of memory.
3. Run `setup\build compiler.cmd` and leave its window open. It took 3 hours and 15 minutes on a six-core desktop PC with 40 GB of memory.

The compiler and everything it needs go in `~/rattleamp-build` inside Linux. The log and a copy of the compiler are saved in `setup`. The build works with Windows drives closed off from Linux, and never needs them.

## Build and test

Run these inside Linux, in a copy of this repo there. They need the packages `build-essential`, `python3`, `libsdl2-dev`, `libsdl2-ttf-dev`, `libxext-dev`, `pkg-config` and, for the tests, `ffmpeg`, `xvfb`, `xdotool`, `imagemagick`, `openbox`, `x11-utils` and `xterm`.

- `./build.sh` makes `build/rattleamp`, and beside it the decoder and the fonts. They have to stay together.
- `./test.sh` builds it and runs every test, without a real screen or speakers. It takes about fifteen minutes. `tests/wsl.sh` tries the windows on a desktop that treats them as the one in WSL does (`tests/wsl desktop.c`), which is odd in ways that have broken this player before.
- `tests/windows program.sh` tries `Rattleamp.exe` itself, with `wine`. `windows/build.sh` makes it, with `gcc-mingw-w64-x86-64`.
- `./fuzz.sh` looks for damaged MP3s that break the decoder.
- `./prove.sh` has Rattle check the proofs. [What is proven.md](What%20is%20proven.md) says what that means. It needs the "proof kit", a folder of about 1.2 GB with Rattle's compiler and its own proofs. It isn't in this repo; `setup/make proof kit.sh` says how it is made. Put it in `~/rattleamp-build/proof kit`, or set `KIT` to where it is.
- `windows/check.sh` checks the parts of `Rattleamp.exe` that count and read bytes, with the package `cbmc`.
- `tests/proofs.sh` plants mistakes in a copy, to see that `./prove.sh` notices them.

If the compiler is somewhere else, set `RATTLE` to the `rattle` folder of Rattle's source.

To make the installer, run `./pack.sh`. It needs `gcc-mingw-w64-x86-64` too. It puts everything in `build/for Windows`, and the same files in one zip, such as `build/Rattleamp build 34 2026-12-26.zip`. The build's number and date come from `setup/build.txt`.

## How it was made

Claude, Anthropic's AI model, wrote the code, the proofs and the tests. A person decided what it should do and how it should look, and tried it out. Each larger change was graded for clean code and for security by another Claude that hadn't written it.

## License

[MIT](LICENSE): use it, change it and share it as you like, as long as the license stays with it. It covers Rattleamp's own code and pictures. The parts under Credits keep their own licenses.

## Credits

- [Rattle](https://github.com/anthropics/rattle) by Anthropic: the language and its library (Apache 2.0)
- [minimp3](https://github.com/lieff/minimp3): the MP3 decoder (CC0)
- [puff](https://github.com/madler/zlib/tree/develop/contrib/puff) by Mark Adler: unpacks skins (zlib license)
- [Barlow](https://github.com/jpt/barlow) by Jeremy Tribby: the font (SIL Open Font License)
- [SDL](https://www.libsdl.org): shows the windows (zlib license)
