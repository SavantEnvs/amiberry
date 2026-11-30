// Host-side stubs for what src/zfile.cpp / src/zfile_archive.cpp link against outside the
// file/archive code, taken from upstream's tests/lzx_archive_test.cpp. The archive and disk-image
// decoders (zip, 7z/xz, lzx, lha, dms, wrp, fdi) are linked for real; only IPF (capsimage plugin)
// and the floppy track decoders of the emulated drive stay stubbed.
#include "sysconfig.h"
#include "sysdeps.h"
#include "zfile.h"
#include "zarchive.h"
#include "fsdb.h"
#include "disk.h"
#include "diskutil.h"
#include "uae/caps.h"

#include <dirent.h>
#include <sys/stat.h>
#include <cstdio>
#include <cstring>
#include <string>

void write_log(const char *, ...) {}

std::string home_dir;

struct my_opendir_s { DIR *dir; };

my_opendir_s *my_opendir(const TCHAR *name)
{
	DIR *d = opendir(name);
	if (!d)
		return nullptr;
	return new my_opendir_s{ d };
}
my_opendir_s *my_opendir(const TCHAR *name, const TCHAR *) { return my_opendir(name); }
void my_closedir(my_opendir_s *d)
{
	if (d) {
		closedir(d->dir);
		delete d;
	}
}
int my_readdir(my_opendir_s *d, TCHAR *name)
{
	struct dirent *e = readdir(d->dir);
	if (!e)
		return 0;
	strcpy(name, e->d_name);
	return 1;
}
bool my_stat(const TCHAR *name, struct mystat *st) noexcept
{
	struct stat s;
	if (stat(name, &s) != 0)
		return false;
	st->size = s.st_size;
	st->mode = S_ISDIR(s.st_mode) ? FILEFLAG_DIR : 0;
	st->mtime.tv_sec = s.st_mtime;
	st->mtime.tv_usec = 0;
	return true;
}
bool my_existsfile2(const TCHAR *name)
{
	struct stat s;
	return stat(name, &s) == 0 && S_ISREG(s.st_mode);
}
bool my_existsdir(const TCHAR *name)
{
	struct stat s;
	return stat(name, &s) == 0 && S_ISDIR(s.st_mode);
}
FILE *my_opentext(const TCHAR *name) noexcept { return fopen(name, "r"); }
int host_remove(const char *path) { return remove(path); }
void amiga_to_timeval(struct mytimeval *tv, int, int, int, int)
{
	tv->tv_sec = 0;
	tv->tv_usec = 0;
}
int DISK_history_add(const TCHAR *, int, int, int) { return 0; }
int isamigatrack(uae_u16 *, uae_u8 *, int, uae_u8 *, uae_u8 *, int, int *) { return 0; }
int ispctrack(uae_u16 *, uae_u8 *, int, uae_u8 *, uae_u8 *, int, int *) { return 0; }
int caps_loadimage(struct zfile *, int, int *) { return 0; }
int caps_loadtrack(uae_u16 *, uae_u16 *, int, int, int *, int *, int *, int *, bool) { return 0; }
void caps_unloadimage(int) {}

// main.cpp's xorshift32 PRNG (fdi2raw uses it for weak-bit noise). The harnesses call
// fuzz_reset_rand() at the start of every input so each result depends only on that input.
static uae_u32 xorshiftstate = 1;
uae_u32 uaerand()
{
	uae_u32 x = xorshiftstate;
	x ^= x << 13;
	x ^= x >> 17;
	x ^= x << 5;
	xorshiftstate = x;
	return x;
}
void fuzz_reset_rand() { xorshiftstate = 1; }
