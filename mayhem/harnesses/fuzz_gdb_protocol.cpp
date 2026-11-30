// GDB remote serial protocol session (src/gdb_protocol.cpp): packet framing, checksums, acks and
// the command dispatcher (m/M/g/G/P/X/Z/z/q*/v*/monitor) that the built-in GDB stub runs on bytes
// from a TCP client. The Target is a fake backed by a small memory array, as in upstream's
// tests/gdb_protocol_test.cpp; all its state lives in this call.
#include "include/gdb_protocol.h"
#include <cstdint>
#include <cstring>

using namespace winuae_gdb;

namespace {
struct FuzzTarget : Target {
	Registers values{};
	uint8_t mem[0x1000] = {};
	Registers registers() override { return values; }
	bool write_registers(const Registers &v, uint32_t mask) override
	{
		for (unsigned i = 0; i < values.size(); ++i)
			if (mask & (1u << i))
				values[i] = v[i];
		return true;
	}
	bool read_memory(uint32_t addr, size_t n, std::vector<uint8_t> &v) override
	{
		if (addr >= sizeof mem || n > sizeof mem - addr)
			return false;
		v.assign(mem + addr, mem + addr + n);
		return true;
	}
	bool write_memory(uint32_t addr, const std::vector<uint8_t> &v) override
	{
		if (addr >= sizeof mem || v.size() > sizeof mem - addr)
			return false;
		memcpy(mem + addr, v.data(), v.size());
		return true;
	}
	bool breakpoint(bool, unsigned, uint32_t, uint32_t) override { return true; }
	std::string memory_map() override { return "<memory-map/>"; }
	bool disassemble(uint32_t, unsigned, std::string &out) override { out = "NOP\n"; return true; }
	MonitorResult monitor(const std::string &c, std::string &out) override
	{
		if (c == "ok") { out = "{}"; return MonitorResult::ok; }
		if (c == "pending") return MonitorResult::pending;
		if (c == "error") return MonitorResult::error;
		return MonitorResult::unsupported;
	}
	void interrupt() override {}
	void resume(bool) override {}
	bool resume_range(uint32_t, uint32_t) override { return true; }
	void detach() override {}
};
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
	FuzzTarget target;
	Session session(target);
	// Feed the stream in client-sized chunks so the incremental framing state is exercised.
	size_t pos = 0;
	while (pos < size && !session.finished()) {
		size_t n = size - pos < 61 ? size - pos : 61;
		session.receive(reinterpret_cast<const char *>(data) + pos, n);
		session.take_output();
		pos += n;
	}
	return 0;
}
