// INI reader (src/ini.cpp) used for amiberry's .ini settings, the RetroPlatform/WinUAE registry
// files and ROM lists: ini_load(path, sort) on the input, then every section and key/value read
// back through the public getters (string, number, bool and hex-data forms).
#include "sysconfig.h"
#include "sysdeps.h"
#include "ini.h"
#include "fuzz_tmpfile.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
	if (size < 1)
		return -1;
	std::string path = fuzz_write("ini", data + 1, size - 1);
	struct ini_data *ini = ini_load(path.c_str(), data[0] & 1);
	if (ini) {
		TCHAR *section = nullptr;
		for (int s = 0; s < 64 && ini_getsection(ini, s, &section); s++) {
			TCHAR *key = nullptr, *val = nullptr;
			for (int k = 0; k < 256 && ini_getsectionstring(ini, section, k, &key, &val); k++) {
				TCHAR *str = nullptr;
				if (ini_getstring(ini, section, key, &str))
					xfree(str);
				int v;
				ini_getval(ini, section, key, &v);
				bool b;
				ini_getbool(ini, section, key, &b);
				uae_u8 *bin = nullptr;
				int binsize = 0;
				if (ini_getdata(ini, section, key, &bin, &binsize))
					xfree(bin);
				xfree(key);
				xfree(val);
			}
			xfree(section);
		}
		ini_free(ini);
	}
	unlink(path.c_str());
	return 0;
}
