/* SPDX-License-Identifier: GPL-3.0-only
 * Mock only: checks ownership, parameters, bounds and operation sequence;
 * Direct2D tessellation and Composition are tested on Windows. */
#include <assert.h>
#include <stdlib.h>
#include <stdio.h>
#include <math.h>
#include "UnionGeometry.c"
typedef struct M {void **vt; int refs,kind; struct M *owner; float l,t,r,b;} M;
static void *fv[11], *pv[18], *sv[10];
static M factory;
static int live, unions, intersects, failcombine, calls, allocs, closes;
static void *aalloc(size_t n){void*p=malloc(n);if(p)allocs++;return p;}
static void afree(void*p){if(p){allocs--;free(p);}}
static U32 ma(void *p){return ++((M*)p)->refs;}
static U32 mr(void *p){M*m=p;int n=--m->refs;if(!n){assert(m!=&factory);live--;free(m);}return n;}
static M *make(void **vt,int kind){M*m=calloc(1,sizeof *m);assert(m);m->vt=vt;m->kind=kind;m->refs=1;m->l=m->t=1e9f;m->r=m->b=-1e9f;live++;return m;}
static HR mk(void*p,void**out){assert(p==&factory);*out=make(pv,1);return 0;}
static HR op(void*p,void**out){M*m=p;assert(m->kind==1);M*s=make(sv,2);s->owner=m;*out=s;return 0;}
static void record(M*s,Point p){M*m=s->owner;assert(s->kind==2);m->l=fminf(m->l,p.x);m->r=fmaxf(m->r,p.x);m->t=fminf(m->t,p.y);m->b=fmaxf(m->b,p.y);}
static void fill(void*p,U32 m){assert(((M*)p)->kind==2&&m==1);}
static void begin(void*p,Point v,U32 m){assert(m==0);record(p,v);}
static void ls(void*p,const Point*v,U32 n){while(n--)record(p,*v++);}
static void cs(void*p,const Bezier*v,U32 n){while(n--){record(p,v->a);record(p,v->b);record(p,v->c);v++;}}
static void end(void*p,U32 m){assert(((M*)p)->kind==2&&m==1);}
static HR close_sink(void*p){assert(((M*)p)->kind==2);closes++;return 0;}
static HR comb(void*p,void*q,U32 mode,const void*matrix,float tolerance,void*sink){
    M*a=p,*b=q,*s=sink,*m=s->owner;assert(a->kind==1&&b->kind==1&&s->kind==2&&!matrix&&fabsf(tolerance-.025f)<.00001f);
    if(++calls==failcombine)return INVALID;
    if(mode==0){unions++;m->l=fminf(a->l,b->l);m->t=fminf(a->t,b->t);m->r=fmaxf(a->r,b->r);m->b=fmaxf(a->b,b->b);}
    else{assert(mode==1);intersects++;m->l=fmaxf(a->l,b->l);m->t=fmaxf(a->t,b->t);m->r=fminf(a->r,b->r);m->b=fminf(a->b,b->b);}
    return 0;
}
static void reset(void){assert(!live&&!allocs&&factory.refs==1);unions=intersects=calls=closes=failcombine=0;}
int main(void){
    fv[1]=pv[1]=sv[1]=ma;fv[2]=pv[2]=sv[2]=mr;fv[10]=mk;pv[17]=op;pv[11]=comb;
    sv[3]=fill;sv[5]=begin;sv[6]=ls;sv[7]=cs;sv[8]=end;sv[9]=close_sink;factory=(M){.vt=fv,.refs=1};
    int cases=0;
    for(int dir=0;dir<2;dir++)for(int mask=0;mask<16;mask++)for(int h=1;h<=120;h++){
        reset();float p[30]={10,200,400,40,40,0,0,0,7,0, 110,dir?200-h:240,100,120,h,dir?0:120-h,7,0,0,7, 210,240,100,90,25,65,0,0,7,7};
        for(int i=0;i<4;i++)p[16+i]=(mask&(1<<i))?7:0;
        void *src=0,*io=0,*geo=0,*id=0;
        assert(CreatePiecesGeometry(&factory,p,3,aalloc,afree,&src)==0&&src&&live==1&&allocs==1);
        assert(unions==2&&intersects==(h==120?1:2));
        assert(qi(src,&interop,&io)==0&&qi(io,&unk,&id)==0&&id==src);release(id);
        assert(get(io,&geo)==0);M*m=geo;assert(m->l==10&&m->r==410&&m->t==(dir?200-h:200)&&m->b==(dir?265:240+(h>25?h:25)));unref(geo);
        assert(release(io)==1&&release(src)==0);reset();cases++;
    }
    float p[20]={0,0,400,40,40,0,0,0,7,7,100,40,100,120,5,115,0,0,7,7};
    for(int f=1;f<=2;f++){reset();failcombine=f;void*s=0;assert(CreatePiecesGeometry(&factory,p,2,aalloc,afree,&s)==INVALID&&!s);reset();}
    p[14]=121;void*s=0;assert(CreatePiecesGeometry(&factory,p,2,aalloc,afree,&s)==INVALID&&!s);reset();
    printf("PASS: %d mixed-corner/up/down/two-panel crop cases; COM ownership, native operation sequence, bounds mock, invalid args and failed combine cleanup\n",cases);
}
