// Offline host. A title is only ever read through a non-executable mapping.
// Mock callbacks use a private arena. No title instructions run here.
#include "plugin.cpp"
#include <cassert>
#include <array>

extern "C" void vl_fixture();
using namespace speech;
namespace {
bool refuse;
int hooks, sends, states;
Engine fake{};
const uint8_t* image;
uintptr_t mockSend(const Job*) { ++sends; return 29; }
uintptr_t mockTransition(uint32_t id,uint32_t next) {
    ++states;
    if(id<streams) fake.voices[id].state=next;
    return 55;
}
vise_status_t VISE_CALL observeMock(void*,const vise_hook_desc_v1* d,vise_handle_t* h) {
    assert(d->size==sizeof *d && d->original && d->detour && d->expected_len>=5);
    assert(!memcmp(d->expected,image+d->target_rva,d->expected_len));
    if (d->target_rva==sendRva) *d->original=reinterpret_cast<void*>(mockSend);
    else {
        assert(d->target_rva==transitionRva);
        if(refuse) return VISE_ERR_ALREADY_REGISTERED;
        *d->original=reinterpret_cast<void*>(mockTransition);
    }
    ++hooks;
    h->id=uint32_t(hooks);
    return VISE_OK;
}
vise_status_t VISE_CALL unobserve(void*,vise_handle_t h) {assert(h.id && hooks>0);--hooks;return VISE_OK;}
void checkImage(const wchar_t* path) {
    auto file=CreateFileW(path,GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,0,nullptr);
    assert(file!=INVALID_HANDLE_VALUE);
    auto map=CreateFileMappingW(file,nullptr,PAGE_READONLY|SEC_IMAGE_NO_EXECUTE,0,0,nullptr);
    assert(map);
    image=(const uint8_t*)MapViewOfFile(map,FILE_MAP_READ,0,0,0);
    assert(image);
    const auto dos=(const IMAGE_DOS_HEADER*)image;
    const auto pe=(const IMAGE_NT_HEADERS64*)(image+dos->e_lfanew);
    vise_target_image_info_v1 t{sizeof t,pe->FileHeader.TimeDateStamp,uintptr_t(image),pe->OptionalHeader.SizeOfImage,view("1.0.2.1")};
    assert(matchesTitle(t));
    t.coff_timestamp++;
    assert(!matchesTitle(t));
    t.coff_timestamp--;
    refuse=true;
    assert(observeGame(t)==VISE_ERR_ALREADY_REGISTERED && hooks==0);
    refuse=false;
    assert(observeGame(t)==VISE_OK && hooks==2);
    assert(engine==(Engine*)(image+audioRva));
    UnmapViewOfFile(image);
    CloseHandle(map);
    CloseHandle(file);
    engine=&fake;
}
void checkDelivery(){
    vl_fixture();
    fake.bytes=pcmStart+slots*pcmStride;
    fake.memory=(uint8_t*)VirtualAlloc(nullptr,fake.bytes,MEM_RESERVE|MEM_COMMIT,PAGE_READWRITE);
    assert(fake.memory);
    fake.count=streams;
    fake.process=1;
    fake.connection=5;
    const uint32_t id=255,slot=127;
    auto& voice=fake.voices[id];
    voice={4,3840,slot};
    auto src=fake.memory+slot*packetBytes;
    auto dst=fake.memory+pcmStart+slot*pcmStride;
    memset(src,29,100);
    *src=0xf8;
    Job j{};
    j.data=src;
    j.length=102;
    j.stream=id;
    j.channels=1;
    auto process=[&](){
        const auto i=sends,k=states;
        voice.state=4;
        assert(speech::send(&j)==29);
        assert(transition(id,5)==55 && voice.state==5);
        assert(sends==i+1 && states==k+1);
    };
    process();
    assert(!packets && !delivered && !vl_hits());
    enable(true);
    process();
    assert(packets==1 && delivered==1 && vl_hits()==1);
    std::array<uint8_t,3840> whole{};
    assert(memcmp(whole.data(),dst,whole.size()));
    memcpy(whole.data(),dst,whole.size());
    memset(dst-1,0x7f,pcmStride+1);
    auto unchanged=[&](){
        for(int i=-1;i<int(pcmStride);++i) assert(dst[i]==0x7f);
    };
    transition(id,5); // same result cannot be applied twice
    unchanged();
    transition(id,2); // reset
    j.first=241;
    voice.outBytes=4*(960-241);
    process();
    assert(packets==2 && delivered==2 && vl_hits()==2);
    assert(!memcmp(whole.data()+241*4,dst,voice.outBytes));
    assert(dst[-1]==0x7f && dst[voice.outBytes]==0x7f);
    memset(dst,0x7f,pcmStride);
    transition(id,0);
    memset(src+1,55,99); // unrelated mono
    j.first=0;
    voice.outBytes=3840;
    process();
    assert(packets==3 && delivered==2);
    unchanged();
    memset(src+1,29,99);
    transition(id,2);
    j.channels=2;
    process();
    j.channels=1;
    voice.outBytes=3844;
    process();
    voice.outBytes=3840;
    voice.slot=slots;
    process();
    voice.slot=slot;
    j.length=643;
    process();
    j.length=102;
    voice.state=4;
    speech::send(&j);
    voice.slot--;
    transition(id,5);
    voice.slot=slot;
    transition(id,2);
    voice.state=4;
    speech::send(&j);
    enable(false);
    enable(true);
    transition(id,5);
    unchanged();
    assert(packets==3 && delivered==2);
    process();
    assert(packets==4 && delivered==3 && !memcmp(dst,whole.data(),whole.size()));
    transition(id,2);
    memset(dst,0x7f,pcmStride);
    j.first=1000;
    voice.outBytes=0;
    process();
    assert(packets==5 && delivered==3 && vl_hits()==3);
    unchanged();
    assert(writable(dst,3840));
    stop();
    assert(!hooks);
    assert(VirtualFree(fake.memory,0,MEM_RELEASE));
    assert(!writable(dst,3840));
}
}
int wmain(int argc,wchar_t** argv) {
    assert(argc==5);
    vise_host_api_v1 host{};
    host.size=sizeof host;
    host.abi_major=VISE_ABI_MAJOR;
    host.abi_minor=VISE_ABI_MINOR;
    host.register_hook=observeMock;
    host.unregister_hook=unobserve;
    api=&host;
    assert(stock(argv[1]) && !stock(argv[2]));
    if(selected(argv[4])) puts("Vicki selected in the current INI.");
    else puts("Vicki off or missing in the current INI.");
    checkImage(argv[3]);
    puts("PASS: stock-only runner check, game profile and four audio routine hashes, partial VISE registration rollback.");
    checkDelivery();
    puts("PASS: synthetic Opus handoff, frame trimming and bounds, stereo/miss pass-through, stale slots, reset, toggle and shutdown.");
    auto plugin=LoadLibraryW(L"target\\VickiVoice.asi");
    assert(plugin);
    auto address=GetProcAddress(plugin,"vise_plugin_init");
    vise_plugin_entry_fn init=nullptr;
    memcpy(&init,&address,sizeof init);
    auto finish=GetProcAddress(plugin,"vise_plugin_shutdown");
    vise_plugin_shutdown_fn shutdown=nullptr;
    memcpy(&shutdown,&finish,sizeof shutdown);
    vise_plugin_info_v1 info{};
    assert(init && shutdown && init(&host,&info)==VISE_OK && !hooks && info.name.len==10);
    shutdown(&host);
    FreeLibrary(plugin);
    puts("PASS: actual production ASI loaded, stayed inactive on test host and unloaded.");
    return 0;
}
