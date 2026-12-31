// /reloader for kernel-patched iOS 10 jailbreaks, run in place of CrashHousekeeping.
// iOS 10 launchd never starts socket-activated sshd, so like p0insettia run it standalone after loading the daemons.
// Cydia's first-boot AutoInstall reloads the sshd job from openssh's extrainst_, so wait for it before unloading.
#include <fcntl.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

#define SSHD_PLIST "/Library/LaunchDaemons/com.openssh.sshd.plist"
#define AUTOINSTALL "/var/root/Media/Cydia/AutoInstall"

static void run(const char *cmd) {
    char *argv[] = {"/bin/bash", "-c", (char *)cmd, NULL};
    pid_t pid;
    if (posix_spawn(&pid, argv[0], NULL, NULL, argv, environ) == 0)
        waitpid(pid, NULL, 0);
}

int main(int argc, char **argv) {
    int console = open("/dev/console", O_WRONLY);
    if (console >= 0) {
        dup2(console, 1);
        dup2(console, 2);
    }
    setenv("PATH", "/bin:/sbin:/usr/bin:/usr/sbin:/usr/local/bin", 1);
    printf("reloader: rc.d\n");
    run("/usr/libexec/dirhelper");
    printf("reloader: /Library/LaunchDaemons\n");
    run("/bin/launchctl load /Library/LaunchDaemons/*");
    if (access(SSHD_PLIST, F_OK) == 0) {
        printf("reloader: sshd\n");
        // detached, since launchd kills the CrashHousekeeping job's process group when it exits
        if (fork() == 0) {
            setsid();
            run("i=0; while [[ $i -lt 600 ]] && compgen -G '" AUTOINSTALL "/*.deb' >/dev/null; do sleep 2; i=$((i+2)); done; sleep 5; "
                "/bin/launchctl unload " SSHD_PLIST "; /usr/libexec/sshd-keygen-wrapper");
            _exit(0);
        }
    }
    printf("reloader: done\n");
    argv[0] = "/usr/libexec/CrashHousekeeping_";
    execve(argv[0], argv, environ);
    return 0;
}
