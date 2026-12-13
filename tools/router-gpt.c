// SPDX-License-Identifier: GPL-2.0-only
// Static x86-64 sysupgrade helper. Only EFI/GPT, 512-byte sectors.
// Never copy an image partition table onto the host disk.
#define _FILE_OFFSET_BITS 64
#define OPENSSL_SUPPRESS_DEPRECATED
#include <openssl/sha.h>
#include <zlib.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#ifndef TEST_DISK
#include <linux/fs.h>
#include <sys/ioctl.h>
#endif

#define REQUIRE(ok, msg) do { if (!(ok)) { fprintf(stderr, "router-gpt: %s\n", msg); exit(1); } } while (0)
#define S 512ULL
#define M (1024*1024)
#ifndef GRANT
#define GRANT "/tmp/router-loss.grant"
#endif
typedef struct {
    uint8_t type[16], id[16];
    uint64_t start, end, flags;
    uint8_t name[72];
} Part;
typedef struct {
    char magic[8];
    uint32_t version, size, crc, reserved;
    uint64_t here, other, first, last;
    uint8_t id[16];
    uint64_t table;
    uint32_t count, width, sum;
    uint8_t padding[420];
} Header;
typedef struct { Header h; Part p[128]; } GPT;
_Static_assert(sizeof(GPT)==33*S && sizeof(Part)==128, "GPT packing");
static unsigned char buf[M], zero[16];

static int used(const Part *p) { return memcmp(p->type,zero,16)!=0; }
static uint32_t checksum(const void *p, int n) { return crc32(0,p,n); }
static void verify(GPT *g, uint64_t sectors, int backup) {
    Header h = g->h;
    h.crc=0;
    REQUIRE(!memcmp(h.magic,"EFI PART",8) && h.size==92 && h.version==65536 &&
        checksum(&h,92)==g->h.crc && h.count==128 && h.width==128 &&
        h.sum==checksum(g->p,sizeof g->p), "GPT header/table CRC or format");
    REQUIRE(sectors>68 && h.here==(backup?sectors-1:1) && h.other==(backup?1:sectors-1)
        && h.table==(backup?sectors-33:2) && h.first==34 && h.last<=sectors-34,
        "GPT geometry (check secondary GPT location)");
    for (int i=0;i<128;i++) {
        Part a=g->p[i];
        if (!used(&a)) continue;
        REQUIRE(a.start>=h.first && a.start<=a.end && a.end<=h.last &&
            memcmp(a.id,zero,16), "invalid partition");
        for (int j=0;j<i;j++) {
            Part b=g->p[j];
            REQUIRE(!used(&b) || ((a.start>b.end || b.start>a.end) &&
                memcmp(a.id,b.id,16)), "overlap or duplicate partition GUID");
        }
    }
    Part *p=g->p;
    REQUIRE(used(p) && used(p+1) && used(p+127) && p[127].start==34 &&
        p[127].end==511 && p[0].start==512 && p[1].start==p[0].end+1,
        "expected ImmortalWrt EFI p128/p1/p2 layout");
}
static void read_disk(int fd, GPT *g, uint64_t n) {
    GPT b;
    REQUIRE(pread(fd,g,sizeof *g,S)==sizeof *g &&
        pread(fd,b.p,sizeof b.p,(n-33)*S)==sizeof b.p &&
        pread(fd,&b.h,S,(n-1)*S)==S, "read GPT");
    verify(g,n,0);
    verify(&b,n,1);
    REQUIRE(!memcmp(b.p,g->p,sizeof b.p) && !memcmp(b.h.id,g->h.id,16) &&
        b.h.last==g->h.last, "primary/secondary GPT mismatch");
}
static void commit(int fd, GPT *g, uint64_t n) {
    g->h.sum=checksum(g->p,sizeof g->p);
    g->h.crc=0;
    g->h.crc=checksum(&g->h,92);
    Header b=g->h;
    b.here=n-1; b.other=1; b.table=n-33; b.crc=0;
    b.crc=checksum(&b,92);
    verify(g,n,0);
    REQUIRE(pwrite(fd,g->p,sizeof g->p,b.table*S)==sizeof g->p &&
        pwrite(fd,&b,S,b.here*S)==S && !fsync(fd) &&
        pwrite(fd,g,sizeof *g,S)==sizeof *g && !fsync(fd), "GPT update");
    GPT check;
    read_disk(fd,&check,n);
    REQUIRE(!memcmp(&check,g,sizeof *g), "GPT readback");
#ifndef TEST_DISK
    REQUIRE(!ioctl(fd,BLKRRPART), "reload partition table");
#endif
}

// Hash the compressed upload, current GPT and device name. No password reaches this process.
static void fingerprint(int img, const char *dev, GPT *g, char hex[65]) {
    REQUIRE(lseek(img,0,SEEK_SET)==0,"seek upload");
    SHA256_CTX c;
    unsigned char hash[32];
    SHA256_Init(&c);
    SHA256_Update(&c,dev,strlen(dev));
    SHA256_Update(&c,g,sizeof *g);
    ssize_t len;
    while ((len=read(img,buf,sizeof buf))>0) SHA256_Update(&c,buf,len);
    REQUIRE(!len && lseek(img,0,SEEK_SET)==0,"hash upload");
    SHA256_Final(hash,&c);
    for (int i=0;i<32;i++) sprintf(hex+2*i,"%02x",hash[i]);
}
static void permission(const char *hex, int consume) {
    int fd=open(GRANT,O_RDONLY|O_NOFOLLOW|O_NONBLOCK);
    struct stat st;
    struct timespec ts;
    char saved[65]={0};
    long until=0;
    REQUIRE(fd>=0 && !fstat(fd,&st) && S_ISREG(st.st_mode) && st.st_uid==geteuid()
        && !(st.st_mode&077), "space conflict: root confirmation required");
    FILE *fp=fdopen(fd,"r");
    REQUIRE(fp && fscanf(fp,"%64s %ld",saved,&until)==2 && !strcmp(hex,saved)
        && !clock_gettime(CLOCK_MONOTONIC,&ts) && until>=ts.tv_sec &&
        until-ts.tv_sec<=180, "expired or unrelated root confirmation");
    fclose(fp);
    if (consume) REQUIRE(!unlink(GRANT),"consume confirmation");
}

// Two passes in RAMFS. Check the complete gzip stream before opening the write path.
// Copy exactly [p1.start, p2.end], excluding GPT, boot stub and trailing image metadata.
static void transfer(int img, GPT *layout, int out) {
    REQUIRE(lseek(img,0,SEEK_SET)==0,"rewind image");
    gzFile f=gzdopen(dup(img),"rb");
    uint64_t start=layout->p[0].start*S, root=layout->p[1].start*S;
    uint64_t end=(layout->p[1].end+1)*S;
    REQUIRE(f && gzread(f,buf,start)==(int)start &&
        !memcmp(buf+S,layout,sizeof *layout),"image changed");
    for (uint64_t pos=start;pos<end;) {
        int len=end-pos>M?M:(int)(end-pos);
        REQUIRE(gzread(f,buf,len)==len,"truncated firmware");
        if (pos==start) REQUIRE(buf[510]==85 && buf[511]==170 &&
            (!memcmp(buf+54,"FAT",3) || !memcmp(buf+82,"FAT",3)), "EFI FAT required");
        if (pos==root) {
            REQUIRE(buf[1080]==0x53 && buf[1081]==0xef,"ext4 required");
            if (out==-2) {
                REQUIRE(gzclose(f)==Z_OK,"image prefix");
                return;
            }
        }
        if (out>=0) REQUIRE(pwrite(out,buf,len,pos)==len,"write system partitions");
        pos+=len;
    }
    int tail=gzread(f,buf,sizeof buf);
    REQUIRE(tail>=0 && tail<M && gzeof(f) && gzclose(f)==Z_OK,"gzip integrity");
}

static void load_image(int img, GPT *image) {
    gzFile f=gzdopen(dup(img),"rb");
    REQUIRE(f && gzread(f,buf,S)==S && buf[510]==85 && buf[511]==170 &&
        buf[0]==0xeb && (buf[1]==0x48 || buf[1]==0x63) &&
        gzread(f,image,sizeof *image)==sizeof *image && gzclose(f)==Z_OK,"invalid x86 image");
    REQUIRE(lseek(img,0,SEEK_SET)==0,"seek");
    verify(image,image->h.other+1,0);
    uint64_t root=image->p[1].start, end=image->p[1].end+1;
    REQUIRE(root>=512+32*2048 && root<=512+1024*2048 && (root-512)%2048==0 &&
        end-root>=2048 && end-root<=32768ULL*2048 && (end-root)%2048==0,
        "unsupported EFI or ext4 partition size");
    for (int i=2;i<127;i++) REQUIRE(!used(image->p+i),"unexpected extra image partition");
}

int main(int argc,char **argv) {
    if (argc==3 && !strcmp(argv[1],"verify-image")) {
        int fd=open(argv[2],O_RDONLY|O_NOFOLLOW);
        GPT image;
        REQUIRE(fd>=0,"open image");
        load_image(fd,&image);
        transfer(fd,&image,-1);
        return 0;
    }
    REQUIRE(argc==4,"status|check|write DISK IMAGE");
    int apply=!strcmp(argv[1],"write"), status=!strcmp(argv[1],"status");
    REQUIRE(apply || status || !strcmp(argv[1],"check"),"invalid action");
    int disk=open(argv[2],(apply?O_RDWR|O_EXCL:O_RDONLY)|O_NOFOLLOW);
    int img=open(argv[3],O_RDONLY|O_NOFOLLOW|O_NONBLOCK);
    struct stat st;
    REQUIRE(disk>=0 && img>=0 && !fstat(img,&st) && S_ISREG(st.st_mode),"open disk/image");
    uint64_t bytes;
#ifdef TEST_DISK
    REQUIRE(!fstat(disk,&st) && S_ISREG(st.st_mode),"test files only");
    bytes=st.st_size;
#else
    int sector;
    REQUIRE(!ioctl(disk,BLKSSZGET,&sector) && sector==512 &&
        !ioctl(disk,BLKGETSIZE64,&bytes),"expected 512-byte block device");
#endif
    uint64_t n=bytes/S;
    GPT old,image;
    read_disk(disk,&old,n);
    load_image(img,&image);
    uint64_t end=image.p[1].end+1;
    if (status && end>old.h.last+1) {
        printf("{\"tooLarge\":true}\n");
        return 0;
    }
    REQUIRE(end<=old.h.last+1, "firmware exceeds physical disk");
    uint64_t limit=old.h.last+1;
    int loss=0;
    for (int i=2;i<127;i++) {
        if (!used(old.p+i)) continue;
        if (old.p[i].start<limit) limit=old.p[i].start;
        if (old.p[i].start<end) loss++;
    }
    // Reject incompatible filesystem types before prompting or stopping services.
    if (!apply) transfer(img,&image,-2);
    char hex[65]="";
    if (loss) fingerprint(img,argv[2],&old,hex);
    if (status) {
        printf("{\"loss\":%d,\"limit\":%llu,\"end\":%llu,\"key\":\"%s\","
               "\"efi\":%llu,\"root\":%llu,\"oldEfi\":%llu,\"oldRoot\":%llu,\"free\":%llu}\n",
            loss,(unsigned long long)limit,(unsigned long long)end,hex,
            (image.p[1].start-512)/2048ULL,(end-image.p[1].start)/2048ULL,
            old.p[1].start-512ULL,old.p[1].end+1ULL-old.p[1].start,
            limit-old.p[1].end-1ULL);
        return 0;
    }
    if (loss) permission(hex,apply);
    if (!apply) return 0;
    transfer(img,&image,-1);
    GPT next=old;
    for (int i=0;i<2;i++) {
        next.p[i].start=image.p[i].start;
        next.p[i].end=image.p[i].end;
    }
    for (int i=2;i<127;i++)
        if (used(next.p+i) && next.p[i].start<end) memset(&next.p[i],0,sizeof(Part));
    transfer(img,&image,disk);
    REQUIRE(!fsync(disk),"flush system data");
    if (memcmp(&next,&old,sizeof old)) commit(disk,&next,n);
    const uint8_t *id=next.p[1].id;
    printf("%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x\n",
           id[3],id[2],id[1],id[0],id[5],id[4],id[7],id[6],
           id[8],id[9],id[10],id[11],id[12],id[13],id[14],id[15]);
    return 0;
}
