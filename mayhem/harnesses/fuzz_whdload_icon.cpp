// WHDLoad game-folder icon (.info) parser, src/osdep/amiberry_whdload_icon.h (header-only): the
// Amiga DiskObject/ToolTypes reader the WHDLoad auto-booter runs on .info files inside a
// user-supplied LHA/directory, then the tooltype -> argument extraction.
#include "amiberry_whdload_icon.h"
#include <cstdint>
#include <string>
#include <vector>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
	std::vector<std::string> tooltypes;
	if (whdload_icon_tooltypes(data, size, tooltypes))
		(void)whdload_icon_args(tooltypes);
	return 0;
}
