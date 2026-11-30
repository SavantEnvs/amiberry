#!/usr/bin/env bash
# mayhem/build.sh — builds the amiberry fuzz harnesses and the upstream unit tests test.sh runs.
#
# Amiberry's real build (CMake) produces an SDL3/OpenGL GUI emulator, not a library, so — like
# upstream's own tests/test_*.sh — the fuzzed subsystems are compiled from their sources directly:
# the zfile archive/disk-image layer with every bundled decoder (zip, 7z/xz, lzx, lha via
# external/lhasa, dms, wrp, fdi2raw), the SCP reader, the RP9 manifest parser and the GDB
# protocol session. All of it is built with $SANITIZER_FLAGS. Outputs go to mayhem/out (gitignored).
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
: "${SRC:=/mayhem}"
cd "$SRC"

OUT="$SRC/mayhem/out"
OBJ="$SRC/mayhem/obj"
mkdir -p "$OUT" "$OBJ/fuzz" "$OUT/tests"

SDL_CFLAGS=$(pkg-config --cflags sdl3)
SDL_LIBS=$(pkg-config --libs sdl3)
FUZZ_CFLAGS="-O1 $SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link -w"
ZINC="-Isrc -Isrc/include -Isrc/osdep -Isrc/threaddep -Isrc/archivers -Iexternal/lhasa/lib -Iexternal/lhasa/lib/public $SDL_CFLAGS"

C_SRCS=""
for f in 7zAlloc 7zArcIn 7zBuf 7zBuf2 7zCrc 7zCrcOpt 7zDec 7zStream Alloc Bcj2 Bra Bra86 BraIA64 \
	CpuArch Delta Lzma2Dec LzmaDec Ppmd7 Ppmd7Dec Sha256 Xz XzCrc64 XzCrc64Opt XzDec; do
	C_SRCS="$C_SRCS src/archivers/7z/$f.c"
done
for f in crc16 ext_header lha_decoder lha_endian lha_file_header lha_input_stream lha_basic_reader \
	lha_reader macbinary null_decoder lh1_decoder lh5_decoder lh6_decoder lh7_decoder lhx_decoder \
	lk7_decoder lz5_decoder lzs_decoder pm1_decoder pm2_decoder lha_arch_unix; do
	C_SRCS="$C_SRCS external/lhasa/lib/$f.c"
done
CXX_SRCS="src/zfile.cpp src/zfile_archive.cpp src/crc32.cpp src/osdep/charset.cpp src/fdi2raw.cpp src/scp.cpp
	src/archivers/lzx/lzx.cpp src/archivers/zip/unzip.cpp src/archivers/lha/uae_lha.cpp src/archivers/wrp/warp.cpp
	src/archivers/dms/crc_csum.cpp src/archivers/dms/getbits.cpp src/archivers/dms/maketbl.cpp
	src/archivers/dms/pfile.cpp src/archivers/dms/tables.cpp src/archivers/dms/u_deep.cpp
	src/archivers/dms/u_heavy.cpp src/archivers/dms/u_init.cpp src/archivers/dms/u_medium.cpp
	src/archivers/dms/u_quick.cpp src/archivers/dms/u_rle.cpp mayhem/harnesses/zfile_stubs.cpp"

objname() { echo "$OBJ/fuzz/$(echo "$1" | tr '/' '_').o"; }

# Sanitized + coverage-instrumented zfile stack (one object per source, parallel).
pids=()
for f in $C_SRCS; do
	$CC $FUZZ_CFLAGS -Isrc/archivers/7z -Iexternal/lhasa/lib -Iexternal/lhasa/lib/public -c "$f" -o "$(objname "$f")" &
	pids+=($!)
	if [ ${#pids[@]} -ge "$MAYHEM_JOBS" ]; then wait "${pids[0]}"; pids=("${pids[@]:1}"); fi
done
for f in $CXX_SRCS; do
	$CXX -std=c++17 -pthread $FUZZ_CFLAGS $ZINC -c "$f" -o "$(objname "$f")" &
	pids+=($!)
	if [ ${#pids[@]} -ge "$MAYHEM_JOBS" ]; then wait "${pids[0]}"; pids=("${pids[@]:1}"); fi
done
for p in "${pids[@]}"; do wait "$p"; done
ZOBJS=""
for f in $C_SRCS $CXX_SRCS; do ZOBJS="$ZOBJS $(objname "$f")"; done

$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -c mayhem/lsan_off.cc -o "$OBJ/lsan_off.o"
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$OBJ/standalone_main.o"

link_both() { # name objects... -- extra libs
	local name=$1; shift
	$CXX $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE -pthread "$@" "$OBJ/lsan_off.o" -o "$OUT/$name"
	$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -pthread "$OBJ/standalone_main.o" "$@" "$OBJ/lsan_off.o" -o "$OUT/$name-standalone"
}

for h in fuzz_zfile_archive fuzz_zfile_image fuzz_fdi2raw fuzz_scp; do
	$CXX -std=c++17 -pthread $FUZZ_CFLAGS $ZINC -Imayhem/harnesses -c "mayhem/harnesses/$h.cpp" -o "$OBJ/$h.o"
	link_both "$h" "$OBJ/$h.o" $ZOBJS $SDL_LIBS -lz
done

# RP9 manifest (rp9_manifest.cpp + bundled tinyxml2).
for f in src/osdep/rp9_manifest.cpp src/tinyxml2.cpp mayhem/harnesses/fuzz_rp9_manifest.cpp; do
	$CXX -std=c++17 $FUZZ_CFLAGS -Isrc/include -Isrc/osdep -c "$f" -o "$(objname "$f")"
done
link_both fuzz_rp9_manifest "$(objname src/osdep/rp9_manifest.cpp)" "$(objname src/tinyxml2.cpp)" \
	"$(objname mayhem/harnesses/fuzz_rp9_manifest.cpp)"

# GDB remote protocol session.
for f in src/gdb_protocol.cpp mayhem/harnesses/fuzz_gdb_protocol.cpp; do
	$CXX -std=c++17 $FUZZ_CFLAGS -Isrc -c "$f" -o "$(objname "$f")"
done
link_both fuzz_gdb_protocol "$(objname src/gdb_protocol.cpp)" "$(objname mayhem/harnesses/fuzz_gdb_protocol.cpp)"

# WHDLoad .info icon parser (header-only) and the ZZ9000 SDK transport-stream demuxer.
$CXX -std=c++17 $FUZZ_CFLAGS -Isrc/osdep -c mayhem/harnesses/fuzz_whdload_icon.cpp -o "$OBJ/fuzz_whdload_icon.o"
link_both fuzz_whdload_icon "$OBJ/fuzz_whdload_icon.o"
for f in src/zz9000_sdk_ts.cpp mayhem/harnesses/fuzz_zz9000_ts.cpp; do
	$CXX -std=c++17 $FUZZ_CFLAGS -Isrc/include -c "$f" -o "$(objname "$f")"
done
link_both fuzz_zz9000_ts "$(objname src/zz9000_sdk_ts.cpp)" "$(objname mayhem/harnesses/fuzz_zz9000_ts.cpp)"

# MAME CHD reader (src/archivers/chd, built as the libretro Makefile does: bundled dr_flac, unix osd).
# UBSan's alignment check is relaxed for this target only: chdcodec.cpp's lzma_allocator::fast_alloc
# returns `uint32_t* + 1` (4-byte aligned) for LzmaEnc's 8-byte-aligned CLzmaEnc, so every LZMA-coded
# CHD (chdman's default for CDs) would stop at LzmaEnc.c on its first input. Everything else halts.
CHD_CFLAGS="$FUZZ_CFLAGS -fno-sanitize=alignment"
CHD_INC="-Isrc -Isrc/include -Isrc/osdep -Isrc/threaddep -Isrc/archivers -Isrc/archivers/chd -Isrc/archivers/7z -Ilibretro \
	-DCHD_FLAC_PLATFORM_HEADER=\"flac_platform_internal_libretro.h\" -DUTF8PROC_STATIC -D_FILE_OFFSET_BITS=64 $SDL_CFLAGS"
mkdir -p "$OBJ/chd"
CHD_OBJS=""
pids=()
for f in avhuff bitmap cdrom chd chdcd chdcodec corealloc corefile corestr flac harddisk hashing huffman md5 \
	osdcore osdlib_unix osdsync palette posixdir posixfile posixptty posixsocket strconv strformat unicode vecstream; do
	$CXX -std=c++17 $CHD_CFLAGS $CHD_INC -c "src/archivers/chd/$f.cpp" -o "$OBJ/chd/$f.o" &
	pids+=($!); CHD_OBJS="$CHD_OBJS $OBJ/chd/$f.o"
done
$CC $CHD_CFLAGS -DUTF8PROC_STATIC -c src/archivers/chd/utf8proc.c -o "$OBJ/chd/utf8proc.o" &
pids+=($!); CHD_OBJS="$CHD_OBJS $OBJ/chd/utf8proc.o"
for f in 7zAlloc 7zCrc 7zCrcOpt CpuArch LzmaDec LzFind LzmaEnc Alloc Bra86 Delta; do
	$CC $CHD_CFLAGS -Isrc/archivers/7z -c "src/archivers/7z/$f.c" -o "$OBJ/chd/7z_$f.o" &
	pids+=($!); CHD_OBJS="$CHD_OBJS $OBJ/chd/7z_$f.o"
done
$CXX -std=c++17 $CHD_CFLAGS $CHD_INC -Imayhem/harnesses -c mayhem/harnesses/fuzz_chd.cpp -o "$OBJ/chd/fuzz_chd.o" &
pids+=($!)
for p in "${pids[@]}"; do wait "$p"; done
link_both fuzz_chd "$OBJ/chd/fuzz_chd.o" $CHD_OBJS $SDL_LIBS -lz

# INI reader.
for f in src/ini.cpp mayhem/harnesses/fuzz_ini.cpp; do
	$CXX -std=c++17 -pthread $FUZZ_CFLAGS $ZINC -Imayhem/harnesses -c "$f" -o "$(objname "$f")"
done
link_both fuzz_ini "$(objname src/ini.cpp)" "$(objname mayhem/harnesses/fuzz_ini.cpp)" $ZOBJS $SDL_LIBS -lz

# SPS capsimage (external/capsimage, the IPF/CT Raw library amiberry loads as its capsimg plugin),
# with the sources and include dirs of its CMakeLists.txt (POSIX). CapsImageStd.cpp alone is built
# without UBSan's signed-integer-overflow check: its MFM table setup computes
# (1 << ((mfmreadlen * 2) - 1)) - 1 = INT_MIN - 1 for the standard 16-bit read length on every image,
# which would stop each input before any decoding. Everything else halts as usual.
C=external/capsimage
CAPS_INC="-I$C/Core -I$C/Codec -I$C/CAPSImg -I$C/Device -I$C/LibIPF -I$C/Compatibility/Posix -I$C/Compatibility/GCC4x"
mkdir -p "$OBJ/caps"
CAPS_OBJS=""
pids=()
for f in Codec/CTRawCodec Codec/CTRawCodecDecompressor Codec/DiskEncoding Core/BaseFile Core/BitBuffer Core/CRC \
	Core/DiskFile Core/MemoryFile CAPSImg/CapsAPI CAPSImg/CapsFDCEmulator CAPSImg/CapsFormatMFM CAPSImg/CapsImage \
	CAPSImg/CapsImageStd CAPSImg/CAPSImg CAPSImg/CapsLoader CAPSImg/DiskImage CAPSImg/DiskImageFactory \
	CAPSImg/StreamCueImage CAPSImg/StreamImage CAPSImg/stdafx Compatibility/Posix/posixfix; do
	extra=""
	[ "$f" = CAPSImg/CapsImageStd ] && extra="-fno-sanitize=signed-integer-overflow"
	$CXX -std=c++17 $FUZZ_CFLAGS $extra $CAPS_INC -c "$C/$f.cpp" -o "$OBJ/caps/$(basename "$f").o" &
	pids+=($!); CAPS_OBJS="$CAPS_OBJS $OBJ/caps/$(basename "$f").o"
done
for p in "${pids[@]}"; do wait "$p"; done
$CXX -std=c++17 $FUZZ_CFLAGS $CAPS_INC -c mayhem/harnesses/fuzz_caps_ipf.cpp -o "$OBJ/caps/fuzz_caps_ipf.o"
link_both fuzz_caps_ipf "$OBJ/caps/fuzz_caps_ipf.o" $CAPS_OBJS

# Upstream unit tests (normal flags), exactly as tests/test_*.sh compile them; test.sh runs them.
T="$OUT/tests"
$CXX -std=c++17 -O1 $COVERAGE_FLAGS -Isrc -o "$T/gdb_protocol_test" src/gdb_protocol.cpp tests/gdb_protocol_test.cpp
$CXX -std=c++17 -O1 $COVERAGE_FLAGS -Isrc/include -Isrc/osdep -o "$T/rp9_manifest_test" \
	tests/rp9_manifest_test.cpp src/osdep/rp9_manifest.cpp src/tinyxml2.cpp
$CXX -std=c++17 -O1 $COVERAGE_FLAGS -Isrc -Isrc/include -Isrc/osdep -Isrc/threaddep $SDL_CFLAGS \
	-o "$T/scp_reader_test" tests/scp_reader_test.cpp src/scp.cpp
$CXX -std=c++17 -O1 $COVERAGE_FLAGS -Isrc/osdep -o "$T/whdload_icon_test" tests/whdload_icon_test.cpp
$CXX -std=c++17 -O1 $COVERAGE_FLAGS -Isrc/include -o "$T/zz9000_sdk_ts_test" tests/zz9000_sdk_ts_test.cpp src/zz9000_sdk_ts.cpp
mkdir -p "$OBJ/test7z"
T7=""
for f in 7zAlloc 7zArcIn 7zBuf 7zBuf2 7zCrc 7zCrcOpt 7zDec 7zStream Alloc Bcj2 Bra Bra86 BraIA64 \
	CpuArch Delta Lzma2Dec LzmaDec Ppmd7 Ppmd7Dec Sha256 Xz XzCrc64 XzCrc64Opt XzDec; do
	$CC -O1 -w $COVERAGE_FLAGS -Isrc/archivers/7z -c -o "$OBJ/test7z/$f.o" "src/archivers/7z/$f.c"
	T7="$T7 $OBJ/test7z/$f.o"
done
$CXX -std=c++17 -O1 -w $COVERAGE_FLAGS -pthread -Isrc -Isrc/include -Isrc/osdep -Isrc/threaddep -Isrc/archivers $SDL_CFLAGS \
	-o "$T/lzx_archive_test" tests/lzx_archive_test.cpp src/zfile.cpp src/zfile_archive.cpp \
	src/archivers/lzx/lzx.cpp src/archivers/zip/unzip.cpp src/crc32.cpp src/osdep/charset.cpp $T7 $SDL_LIBS -lz
echo "build.sh: done"
