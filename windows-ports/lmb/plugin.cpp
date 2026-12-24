// SPDX-License-Identifier: GPL-3.0-or-later
// VISE audio adapter for LarpMoreBetter 0.8.1 x64 only.
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <cstdint>
#include <cstring>
#include "vise.h"
#include "MinHook.h"

using Decode = int (*)(void*, const unsigned char*, int, float*, int, int);
extern "C" int VickiDecodeFloat(void*, const unsigned char*, int, float*, int, int);
extern "C" uint32_t VickiLmbDecoder();
extern "C" int VickiBind(Decode);
extern "C" void VickiSetActive(int);

namespace {
const vise_host_api_v1* host = nullptr;
void* decoder = nullptr;
void note(const vise_host_api_v1* api, vise_log_level_t level, const char* msg) {
    if (api && api->log) api->log(api->ctx,level,{msg,strlen(msg)});
}

// The installed core hash was checked by Rust. Check the live decoder entry
// and both calls as well, so another audio mod gets priority on a conflict.
bool matches(const unsigned char* base, uint32_t rva) {
    constexpr unsigned char prefix[] = {
        0x48,0x83,0xec,0x58,0x8b,0x84,0x24,0x80,0,0,0,0x85,0xc0,0x7e,0x35,
        0x44,0x8b,0x94,0x24,0x88,0,0,0,0x44,0x89,0x54,0x24,0x28
    };
    if (!base || (rva != 0x1e3430 && rva != 0x1f4420)) return false;
    if (memcmp(base+rva,prefix,sizeof prefix)) return false;
    auto same = [&](int pos) {
        int32_t offset = 0;
        memcpy(&offset,base+pos+1,4);
        return base[pos]==0xe8 && (int64_t(pos)+5+offset)==rva;
    };
    return rva==0x1e3430 ? same(0x492c42) && same(0xb87d2b)
                         : same(0x486b05) && same(0xb7a22f);
}

vise_status_t start(const vise_host_api_v1* api, void* opus) {
    if (decoder && decoder != opus) return VISE_ERR_ALREADY_REGISTERED;
    if (!decoder) {
        if (MH_Initialize()!=MH_OK) return VISE_ERR_UNAVAILABLE;
        void* stock = nullptr;
        if (MH_CreateHook(opus,reinterpret_cast<void*>(&VickiDecodeFloat),&stock)!=MH_OK) {
            MH_Uninitialize();
            return VISE_ERR_UNAVAILABLE;
        }
        // Keep the callback and original callable until exit. A worker could
        // already be inside either one when VISE shuts down.
        HMODULE owner = nullptr;
        if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_PIN,
                reinterpret_cast<LPCWSTR>(&decoder),&owner) || !VickiBind(reinterpret_cast<Decode>(stock))) {
            MH_Uninitialize();
            return VISE_ERR_INTERNAL;
        }
        decoder=opus;
    }
    if (MH_EnableHook(decoder)!=MH_OK) return VISE_ERR_UNAVAILABLE;
    host=api;
    VickiSetActive(1);
    note(api,VISE_LOG_INFO,"[Vicki-LMB] 0.8.1 native Opus ready. Waiting for Vicki and game audio.");
    return VISE_OK;
}
}

#define LABEL(s) {s,sizeof(s)-1}
VISE_PLUGIN_ENTRY(const vise_host_api_v1* api, vise_plugin_info_v1* info) {
    if (!info || !vise_host_compatible(api)) return VISE_ERR_ABI_MISMATCH;
    if (host) return VISE_ERR_ALREADY_REGISTERED;
    *info={sizeof(*info),VISE_ABI_MAJOR,VISE_ABI_MINOR,LABEL("Vicki-LMB"),LABEL("1.0.0"),LABEL("Vicki Love contributors")};
    auto* base=reinterpret_cast<unsigned char*>(GetModuleHandleW(nullptr));
    auto rva=VickiLmbDecoder();
    if (!matches(base,rva)) {
        note(api,VISE_LOG_WARN,"[Vicki-LMB] Expected unmodified LMB 0.8.1 native Opus. Original dialogue retained.");
        return VISE_ERR_NOT_SUPPORTED;
    }
    auto result=start(api,base+rva);
    if (result!=VISE_OK)
        note(api,VISE_LOG_WARN,"[Vicki-LMB] Could not connect to Opus. Original dialogue retained.");
    return result;
}

VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1* api) {
    if (!host || host!=api) return;
    VickiSetActive(0);
    MH_DisableHook(decoder);
    host=nullptr;
}
