// SPDX-License-Identifier: GPL-3.0-or-later
// Local tests only. Neither a game nor an LMB core is executed.
#include <cassert>
#include <cstdio>
#include <fstream>
#include <vector>
#include "plugin.cpp"

struct Header {
    int offsets[2]{}, channels=1, rate=48000, reserved[16]{}, duration=0;
};
static_assert(offsetof(Header,duration)==0x50);

__declspec(noinline) int fixture(void* state, const unsigned char*, int, float* pcm, int frames, int fec) {
    if (frames<960 || fec) return -2;
    static_cast<Header*>(state)->duration=960;
    for(int i=0;i<960;++i) pcm[i]=0.25f;
    return 960;
}

void inspect(const wchar_t* file, uint32_t rva) {
    std::ifstream f(file,std::ios::binary);
    assert(f);
    std::vector<unsigned char> image(0xc00000);
    // File .text starts at 0x400 and maps at RVA 0x1000 in both checked cores.
    f.seekg(0x400);
    f.read(reinterpret_cast<char*>(image.data()+0x1000),image.size()-0x1000);
    assert(f.good() && matches(image.data(),rva));
    image[rva]=0;
    assert(!matches(image.data(),rva));
}

int wmain(int argc, wchar_t** argv) {
    assert(argc==2 || argc==4);
    if (argc==4) {
        inspect(argv[2],0x1e3430);
        inspect(argv[3],0x1f4420);
        puts("PASS: both LMB decoder layouts and rejection of a modified entry.");
    }
    vise_host_api_v1 api{};
    api.size=sizeof(api);
    api.abi_major=VISE_ABI_MAJOR;
    api.abi_minor=VISE_ABI_MINOR;
    vise_plugin_info_v1 info{};
    HMODULE plugin=LoadLibraryW(argv[1]);
    assert(plugin);
    auto init=reinterpret_cast<vise_plugin_entry_fn>(GetProcAddress(plugin,"vise_plugin_init"));
    auto shut=reinterpret_cast<vise_plugin_shutdown_fn>(GetProcAddress(plugin,"vise_plugin_shutdown"));
    assert(init && shut && init(&api,&info)==VISE_ERR_NOT_SUPPORTED);
    assert(init(nullptr,&info)==VISE_ERR_ABI_MISMATCH);
    shut(&api);
    FreeLibrary(plugin);
    // Exercise the actual C++/Rust ABI and shutdown with a synthetic decoder.
    Decode volatile fn=&fixture;
    unsigned char sample[100]={0xf8};
    for(int round=0;round<2;round++) {
        assert(start(&api,reinterpret_cast<void*>(&fixture))==VISE_OK);
        Header header;
        float pcm[960]{};
        assert(fn(&header,sample,100,pcm,960,0)==960 && header.duration==960);
        assert(pcm[0]==0.25f && pcm[959]==0.25f);
        assert(fn(&header,sample,100,pcm,480,0)==-2);
        vise_plugin_shutdown(&api);
        assert(fn(&header,sample,100,pcm,960,0)==960);
    }
    puts("PASS: VISE exports, unsupported host, passthrough, decoder ABI, shutdown and restart.");
}
