/* SPDX-License-Identifier: GPL-3.0-only
 * Immutable geometry source, including the original lab control and the
 * application union of up to three cropped asymmetric rounded pieces.
 * ABI: IGeometrySource2D, IGeometrySource2DInterop, ID2D1Factory,
 * ID2D1PathGeometry and ID2D1SimplifiedGeometrySink (Windows SDK).
 */
typedef unsigned int U32;
typedef unsigned short U16;
typedef unsigned char U8;
typedef int HR;
typedef __SIZE_TYPE__ SIZE;
typedef struct {U32 a; U16 b,c; U8 d[8];} GUID;
#define G(a,b,c,d,e,f,g,h,i,j,k) {0x##a,0x##b,0x##c,{0x##d,0x##e,0x##f,0x##g,0x##h,0x##i,0x##j,0x##k}}
static const GUID unk=G(00000000,0000,0000,C0,00,00,00,00,00,00,46);
static const GUID insp=G(AF86E2E0,B12D,4C6A,9C,5A,D7,AA,65,10,1E,90);
static const GUID agile=G(94EA2B94,E9CC,49E0,C0,FF,EE,64,CA,8F,5B,90);
static const GUID source=G(CAFF7902,670C,4181,A6,24,DA,97,72,03,B8,45);
static const GUID interop=G(0657AF73,53FD,47CF,84,FF,C8,49,2D,2A,80,A3);
#define PTR ((HR)0x80004003u)
#define NOIF ((HR)0x80004002u)
#define INVALID ((HR)0x80070057u)
#define NOTIMPL ((HR)0x80004001u)
#define OOM ((HR)0x8007000Eu)
#define VT(p,n) ((*(void***)(p))[n])
typedef void *(*Alloc)(SIZE);
typedef void (*Free)(void *);
typedef U32 (*Ref)(void *);
typedef struct {float x,y;} Point;
typedef struct {Point a,b,c;} Bezier;
typedef struct Obj Obj;
typedef struct {const void *const *vt; Obj *owner;} Face;
struct Obj {Face main,io; U32 refs; void *geometry; Alloc alloc; Free free; float x,y,w,bh,pw,h,r;};
static int eq(const GUID *a,const GUID *b) { const U8 *x=(const U8*)a,*y=(const U8*)b; for(int i=0;i<16;i++) if(x[i]!=y[i]) return 0; return 1; }
static void ref(void *p) {((Ref)VT(p,1))(p);}
static void unref(void *p) {if(p) ((Ref)VT(p,2))(p);}
static U32 add(Face *f) {return __atomic_add_fetch(&f->owner->refs,1,__ATOMIC_RELAXED);}
static U32 release(Face *f) {Obj *o=f->owner; U32 n=__atomic_sub_fetch(&o->refs,1,__ATOMIC_ACQ_REL); if(!n){unref(o->geometry); o->free(o);} return n;}
static HR qi(Face *f,const GUID *id,void **p) {if(!p) return PTR; *p=0; if(!id) return PTR; Obj *o=f->owner; if(eq(id,&unk)||eq(id,&insp)||eq(id,&source)||eq(id,&agile)) *p=&o->main; else if(eq(id,&interop)) *p=&o->io; else return NOIF; add(f); return 0;}
static HR iids(Face *f,U32 *n,GUID **p) {if(!n||!p) return PTR; *n=0; *p=0; GUID *a=f->owner->alloc(sizeof(GUID)); if(!a)return OOM; *a=source; *p=a; *n=1; return 0;}
static HR classname(Face *f,void **p) {(void)f; if(!p)return PTR; *p=0; return 0;}
static HR trust(Face *f,int *p) {(void)f;if(!p)return PTR;*p=0;return 0;}
static void line(void *sink,float x,float y) {Point p={x,y}; ((void(*)(void*,const Point*,U32))VT(sink,6))(sink,&p,1);}
static void curve(void *sink,float x1,float y1,float x2,float y2,float x,float y) {Bezier b={{x1,y1},{x2,y2},{x,y}}; ((void(*)(void*,const Bezier*,U32))VT(sink,7))(sink,&b,1);}
static HR build(Obj *o,void *factory,void **out) {
    if(!out)return PTR; *out=0; if(!factory)return PTR;
    void *path=0,*sink=0;
    HR hr=((HR(*)(void*,void**))VT(factory,10))(factory,&path);
    if(hr<0)return hr;
    hr=((HR(*)(void*,void**))VT(path,17))(path,&sink);
    if(hr<0){unref(path);return hr;}
    float l=o->x,t=o->y,b=t+o->bh,rr=l+o->w,r=o->r,k=0.5522847498f;
    float pl=l+(o->w-o->pw)*0.5f,pr=pl+o->pw,pb=b+o->h, q=o->h<r?o->h:r;
    ((void(*)(void*,U32))VT(sink,3))(sink,1); /* winding */
    Point start={l,t};
    ((void(*)(void*,Point,U32))VT(sink,5))(sink,start,0); /* filled */
    line(sink,rr,t); line(sink,rr,b-r);
    curve(sink,rr,b-r+k*r,rr-r+k*r,b,rr-r,b);
    if(o->h>0){
        line(sink,pr,b); line(sink,pr,pb-q);
        curve(sink,pr,pb-q+k*q,pr-q+k*q,pb,pr-q,pb);
        line(sink,pl+q,pb);
        curve(sink,pl+q-k*q,pb,pl,pb-q+k*q,pl,pb-q);
        line(sink,pl,b);
    }
    line(sink,l+r,b);
    curve(sink,l+r-k*r,b,l,b-r+k*r,l,b-r);
    line(sink,l,t);
    ((void(*)(void*,U32))VT(sink,8))(sink,1); /* closed */
    hr=((HR(*)(void*))VT(sink,9))(sink);
    unref(sink); if(hr<0){unref(path);return hr;} *out=path; return 0;
}
/* Prebuild the D2D geometry on the creating thread, before WinRT sees the source.
 * Follow HelloVectors: GetGeometry returns an owned reference; the optional
 * factory-specific path is deliberately unsupported, not rebuilt in a callback. */
static HR get(Face *f,void **out){if(!out)return PTR; *out=f->owner->geometry; ref(*out); return 0;}
static HR get_using(Face *f,void *factory,void **out){(void)f;(void)factory;if(!out)return PTR;*out=0;return NOTIMPL;}
static const void *const mainvt[]={qi,add,release,iids,classname,trust};
static const void *const iovt[]={qi,add,release,get,get_using};
#ifdef _WIN32
#define EXPORT __declspec(dllexport)
#else
#define EXPORT __attribute__((visibility("default")))
#endif
/* factory must be multi-threaded; params = x,y,w,barHeight,panelWidth,panelHeight,radius. */
EXPORT HR CreateUnionGeometry(void *factory,const float *p,Alloc alloc,Free free,void **out){
    if(!out)return PTR; *out=0; if(!factory||!p||!alloc||!free)return PTR;
    if(!(p[2]>0 && p[3]>0 && p[4]>0 && p[5]>=0 && p[6]>=0 && p[6]<=p[3] && 2*p[6]<=p[4] && p[4]+2*p[6]<=p[2]))return INVALID;
    Obj *o=alloc(sizeof(Obj));if(!o)return OOM;
    o->main.vt=mainvt;o->main.owner=o;o->io.vt=iovt;o->io.owner=o;o->refs=1;
    o->geometry=0;o->alloc=alloc;o->free=free;
    o->x=p[0];o->y=p[1];o->w=p[2];o->bh=p[3];o->pw=p[4];o->h=p[5];o->r=p[6];
    HR hr=build(o,factory,&o->geometry);
    if(hr<0){free(o);return hr;}
    *out=&o->main;return 0;
}

/* One full piece in monitor-local coordinates, then clip to the exact visible
 * slice.  p = x,y,w,fullHeight,visibleHeight,sourceY,tl,tr,bl,br. */
static HR open_path(void *factory,void **path,void **sink){
    *path=0; *sink=0;
    HR hr=((HR(*)(void*,void**))VT(factory,10))(factory,path);
    if(hr<0)return hr;
    hr=((HR(*)(void*,void**))VT(*path,17))(*path,sink);
    if(hr<0){unref(*path);*path=0;}return hr;
}
static HR finish_path(void *path,void *sink,HR hr,void **out){
    HR closed=((HR(*)(void*))VT(sink,9))(sink);
    unref(sink);
    if(hr>=0)hr=closed;
    if(hr<0){unref(path);return hr;}*out=path;return 0;
}
static void begin_path(void *sink,float x,float y){
    Point start={x,y};
    ((void(*)(void*,U32))VT(sink,3))(sink,1);
    ((void(*)(void*,Point,U32))VT(sink,5))(sink,start,0);
}
static HR rounded_path(void *factory,const float *p,void **out){
    void *path=0,*sink=0;*out=0;
    HR hr=open_path(factory,&path,&sink);if(hr<0)return hr;
    float l=p[0],t=p[1]-p[5],r=l+p[2],b=t+p[3];
    float tl=p[6],tr=p[7],bl=p[8],br=p[9],k=0.5522847498f;
    begin_path(sink,l+tl,t);
    line(sink,r-tr,t);if(tr)curve(sink,r-tr+k*tr,t,r,t+tr-k*tr,r,t+tr);
    line(sink,r,b-br);if(br)curve(sink,r,b-br+k*br,r-br+k*br,b,r-br,b);
    line(sink,l+bl,b);if(bl)curve(sink,l+bl-k*bl,b,l,b-bl+k*bl,l,b-bl);
    line(sink,l,t+tl);if(tl)curve(sink,l,t+tl-k*tl,l+tl-k*tl,t,l+tl,t);
    ((void(*)(void*,U32))VT(sink,8))(sink,1);
    return finish_path(path,sink,0,out);
}
/* ID2D1Geometry::CombineWithGeometry, vtable slot 11. The output is a
 * single geometry, not separate visuals. Use subpixel flattening tolerance. */
static HR combine(void *factory,void *a,void *b,U32 mode,void **out){
    void *path=0,*sink=0;*out=0;
    HR hr=open_path(factory,&path,&sink);if(hr<0)return hr;
    hr=((HR(*)(void*,void*,U32,const void*,float,void*))VT(a,11))(a,b,mode,0,0.025f,sink);
    return finish_path(path,sink,hr,out);
}
static HR visible_piece(void *factory,const float *p,void **out){
    void *full=0,*crop=0;*out=0;
    HR hr=rounded_path(factory,p,&full);if(hr<0)return hr;
    if(p[4]==p[3] && p[5]==0){*out=full;return 0;}
    float rect[10]={p[0],p[1],p[2],p[4],p[4],0,0,0,0,0};
    hr=rounded_path(factory,rect,&crop);
    if(hr>=0)hr=combine(factory,full,crop,1,out); /* INTERSECT */
    unref(crop);unref(full);return hr;
}
static int valid_piece(const float *p){
    if(!(p[0]>=-100000 && p[0]<=100000 && p[1]>=-100000 && p[1]<=100000 &&
         p[2]>0 && p[2]<=100000 && p[3]>0 && p[3]<=100000 &&
         p[4]>0 && p[5]>=0 && p[4]+p[5]<=p[3]))return 0;
    for(int i=6;i<10;i++)if(!(p[i]>=0 && 2*p[i]<=p[2] && 2*p[i]<=p[3]))return 0;
    return 1;
}
EXPORT HR CreatePiecesGeometry(void *factory,const float *pieces,U32 count,Alloc alloc,Free free,void **out){
    if(!out)return PTR;*out=0;
    if(!factory||!pieces||!alloc||!free)return PTR;
    if(count<1||count>3)return INVALID;
    for(U32 i=0;i<count;i++)if(!valid_piece(pieces+10*i))return INVALID;
    Obj *o=alloc(sizeof(Obj));if(!o)return OOM;
    o->main.vt=mainvt;o->main.owner=o;o->io.vt=iovt;o->io.owner=o;o->refs=1;
    o->geometry=0;o->alloc=alloc;o->free=free;
    HR hr=0;
    for(U32 i=0;i<count;i++){
        void *piece=0,*merged=0;
        hr=visible_piece(factory,pieces+10*i,&piece);
        if(hr<0)break;
        if(!o->geometry){o->geometry=piece;continue;}
        hr=combine(factory,o->geometry,piece,0,&merged); /* UNION */
        unref(piece);
        if(hr<0)break;
        unref(o->geometry);o->geometry=merged;
    }
    if(hr<0){unref(o->geometry);free(o);return hr;}
    *out=&o->main;return 0;
}

#ifdef _WIN32
/* MSVC ABI float-use marker; no CRT is linked. */
int _fltused=0;
#endif
