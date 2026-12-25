#include <stdio.h>
#include <string.h>
#include <fts.h>
#include <time.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <sys/attr.h>
#include <unistd.h>
/* own DIR DAYS: files of DIR, NUL-separated, that squash well, are older than DAYS, are not squashed yet and share no blocks with a clone */
int main(int c,char**v){struct attrlist a;memset(&a,0,sizeof a);a.bitmapcount=ATTR_BIT_MAP_COUNT;a.forkattr=ATTR_CMNEXT_PRIVATESIZE;
char*p[2]={v[1],0};FTS*f=fts_open(p,FTS_PHYSICAL|FTS_NOCHDIR,0);FTSENT*e;struct{unsigned len;long long sz;}__attribute__((packed))b;time_t old=time(0)-atof(v[2])*86400;
const char*x[]={".res",".ply",".f32",".bin",".glb",".jsonl",".json",".tif",".exr",".obj",".blend",".xf",0};
while((e=fts_read(f)))if(e->fts_info==FTS_F){struct stat*s=e->fts_statp;if(s->st_size<65536||s->st_mtime>old||s->st_nlink>1||(s->st_flags&UF_COMPRESSED))continue;
char*d=strrchr(e->fts_name,'.');if(!d)continue;int k=0;for(int i=0;x[i];i++)if(!strcmp(d,x[i]))k=1;if(!k)continue;
if(getattrlist(e->fts_path,&a,&b,sizeof b,FSOPT_ATTR_CMN_EXTENDED)||b.sz<s->st_size*.9)continue;fputs(e->fts_path,stdout);putchar(0);}}
