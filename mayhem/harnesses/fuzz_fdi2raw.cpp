// FDI (Formatted Disk Image) flux/track decoder, src/fdi2raw.cpp, through its public API the
// way the floppy code uses it: parse the header, then decode every track to raw MFM.
#include "sysconfig.h"
#include "sysdeps.h"
#include "zfile.h"
#include "fdi2raw.h"
#include <vector>

void fuzz_reset_rand();

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
	fuzz_reset_rand();
	struct zfile *z = zfile_fopen_data(_T("fuzz.fdi"), size, data);
	if (!z)
		return 0;
	FDI *fdi = fdi2raw_header(z);
	if (fdi) {
		std::vector<uae_u16> mfm(0x10000), timing(0x10000);
		int last = fdi2raw_get_last_track(fdi);
		if (last > 166 * 2)
			last = 166 * 2;
		for (int t = 0; t < last; t++) {
			int len = 0, indexoffset = 0, multirev = 0;
			fdi2raw_loadtrack(fdi, mfm.data(), timing.data(), t, &len, &indexoffset, &multirev, 1);
		}
		fdi2raw_header_free(fdi);
	}
	zfile_fclose(z);
	zfile_exit();
	return 0;
}
