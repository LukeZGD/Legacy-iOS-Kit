// powdersn0w post-restore step for all versions, run from the restore ramdisk as /sbin/reboot (needs no tools on the ramdisk)
// Adds the exploit (and bootloader) partition to the MBR (iOS 3), the GPT on rdisk0 (iOS 4) or the LwVM GPT (iOS 5+),
// writes them, sets nvram and reboots. Legacy iOS Kit writes the settings to /powder.conf:
//   exploit_size=<bytes> bootloader_size=<bytes> bootloader_first=<0|1> boot_ramdisk=<path> auto_boot=<0|1>
//   nvram_only=<0|1>: clear nvram, set debug-uarts and auto-boot, and reboot without changing the disk
// /exploit and /bootloader (optional) are raw images of those partitions; /ios7 moves the jailbreak launch daemons for aquila.
// /jbloader: iOS 8+ launchd skips /Library/LaunchDaemons, so /reloader loads them in place of CrashHousekeeping.
// clang -target armv7-apple-ios3.2 -isysroot iPhoneOS5.1.sdk -O2 -Wl,-dead_strip_dylibs reboot.c -o reboot -framework IOKit -framework CoreFoundation
#include <CoreFoundation/CoreFoundation.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <mach/mach.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <sys/mount.h>
#include <sys/stat.h>

// <sys/disk.h> and <hfs/hfs_fsctl.h> are missing from the iOS SDK
#define DKIOCSYNCHRONIZECACHE _IO('d', 22)
#define DKIOCGETBLOCKSIZE _IOR('d', 24, uint32_t)
#define DKIOCGETBLOCKCOUNT _IOR('d', 25, uint64_t)
#define HFS_RESIZE_VOLUME _IOW('h', 2, uint64_t)
extern int fsctl(const char *, unsigned long, void *, unsigned int);

#include "restorecheck.h"

kern_return_t IORegistryEntrySetCFProperty(io_object_t, CFStringRef, CFTypeRef);
kern_return_t IORegistryEntryCreateCFProperties(io_object_t, CFMutableDictionaryRef *, CFAllocatorRef, uint32_t);

static struct {
    uint64_t exploit_size, bootloader_size;
    int bootloader_first, auto_boot, nvram_only;
    char boot_ramdisk[256];
} conf = {0x80000, 0, 0, 0, 0, ""};

struct image {
    const char *path;
    unsigned char *data;
    size_t len;
};
static struct image exploit_img = {"/exploit"}, boot_img = {"/bootloader"};
static int disk_mbr;

static int load_image(struct image *img, size_t max, int required) {
    struct stat st;
    if (stat(img->path, &st) != 0 || st.st_size <= 0) {
        if (required)
            printf("missing %s\n", img->path);
        return required ? -1 : 0;
    }
    size_t want = (size_t)st.st_size < max ? (size_t)st.st_size : max;
    if (want < (size_t)st.st_size)
        printf("  %s is %lld bytes, writing the first %zu\n", img->path, (long long)st.st_size, max);
    int fd = open(img->path, O_RDONLY);
    img->data = calloc(1, max);
    img->len = fd >= 0 && img->data ? read(fd, img->data, want) : 0;
    if (fd >= 0)
        close(fd);
    if (img->len != want) {
        printf("cannot read %s\n", img->path);
        return -1;
    }
    return 0;
}

// set once the partition table or a file system has been changed
static int disk_changed;

// raw disk holding the partition table, and the prefixes of its slices
static const char *disk = "/dev/rdisk0", *slice = "/dev/disk0s", *rslice = "/dev/rdisk0s";

struct gpt_header {
    char signature[8];
    uint32_t revision, header_size, header_crc, reserved;
    uint64_t current_lba, backup_lba, first_usable, last_usable;
    uint8_t disk_guid[16];
    uint64_t entries_lba;
    uint32_t entry_count, entry_size, entries_crc;
} __attribute__((packed));

struct gpt_entry {
    uint8_t type[16], guid[16];
    uint64_t first_lba, last_lba, attributes;
    uint16_t name[36];
} __attribute__((packed));

// 48465300-0000-11AA-AA11-00306543ECAC, Apple HFS+
static const uint8_t hfs_type[16] = {0x00, 0x53, 0x46, 0x48, 0x00, 0x00, 0xaa, 0x11,
                                     0xaa, 0x11, 0x00, 0x30, 0x65, 0x43, 0xec, 0xac};

static uint32_t crc32(const void *data, size_t len) {
    const uint8_t *p = data;
    uint32_t crc = 0xffffffff;
    while (len--) {
        crc ^= *p++;
        for (int i = 0; i < 8; i++)
            crc = (crc >> 1) ^ (0xedb88320 & -(crc & 1));
    }
    return ~crc;
}

static uint32_t le32(const unsigned char *p) { return p[0] | p[1] << 8 | p[2] << 16 | (uint32_t)p[3] << 24; }

static void put32(unsigned char *p, uint32_t v) {
    p[0] = v;
    p[1] = v >> 8;
    p[2] = v >> 16;
    p[3] = v >> 24;
}

static void flush(unsigned int seconds) {
    sync();
    sync();
    sync();
    sleep(seconds);
}

static int exists(const char *path) {
    struct stat st;
    return lstat(path, &st) == 0;
}

static void conf_read(void) {
    char line[512];
    FILE *f = fopen("/powder.conf", "r");
    if (!f) {
        printf("no /powder.conf, using defaults\n");
        return;
    }
    while (fgets(line, sizeof(line), f)) {
        line[strcspn(line, "\r\n")] = 0;
        char *v = strchr(line, '=');
        if (!v)
            continue;
        *v++ = 0;
        if (!strcmp(line, "exploit_size"))
            conf.exploit_size = strtoull(v, NULL, 0);
        else if (!strcmp(line, "bootloader_size"))
            conf.bootloader_size = strtoull(v, NULL, 0);
        else if (!strcmp(line, "bootloader_first"))
            conf.bootloader_first = atoi(v);
        else if (!strcmp(line, "auto_boot"))
            conf.auto_boot = atoi(v);
        else if (!strcmp(line, "nvram_only"))
            conf.nvram_only = atoi(v);
        else if (!strcmp(line, "boot_ramdisk"))
            snprintf(conf.boot_ramdisk, sizeof(conf.boot_ramdisk), "%s", v);
    }
    fclose(f);
    if (conf.nvram_only)
        printf("  nvram only\n");
    else
        printf("  exploit %llu, bootloader %llu%s, boot-ramdisk \"%s\"\n", conf.exploit_size, conf.bootloader_size,
               conf.bootloader_first ? " (first)" : "", conf.boot_ramdisk);
}

static int disk_rw(int fd, int write_, void *buf, uint64_t lba, uint64_t blocks, uint32_t bs) {
    ssize_t want = (ssize_t)(blocks * bs);
    ssize_t got = write_ ? pwrite(fd, buf, want, (off_t)(lba * bs)) : pread(fd, buf, want, (off_t)(lba * bs));
    if (got != want) {
        printf("%s of %llu blocks at %llu failed: %s\n", write_ ? "write" : "read", blocks, lba, strerror(errno));
        return -1;
    }
    return 0;
}

static const char *mounted_on(const char *dev) {
    static char where[MNAMELEN];
    struct statfs *mounts;
    int n = getmntinfo(&mounts, MNT_NOWAIT);
    for (int i = 0; i < n; i++) {
        if (!strcmp(mounts[i].f_mntfromname, dev)) {
            snprintf(where, sizeof(where), "%s", mounts[i].f_mntonname);
            return where;
        }
    }
    return NULL;
}

static int mount_hfs(const char *dev, const char *where) {
    struct {
        char *fspec;
        uid_t uid;
        gid_t gid;
        mode_t mask;
        uint32_t encoding;
        struct timezone tz;
        int flags, journal_tbuffer_size, journal_flags, journal_disable;
    } args;
    memset(&args, 0, sizeof(args));
    args.fspec = (char *)dev;
    args.uid = (uid_t)-1;
    args.gid = (gid_t)-1;
    args.mask = (mode_t)-1;
    args.encoding = (uint32_t)-1;
    mkdir(where, 0755);
    if (mount("hfs", where, 0, &args) != 0) {
        printf("mount %s on %s failed: %s\n", dev, where, strerror(errno));
        return -1;
    }
    return 0;
}

// a disk with a mounted slice can only be opened read-only, so reopen it for writing once everything is unmounted
static int reopen_rw(int *fd) {
    int rw = -1;
    for (int i = 0; i < 10 && rw < 0; i++) {
        rw = open(disk, O_RDWR);
        if (rw < 0) {
            printf("  open %s for writing: %s\n", disk, strerror(errno));
            sleep(1);
        }
    }
    if (rw < 0)
        return -1;
    close(*fd);
    *fd = rw;
    return 0;
}

static void unmount_all(const char *where) {
    sync();
    if (unmount(where, 0) != 0 && unmount(where, MNT_FORCE) != 0)
        printf("  unmount %s: %s\n", where, strerror(errno));
}

static void move(const char *from, const char *to) {
    if (rename(from, to) == 0)
        printf("  %s -> %s\n", from, to);
}

// System/Library/LaunchDaemons/* -> Library/LaunchDaemons, except what has to start before the untether
static void jailbreak_daemons(void) {
    static const char *keep[] = {"bootps.plist", "com.apple.CrashHousekeeping.plist",
                                 "com.apple.MobileFileIntegrity.plist", "com.apple.sandboxd.plist",
                                 "com.saurik.Cydia.Startup.plist", NULL};
    const char *sys = "/mnt1/System/Library/LaunchDaemons", *lib = "/mnt1/Library/LaunchDaemons";
    char from[1024], to[1024], **names = NULL;
    size_t count = 0;
    struct dirent *d;
    DIR *dir = opendir(sys);
    if (!dir) {
        printf("cannot open %s\n", sys);
        return;
    }
    printf("Move launch daemons for iOS 7 untether\n");
    mkdir(lib, 0755);
    // renaming while reading a directory can skip entries
    while ((d = readdir(dir))) {
        if (d->d_name[0] == '.')
            continue;
        names = realloc(names, (count + 1) * sizeof(*names));
        names[count++] = strdup(d->d_name);
    }
    closedir(dir);
    for (size_t i = 0; i < count; i++) {
        snprintf(from, sizeof(from), "%s/%s", sys, names[i]);
        snprintf(to, sizeof(to), "%s/%s", lib, names[i]);
        rename(from, to);
    }
    for (size_t j = 0; j < count; j++) {
        const char *n = names[j];
        size_t len = strlen(n);
        int back = !strncmp(n, "com.apple.jetsamproperties.", 27) && len > 6 && !strcmp(n + len - 6, ".plist");
        for (int i = 0; keep[i] && !back; i++)
            back = !strcmp(n, keep[i]);
        if (!back)
            continue;
        snprintf(from, sizeof(from), "%s/%s", lib, n);
        snprintf(to, sizeof(to), "%s/%s", sys, n);
        move(from, to);
    }
    for (size_t j = 0; j < count; j++)
        free(names[j]);
    free(names);
    move("/mnt1/usr/libexec/CrashHousekeeping", "/mnt1/usr/libexec/CrashHousekeeping.backup");
    unlink("/mnt1/usr/libexec/CrashHousekeeping");
    symlink("/aquila", "/mnt1/usr/libexec/CrashHousekeeping");
}

static void jailbreak_loader(void) {
    printf("Start /Library/LaunchDaemons from reloader\n");
    move("/mnt1/usr/libexec/CrashHousekeeping", "/mnt1/usr/libexec/CrashHousekeeping_");
    unlink("/mnt1/usr/libexec/CrashHousekeeping");
    symlink("/reloader", "/mnt1/usr/libexec/CrashHousekeeping");
}

static void system_edits(const char *system_disk) {
    if (!mounted_on(system_disk) && mount_hfs(system_disk, "/mnt1"))
        return;
    unlink("/mnt1/System/Library/LaunchDaemons/com.apple.mobile.softwareupdated.plist");
    unlink("/mnt1/System/Library/LaunchDaemons/com.apple.softwareupdateservicesd.plist");
    if (exists("/ios7"))
        jailbreak_daemons();
    else if (exists("/jbloader"))
        jailbreak_loader();
    unmount_all("/mnt1");
}

static uint64_t slice_bytes(const char *dev) {
    uint32_t bs = 0;
    uint64_t count = 0;
    int fd = open(dev, O_RDONLY);
    if (fd < 0)
        return 0;
    if (ioctl(fd, DKIOCGETBLOCKSIZE, &bs) || ioctl(fd, DKIOCGETBLOCKCOUNT, &count))
        count = 0;
    close(fd);
    return count * bs;
}

// write an image to a new partition, through its slice if it appeared with the right size, else at its offset on the raw disk
static int write_partition(int fd, int num, struct image *img, uint64_t first, uint64_t blocks, uint32_t bs) {
    char dev[64];
    int out = -1, ret = -1;
    size_t size = blocks * bs;
    uint64_t have = 0;
    snprintf(dev, sizeof(dev), "%s%d", rslice, num);
    for (int i = 0; i < 5 && have != size; i++) {
        have = slice_bytes(dev);
        if (have != size)
            sleep(1);
    }
    if (have == size)
        out = open(dev, O_RDWR);
    if (out >= 0) {
        printf("  %s (%zu bytes) -> %s\n", img->path, img->len, dev);
        ret = pwrite(out, img->data, size, 0) == (ssize_t)size ? 0 : -1;
        if (ret)
            printf("write %s failed: %s\n", dev, strerror(errno));
        fsync(out);
        close(out);
    } else {
        printf("  %s (%zu bytes) -> %s block %llu (%s is %llu bytes, not %zu)\n", img->path, img->len, disk, first, dev,
               have, size);
        ret = disk_rw(fd, 1, img->data, first, blocks, bs);
    }
    return ret;
}

// read the primary GPT back (through LwVM on ios 5+): the partitions must be there, lwvm may present its own count and crcs
static int gpt_verify(int fd, uint32_t bs, uint64_t entries_lba, uint32_t n, uint32_t esize, const struct gpt_entry *want,
                      const int *idx, int count) {
    uint64_t blocks = ((uint64_t)n * esize + bs - 1) / bs;
    struct gpt_header *hdr = malloc(bs);
    struct gpt_entry *e = calloc(blocks, bs);
    int ret = -1;
    if (!hdr || !e || disk_rw(fd, 0, hdr, 1, 1, bs) || disk_rw(fd, 0, e, entries_lba, blocks, bs))
        goto end;
    uint32_t hcrc = hdr->header_crc;
    hdr->header_crc = 0;
    if (memcmp(hdr->signature, "EFI PART", 8)) {
        printf("  GPT read back: no GPT header\n");
        goto end;
    }
    if (hdr->header_size < 92 || hdr->header_size > bs || crc32(hdr, hdr->header_size) != hcrc)
        printf("  GPT read back: header crc differs\n");
    if (hdr->entry_count != n || crc32(e, (size_t)n * esize) != hdr->entries_crc)
        printf("  GPT read back: %u entries (wrote %u), entries crc %s\n", hdr->entry_count, n,
               crc32(e, (size_t)n * esize) == hdr->entries_crc ? "ok" : "differs");
    for (int i = 0; i < count; i++) {
        const struct gpt_entry *a = &e[idx[i]], *b = &want[idx[i]];
        if (a->first_lba != b->first_lba || a->last_lba != b->last_lba || memcmp(a->type, b->type, 16)) {
            printf("  GPT read back: partition %d is %llu-%llu, wrote %llu-%llu\n", idx[i] + 1, a->first_lba,
                   a->last_lba, b->first_lba, b->last_lba);
            goto end;
        }
    }
    printf("  GPT read back ok\n");
    ret = 0;
end:
    free(hdr);
    free(e);
    return ret;
}

static void new_entry(struct gpt_entry *e, uint64_t first, uint64_t last, const char *name) {
    memset(e, 0, sizeof(*e));
    memcpy(e->type, hfs_type, 16);
    for (int i = 0; i < 16; i += 4) {
        uint32_t r = arc4random();
        memcpy(e->guid + i, &r, 4);
    }
    e->guid[7] = (e->guid[7] & 0x0f) | 0x40;
    e->guid[8] = (e->guid[8] & 0x3f) | 0x80;
    e->first_lba = first;
    e->last_lba = last;
    for (int i = 0; name[i] && i < 35; i++)
        e->name[i] = (uint8_t)name[i];
}

static int gpt(int *fdp, uint32_t bs, uint64_t count) {
    int fd = *fdp;
    struct gpt_header *hdr = malloc(bs);
    if (!hdr || disk_rw(fd, 0, hdr, 1, 1, bs))
        return -1;
    if (hdr->entry_size != sizeof(struct gpt_entry) || hdr->header_size < 92 || hdr->header_size > bs) {
        printf("unsupported GPT on %s\n", disk);
        return -1;
    }
    uint32_t n = 128;
    uint64_t entry_blocks = ((uint64_t)n * hdr->entry_size + bs - 1) / bs;
    if (hdr->entries_lba + entry_blocks > hdr->first_usable) {
        n = hdr->entry_count;
        entry_blocks = ((uint64_t)n * hdr->entry_size + bs - 1) / bs;
    }
    uint64_t old_blocks = ((uint64_t)hdr->entry_count * hdr->entry_size + bs - 1) / bs;
    struct gpt_entry *e = calloc(entry_blocks > old_blocks ? entry_blocks : old_blocks, bs);
    if (!e || disk_rw(fd, 0, e, hdr->entries_lba, old_blocks, bs))
        return -1;

    // the data partition is the last one in use
    static const uint8_t zero[16];
    int data = -1;
    for (uint32_t i = 0; i < hdr->entry_count; i++) {
        if (memcmp(e[i].type, zero, 16)) {
            printf("  partition %u: %llu-%llu\n", i + 1, e[i].first_lba, e[i].last_lba);
            data = i;
        }
    }
    uint64_t exploit_blocks = conf.exploit_size / bs, boot_blocks = conf.bootloader_size / bs;
    if (data < 1 || data + (boot_blocks ? 2 : 1) >= (int)n) {
        printf("unexpected partition layout\n");
        return -1;
    }
    uint64_t data_last = e[data].last_lba;
    uint64_t new_last = data_last - exploit_blocks - boot_blocks;
    if (!exploit_blocks || new_last <= e[data].first_lba) {
        printf("bad exploit size %llu\n", conf.exploit_size);
        return -1;
    }
    if (load_image(&exploit_img, exploit_blocks * bs, 1) || (boot_blocks && load_image(&boot_img, boot_blocks * bs, 0)))
        return -1;
    uint64_t exploit_first = conf.bootloader_first ? data_last - exploit_blocks + 1 : new_last + 1;
    uint64_t boot_first = conf.bootloader_first ? new_last + 1 : new_last + exploit_blocks + 1;
    int exploit_num = data + (conf.bootloader_first && boot_blocks ? 3 : 2);
    int boot_num = data + (conf.bootloader_first ? 2 : 3);

    // slices are not always numbered after the entries (ios 5 lwvm puts data on s1s3), so find data by its size
    uint64_t data_bytes = (data_last - e[data].first_lba + 1) * bs;
    int shift = -1;
    char data_disk[64];
    for (int i = 0; i < 3 && shift < 0; i++) {
        snprintf(data_disk, sizeof(data_disk), "%s%d", rslice, data + 1 + i);
        if (slice_bytes(data_disk) == data_bytes)
            shift = i;
    }
    if (shift < 0) {
        printf("  no slice of %llu bytes for partition %d, assuming %s%d\n", data_bytes, data + 1, slice, data + 1);
        shift = 0;
    }
    // ios 4 data is the content protection slice of the partition, ios 10 restored leaves it mounted on /mnt2
    snprintf(data_disk, sizeof(data_disk), "%s%ds1", slice, data + 1 + shift);
    if (!exists(data_disk))
        snprintf(data_disk, sizeof(data_disk), "%s%d", slice, data + 1 + shift);
    const char *mnt = mounted_on(data_disk);
    if (!mnt) {
        if (mount_hfs(data_disk, "/mnt2"))
            return -1;
        mnt = "/mnt2";
    }
    // ios 4 data is a slice nested in the partition, so shrink the volume itself by the space taken
    uint64_t new_size = (new_last - e[data].first_lba + 1) * bs;
    struct statfs vol;
    if (statfs(mnt, &vol) == 0) {
        uint64_t vol_size = (uint64_t)vol.f_blocks * vol.f_bsize, taken = (exploit_blocks + boot_blocks) * bs;
        if (vol_size > taken && vol_size - taken < new_size)
            new_size = vol_size - taken;
    }
    printf("  resize %s on %s to %llu bytes\n", data_disk, mnt, new_size);
    disk_changed = 1;
    if (fsctl(mnt, HFS_RESIZE_VOLUME, &new_size, 0) != 0) {
        printf("resize failed: %s\n", strerror(errno));
        return -1;
    }
    unmount_all(mnt);
    flush(1);
    if (reopen_rw(fdp))
        return -1;
    fd = *fdp;

    e[data].last_lba = new_last;
    new_entry(&e[exploit_num - 1], exploit_first, exploit_first + exploit_blocks - 1, "exploit");
    if (boot_blocks)
        new_entry(&e[boot_num - 1], boot_first, boot_first + boot_blocks - 1, "bootloader");
    hdr->entry_count = n;
    hdr->entries_crc = crc32(e, (size_t)n * hdr->entry_size);
    hdr->header_crc = 0;
    hdr->header_crc = crc32(hdr, hdr->header_size);
    printf("  data %llu-%llu, exploit (%d) %llu-%llu", e[data].first_lba, new_last, exploit_num, exploit_first,
           exploit_first + exploit_blocks - 1);
    if (boot_blocks)
        printf(", bootloader (%d) %llu-%llu", boot_num, boot_first, boot_first + boot_blocks - 1);
    printf("\n");
    if (disk_rw(fd, 1, e, hdr->entries_lba, entry_blocks, bs) || disk_rw(fd, 1, hdr, 1, 1, bs))
        return -1;
    fsync(fd);
    ioctl(fd, DKIOCSYNCHRONIZECACHE);
    int check[3] = {data, exploit_num - 1, boot_num - 1};
    if (gpt_verify(fd, bs, hdr->entries_lba, n, hdr->entry_size, e, check, boot_blocks ? 3 : 2))
        return -1;

    uint64_t backup = hdr->backup_lba;
    if (backup > hdr->last_usable + entry_blocks && backup < count) {
        hdr->current_lba = backup;
        hdr->backup_lba = 1;
        hdr->entries_lba = backup - entry_blocks;
        hdr->header_crc = 0;
        hdr->header_crc = crc32(hdr, hdr->header_size);
        if (disk_rw(fd, 1, e, hdr->entries_lba, entry_blocks, bs) || disk_rw(fd, 1, hdr, backup, 1, bs))
            printf("  backup GPT not written\n");
    }
    fsync(fd);
    ioctl(fd, DKIOCSYNCHRONIZECACHE);
    flush(2);

    printf("Write exploit\n");
    if (write_partition(fd, exploit_num + shift, &exploit_img, exploit_first, exploit_blocks, bs))
        return -1;
    if (boot_blocks && boot_img.data) {
        printf("Write bootloader\n");
        if (write_partition(fd, boot_num + shift, &boot_img, boot_first, boot_blocks, bs))
            return -1;
    }
    return 0;
}

// ios 3: the exploit goes in MBR slot 3, right after the system partition
static int mbr(int *fdp, unsigned char *mbr, uint32_t bs) {
    uint32_t size = conf.exploit_size / bs;
    unsigned char *sys = mbr + 0x1be, *p3 = mbr + 0x1be + 32;
    for (int i = 0; i < 4; i++) {
        unsigned char *e = mbr + 0x1be + i * 16;
        printf("  partition %d: type %02x start %u size %u\n", i + 1, e[4], le32(e + 8), le32(e + 12));
    }
    uint32_t start = le32(sys + 8) + le32(sys + 12);
    if (sys[4] != 0xaf || !size) {
        printf("partition 1 is not the system partition\n");
        return -1;
    }
    for (int i = 1; i < 4; i++) {
        unsigned char *e = mbr + 0x1be + i * 16;
        uint32_t s = le32(e + 8), n = le32(e + 12);
        if (i != 2 && e[4] && n && start < s + n && s < start + size) {
            printf("partition 3 at %u would overlap partition %d\n", start, i + 1);
            return -1;
        }
    }
    memset(p3, 0, 16);
    p3[1] = p3[5] = 0xfe;
    p3[2] = p3[3] = p3[6] = p3[7] = 0xff;
    p3[4] = 0xaf;
    put32(p3 + 8, start);
    put32(p3 + 12, size);
    printf("  partition 3: start %u size %u\n", start, size);

    if (load_image(&exploit_img, (size_t)size * bs, 1) || reopen_rw(fdp))
        return -1;
    int fd = *fdp;
    printf("Write exploit\n");
    disk_changed = 1;
    if (disk_rw(fd, 1, exploit_img.data, start, size, bs) || disk_rw(fd, 1, mbr, 0, 1, bs))
        return -1;
    return 0;
}

static int partition(void) {
    uint32_t bs = 0;
    uint64_t count = 0;
    const char *system_disk = "/dev/disk0s1";
    // LwVM (ios 5+) presents its own GPT on rdisk0s1
    if (exists("/dev/rdisk0s1s1")) {
        disk = "/dev/rdisk0s1";
        slice = "/dev/disk0s1s";
        rslice = "/dev/rdisk0s1s";
        system_disk = "/dev/disk0s1s1";
    }
    int fd = open(disk, O_RDONLY);
    if (fd < 0 || ioctl(fd, DKIOCGETBLOCKSIZE, &bs) || ioctl(fd, DKIOCGETBLOCKCOUNT, &count) || bs < 512) {
        printf("%s: %s\n", disk, strerror(errno));
        return -1;
    }
    printf("  %s: block size %u, %llu blocks\n", disk, bs, count);
    unsigned char *buf = malloc(bs * 2);
    if (!buf || disk_rw(fd, 0, buf, 0, 2, bs))
        return -1;
    int ret;
    if (!memcmp(buf + bs, "EFI PART", 8)) {
        system_edits(system_disk);
        ret = gpt(&fd, bs, count);
    } else if (buf[510] == 0x55 && buf[511] == 0xaa) {
        disk_mbr = 1;
        unmount_all("/mnt2");
        unmount_all("/mnt1");
        ret = mbr(&fd, buf, bs);
    } else {
        printf("no partition table on %s\n", disk);
        ret = -1;
    }
    fsync(fd);
    ioctl(fd, DKIOCSYNCHRONIZECACHE);
    close(fd);
    return ret;
}

// like nvram(8): try the value as a boolean, number, string and data until the kernel takes it
static void nvram_set(io_object_t options, const char *key, const char *value) {
    CFStringRef k = CFStringCreateWithCString(NULL, key, kCFStringEncodingUTF8);
    CFTypeRef tries[4] = {NULL, NULL, NULL, NULL};
    char *end;
    long num = strtol(value, &end, 0);
    if (!strcmp(value, "true"))
        tries[0] = CFRetain(kCFBooleanTrue);
    else if (!strcmp(value, "false"))
        tries[0] = CFRetain(kCFBooleanFalse);
    if (*value && !*end)
        tries[1] = CFNumberCreate(NULL, kCFNumberLongType, &num);
    tries[2] = CFStringCreateWithCString(NULL, value, kCFStringEncodingUTF8);
    tries[3] = CFDataCreate(NULL, (const UInt8 *)value, strlen(value));
    int ok = 0;
    for (int i = 0; i < 4; i++) {
        if (!ok && tries[i] && IORegistryEntrySetCFProperty(options, k, tries[i]) == KERN_SUCCESS)
            ok = 1;
        if (tries[i])
            CFRelease(tries[i]);
    }
    printf(ok ? "  %s=%s\n" : "  failed to set %s=%s\n", key, value);
    CFRelease(k);
}

static void nvram(int sync, int only_clear) {
    io_object_t options = IORegistryEntryFromPath(kIOMasterPortDefault, "IODeviceTree:/options");
    CFMutableDictionaryRef dict = NULL;
    if (!options) {
        printf("no IODeviceTree:/options\n");
        return;
    }
    if (IORegistryEntryCreateCFProperties(options, &dict, NULL, 0) == KERN_SUCCESS && dict) {
        CFIndex n = CFDictionaryGetCount(dict);
        const void **keys = malloc(n * sizeof(*keys));
        CFDictionaryGetKeysAndValues(dict, keys, NULL);
        for (CFIndex i = 0; i < n; i++)
            IORegistryEntrySetCFProperty(options, CFSTR("IONVRAM-DELETE-PROPERTY"), keys[i]);
        if (only_clear)
            printf("  cleared %ld nvram variables\n", (long)n);
        free(keys);
        CFRelease(dict);
    }
    if (!only_clear) {
        nvram_set(options, "boot-partition", "2");
        nvram_set(options, "debug-uarts", "3");
        if (conf.auto_boot)
            nvram_set(options, "auto-boot", "true");
        if (conf.boot_ramdisk[0])
            nvram_set(options, "boot-ramdisk", conf.boot_ramdisk);
    } else {
        nvram_set(options, "debug-uarts", "3");
        nvram_set(options, "auto-boot", "true");
    }
    // ios 3 kernels have no sync key and would store it as a variable; they write nvram at reboot
    if (sync)
        IORegistryEntrySetCFProperty(options, CFSTR("IONVRAM-SYNCNOW-PROPERTY"),
                                    only_clear ? CFSTR("auto-boot") : CFSTR("boot-partition"));
    IOObjectRelease(options);
}

// only used with nvram_only, to avoid using the sync key on ios 3
static int disk_is_mbr(void) {
    if (exists("/dev/rdisk0s1s1"))
        return 0;
    uint32_t bs = 0;
    int fd = open("/dev/rdisk0", O_RDONLY);
    if (fd < 0)
        return 0;
    int ret = 0;
    if (!ioctl(fd, DKIOCGETBLOCKSIZE, &bs) && bs >= 512) {
        unsigned char *buf = malloc(bs * 2);
        if (buf && !disk_rw(fd, 0, buf, 0, 2, bs)) {
            if (memcmp(buf + bs, "EFI PART", 8) && buf[510] == 0x55 && buf[511] == 0xaa)
                ret = 1;
        }
        free(buf);
    }
    close(fd);
    return ret;
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    printf("0. Check restore\n");
    if (!restore_succeeded()) {
        printf("The restore did not finish, leaving the device as it is\n");
        flush(1);
        reboot(0);
        return 1;
    }
    printf("1. Read settings\n");
    conf_read();
    sync();

    if (conf.nvram_only) {
        printf("2. Clear nvram variables\n");
        nvram(!disk_is_mbr(), 1);
        flush(1);

        printf("3. System reboot\n");
        reboot(0);
        return 0;
    }

    printf("2. Add exploit partition\n");
    if (partition()) {
        printf(disk_changed ? "Failed after changing the disk, restore again\n"
                            : "Failed, the exploit has to be enabled from the SSH ramdisk\n");
        flush(1);
        reboot(0);
        return 1;
    }
    flush(2);

    printf("3. Set nvram variables\n");
    nvram(!disk_mbr, 0);
    flush(1);

    printf("4. System reboot\n");
    reboot(0);
    return 0;
}
