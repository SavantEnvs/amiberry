// MAME CHD (compressed hunks of data) CD image reader, src/archivers/chd (header v1-v5, hunk map,
// zlib/LZMA/Huffman/FLAC/CD codecs), opened as blkdev_cdimage.cpp's parsechd() does: chd_file::open
// on the image path, cdrom_open for the CD view, then the table of contents and every hunk (capped).
#include "archivers/chd/chd.h"
#include "archivers/chd/cdrom.h"
#include "fuzz_tmpfile.h"
#include <vector>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
	std::string path = fuzz_write("chd", data, size);
	{
		chd_file cf;
		if (cf.open(path, false, nullptr) == std::error_condition()) {
			std::string meta;
			cf.read_metadata(CHDMETATAG_WILDCARD, 0, meta);
			if (cdrom_file *cdf = cdrom_open(&cf)) {
				const cdrom_toc *toc = cdrom_get_toc(cdf);
				(void)toc;
				std::vector<uint8_t> sector(2352);
				for (uint32_t lba = 0; lba < 16; lba++)
					cdrom_read_data(cdf, lba, sector.data(), CD_TRACK_RAW_DONTCARE);
				cdrom_close(cdf);
			}
			uint32_t hunks = cf.hunk_count(), bytes = cf.hunk_bytes();
			if (bytes && bytes <= (1u << 20)) {
				std::vector<uint8_t> buf(bytes);
				for (uint32_t h = 0; h < hunks && h < 64; h++)
					cf.read_hunk(h, buf.data());
			}
			cf.close();
		}
	}
	unlink(path.c_str());
	return 0;
}
