#include <windows.h>
#include <pdh.h>
#include <pdhmsg.h>
#include <cstdio>
#include <string>
#include <vector>
int wmain(int argc,wchar_t**argv){
    if(argc!=3)return 1;
    DWORD pid=_wtoi(argv[1]);
    HANDLE proc=OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION,FALSE,pid);
    if(!proc)return 2;
    PDH_HQUERY query{};
    PDH_HCOUNTER counter{};
    PdhOpenQueryW(nullptr,0,&query);
    auto hr=PdhAddEnglishCounterW(query,L"\\GPU Engine(*)\\Utilization Percentage",0,&counter);
    printf("pid %lu gpu counter status %lx\n",pid,hr);
    auto cpu=[&](){
        FILETIME a,b,c,d;GetProcessTimes(proc,&a,&b,&c,&d);
        return (double(c.dwHighDateTime)+d.dwHighDateTime)*4294967296.+c.dwLowDateTime+d.dwLowDateTime;
    };
    auto start=GetTickCount64();auto before=cpu();
    double total=0,maxValue=0;
    int samples=0;
    std::wstring prefix=L"pid_"+std::to_wstring(pid)+L"_";
    PdhCollectQueryData(query);
    for(int i=0;i<_wtoi(argv[2]);++i){
        Sleep(1000);
        if(hr || PdhCollectQueryData(query)!=ERROR_SUCCESS)continue;
        DWORD bytes=0,n=0;
        if(PdhGetFormattedCounterArrayW(counter,PDH_FMT_DOUBLE,&bytes,&n,nullptr)!=PDH_MORE_DATA)continue;
        std::vector<BYTE> mem(bytes);
        auto items=(PDH_FMT_COUNTERVALUE_ITEM_W*)mem.data();
        if(PdhGetFormattedCounterArrayW(counter,PDH_FMT_DOUBLE,&bytes,&n,items)!=ERROR_SUCCESS)continue;
        double v=-1;
        for(unsigned j=0;j<n;++j)
            if(std::wstring(items[j].szName).starts_with(prefix) && items[j].FmtValue.CStatus<=1)
                v=(std::max)(v,items[j].FmtValue.doubleValue);
        if(v>=0){total+=v;++samples;maxValue=(std::max)(maxValue,v);}
    }
    auto elapsed=GetTickCount64()-start;
    printf("CPU %.3f%% over %llu ms, GPU samples %d, busiest engine avg %.3f%% peak %.3f%%\n",
        (cpu()-before)/elapsed/100/GetActiveProcessorCount(ALL_PROCESSOR_GROUPS),elapsed,samples,samples?total/samples:-1,maxValue);
    PdhCloseQuery(query);
    CloseHandle(proc);
}
