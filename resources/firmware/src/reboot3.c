// powdersn0w iOS 3 post-restore step, run from the restore ramdisk as /sbin/reboot (the ramdisk has no shell or dd)
// clang -target armv7-apple-ios3.2 -isysroot iPhoneOS5.1.sdk -O2 -Wl,-dead_strip_dylibs reboot3.c -o reboot3

#include <fcntl.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <sys/mount.h>
#include <sys/wait.h>

#define EXPLOIT_SIZE 0x10000
#define DKIOCGETBLOCKSIZE _IOR('d', 24, uint32_t) // <sys/disk.h>, missing from the iOS SDK

extern char **environ;

static int run(const char *path, char *const argv[]) {
    pid_t pid;
    int status;
    if (posix_spawn(&pid, path, NULL, NULL, argv, environ) != 0) {
        perror(path);
        return -1;
    }
    if (waitpid(pid, &status, 0) == -1) {
        perror("waitpid");
        return -1;
    }
    return status;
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

static int write_exploit(void) {
    uint32_t bs = 0;
    unsigned char *mbr, *exploit;
    int fd = open("/dev/rdisk0", O_RDWR), in, i;
    if (fd < 0 || ioctl(fd, DKIOCGETBLOCKSIZE, &bs) || bs < 512 || bs > EXPLOIT_SIZE) {
        perror("/dev/rdisk0");
        return -1;
    }
    mbr = malloc(bs);
    exploit = malloc(EXPLOIT_SIZE);
    in = open("/exploit", O_RDONLY);
    if (!mbr || !exploit || in < 0 || read(in, exploit, EXPLOIT_SIZE) != EXPLOIT_SIZE) {
        perror("/exploit");
        return -1;
    }
    close(in);
    if (pread(fd, mbr, bs, 0) != (ssize_t)bs || mbr[510] != 0x55 || mbr[511] != 0xaa) {
        printf("no MBR on /dev/rdisk0\n");
        return -1;
    }
    for (i = 0; i < 4; i++) {
        unsigned char *e = mbr + 0x1be + i * 16;
        printf("  partition %d: type %02x start %u size %u\n", i + 1, e[4], le32(e + 8), le32(e + 12));
    }
    unsigned char *sys = mbr + 0x1be, *p3 = mbr + 0x1be + 32;
    uint32_t start = le32(sys + 8) + le32(sys + 12), size = EXPLOIT_SIZE / bs;
    if (sys[4] != 0xaf) {
        printf("partition 1 is not the system partition\n");
        return -1;
    }
    for (i = 1; i < 4; i++) {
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
    printf("  partition 3: start %u size %u (block size %u)\n", start, size, bs);
    if (pwrite(fd, exploit, EXPLOIT_SIZE, (off_t)start * bs) != EXPLOIT_SIZE ||
        pwrite(fd, mbr, bs, 0) != (ssize_t)bs) {
        perror("write");
        return -1;
    }
    fsync(fd);
    close(fd);
    return 0;
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    printf("1. Unmount file systems\n");
    sync();
    unmount("/mnt2", MNT_FORCE);
    unmount("/mnt1", MNT_FORCE);
    flush(1);

    printf("2. Write exploit partition\n");
    if (write_exploit()) {
        printf("Failed, the exploit has to be enabled from the SSH ramdisk\n");
        flush(1);
        reboot(0);
        return 1;
    }
    flush(3);

    printf("3. Set nvram variables\n");
    run("/usr/sbin/nvram", (char *[]){"/usr/sbin/nvram", "-c", NULL});
    run("/usr/sbin/nvram", (char *[]){"/usr/sbin/nvram", "boot-partition=2", NULL});
    run("/usr/sbin/nvram", (char *[]){"/usr/sbin/nvram", "debug-uarts=3", NULL});
    run("/usr/sbin/nvram", (char *[]){"/usr/sbin/nvram", "auto-boot=1", NULL});
    flush(1);

    printf("4. System reboot\n");
    reboot(0);
    return 0;
}
