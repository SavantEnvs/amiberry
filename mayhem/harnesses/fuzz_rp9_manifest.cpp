// RP9 package manifest (rp9-manifest.xml) parser, src/osdep/rp9_manifest.cpp (tinyxml2 based):
// the XML a user-supplied .rp9 Amiga Forever package carries.
#include "rp9_manifest.h"
#include <cstdint>
#include <string>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
	rp9::Manifest manifest;
	std::string error;
	rp9::parse_manifest(reinterpret_cast<const char *>(data), size, manifest, error);
	return 0;
}
