/* SPDX-License-Identifier: GPL-3.0-only
 * Host-side ABI contract checks with fake COM objects; not a Windows renderer test. */
#include <assert.h>
#include <stdlib.h>
#include <stdio.h>
#include "GaussianEffect.c"
typedef struct {const void *const *vt; unsigned refs;} Fake;
static HR fakeqi(void *self,const GUID *id,void **p) { Fake *f=self; *p=0; if(!eq(id,&agile))return NOIF; f->refs++; *p=f; return OK; }
static U32 fakeadd(void *self) { Fake *f=self;return ++f->refs;}
static U32 fakerel(void *self) { Fake *f=self;return --f->refs;}
static const void *const fakevt[]={fakeqi,fakeadd,fakerel};
int main(void) {
    Fake a={fakevt,1},b={fakevt,1},c={fakevt,1},d={fakevt,1};
    for(int k=0;k<100;k++) {
        Face *f=0,*io=0,*s=0,*id=0; void *p=0; U32 n=0; GUID g,*list=0;
        assert(CreateGaussianEffect(&a,&b,&c,&d,malloc,(void**)&f)==OK);
        assert(a.refs==2&&b.refs==2&&c.refs==2&&d.refs==2);
        assert(qi(f,&interop,(void**)&io)==OK&&io!=f);
        assert(qi(io,&source,(void**)&s)==OK&&s!=io);
        assert(qi(s,&unk,(void**)&id)==OK&&id==f);
        assert(qi(f,&agile,&p)==OK&&p==f); release(p);
        assert(iids(f,&n,&list)==OK&&n==3&&eq(&list[2],&interop)); free(list);
        assert(effectid(io,&g)==OK&&eq(&g,&blur));
        assert(countprops(io,&n)==OK&&n==3);
        assert(getprop(io,0,&p)==OK&&p==&b&&b.refs==3); unref(p);
        assert(getprop(io,3,&p)==BOUNDS&&!p);
        assert(countsrc(io,&n)==OK&&n==1);
        assert(getsource(io,0,&p)==OK&&p==&a&&a.refs==3); unref(p);
        assert(getsource(io,1,&p)==BOUNDS&&!p);
        assert(release(id)==3); assert(release(s)==2); assert(release(io)==1); assert(release(f)==0);
        assert(a.refs==1&&b.refs==1&&c.refs==1&&d.refs==1);
    }
    puts("PASS: 100 descriptor lifecycles, interface identity, properties, source, refcounts");
}
