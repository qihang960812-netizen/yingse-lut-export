#include "Cube.h"
#include <zlib.h>
#include <math.h>
#include <string.h>
#include <stdio.h>
#include <ctype.h>
#include <xlocale.h>
static int tag(const char *p, const char *key){
    int n=(int)strlen(key);
    return !strncmp(p,key,n) && (!p[n] || isspace((unsigned char)p[n]));
}
static int numbers(const char *p, float *v, int count){
    char *q;
    for(int i=0;i<count;i++){
        while(*p==' '||*p=='\t')p++;
        if(!strchr("+-.0123456789",*p)||!*p)return 0;
        v[i]=strtof_l(p,&q,NULL);
        if(q==p || !isfinite(v[i]) || fabsf(v[i])>65504.f)return 0;
        if(i<count-1 && !isspace((unsigned char)*q))return 0;
        p=q;
    }
    while(*p==' '||*p=='\t')p++;
    return !*p || *p=='#';
}
static int boundary(unsigned char c){return c=='\r'||c=='\n';}
static int printable(unsigned char c){return c=='\t'||(c>=32&&c!=127);}
static int head(const char *p){
    return *p=='#'||tag(p,"TITLE")||tag(p,"DOMAIN_MIN")||tag(p,"DOMAIN_MAX")||
           tag(p,"LUT_3D_INPUT_RANGE")||tag(p,"LUT_1D_SIZE")||tag(p,"LUT_1D_INPUT_RANGE");
}
// Locate text within a binary payload, then require exactly N^3 valid RGB triples.
int decode_cube(const unsigned char *b,size_t len,size_t at,int strict,CubeInfo *out){
    *out=(CubeInfo){.high={1,1,1}};
    if(at>=len || len<13 || len>64*1024*1024)return 0;
    char line[4097];
    size_t start=at,rows=0,total=0;
    while(start>0 && (b[start-1]==' '||b[start-1]=='\t'))start--;
    while(start>0 && boundary(b[start-1]) && at-start<65536){
        size_t end=start;
        while(end>0 && boundary(b[end-1]))end--;
        size_t j=end;
        while(j>0 && printable(b[j-1]) && end-j<4096)j--;
        if(j>=end)break;
        memcpy(line,b+j,end-j);line[end-j]=0;
        char *p=line;
        if(!strncmp(p,"\xef\xbb\xbf",3))p+=3;
        while(*p==' '||*p=='\t')p++;
        if(!head(p)&&*p)break;
        start=j;
    }
    if(strict)start=0;
    out->begin=start;
    size_t pos=start;
    if(len-pos>=3&&!memcmp(b+pos,"\xef\xbb\xbf",3))pos+=3;
    while(pos<len){
        if(boundary(b[pos])){pos++;continue;}
        size_t j=pos;
        while(pos<len && printable(b[pos]) && pos-j<=4096)pos++;
        if(pos==j||pos-j>4096){
            if(!strict && total && rows==total)break;
            goto invalid;
        }
        memcpy(line,b+j,pos-j);line[pos-j]=0;
        char *p=line;
        while(*p==' '||*p=='\t')p++;
        if(pos<len && b[pos]=='\r')pos++;
        if(pos<len && b[pos]=='\n')pos++;
        if(!*p || *p=='#'){if(rows==total && total)out->end=pos;continue;}
        if(rows==total && total){
            float more[3];
            if(strict || numbers(p,more,3))goto invalid;
            break;
        }
        if(tag(p,"TITLE")&&!rows)continue;
        if(tag(p,"LUT_3D_SIZE") && !total){
            float num;
            if(!numbers(p+11,&num,1) || num<2 || num>128 || (int)num!=num)goto invalid;
            int n=out->size=(int)num;total=n*n*n;
            if(len-pos<total*6-1)goto invalid;
            out->values=malloc(total*4*sizeof(float));
            if(!out->values)goto invalid;
            continue;
        }
        if(!rows && tag(p,"DOMAIN_MIN")){if(!numbers(p+10,out->low,3))goto invalid;continue;}
        if(!rows && tag(p,"DOMAIN_MAX")){if(!numbers(p+10,out->high,3))goto invalid;continue;}
        if(!rows && tag(p,"LUT_3D_INPUT_RANGE")){
            float r[2];
            if(!numbers(p+18,r,2))goto invalid;
            for(int k=0;k<3;k++){out->low[k]=r[0];out->high[k]=r[1];}
            continue;
        }
        if(!total || !numbers(p,out->values+rows*4,3))goto invalid;
        out->values[rows*4+3]=1.f;
        if(++rows==total)out->end=pos;
    }
    if(!total||rows!=total)goto invalid;
    for(int k=0;k<3;k++)if(out->high[k]-out->low[k]<1.e-8f)goto invalid;
    if(strict)out->end=len;
    return 1;
invalid:
    free(out->values);out->values=NULL;
    return 0;
}
size_t unpack_table(const unsigned char *src,size_t len,unsigned char *dest,size_t cap,int raw){
    if(!src||!dest||!len||len>64*1024*1024||cap>64*1024*1024)return 0;
    z_stream stream={0};
    stream.next_in=(Bytef *)src;stream.avail_in=(unsigned)len;
    stream.next_out=dest;stream.avail_out=(unsigned)cap;
    if(inflateInit2(&stream,raw?-15:47)!=Z_OK)return 0;
    int code=inflate(&stream,Z_FINISH);
    size_t bytes=stream.total_out;
    inflateEnd(&stream);
    return code==Z_STREAM_END ? bytes:0;
}
