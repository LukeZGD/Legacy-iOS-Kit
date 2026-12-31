// Installs the iocaste (9.3.5/9.3.6) or procyon (10.x) untether into the system on disk0s1s1 by running its installer
// chrooted into it: the installers read the dyld cache, kernelcache and SystemVersion.plist of the system they run on.
// As /sbin/reboot of the restore ramdisk it runs /sbin/reboot_ when done; from the SSH ramdisk it exits with the result.
// clang -target armv7-apple-ios3.2 -isysroot iPhoneOS5.1.sdk -O2 untether.c -o untether -framework IOKit -framework CoreFoundation
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/wait.h>

#include "restorecheck.h"

#define ROOT "/mnt1"
#define VAR ROOT "/private/var"
#define DEV ROOT "/dev"
#define LOG VAR "/root/untether.log"

static const char *system_disk = "/dev/disk0s1s1", *data_disk = "/dev/disk0s1s2";

static const char *mounted_on(const char *dev, int *rdonly) {
    static char where[MNAMELEN];
    struct statfs *mounts;
    int n = getmntinfo(&mounts, MNT_NOWAIT);
    for (int i = 0; i < n; i++) {
        if (!strcmp(mounts[i].f_mntfromname, dev)) {
            snprintf(where, sizeof(where), "%s", mounts[i].f_mntonname);
            if (rdonly)
                *rdonly = (mounts[i].f_flags & MNT_RDONLY) != 0;
            return where;
        }
    }
    return NULL;
}

static int mount_hfs(const char *dev, const char *where, int flags) {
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
    if (mount("hfs", where, flags, &args) != 0) {
        printf("mount %s on %s failed: %s\n", dev, where, strerror(errno));
        return -1;
    }
    return 0;
}

static void unmount_path(const char *where) {
    sync();
    if (unmount(where, 0) != 0 && unmount(where, MNT_FORCE) != 0)
        printf("  unmount %s: %s\n", where, strerror(errno));
}

// mounts dev read/write on where, moving it there if it is mounted somewhere else
static int mount_at(const char *dev, const char *where) {
    int rdonly = 0;
    const char *now = mounted_on(dev, &rdonly);
    if (now && !strcmp(now, where)) {
        if (!rdonly)
            return 0;
        printf("  remount %s read/write\n", where);
        return mount_hfs(dev, where, MNT_UPDATE);
    }
    if (now) {
        printf("  move %s from %s to %s\n", dev, now, where);
        unmount_path(now);
    } else {
        printf("  mount %s on %s\n", dev, where);
    }
    return mount_hfs(dev, where, 0);
}

static int run_installer(const char *installer) {
    int fds[2], status = 0;
    if (pipe(fds) != 0)
        return -1;
    pid_t pid = fork();
    if (pid < 0)
        return -1;
    if (pid == 0) {
        dup2(fds[1], 1);
        dup2(fds[1], 2);
        close(fds[0]);
        close(fds[1]);
        // exec'd outside the chroot so dyld maps the ramdisk's shared cache (it cannot map the system's from
        // inside one, errno 22); the installer chroots itself before reading anything (--chroot, LIK's forks)
        char path[256];
        snprintf(path, sizeof(path), ROOT "%s", installer);
        char *argv[] = {(char *)installer, "install", "--chroot", ROOT, NULL};
        char *envp[] = {"PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin", "HOME=/var/root",
                        "USER=root", "LOGNAME=root", NULL};
        execve(path, argv, envp);
        printf("exec %s: %s\n", path, strerror(errno));
        _exit(127);
    }
    close(fds[1]);
    int log = open(LOG, O_WRONLY | O_CREAT | O_APPEND, 0644);
    char buf[512];
    ssize_t len;
    while ((len = read(fds[0], buf, sizeof(buf))) > 0) {
        write(1, buf, len);
        if (log >= 0)
            write(log, buf, len);
    }
    close(fds[0]);
    while (waitpid(pid, &status, 0) < 0 && errno == EINTR)
        ;
    if (WIFSIGNALED(status))
        snprintf(buf, sizeof(buf), "%s install killed by signal %d (%s)\n", installer, WTERMSIG(status),
                 strsignal(WTERMSIG(status)));
    else
        snprintf(buf, sizeof(buf), "%s install exited with %d\n", installer, WEXITSTATUS(status));
    printf("%s", buf);
    if (log >= 0) {
        write(log, buf, strlen(buf));
        fsync(log);
        close(log);
    }
    return WIFEXITED(status) && WEXITSTATUS(status) == 0 ? 0 : -1;
}

// procyon moves disabled.plist to disabled_orig.plist and the untether swaps them back at boot, so a freshly
// restored data partition (no launchd state yet) needs an empty one
static void procyon_prepare(void) {
    static const char *dir = VAR "/db/com.apple.xpc.launchd", *plist = VAR "/db/com.apple.xpc.launchd/disabled.plist";
    static const char empty[] = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
                                "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" "
                                "\"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
                                "<plist version=\"1.0\">\n<dict/>\n</plist>\n";
    mkdir(VAR "/db", 0755);
    mkdir(dir, 0755);
    chown(dir, 0, 0);
    if (access(plist, F_OK) == 0)
        return;
    printf("  create %s\n", plist);
    int fd = open(plist, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) {
        printf("  %s: %s\n", plist, strerror(errno));
        return;
    }
    write(fd, empty, sizeof(empty) - 1);
    fsync(fd);
    close(fd);
    chown(plist, 0, 0);
}

static int install(void) {
    static const char *installers[] = {"/usr/bin/iocaste", "/usr/bin/procyon", NULL};
    char path[256];
    const char *installer = NULL;
    int ret = -1, devfs = 0;

    printf("1. Mount system and data\n");
    if (mount_at(system_disk, ROOT) || mount_at(data_disk, VAR))
        return -1;
    for (int i = 0; installers[i] && !installer; i++) {
        snprintf(path, sizeof(path), ROOT "%s", installers[i]);
        if (access(path, X_OK) == 0)
            installer = installers[i];
    }
    if (!installer) {
        printf("no untether installer in " ROOT "/usr/bin\n");
        return -1;
    }

    if (!strcmp(installer, "/usr/bin/procyon"))
        procyon_prepare();

    printf("2. Mount devfs\n");
    mkdir(DEV, 0555);
    if (mount("devfs", DEV, 0, NULL) == 0)
        devfs = 1;
    else
        printf("mount devfs on %s failed: %s\n", DEV, strerror(errno));

    printf("3. Run %s install\n", installer);
    ret = run_installer(installer);

    printf("4. Sync\n");
    sync();
    sync();
    if (devfs)
        unmount_path(DEV);
    return ret;
}

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    const char *name = strrchr(argv[0], '/');
    int hook = !strcmp(name ? name + 1 : argv[0], "reboot");
    if (hook && !restore_succeeded()) {
        printf("The restore did not finish, skipping the untether\n");
        execv("/sbin/reboot_", argv);
        reboot(0);
        return 1;
    }
    int ret = install();
    printf(ret ? "Untether install failed, see /var/root/untether.log\n" : "Untether installed\n");
    unmount_path(VAR);
    if (!hook) {
        sync();
        return ret ? 1 : 0;
    }

    unmount_path(ROOT);
    sync();
    sleep(1);
    printf("5. System reboot\n");
    execv("/sbin/reboot_", argv);
    printf("exec /sbin/reboot_: %s\n", strerror(errno));
    reboot(0);
    return 0;
}
