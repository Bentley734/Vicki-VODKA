// Stock Continued 1.1.1. VISE owns both game callbacks and their lifetimes.
#include "speech.hpp"
#include <string>
#include <filesystem>
#include <cstdio>
#include <cwchar>
namespace fs=std::filesystem;
namespace {
using namespace speech;
const vise_host_api_v1* api{};
vise_handle_t sendHook{},stateHook{},ticker{};
HANDLE worker{},stopEvent{};
enum class State { waiting, off, loading, ready, failed };
std::atomic<State> status{State::waiting};
std::wstring iniPath,bankPath;

bool stock(const wchar_t* path) {
    const auto file=CreateFileW(path,GENERIC_READ,FILE_SHARE_READ,nullptr,OPEN_EXISTING,0,nullptr);
    if(file==INVALID_HANDLE_VALUE) return false;
    bool ok=false;
    LARGE_INTEGER size{};
    if(GetFileSizeEx(file,&size) && size.QuadPart==40763392) {
        auto mapping=CreateFileMappingW(file,nullptr,PAGE_READONLY,0,0,nullptr);
        if(mapping) {
            auto data=MapViewOfFile(mapping,FILE_MAP_READ,0,0,0);
            if(data) {
                __try { ok=digest(data,40763392,"6f61e79bbba9353613f206ed05c78e200d4d56f3ad1a351ea3d859d420bea131"); }
                __except(EXCEPTION_EXECUTE_HANDLER) {ok=false;}
                UnmapViewOfFile(data);
            }
            CloseHandle(mapping);
        }
    }
    CloseHandle(file);
    return ok;
}
template<size_t N> constexpr vise_str_view_t view(const char(&s)[N]) {return {s,N-1};}
void logLine(const char* line, vise_log_level_t level=VISE_LOG_INFO) {
    if(api && api->log) api->log(api->ctx,level,{line,strlen(line)});
}
char* trim(char* p) {
    p+=strspn(p," \t\r\n");
    auto end=p+strlen(p);
    while(end>p && strchr(" \t\r\n",end[-1])) *--end=0;
    return p;
}
bool selected(const wchar_t* path) {
    // An incomplete or unavailable INI during a change leaves original audio.
    FILE* f=nullptr;
    if(_wfopen_s(&f,path,L"rb") || !f) return false;
    bool active=false,vicki=false;
    char line[1024];
    while(fgets(line,sizeof line,f)) {
        auto p=line;
        if(strncmp(p,"\xef\xbb\xbf",3)==0) p+=3;
        p[strcspn(p,";#")]=0;
        auto eq=strchr(p,'=');
        if(!eq) continue;
        *eq=0;
        auto k=trim(p), value=trim(eq+1);
        if(!_stricmp(k,"mod")) active=!_stricmp(value,"on") || !strcmp(value,"1");
        if(!_stricmp(k,"lucia")) vicki=!_stricmp(value,"vicki") || !_stricmp(value,"vicky");
    }
    const bool good=!ferror(f) && active && vicki;
    fclose(f);
    return good;
}
DWORD WINAPI monitor(void*) {
    SetThreadPriority(GetCurrentThread(),THREAD_PRIORITY_BELOW_NORMAL);
    bool loaded=false;
    do {
        const bool present=GetModuleHandleW(L"vicki-love.dll")!=nullptr;
        const bool want=present && selected(iniPath.c_str());
        if(want && !loaded) {
            status=State::loading;
            loaded=vl_load(bankPath.c_str(),bankPath.size())==1;
            if(!loaded) {status=State::failed; return 0;}
            // Recheck after indexing, in case the user switched characters.
            continue;
        }
        enable(want);
        status=want ? State::ready : present ? State::off : State::waiting;
    } while(WaitForSingleObject(stopEvent,750)==WAIT_TIMEOUT);
    enable(false);
    return 0;
}
void VISE_CALL report(void*,double) {
    static ULONGLONG check=0;
    static int last=-1;
    static uint64_t previous=0, published=0;
    const auto now=GetTickCount64();
    if(now<check) return;
    check=now+1000;
    const auto state=status.load();
    if(int(state)!=last) {
        last=int(state);
        switch(state) {
        case State::waiting: logLine("VickiVoice: waiting for the Vicki Love visual mod"); break;
        case State::off: logLine("VickiVoice: original voices selected"); break;
        case State::loading: logLine("VickiVoice: verifying and indexing dialogue bank"); break;
        case State::ready: logLine("VickiVoice: bank ready, Vicki selected"); break;
        case State::failed: logLine("VickiVoice: bank failed verification, keeping original voices",VISE_LOG_ERROR); break;
        }
    }
    const uint64_t done=delivered.load(), seen=packets.load(), skipped=invalid.load();
    if((!previous && done) || ((seen || skipped) && now>=published)) {
        char buf[188];
        sprintf_s(buf,"VickiVoice: mono packets=%llu, matched=%llu, delivered=%llu, skipped=%llu",
            seen,vl_hits(),done,skipped);
        logLine(buf);
        previous=done;
        published=now+30000;
    }
}
template<size_t N>
vise_status_t observe(uintptr_t rva,const uint8_t(&prefix)[N],void* callback,void** original,vise_handle_t* handle) {
    vise_hook_desc_v1 desc{};
    desc.size=sizeof desc;
    desc.target_rva=rva;
    desc.expected=prefix;
    desc.expected_len=uint32_t(N);
    desc.detour=callback;
    desc.original=original;
    return api->register_hook(api->ctx,&desc,handle);
}
void stop() {
    if(stopEvent) SetEvent(stopEvent);
    if(worker) {
        WaitForSingleObject(worker,INFINITE);
        CloseHandle(worker);
        worker=nullptr;
    }
    if(stopEvent) {CloseHandle(stopEvent); stopEvent=nullptr;}
    enable(false);
    if(ticker.id) api->unregister_tick(api->ctx,ticker);
    if(sendHook.id) api->unregister_hook(api->ctx,sendHook);
    if(stateHook.id) api->unregister_hook(api->ctx,stateHook);
    ticker=sendHook=stateHook={};
}
vise_status_t observeGame(const vise_target_image_info_v1& t) {
    if(!matchesTitle(t)) return VISE_ERR_NOT_FOUND;
    engine=reinterpret_cast<Engine*>(t.base_address+audioRva);
    constexpr uint8_t sendHead[]={0x56,0x57,0x53,0x48,0x83,0xec,0x60,0x48,0x63,0x41,0x14};
    constexpr uint8_t stateHead[]={0x48,0x63,0xc1,0x4c,0x8d,0x05,0x16,0xe0,0xc3,0x04};
    auto rc=observe(sendRva,sendHead,reinterpret_cast<void*>(send),&originalSend,&sendHook);
    if(rc==VISE_OK) rc=observe(transitionRva,stateHead,reinterpret_cast<void*>(transition),&originalTransition,&stateHook);
    if(rc==VISE_OK && (!originalSend || !originalTransition)) rc=VISE_ERR_UNAVAILABLE;
    if(rc!=VISE_OK) stop();
    return rc;
}
}
VISE_PLUGIN_ENTRY(const vise_host_api_v1* host,vise_plugin_info_v1* info) {
    if(!vise_host_compatible(host) || !info) return VISE_ERR_ABI_MISMATCH;
    *info={sizeof(*info),VISE_ABI_MAJOR,VISE_ABI_MINOR,view("VickiVoice"),view("0.1.0"),view("Bentley734 / Vicki Love")};
    api=host;
    try {
        wchar_t path[32768];
        DWORD n=GetModuleFileNameW(nullptr,path,_countof(path));
        if(!n || n>=_countof(path) || !stock(path)) {
            logLine("VickiVoice: inactive outside verified stock Continued 1.1.1");
            return VISE_OK;
        }
        int32_t supported=0;
        vise_target_image_info_v1 t{};
        t.size=sizeof t;
        if(!host->register_hook || !host->unregister_hook || !host->target_image ||
           !host->register_tick || !host->unregister_tick || !host->query_capability ||
           host->query_capability(host->ctx,view("hooks"),&supported)!=VISE_OK || !supported ||
           host->target_image(host->ctx,&t)!=VISE_OK) return VISE_ERR_NOT_SUPPORTED;
        const auto root=fs::path(path).parent_path();
        iniPath=(root/L"mods"/L"protagonist-swap.ini").wstring();
        bankPath=(root/L"Vicki-Love"/L"audio"/L"dialogue.bin").wstring();
        auto rc=observeGame(t);
        if(rc!=VISE_OK) {
            logLine("VickiVoice: game audio callbacks unavailable, original voices kept",VISE_LOG_WARN);
            return rc;
        }
        rc=api->register_tick(api->ctx,report,nullptr,&ticker);
        if(rc!=VISE_OK) {stop(); return rc;}
        stopEvent=CreateEventW(nullptr,TRUE,FALSE,nullptr);
        if(stopEvent) worker=CreateThread(nullptr,0,monitor,nullptr,0,nullptr);
        if(!worker) {stop(); return VISE_ERR_INTERNAL;}
        logLine("VickiVoice: stock 1.1.1, game audio callbacks ready");
        return VISE_OK;
    } catch(...) {stop();return VISE_ERR_INTERNAL;}
}
VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1*) {stop();}
