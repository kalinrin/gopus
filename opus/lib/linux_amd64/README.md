# linux_amd64

Place the Linux x86_64 static Opus library here as `libopus.a` (ELF, built with
gcc or clang, `-fPIC`).

Build it from the opus source tree (tag `v1.6.1`, same version as the Windows
library) with `build_static_opus_linux.sh` (bundled in the gopus repo under
`scripts/`), e.g. inside WSL2:

```sh
cd opus            # the xiph/opus checkout
git checkout v1.6.1
sh build_static_opus_linux.sh
cp build/lib/libopus.a <gopus>/opus/lib/linux_amd64/libopus.a
```

This directory only contains this README until the library is built and
committed.
