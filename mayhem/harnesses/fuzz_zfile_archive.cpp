// Archive listing + extraction through the real zfile archive layer (src/zfile.cpp,
// src/zfile_archive.cpp): zip, 7z, lzx, lha/lzh, tar, rar-by-plugin and the ADF/RDB/FAT volume
// readers. The first byte picks the archive extension (zfile dispatches on it), the rest is the
// archive. zfile_zopen() is the scan the ROM and disk scanners use: it lists the archive and
// opens every member (unpacking nested gz/dms/... too), and the harness reads each member fully.
#include "sysconfig.h"
#include "sysdeps.h"
#include "zfile.h"
#include "fuzz_tmpfile.h"

static const char *exts[] = { "zip", "7z", "lzx", "lha", "lzh", "tar", "adf", "hdf", "dsq", "rp9", "rar" };

static int read_member(struct zfile *f, void *)
{
	uae_u8 buf[4096];
	while (zfile_fread(buf, 1, sizeof buf, f) > 0) {
	}
	return 0;
}

void fuzz_reset_rand();

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
	fuzz_reset_rand();
	if (size < 1)
		return -1;
	const char *ext = exts[data[0] % (sizeof exts / sizeof exts[0])];
	std::string path = fuzz_write(ext, data + 1, size - 1);
	zfile_zopen(path.c_str(), read_member, nullptr);
	zfile_exit();
	unlink(path.c_str());
	return 0;
}
