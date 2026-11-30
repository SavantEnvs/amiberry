// Writes one fuzz input to a fresh file under $TMPDIR so the zfile code can open it by path
// (archive member paths are "<absolute archive path>/<member>"). Every input gets a new name, so
// zfile.cpp's name-keyed decoded-disk cache (zcache) can never serve a previous input's result.
#pragma once
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <unistd.h>

static std::string fuzz_tmpdir()
{
	static std::string dir;
	if (dir.empty()) {
		const char *t = getenv("TMPDIR");
		std::string tmpl = std::string(t && *t ? t : "/tmp") + "/amiberry_fuzz_XXXXXX";
		char *d = mkdtemp(&tmpl[0]);
		if (!d)
			abort();
		dir = d;
	}
	return dir;
}

static std::string fuzz_write(const char *ext, const uint8_t *data, size_t size)
{
	static unsigned long counter;
	std::string path = fuzz_tmpdir() + "/in" + std::to_string(counter++) + "." + ext;
	FILE *f = fopen(path.c_str(), "wb");
	if (!f)
		abort();
	if (size && fwrite(data, 1, size, f) != size)
		abort();
	fclose(f);
	return path;
}
