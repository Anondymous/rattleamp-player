# puff

Unpacks "deflate", the usual compression in zip files. Copied unchanged from `contrib/puff` in https://github.com/madler/zlib. Its author is Mark Adler, one of the two authors of zlib.

- Version: 2.3, from zlib 1.4 (tag `v1.4`, commit `99623ef7097352da7993ba614161fd6a311e046e`, 2026-11-04)
- sha256 of `puff.c`: `4247d373526e74d9ec5ae7a81dee201133d0679f500db9726fe6e54963e7d5ae`, and of `puff.h`: `969b7be2a930db0cdcb19b0e5b29ae6741f5a8f663b6dba6d647e12ec60cfa8e`. `build.sh` checks both.
- License: zlib's, at the top of `puff.h`

It is slower than zlib itself, but small enough to read, it never asks for memory, and it stops at the end of the room that it is given. Before moving to a newer one, wait 10 days, read what changed, and run `fuzz.sh`.
