// Vicki Love for VISE. Game 1.0.2.1 audio jobs, never the runner's decoder.
#pragma once
#define NOMINMAX
#include <windows.h>
#include <bcrypt.h>
#include <atomic>
#include <cstdint>
#include <cstring>
#include <cstddef>
#include "vise.h"

extern "C" {
int vl_load(const wchar_t*, size_t);
void vl_enable(int);
void vl_reset(uintptr_t, uint32_t);
int vl_process(uintptr_t, uint32_t, const uint8_t*, size_t, uint8_t*, size_t);
uint64_t vl_hits();
}

namespace speech {
constexpr uint32_t streams=256, slots=128, packetBytes=640, samples=960;
constexpr uint32_t pcmStart=slots*packetBytes, pcmStride=2*samples*sizeof(float);
constexpr uintptr_t audioRva=0x09ae8960, sendRva=0x04f20ad0, transitionRva=0x04eaa940;
struct Job {
    const uint8_t *data;
    uint64_t length;         // includes the two-byte game header
    uint32_t reserved, stream, rate, unused, first;
    uint8_t channels;
    uint8_t padding[3];
};
struct Voice { uint32_t state, outBytes, slot; };
struct Engine {
    uintptr_t connection;
    uint8_t reserved[0x328];
    Voice voices[streams];
    uint32_t process, count, commands, bytes, fixedFrames, options;
    uint8_t *memory;
};
static_assert(sizeof(Job)==0x28 && offsetof(Job,stream)==0x14 && offsetof(Job,channels)==0x24);
static_assert(offsetof(Engine,voices)==0x330 && offsetof(Engine,process)==0xf30 && offsetof(Engine,memory)==0xf48);
struct Pending {
    uintptr_t connection;
    uint8_t *memory;
    uint32_t slot, bytes, first;
    uint64_t session;
};
inline Engine* engine;
inline Pending pending[streams]{};
inline SRWLOCK guard=SRWLOCK_INIT;
inline std::atomic<uint64_t> session{0}; // even is off
inline std::atomic<uint64_t> packets{}, delivered{}, invalid{};
inline void enable(bool on) {
    const auto old=session.load();
    if (bool(old&1)==on) return;
    if (!on) session.store(old+1);
    vl_enable(on ? 1 : 0);
    if (on) session.store(old+1);
}
inline bool valid(const Engine& e, uint32_t id) {
    return e.connection && e.memory && e.process==1 && id<e.count && e.count<=streams &&
        e.bytes>=pcmStart+slots*pcmStride && e.voices[id].slot<slots;
}
// The game assigns one of 128 slots to a stream before it calls send.
// Store sizes only. Never retain the request packet or use a freed slot.
inline void beforeSend(const Job& job) {
    const uint64_t generation=session.load();
    if (!(generation&1) || job.stream>=streams) return;
    const Engine& e=*engine;
    Pending p{};
    if (job.data && job.channels==1 && job.length>2 && job.length<=packetBytes+2 &&
        valid(e,job.stream)) {
        // A fully trimmed packet after seeking still advances the decoder.
        const uint32_t first=job.first<samples ? job.first : samples;
        p={e.connection,e.memory,e.voices[job.stream].slot,uint32_t(job.length-2),first,generation};
    } else if (job.channels==1) ++invalid;
    AcquireSRWLockExclusive(&guard);
    pending[job.stream]=p;
    ReleaseSRWLockExclusive(&guard);
}
inline bool writable(uint8_t* base, size_t bytes) {
    MEMORY_BASIC_INFORMATION m{};
    if (VirtualQuery(base,&m,sizeof m)!=sizeof m || m.State!=MEM_COMMIT ||
        (m.Protect&PAGE_GUARD) || (m.Protect&255)!=PAGE_READWRITE) return false;
    return m.RegionSize>=bytes && uintptr_t(base)-uintptr_t(m.BaseAddress)<=m.RegionSize-bytes;
}
// State 5 is published immediately after dequeue and before the consumer reads
// the mono float samples. The game's original decode and stream state stay intact.
inline void beforeTransition(uint32_t id,uint32_t next) {
    const uint64_t generation=session.load();
    if (!(generation&1) || id>=streams || next==4 || next>5) return;
    AcquireSRWLockExclusive(&guard);
    const Pending p=pending[id];
    pending[id]={};
    ReleaseSRWLockExclusive(&guard);
    const Engine& e=*engine;
    if (next!=5) { // release, activate, reset, deactivate
        if (e.connection) vl_reset(e.connection,id);
        return;
    }
    if (p.session!=generation) return;
    const Voice& voice=e.voices[id];
    const auto n=voice.outBytes;
    if (!valid(e,id) || e.connection!=p.connection || e.memory!=p.memory ||
        voice.slot!=p.slot || voice.state!=4 || n%4!=0 || n>(samples-p.first)*4) {
        ++invalid;
        return;
    }
    auto src=e.memory+packetBytes*p.slot;
    auto dst=e.memory+pcmStart+pcmStride*p.slot;
    if (!writable(src,p.bytes) || (n && !writable(dst,n))) { ++invalid; return; }
    // Use a local full-frame scratch buffer so the first/last shortened packets
    // keep the same sample offsets as the decoder. A miss writes nothing.
    alignas(float) uint8_t frame[samples*4];
    ++packets;
    if (vl_process(p.connection,id,src,p.bytes,frame,n ? samples : 0) && n && session.load()==generation) {
        std::memcpy(dst,frame+p.first*4,n);
        ++delivered;
    }
}
using Send=uintptr_t (*)(const Job*);
using Transition=uintptr_t (*)(uint32_t,uint32_t);
inline void *originalSend, *originalTransition;
inline uintptr_t send(const Job* job) {
    if (job) beforeSend(*job);
    return reinterpret_cast<Send>(originalSend)(job);
}
inline uintptr_t transition(uint32_t id,uint32_t next) {
    beforeTransition(id,next);
    return reinterpret_cast<Transition>(originalTransition)(id,next);
}
inline bool digest(const void* data, ULONG bytes, const char* expected) {
    unsigned char hash[32]{};
    if (BCryptHash(BCRYPT_SHA256_ALG_HANDLE,nullptr,0,(PUCHAR)data,bytes,hash,sizeof hash)<0) return false;
    for (uint8_t b:hash) {
        constexpr char hex[]="0123456789abcdef";
        if (*expected++!=hex[b>>4] || *expected++!=hex[b&15]) return false;
    }
    return *expected==0;
}
inline bool matchesTitle(const vise_target_image_info_v1& t) {
    if (t.coff_timestamp!=0x6af783d4 || t.image_size!=184995840 || !t.base_address ||
        !t.build.data || t.build.len!=7 || memcmp(t.build.data,"1.0.2.1",7)) return false;
    const auto image=reinterpret_cast<const uint8_t*>(t.base_address);
    __try {
        // Confirm slot allocation, job layout, output dispatch, and state transitions
        // together. No private function of the runner is called by this plugin.
        return digest(image+0x04f20a60,0x5f,"7ddba72d35f29eacb266301fc0d403dd25e7e8af37559dd7c3e74a6b2fa064e2") &&
            digest(image+sendRva,0x101,"1bc401473ce23909dff355330843ef1eadf5b9740a8b4e07f230c941103bca77") &&
            digest(image+0x04eaa840,0xf1,"a0e2f9125837b794b61c58944a66a6455430f64f42b325f39906684f4af51233") &&
            digest(image+transitionRva,0x23,"27268ec4af2a227561515f24d95029f8592f574dd67ab4f99264f8bab0164750");
    } __except(EXCEPTION_EXECUTE_HANDLER) {return false;}
}
}
