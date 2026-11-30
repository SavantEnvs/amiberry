// IPF / CT Raw floppy images through the bundled SPS capsimage library (external/capsimage),
// called in the order src/caps/caps_amiberry.cpp drives the plugin: detect the image type, lock
// the image from memory, read its info, load it, then decode every track with the emulator's
// lock flags (two revolution seeds per track, as the drive code does).
#include "CapsLibAll.h"
#include <cstddef>
#include <cstdint>

static const uint32_t caps_flags = DI_LOCK_DENVAR | DI_LOCK_DENNOISE | DI_LOCK_NOISE | DI_LOCK_UPDATEFD |
	DI_LOCK_TYPE | DI_LOCK_OVLBIT | DI_LOCK_TRKBIT;

extern "C" int LLVMFuzzerInitialize(int *, char ***)
{
	CAPSInit();
	return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
	int32_t type = CAPSGetImageTypeMemory(const_cast<uint8_t *>(data), (uint32_t)size);
	if (type == citError || type == citUnknown || type == citKFStream || type == citDraft)
		return 0;
	int32_t id = CAPSAddImage();
	if (id < 0)
		return 0;
	if (CAPSLockImageMemory(id, const_cast<uint8_t *>(data), (uint32_t)size, 0) == imgeOk) {
		CapsImageInfo ci;
		if (CAPSGetImageInfo(&ci, id) == imgeOk && CAPSLoadImage(id, caps_flags) == imgeOk) {
			for (uint32_t cyl = ci.mincylinder; cyl <= ci.maxcylinder && cyl < 168; cyl++) {
				for (uint32_t head = ci.minhead; head <= ci.maxhead && head < 2; head++) {
					for (uint32_t seed = 1; seed <= 2; seed++) {
						CapsTrackInfoT2 ti{};
						ti.type = 2;
						ti.wseed = seed;
						CAPSLockTrack(&ti, id, cyl, head, caps_flags | DI_LOCK_SETWSEED);
					}
					CAPSUnlockTrack(id, cyl, head);
				}
			}
		}
		CAPSUnlockAllTracks(id);
		CAPSUnlockImage(id);
	}
	CAPSRemImage(id);
	return 0;
}
