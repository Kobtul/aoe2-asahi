// x86 ordering check: plain stores must stay in order for another thread, and plain loads must too.
#include <windows.h>
#include <stdio.h>
#define N 4096
static struct { volatile LONG v; char pad[252]; } data[N], flag[N];
static volatile LONG go, bad, seen;
static DWORD WINAPI writer(void *a){ for(int r=1;r<=3000;r++){ while(go!=r); for(int i=0;i<N;i++){ data[(i*67)%N].v=r; flag[i].v=r; } while(go==r); } return 0; }
int main(void){
  LARGE_INTEGER f,s,e; HANDLE h=CreateThread(0,0,writer,0,0,0); QueryPerformanceFrequency(&f);
  for(int r=1;r<=3000;r++){ go=r; for(int k=0;k<3;k++) for(int i=N-1;i>=0;i--){ LONG x=flag[i].v, y=data[(i*67)%N].v; if(x==r){ seen++; if(y!=r) bad++; } }
    while(flag[N-1].v!=r); go=-r; Sleep(0); }
  printf("ordering seen=%ld bad=%ld\n",seen,bad);
  static volatile int buf[1024]; unsigned t=0; QueryPerformanceCounter(&s);
  for(int r=0;r<200000;r++) for(int i=0;i<1024;i+=4){ t+=buf[i]; buf[i+1]=t; t+=buf[i+2]; buf[i+3]=t; }
  QueryPerformanceCounter(&e); printf("plain load/store %.3f ns each (%u)\n",(e.QuadPart-s.QuadPart)*1e9/f.QuadPart/(200000.*1024),t&1); fflush(stdout);
  Sleep(getenv("HOLD")?20000:0); ExitProcess(0);
}
