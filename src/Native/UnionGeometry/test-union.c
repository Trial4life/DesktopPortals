/* SPDX-License-Identifier: GPL-3.0-only
 * Host-side COM/sink mock, not a Windows or Composition rendering test. */
#include <assert.h>
#include <stdlib.h>
#include <stdio.h>
#include "UnionGeometry.c"
typedef struct {void **vt; int refs;} Mock;
static Mock fac,path,sink;
static int lines,curves,begins,ends,closed;
static float minx,maxx,miny,maxy;
static U32 madd(void *p){return ++((Mock*)p)->refs;}
static U32 mrel(void *p){return --((Mock*)p)->refs;}
static void record(Point p){if(p.x<minx)minx=p.x;if(p.x>maxx)maxx=p.x;if(p.y<miny)miny=p.y;if(p.y>maxy)maxy=p.y;}
static HR mk(void *p,void **o){assert(p==&fac);*o=&path;madd(*o);return 0;}
static HR op(void *p,void **o){assert(p==&path);*o=&sink;madd(*o);return 0;}
static void fill(void*p,U32 m){assert(p==&sink&&m==1);}
static void begin(void*p,Point v,U32 m){assert(p==&sink&&m==0);begins++;record(v);}
static void ls(void*p,const Point*v,U32 n){assert(p==&sink);lines+=n;while(n--)record(*v++);}
static void cs(void*p,const Bezier*v,U32 n){assert(p==&sink);curves+=n;while(n--){record(v->a);record(v->b);record(v->c);v++;}}
static void end(void*p,U32 m){assert(p==&sink&&m==1);ends++;}
static HR close_sink(void*p){assert(p==&sink);closed++;return 0;}
int main(void){
    void *fv[11]={0},*pv[18]={0},*sv[10]={0};
    fv[1]=pv[1]=sv[1]=madd;fv[2]=pv[2]=sv[2]=mrel;fv[10]=mk;pv[17]=op;
    sv[3]=fill;sv[5]=begin;sv[6]=ls;sv[7]=cs;sv[8]=end;sv[9]=close_sink;
    fac=(Mock){fv,1};path=(Mock){pv,0};sink=(Mock){sv,0};
    for(int h=0;h<=212;h++){
        float p[7]={696,55,528,30,176,(float)h,7};
        void *s=0,*io=0,*u=0,*geo=0;GUID *ids=0;U32 n=0;
        lines=curves=begins=ends=closed=0;minx=miny=1e9f;maxx=maxy=-1e9f;
        assert(CreateUnionGeometry(&fac,p,malloc,free,&s)==0&&fac.refs==1&&path.refs==1&&sink.refs==0);
        assert(qi(s,&interop,&io)==0&&io!=s);assert(qi(io,&unk,&u)==0&&u==s);release(u);
        assert(iids(s,&n,&ids)==0&&n==1&&eq(ids,&source));free(ids);
        assert(get(io,&geo)==0&&geo==&path&&path.refs==2);unref(geo);
        assert(begins==1&&ends==1&&closed==1&&curves==(h?4:2));
        assert(minx==696&&maxx==1224&&miny==55&&maxy==85+h);
        assert(get_using(io,&fac,&geo)==NOTIMPL&&geo==0);
        assert(get(io,&geo)==0&&geo==&path);unref(geo);
        assert(begins==1);
        assert(release(io)==1&&release(s)==0&&fac.refs==1&&path.refs==0&&sink.refs==0);
    }
    puts("PASS: 213 heights, geometry commands/bounds, COM identity, refcounts, cached geometry and optional factory path (mock only)");
}
