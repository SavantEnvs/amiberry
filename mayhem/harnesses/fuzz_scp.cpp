// SuperCard Pro flux image reader (src/scp.cpp) the way disk.cpp drives it: scp_open, then load
// every track and the following revolutions into MFM buffers, then scp_close.
#include "sysconfig.h"
#include "sysdeps.h"
#include "zfile.h"
#include "scp.h"
#include <vector>

void fuzz_reset_rand();

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
	fuzz_reset_rand();
	struct zfile *z = zfile_fopen_data(_T("fuzz.scp"), size, data);
	if (!z)
		return 0;
	int tracks = 0;
	if (scp_open(z, 0, &tracks)) {
		const unsigned words = 0x8000;
		std::vector<uae_u16> mfm(words), timing(words);
		if (tracks > 168)
			tracks = 168;
		for (int t = 0; t < tracks; t++) {
			int len = 0;
			if (scp_loadtrack(mfm.data(), timing.data(), words, 0, t, &len)) {
				for (int r = 0; r < 4; r++)
					if (!scp_loadrevolution(mfm.data(), timing.data(), words, 0, &len))
						break;
			}
		}
		scp_close(0);
	}
	zfile_fclose(z);
	zfile_exit();
	return 0;
}
