// Disk-image / compressed-file opening through zfile_fopen(path, "rb", ZFD_ALL): the path the
// emulator takes when the user inserts a floppy or hardfile. It unpacks gzip/adz, xz, DMS, WRP,
// DSQ, FDI (to ADF), extended ADF, PKD and VHD wrappers plus archives, and the harness reads the
// result to EOF. The first byte picks the file extension (zfile dispatches on it); the rest is
// the file.
#include "sysconfig.h"
#include "sysdeps.h"
#include "zfile.h"
#include "fuzz_tmpfile.h"

static const char *exts[] = { "adf", "adz", "gz", "xz", "dms", "wrp", "dsq", "fdi", "pkd", "ima",
	"hdf", "vhd", "zip", "lha", "7z", "lzx", "img", "roz" };

void fuzz_reset_rand();

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
	fuzz_reset_rand();
	if (size < 1)
		return -1;
	const char *ext = exts[data[0] % (sizeof exts / sizeof exts[0])];
	std::string path = fuzz_write(ext, data + 1, size - 1);
	struct zfile *z = zfile_fopen(path.c_str(), _T("rb"), ZFD_ALL);
	if (z) {
		uae_u8 buf[4096];
		while (zfile_fread(buf, 1, sizeof buf, z) > 0) {
		}
		zfile_fclose(z);
	}
	zfile_exit();
	unlink(path.c_str());
	return 0;
}
