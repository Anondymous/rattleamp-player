# What is proven

Rattle can check proofs about a program. This page says what has been proven about Rattleamp, what that rests on, and what is only tested. `./prove.sh` checks the proofs again in about a minute, and fails if one no longer holds.

## The short version

- **Proven:** Rattleamp's own Rattle code never reads or writes memory that it shouldn't. That kind of mistake is how a damaged or hostile music file usually takes over a program.
- **Proven:** the sound code hands on whole pieces of sound, of exactly the right size, and counts them right. It never believes that more was heard than was sent.
- **Checked for every input:** no bytes from Linux can make the part of the Windows program that decodes each message touch memory outside its own.
- **Assumed:** 52 promises about C code, which the proof can't look into. They were checked by reading and by trying.
- **Not proven:** that every feature works right, that the program never stops with an error, or that the sound never crackles.

## Proven

These hold for every song, skin, click and key, not only for the ones that were tried.

| What | Where it says so |
|---|---|
| None of Rattleamp's own functions, about 740, reads or writes outside of its memory, uses something of its own that is gone, or ends something twice | All of `src`. There is no `unsafe` code in it. |
| Text always ends the way that C needs it to, and is never longer than C's text library can count | `is_c_text`, in `src/sdl.rt` and `src/process.rt` |
| SDL is never asked to draw in an area so large that it would lose count and write outside of the picture | `is_small`, in `src/sdl.rt` |
| No window is ever larger than SDL can handle | `rattleamp_window`, `rattleamp_window_of` and `rattleamp_resize`, in `src/sdl.rt` |
| Each frame of a song becomes exactly one stereo frame for the speakers, 4 bytes | `Mix::apply`, in `src/mix.rt` |
| What is taken from the decoder is always whole frames, and never more than has arrived | `Source::whole_frames`, in `src/source.rt` |
| The player counts exactly as many frames as it makes ready for the speakers | `Player::queue`, in `src/player.rt` |
| Never more was heard than was sent, and what is counted as waiting is always the difference | `Ledger`, in `src/ledger.rt` |
| A report from Windows only ever moves that count forward, and only if it is about the sound since the last jump | `Ledger::told` |
| All of a piece of sound is sent to Windows and counted, or none of it | `Link::queue`, in `src/output.rt` |
| Each message to Windows adds exactly as many bytes as its kind should have | `src/wire.rt` |

A frame is one moment of sound: a left and a right sample.

## Checked for every input

The Windows program is C, which Rattle can't check. Its parts that count and read bytes are apart from the rest, and another tool, [CBMC](https://www.cprover.org/cbmc/), checks those: not by trying some inputs, but by working out all of them at once. `windows/check.sh` does it again in half a minute.

| What | Where |
|---|---|
| Any bytes at all from Linux are read safely, and only messages with allowed numbers are taken | `windows/wire.c` |
| Sound goes through the buffer once, in order, with nothing lost, repeated or overwritten. This was checked with a buffer of 8 bytes. The real one works the same way, but is too large to check. It was also checked one step at a time, not with both threads at work at once. | `windows/ring.c` |
| Windows never gets more sound than there is or than it has room for, and the count of what was heard never runs backwards | `windows/turn.c` |

## Assumed

A proof stops where Rattle ends. For each C function that Rattleamp calls, `src/sdl.rt` or `src/process.rt` promises when it is safe to call. The check takes that at its word, and proves that Rattleamp keeps to it. **If a promise is wrong, or that C code has a mistake of its own, the proofs don't help.** So this is where a memory mistake in Rattleamp would most likely be now:

- **SDL and its text library,** which show the window and play the sound, and what they use themselves. The promises were compared with SDL's source code, and tried with odd numbers. That found three that were wrong. None of them could happen in Rattleamp as it was, and all three were put right.
- **About 290 lines of C of our own inside Linux,** in `window/window.c`, `window/wires.c` and `decoder/start.c`.
- **About 350 lines that talk to Windows itself,** in `windows/main.c` and `windows/letters.c`. No tool checked these. They were read by reviewers, and run on an imitation of Windows.
- **The three font files are ours.** The library that reads them isn't made for hostile ones, and they come with Rattleamp.
- **Windows, pictures and fonts are the real ones.** The check knows that Rattleamp never uses one after ending it, and never ends one twice. It doesn't know that each really came from SDL. That holds because nothing in the code can make one: `./prove.sh` also refuses any `unsafe` code, and anything but the bare names in `src/sdl/handle.rt`.
- **The order in which things end.** SDL ends the pictures of a window along with that window, and every window when it stops itself. The check doesn't know that. `Session` and `Sheet` in `src/sdl.rt` see to it that pictures end first and SDL last. Reviewers read that part closely.
- **Rattle itself.** It is an experiment that nobody maintains, and its authors list known mistakes in it.

## Only tested

`./test.sh` tries these, with many files and clicks. That shows that they worked each time, not that they always will.

- That the right songs play in the right order, and that every button, key and window does what it should.
- That each sample comes from the right place in the song, in order, also from one song to the next. A test compares what the speakers get with the song, sample for sample, also on the way through Windows.
- That damaged files give an error message.

## Not covered

- **The program that you run.** The check is about the source code. The program is made from it by Rattle's fast way of building, which checks no proofs. Rattle can also give a "verdict" on a finished program. That was never done.
- **The decoder,** which is C. It is the only part that looks inside music files and skins, and it is locked in: it can only read the one file and send sound or pictures back. The proofs are a second wall behind that one.
- **Stopping with an error.** On purpose, Rattleamp stops if it would ever use a wrong place in a list or run out of memory. The proofs don't say that this never happens.
- **Timing.** No proof says that sound arrives in time, so none of this proves that it never crackles. Instead, the Windows program counts each time that the sound really ran out. **About this song** (Alt and 3) shows that number.

## How we know that the check works

`tests/proofs.sh` plants fourteen mistakes in copies of the code, one at a time, such as text without its end, a picture that is ended twice, or one frame that isn't counted. The check has to refuse each of them.
