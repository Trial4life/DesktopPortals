/* SPDX-License-Identifier: GPL-3.0-only
 * Minimal immutable WinRT GaussianBlur effect description for CompositionLab.
 * No image capture, hooks, shaders, CRT, or external runtime. Windows owns rendering.
 * ABI references: Windows.Graphics.Effects, windows.graphics.effects.interop.h,
 * and Direct2D CLSID_D2D1GaussianBlur. No third-party implementation code.
 */
typedef unsigned int U32;
typedef int HR;
typedef unsigned short U16;
typedef unsigned char U8;
typedef __SIZE_TYPE__ SIZE;
typedef struct { U32 a; U16 b,c; U8 d[8]; } GUID;
#define G(a,b,c,d,e,f,g,h,i,j,k) {0x##a,0x##b,0x##c,{0x##d,0x##e,0x##f,0x##g,0x##h,0x##i,0x##j,0x##k}}
static const GUID unk=G(00000000,0000,0000,C0,00,00,00,00,00,00,46);
static const GUID insp=G(AF86E2E0,B12D,4C6A,9C,5A,D7,AA,65,10,1E,90);
static const GUID agile=G(94EA2B94,E9CC,49E0,C0,FF,EE,64,CA,8F,5B,90);
static const GUID effect=G(CB51C0CE,8FE6,4636,B2,02,86,1F,AA,07,D8,F3);
static const GUID source=G(2D8F9DDC,4339,4EB9,92,16,F9,DE,B7,56,58,A2);
static const GUID interop=G(2FC57384,A068,44D7,A3,31,30,98,2F,CF,71,77);
static const GUID blur=G(1FEB6D69,2FE6,4AC9,8C,58,1D,7F,93,E7,A6,A5);
#define OK 0
#define PTR ((HR)0x80004003u)
#define NOIF ((HR)0x80004002u)
#define INVALID ((HR)0x80070057u)
#define BOUNDS ((HR)0x8000000Bu)
#define OOM ((HR)0x8007000Eu)
#define NOTIMPL ((HR)0x80004001u)
#ifdef _WIN32
#define EXPORT __declspec(dllexport)
#else
#define EXPORT __attribute__((visibility("default")))
#endif
typedef void *(*Alloc)(SIZE);
typedef U32 (*Ref)(void *);
typedef HR (*Query)(void *,const GUID *,void **);
typedef struct Obj Obj;
typedef struct { const void *const *vt; Obj *owner; } Face;
struct Obj { Face main,src,io; int busy; U32 refs; void *input,*props[3]; Alloc alloc; int isAgile; };
static Obj pool[32];
static int eq(const GUID *a,const GUID *b) {
    const U8 *x=(const U8*)a,*y=(const U8*)b;
    for(int i=0;i<16;i++) if(x[i]!=y[i]) return 0;
    return 1;
}
static void ref(void *p) { ((Ref)(*(void***)p)[1])(p); }
static void unref(void *p) { ((Ref)(*(void***)p)[2])(p); }
static int supportsAgile(void *p) {
    void *q=0; HR hr=((Query)(*(void***)p)[0])(p,&agile,&q);
    if(hr<0 || !q) return 0;
    unref(q); return 1;
}
static U32 add(Face *f) { return __atomic_add_fetch(&f->owner->refs,1,__ATOMIC_RELAXED); }
static U32 release(Face *f) {
    Obj *o=f->owner;
    U32 n=__atomic_sub_fetch(&o->refs,1,__ATOMIC_ACQ_REL);
    if(!n) {
        unref(o->input);
        for(int i=0;i<3;i++) unref(o->props[i]);
        __atomic_store_n(&o->busy,0,__ATOMIC_RELEASE);
    }
    return n;
}
static HR qi(Face *f,const GUID *id,void **p) {
    if(!p) return PTR; *p=0; if(!id) return PTR;
    Obj *o=f->owner;
    if(eq(id,&unk)||eq(id,&insp)||eq(id,&effect)||(o->isAgile&&eq(id,&agile))) *p=&o->main;
    else if(eq(id,&source)) *p=&o->src;
    else if(eq(id,&interop)) *p=&o->io;
    else return NOIF;
    add(f); return OK;
}
static HR iids(Face *f,U32 *n,GUID **p) {
    if(!n||!p) return PTR; *n=0; *p=0;
    GUID *a=(GUID*)f->owner->alloc(3*sizeof(GUID)); if(!a) return OOM;
    a[0]=effect; a[1]=source; a[2]=interop; *p=a; *n=3; return OK;
}
static HR classname(Face *f,void **p) { (void)f; if(!p) return PTR; *p=0; return OK; }
static HR trust(Face *f,int *p) { (void)f; if(!p) return PTR; *p=0; return OK; }
static HR setname(Face *f,void *s) { (void)f; (void)s; return NOTIMPL; }
static HR effectid(Face *f,GUID *p) { (void)f; if(!p) return PTR; *p=blur; return OK; }
static int str(const U16 *a,const char *b) { if(!a) return 0; while(*b && *a==(U8)*b){a++;b++;} return !*a && !*b; }
static HR mapping(Face *f,const U16 *name,U32 *index,U32 *kind) {
    (void)f; if(!index||!kind) return PTR;
    *kind=1; /* GRAPHICS_EFFECT_PROPERTY_MAPPING_DIRECT */
    if(str(name,"BlurAmount")) *index=0;
    else if(str(name,"Optimization")) *index=1;
    else if(str(name,"BorderMode")) *index=2;
    else return INVALID;
    return OK;
}
static HR countprops(Face *f,U32 *n) { (void)f; if(!n) return PTR; *n=3; return OK; }
static HR getprop(Face *f,U32 i,void **p) { if(!p) return PTR; *p=0; if(i>=3) return BOUNDS; *p=f->owner->props[i]; ref(*p); return OK; }
static HR getsource(Face *f,U32 i,void **p) { if(!p) return PTR; *p=0; if(i) return BOUNDS; *p=f->owner->input; ref(*p); return OK; }
static HR countsrc(Face *f,U32 *n) { (void)f; if(!n) return PTR; *n=1; return OK; }
static const void *const mainvt[]={qi,add,release,iids,classname,trust,classname,setname};
static const void *const srcvt[]={qi,add,release,iids,classname,trust};
static const void *const iovt[]={qi,add,release,effectid,mapping,countprops,getprop,getsource,countsrc};
EXPORT HR CreateGaussianEffect(void *input,void *sigma,void *optimization,void *border,Alloc alloc,void **out) {
    if(!out) return PTR; *out=0;
    if(!input||!sigma||!optimization||!border||!alloc) return INVALID;
    for(int i=0;i<32;i++) {
        Obj *o=&pool[i]; int expected=0;
        if(!__atomic_compare_exchange_n(&o->busy,&expected,1,0,__ATOMIC_ACQUIRE,__ATOMIC_RELAXED)) continue;
        o->main=(Face){mainvt,o}; o->src=(Face){srcvt,o}; o->io=(Face){iovt,o};
        o->refs=1; o->input=input; o->props[0]=sigma; o->props[1]=optimization; o->props[2]=border; o->alloc=alloc;
        o->isAgile=supportsAgile(input)&&supportsAgile(sigma)&&supportsAgile(optimization)&&supportsAgile(border);
        ref(input); ref(sigma); ref(optimization); ref(border); *out=&o->main; return OK;
    }
    return OOM;
}
