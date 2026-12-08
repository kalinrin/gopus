# gopus

Go bindings for the [Opus](https://opus-codec.org/) audio codec.

This module links against prebuilt static Opus libraries (**Opus 1.6.1**) via
cgo, so you can encode and decode Opus audio directly from Go without shipping
any extra DLLs or shared libraries.

## Supported platforms

| OS      | Arch  | Library                              | Toolchain for cgo            |
|---------|-------|--------------------------------------|------------------------------|
| Windows | amd64 | `opus/lib/windows_amd64/libopus.a`   | llvm-mingw (`clang`/`gcc`)   |
| Linux   | amd64 | `opus/lib/linux_amd64/libopus.a`     | any gcc or clang             |

Other platforms (macOS, 32-bit, arm, ...) are **not supported**.

## Project layout

```
gopus/
├── go.mod
├── opus_nonshared.go         # bindings, static link (windows/amd64, linux/amd64)
├── gopus_test.go             # encode/decode round-trip tests
├── scripts/                  # build scripts for the static libraries
└── opus/
    ├── include/              # Opus public headers (opus.h, opus_defines.h, ...)
    └── lib/
        ├── windows_amd64/libopus.a   # COFF, built with llvm-mingw clang
        └── linux_amd64/libopus.a     # ELF, built with gcc/clang (-fPIC)
```

The `#cgo` directives in `opus_nonshared.go` are filtered by GOOS, so each
platform automatically links its own archive. The static libraries and headers
under `opus/` are bundled with the module, so `go build` works out of the box
as long as you have a working C toolchain.

## Requirements

- Go with cgo enabled (`CGO_ENABLED=1`).
- A C compiler:
  - **Windows**: an mingw-based toolchain (e.g. `clang` / `gcc` from
    **llvm-mingw**). The C compiler used by cgo must belong to the same
    toolchain family that produced the `.a` (llvm-mingw). Mixing MSVC with a
    mingw `.a` will fail to link.
  - **Linux**: any gcc or clang. Unlike Windows, there is no toolchain-family
    split on Linux — a clang-built `.a` links fine with gcc and vice versa.
    No `libopus-dev` / pkg-config installation is needed.

## Usage

Windows (cmd):

```cmd
set CGO_ENABLED=1
set CC=clang
go run .
```

Linux:

```sh
CGO_ENABLED=1 go run .
```

Minimal encode → decode example:

```go
package main

import (
	"fmt"

	gopus "github.com/kalinrin/gopus"
)

func main() {
	const (
		sampleRate = 48000 // Hz
		channels   = 1
		frameSize  = 960 // samples per channel (20 ms @ 48 kHz)
	)

	enc, err := gopus.NewEncoder(sampleRate, channels, gopus.Voip)
	if err != nil {
		panic(err)
	}
	dec, err := gopus.NewDecoder(sampleRate, channels)
	if err != nil {
		panic(err)
	}

	// A frame of PCM (int16) samples. Here it is just silence.
	pcm := make([]int16, frameSize*channels)

	// Encode one frame into an Opus packet (max 4000 bytes buffer).
	packet, err := enc.Encode(pcm, frameSize, 4000)
	if err != nil {
		panic(err)
	}

	// Decode the packet back into PCM.
	out, err := dec.Decode(packet, frameSize, false)
	if err != nil {
		panic(err)
	}

	fmt.Printf("encoded %d bytes, decoded %d samples\n", len(packet), len(out))
}
```

## Rebuilding the static libraries

Both libraries are built from the [xiph/opus](https://github.com/xiph/opus)
source tree at tag **v1.6.1** (float, x86 SSE/SSE2/SSE4.1/AVX2 with run-time
CPU dispatch, no DNN/DRED), using the scripts bundled in `scripts/` — copy
them into the root of your opus checkout before running. Always build both
platforms from the same tag. The SIMD variants are dispatched at run time
(RTCD), so the same `.a` works on old and new CPUs alike; on Linux
`SIMD=0 sh build_static_opus_linux.sh` builds a generic-C-only baseline.

### Windows (llvm-mingw)

```cmd
git checkout v1.6.1
build_static_opus.bat
copy build\lib\libopus.a <gopus>\opus\lib\windows_amd64\libopus.a
```

### Linux (WSL2 recommended)

WSL2 is a lightweight Linux environment built into Windows — no full VM
needed, and you can also run the tests there:

```sh
# one-time setup in an admin PowerShell:  wsl --install -d Ubuntu
# inside WSL (replace /path/to with your checkout locations):
sudo apt install build-essential
cd /path/to/opus
git checkout v1.6.1
sh build_static_opus_linux.sh
cp build/lib/libopus.a /path/to/gopus/opus/lib/linux_amd64/libopus.a

# verify on real Linux:
cd /path/to/gopus
CGO_ENABLED=1 go test ./...
```

### Linux, cross-compiled on Windows (no WSL)

With [zig](https://ziglang.org/download/) on PATH (`zig cc` bundles clang and
the Linux/glibc headers, so it cross-compiles out of the box):

```cmd
git checkout v1.6.1
build_static_opus_linux_zig.bat
copy build\lib-linux\libopus.a <gopus>\opus\lib\linux_amd64\libopus.a
```

Note that this produces the library but cannot run the Linux tests; use WSL2
or a Linux machine for that. This zig variant builds a generic-C-only
library (no SIMD); use the WSL2 route above for the RTCD build.

## API overview

**Encoder**

```go
enc, err := gopus.NewEncoder(sampleRate, channels int, app gopus.Application)
packet, err := enc.Encode(pcm []int16, frameSize, maxDataBytes int) ([]byte, error)

enc.SetBitrate(bitrate int)   // bits per second, or gopus.BitrateMaximum
enc.Bitrate() int
enc.SetVbr(vbr bool)
enc.SetApplication(app gopus.Application)
enc.Application() gopus.Application
enc.ResetState()
```

**Decoder**

```go
dec, err := gopus.NewDecoder(sampleRate, channels int)
pcm, err := dec.Decode(data []byte, frameSize int, fec bool) ([]int16, error)
dec.ResetState()
```

**Helpers & constants**

```go
n, err := gopus.CountFrames(data []byte) // number of Opus frames in a packet

// Application modes:
gopus.Voip
gopus.Audio
gopus.RestrictedLowDelay
```

`Encode`/`Decode` return one of the exported errors (`gopus.ErrBadArgument`,
`gopus.ErrInvalidPacket`, ...) when the underlying Opus call fails.

## License

The Go bindings are provided under this repository's license. Opus itself is
distributed under the BSD-3-Clause license by the Xiph.Org Foundation.
