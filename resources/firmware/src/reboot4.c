// powdersn0w iOS 4 post-restore step, run from the restore ramdisk as /sbin/reboot (the ramdisk has no shell)
// clang -target armv7-apple-ios4.0 -isysroot iPhoneOS5.1.sdk -O2 -Wl,-dead_strip_dylibs reboot4.c -o reboot4_nbr (add -DBOOT_RAMDISK for reboot4)

#include <stdio.h>
#include <unistd.h>
#include <spawn.h>
#include <sys/wait.h>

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

static void flush(unsigned int seconds) {
    sync();
    sync();
    sync();
    sleep(seconds);
}

int main(void) {
    printf("1. Initial file system checks\n");
    run("/sbin/fsck_hfs", (char *[]){"/sbin/fsck_hfs", "-f", "/dev/disk0s1", NULL});
    run("/sbin/fsck_hfs", (char *[]){"/sbin/fsck_hfs", "-f", "/dev/disk0s2s1", NULL});

    printf("2. Mount data partition\n");
    run("/sbin/mount_hfs", (char *[]){"/sbin/mount_hfs", "/dev/disk0s2s1", "/mnt2", NULL});

    printf("3. Remount ramdisk read-write\n");
    run("/sbin/mount", (char *[]){"/sbin/mount", "-u", "-o", "rw", "/", NULL});
    sync();
    sleep(1);

    printf("4. Run partition4\n");
    run("/sbin/partition4", (char *[]){"/sbin/partition4", NULL});
    flush(1);

    printf("5. Unmount data partition\n");
    run("/sbin/umount", (char *[]){"/sbin/umount", "/mnt2", NULL});
    sync();
    sleep(1);

    printf("6. Write partition information\n");
    run("/bin/dd", (char *[]){"/bin/dd", "if=/TwistedMind2", "of=/dev/rdisk0", "bs=8192", NULL});
    flush(3);

    printf("7. Write exploit\n");
    run("/bin/dd", (char *[]){"/bin/dd", "if=/exploit", "of=/dev/rdisk0s4", "bs=512k", NULL});
    flush(3);

    printf("8. Post-write file system checks\n");
    run("/sbin/fsck_hfs", (char *[]){"/sbin/fsck_hfs", "-f", "/dev/disk0s1", NULL});
    run("/sbin/fsck_hfs", (char *[]){"/sbin/fsck_hfs", "-f", "/dev/disk0s2s1", NULL});

    printf("9. Set nvram variables\n");
    run("/usr/sbin/nvram", (char *[]){"/usr/sbin/nvram", "-c", NULL});
    run("/usr/sbin/nvram", (char *[]){"/usr/sbin/nvram", "boot-partition=2", NULL});
    run("/usr/sbin/nvram", (char *[]){"/usr/sbin/nvram", "debug-uarts=3", NULL});
#ifdef BOOT_RAMDISK
    run("/usr/sbin/nvram", (char *[]){"/usr/sbin/nvram", "boot-ramdisk=/a/b/c/d/e/f/g/h/i/j/k/l/m/n/o/p/q/r/s/t/u/v/w/x/y/z/0/1/2/3/4/5/6/7/8/9/A/B/C/disk.dmg", NULL});
#endif
    flush(1);

    printf("10. System reboot\n");
    reboot(0);
    return 0;
}
