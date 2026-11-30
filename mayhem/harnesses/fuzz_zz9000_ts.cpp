// MPEG-2 transport stream / M2TS demuxer of the emulated ZZ9000 card's media SDK
// (src/zz9000_sdk_ts.cpp): sync search, PAT/PMT, PES reassembly into a Program Stream. The first
// byte picks the output dialect and whether audio is followed; the rest is fed in uneven chunks
// as the card's media session does.
#include "zz9000_sdk_ts.h"
#include <cstdint>
#include <vector>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
	if (size < 1)
		return -1;
	zz9000_sdk::TsDemux demux(data[0] & 1 ? zz9000_sdk::TsDemux::Form::mpeg2 : zz9000_sdk::TsDemux::Form::mpeg1,
		(data[0] & 2) == 0);
	std::vector<uint8_t> out;
	size_t pos = 1;
	size_t chunk = 1 + (data[0] >> 2) * 37;
	while (pos < size) {
		size_t n = size - pos < chunk ? size - pos : chunk;
		demux.feed(data + pos, n, out);
		pos += n;
	}
	demux.finish(out);
	return 0;
}
