// x64 checks for behaviour AoE2's protection needs; 16K hosts can only approximate 4K pages.
#include <windows.h>
#include <stdio.h>
#include <string.h>
static volatile LONG faults; static BYTE *watch;
static LONG CALLBACK veh(EXCEPTION_POINTERS *e){
  if(e->ExceptionRecord->ExceptionCode!=EXCEPTION_ACCESS_VIOLATION) return EXCEPTION_CONTINUE_SEARCH;
  BYTE *a=(BYTE*)e->ExceptionRecord->ExceptionInformation[1]; DWORD o;
  if(a<watch||a>=watch+0x10000) return EXCEPTION_CONTINUE_SEARCH;
  InterlockedIncrement(&faults);
  VirtualProtect((void*)((ULONG_PTR)a&~0xfffull),0x1000,PAGE_EXECUTE_READWRITE,&o);
  return EXCEPTION_CONTINUE_EXECUTION;
}
static void code(BYTE *p,int v){ p[0]=0xb8; memcpy(p+1,&v,4); p[5]=0xc3; }
#define CALL(p) (((int(*)(void))(p))())
int main(void){
  LARGE_INTEGER f,a,b; DWORD o; int bad=0; setvbuf(stdout,0,_IONBF,0);
  QueryPerformanceFrequency(&f); AddVectoredExceptionHandler(1,veh);
  BYTE *m=watch=VirtualAlloc(0,0x10000,MEM_RESERVE|MEM_COMMIT,PAGE_EXECUTE_READWRITE);
  // code alone in its 16K host page: no writable 4K neighbour
  { BYTE *q=VirtualAlloc(0,0x10000,MEM_RESERVE,PAGE_EXECUTE_READWRITE); VirtualAlloc(q,0x1000,MEM_COMMIT,PAGE_EXECUTE_READWRITE);
    int w=0; for(int i=0;i<20000;i++){ code(q,i); if(CALL(q)!=i) w++; } printf("smc_alone bad=%d\n",w); }
  QueryPerformanceCounter(&a);
  for(int i=0;i<20000;i++){ code(m,i); if(CALL(m)!=i) bad++; }
  QueryPerformanceCounter(&b);
  printf("smc_same_page bad=%d us_each=%.2f\n",bad,1e6*(b.QuadPart-a.QuadPart)/f.QuadPart/20000);
  // executable code page beside a plain read-write page
  { BYTE *q=VirtualAlloc(0,0x10000,MEM_RESERVE|MEM_COMMIT,PAGE_EXECUTE_READWRITE); VirtualProtect(q+0x1000,0x3000,PAGE_READWRITE,&o);
    int w=0; QueryPerformanceCounter(&a); for(int i=0;i<20000;i++){ code(q,i); if(CALL(q)!=i) w++; } QueryPerformanceCounter(&b);
    printf("smc_rw_neighbour bad=%d us_each=%.2f\n",w,1e6*(b.QuadPart-a.QuadPart)/f.QuadPart/20000); }
  // the read-write neighbour appears after the code was translated
  { int w=0; for(int r=0;r<50;r++){ BYTE *q=VirtualAlloc(0,0x10000,MEM_RESERVE|MEM_COMMIT,PAGE_EXECUTE_READWRITE); code(q,1); CALL(q);
      VirtualProtect(q+0x1000,0x1000,PAGE_READWRITE,&o); for(int i=0;i<8;i++){ code(q,i); if(CALL(q)!=i) w++; } }
    printf("smc_late_rw_neighbour bad=%d\n",w); }
  // neighbour rewritten so often that volpage6 stops trapping it (mapped memory: page by page)
  { HANDLE h=CreateFileMappingA(INVALID_HANDLE_VALUE,0,PAGE_EXECUTE_READWRITE,0,0x10000,0);
    BYTE *q=MapViewOfFile(h,FILE_MAP_ALL_ACCESS|FILE_MAP_EXECUTE,0,0,0); VirtualProtect(q,0x10000,PAGE_EXECUTE_READWRITE,&o);
    int w=0,x=0; for(int i=0;i<2000;i++){ code(q,i); if(CALL(q)!=i) w++; }
    for(int i=0;i<8;i++){ code(q+0x1000,i); if(CALL(q+0x1000)!=i) x++; }
    printf("smc_mapped bad=%d volatile_neighbour bad=%d\n",w,x); }
  bad=0; code(m,7); CALL(m); QueryPerformanceCounter(&a);
  for(int i=0;i<20000;i++){ *(volatile int*)(m+0x1000)=i; if(CALL(m)!=7) bad++; }
  QueryPerformanceCounter(&b);
  printf("data_in_neighbour_page bad=%d us_each=%.2f\n",bad,1e6*(b.QuadPart-a.QuadPart)/f.QuadPart/20000);
  VirtualProtect(m+0x2000,0x1000,PAGE_EXECUTE_READ,&o); faults=0;
  volatile BYTE *v=m; v[0x3000]=1; LONG n=faults; v[0x2000]=1; LONG t=faults;
  printf("4k_protection neighbour_faults=%ld (want 0) own_faults=%ld (want 1)\n",n,t-n);
  bad=0; int stale=0;
  for(int i=0;i<200;i++){ BYTE *p=m+0x5000; code(p,i); if(CALL(p)!=i) stale++;
    VirtualFree(p,0x1000,MEM_DECOMMIT); VirtualAlloc(p,0x1000,MEM_COMMIT,PAGE_EXECUTE_READWRITE);
    for(int k=0;k<4096;k++) if(p[k]){ bad++; break; } }
  printf("decommit_zeroes bad=%d stale_code=%d (want 0 0)\n",bad,stale);
  puts("done"); return 0;
}
