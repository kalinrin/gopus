#!/bin/sh
# ============================================================
#  Opus static library builder for Linux x64 (gcc / clang)
#  Output: build/lib/libopus.a
#  float / generic C + x86 SIMD (SSE / SSE2 / SSE4.1 / AVX2)
#  with run-time CPU detection (RTCD). No DNN/DRED.
#
#  Usage (native Linux, or WSL2 on Windows):
#    sh build_static_opus_linux.sh             # generic + SIMD (RTCD)
#    SIMD=0 sh build_static_opus_linux.sh      # generic C only (baseline)
#  Override tools:
#    CC=clang AR=llvm-ar RANLIB=llvm-ranlib sh build_static_opus_linux.sh
#
#  NOTE: check out the SAME opus version used for the Windows
#  library before building, e.g.:  git checkout v1.6.1
#  All source lists (including the SIMD groups) are read from
#  *_sources.mk, so they always match the checked-out version.
#
#  RTCD: all variants are compiled in; opus_select_arch() runs
#  CPUID once at encoder/decoder init and dispatches to the best
#  implementation the CPU supports. Old CPUs fall back to plain C.
#
#  -fPIC is required so the archive can be linked into PIE
#  executables (the default on most Linux distros / with cgo).
#
#  IMPORTANT: -msse / -msse2 / -msse4.1 / -mavx -mfma -mavx2 are
#  applied ONLY to the matching SIMD source files. Never add them
#  to the global CFLAGS: the compiler would then emit those
#  instructions in generic code too, crashing on older CPUs.
# ============================================================
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd "$ROOT"

CC=${CC:-cc}
AR=${AR:-ar}
RANLIB=${RANLIB:-ranlib}
SIMD=${SIMD:-1}

OBJ=build/obj
LIB=build/lib
OUTLIB=$LIB/libopus.a

CFLAGS="-O2 -DNDEBUG -DOPUS_BUILD -DVAR_ARRAYS -DHAVE_LRINTF -fPIC"
INCS="-Iinclude -I. -Icelt -Isilk -Isilk/float"

if [ "$SIMD" = "1" ]; then
  # OPUS_HAVE_RTCD      : enable run-time CPU detection / dispatch
  # CPU_INFO_BY_C       : use <cpuid.h> __get_cpuid_count in x86cpu.c
  # OPUS_X86_MAY_HAVE_* : compile the SIMD variants (dispatched at run time)
  CFLAGS="$CFLAGS -DOPUS_HAVE_RTCD -DCPU_INFO_BY_C"
  CFLAGS="$CFLAGS -DOPUS_X86_MAY_HAVE_SSE -DOPUS_X86_MAY_HAVE_SSE2"
  CFLAGS="$CFLAGS -DOPUS_X86_MAY_HAVE_SSE4_1 -DOPUS_X86_MAY_HAVE_AVX2"
fi

echo "============================================================"
echo "  CC      = $CC"
echo "  AR      = $AR"
echo "  OUTPUT  = $ROOT/$OUTLIB"
if [ "$SIMD" = "1" ]; then
  echo "  SIMD    = SSE / SSE2 / SSE4.1 / AVX2 (RTCD)"
else
  echo "  SIMD    = disabled (generic C baseline)"
fi
echo "============================================================"

command -v "$CC" >/dev/null 2>&1 || {
  echo "[ERROR] compiler '$CC' not found. Install build-essential (gcc) or clang." >&2
  exit 1
}

mkdir -p "$OBJ" "$LIB"

# Extract one variable's value from a Makefile fragment,
# joining backslash-continued lines. Strips CR for CRLF checkouts.
mk_var() {
  awk -v v="$2" '
    { sub(/\r$/, "") }
    $0 ~ "^"v"[ \t]*=" { sub(/^[^=]*=[ \t]*/, ""); inblock=1 }
    inblock {
      cont = ($0 ~ /\\[ \t]*$/)
      sub(/\\[ \t]*$/, "")
      printf "%s ", $0
      if (!cont) exit
    }' "$1"
}

# ---- baseline sources (always compiled with CFLAGS only) ----
SRC="$(mk_var celt_sources.mk CELT_SOURCES)
$(mk_var silk_sources.mk SILK_SOURCES)
$(mk_var silk_sources.mk SILK_SOURCES_FLOAT)
$(mk_var opus_sources.mk OPUS_SOURCES)
$(mk_var opus_sources.mk OPUS_SOURCES_FLOAT)"

SRC_SSE=""
SRC_SSE2=""
SRC_SSE41=""
SRC_AVX2=""

if [ "$SIMD" = "1" ]; then
  # RTCD support: CPU detection + dispatch tables (baseline flags).
  SRC="$SRC
$(mk_var celt_sources.mk CELT_SOURCES_X86_RTCD)
$(mk_var silk_sources.mk SILK_SOURCES_X86_RTCD)"

  # SIMD groups: each compiled with its OWN instruction-set flags.
  SRC_SSE=$(mk_var celt_sources.mk CELT_SOURCES_SSE)
  SRC_SSE2=$(mk_var celt_sources.mk CELT_SOURCES_SSE2)
  SRC_SSE41="$(mk_var celt_sources.mk CELT_SOURCES_SSE4_1)
$(mk_var silk_sources.mk SILK_SOURCES_SSE4_1)"
  SRC_AVX2="$(mk_var celt_sources.mk CELT_SOURCES_AVX2)
$(mk_var silk_sources.mk SILK_SOURCES_AVX2)
$(mk_var silk_sources.mk SILK_SOURCES_FLOAT_AVX2)"
fi

# ==================== compile ====================
N=0
OBJS=""

# compile_files <extra-flags> <files...>
compile_files() {
  extra=$1
  shift
  for f in "$@"; do
    N=$((N + 1))
    oname=$(printf '%s' "$f" | tr '/' '_')
    oname=${oname%.c}.o
    echo "  [CC] $f"
    $CC -c $CFLAGS $extra $INCS "$f" -o "$OBJ/$oname"
    OBJS="$OBJS $OBJ/$oname"
  done
}

compile_files "" $SRC
if [ "$SIMD" = "1" ]; then
  compile_files "-msse" $SRC_SSE
  compile_files "-msse2" $SRC_SSE2
  compile_files "-msse4.1" $SRC_SSE41
  compile_files "-mavx -mfma -mavx2" $SRC_AVX2
fi

# ==================== archive static lib ====================
echo
echo "  Archiving $N object files into $OUTLIB ..."
rm -f "$OUTLIB"
$AR rcs "$OUTLIB" $OBJS
$RANLIB "$OUTLIB"

[ -f "$OUTLIB" ] || {
  echo "*** ARCHIVE FAILED: $OUTLIB was not created ***" >&2
  exit 1
}

echo
echo "============================================================"
echo "  BUILD OK! compiled $N source files"
echo "  static lib: $ROOT/$OUTLIB"
if [ "$SIMD" = "1" ]; then
  echo "  SIMD:       SSE / SSE2 / SSE4.1 / AVX2, dispatched at run time"
fi
echo
echo "  Copy it into gopus:"
echo "    cp $OUTLIB <gopus>/opus/lib/linux_amd64/libopus.a"
echo "============================================================"
