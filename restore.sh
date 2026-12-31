#!/usr/bin/env bash

ipsw_openssh=1 # OpenSSH will be added to jailbreak/custom IPSW if set to 1.
device_bootargs_default="pio-error=0"
device_bootargs_csbypass="amfi=0xff cs_enforcement_disable=1"
device_disable_sudoloop=1
jelbrek="../resources/jailbreak"
sundance="../saved/SundanceInH2A"
ipsw_marker="lik_metadata.txt" # read by Restore Custom IPSW
ipsw_marker_vars=(device_base_vers device_target_powder device_target_tethered device_target_other device_type_special
                  ipsw_jailbreak ipsw_gasgauge_patch)
ipsw_install_cydia=1
ipsw_install_melder=1
ssh_port=6414
system_partition_add=500
# ipsw_24o=1 # for testing only

bash_test=$(echo -n 0)
(( bash_test += 1 ))
if [ "$bash_test" != "1" ] || [ -z $BASH_VERSION ]; then
    echo "[Error] Detected that script is not running with bash on runtime. Please run the script properly using bash."
    exit 1
fi
bash_ver=$(/usr/bin/env bash -c 'echo ${BASH_VERSINFO[0]}')

print() {
    echo "${color_B}${1}${color_N}"
}

input() {
    echo "${color_Y}[Input] ${1}${color_N}"
}

log() {
    echo "${color_G}[Log] ${1}${color_N}"
}

warn() {
    echo "${color_Y}[WARNING] ${1}${color_N}"
}

error() {
    echo -e "${color_R}[Error] ${1}\n${color_Y}${*:2}${color_N}"
    exit 1
}

pause() {
    input "Press Enter/Return to continue (or press Ctrl+C to cancel)"
    read -s
}

exit_message() {
    echo
    print "* Save the terminal output now if needed. (macOS: Cmd+S, Linux: Ctrl+Shift+S)"
    if [[ -n $commits_current ]]; then
        print "* Legacy iOS Kit $version_current-$commits_current ($git_hash $branch_current)"
    elif [[ -n $version_current ]]; then
        print "* Legacy iOS Kit $version_current ($git_hash $branch_current)"
    else
        print "* Legacy iOS Kit"
    fi
    if [[ -n $platform ]]; then
        print "* Platform: $platform ($platform_ver - $platform_arch) $live_session_str"
    fi
}

clean() {
    exit_message
    kill $httpserver_pid $iproxy_pid $anisette_pid $sshfs_pid 2>/dev/null
    popd &>/dev/null
    [[ -d "$(dirname "$0")/tmp$$/" ]] && rm -rf "$(dirname "$0")/tmp$$/"* "$(dirname "$0")/tmp$$/"
    [[ $noclean == 1 ]] && return
    rm -rf "$(dirname "$0")/AppleTV"*/ "$(dirname "$0")/iP"*/
    if [[ $platform == "macos" && $(ls "$(dirname "$0")" | grep -v tmp$$ | grep -c tmp) == 0 &&
          $no_finder != 1 ]]; then
        killall -CONT AMPDevicesAgent AMPDeviceDiscoveryAgent MobileDeviceUpdater 2>/dev/null
    fi
}

clean_sudo() {
    clean
    [[ -d "$(dirname "$0")/tmp$$/" ]] && $sudo rm -rf "$(dirname "$0")/tmp$$/"* "$(dirname "$0")/tmp$$/"
    [[ $noclean == 1 ]] && return
    $sudo rm -rf "$(dirname "$0")/AppleTV"*/ "$(dirname "$0")/iP"*/ /tmp/futurerestore /tmp/*.json
    $sudo kill $sudoloop_pid 2>/dev/null
}

clean_usbmuxd() {
    [[ $platform != "linux" ]] && return
    if [[ $noclean != 1 ]]; then
        if [[ -z $device_disable_usbmuxd ]]; then
            echo
            log "Terminating own usbmuxd instance(s)"
            if [[ $live_session != 1 ]]; then
                print "* Enter your user password when prompted"
                print "* Your password input may not be visible, but it is still being entered."
            fi
            $sudo true
        fi
    fi
    if [[ $device_sudoloop == 1 ]]; then
        clean_sudo
    else
        clean
    fi
    [[ $noclean == 1 ]] && return
    $sudo killall -9 usbmuxd 2>/dev/null
    sleep 1
    if [[ $(command -v restorecon) ]]; then
        $sudo restorecon /var/run/usbmuxd
        $sudo systemctl restart usbmuxd
    fi
    if [[ $(command -v systemctl) ]]; then
        $sudo systemctl restart usbmuxd 2>/dev/null
    elif [[ $(command -v rc-service) ]]; then
        $sudo rc-service usbmuxd start 2>/dev/null
    fi
}

display_help() {
    echo ' *** Legacy iOS Kit ***
  - Script by LukeZGD -

Usage: ./restore.sh [Options]

List of options:
    --debug                   Enable script debugging (set -x and debug mode)
    --device=<type>           Specify device type (eg. iPhone8,1)
    --dfuhelper               Launch to DFU Mode Helper only
    --disable-usbmuxd         Disable use of own usbmuxd instance on Linux
    --enable-sudoloop         Enable running some tools as root on Linux
    --ecid=<ecid>             Specify device ECID
    --entry-device            Enable manual device type and ECID entry
    --exit-recovery           Attempt to exit recovery mode
    --kdfu                    Enter kDFU mode with the connected device
    --help                    Display this help message
    --model=<model>           Specify device model (eg. n71)
    --no-color                Disable colors for script output
    --no-finder               Disable Finder device detection and keep it disabled after script exit
                              To re-enable it, run the script without this flag and exit
    --no-device               Enable no device mode
    --old-menu                Use the old menus with number select and y/n
    --pwn                     Pwn the connected device
    --skip-verify             Skip verification checks for IPSW selection
    --sshrd                   Enter SSH ramdisk mode
    --sshrd-menu              Re-enter SSH ramdisk menu (device must be in SSH ramdisk mode)
    --udid=<udid>             Specify device UDID

For 32-bit devices compatible with restores/downgrades (see README):
    --build-id=<build>        Specify iOS build ID for SSH ramdisk/tether boot
    --bootargs=<bootargs>     Specify custom bootargs for SSH ramdisk/tether boot
    --dead-bb                 Disable bbupdate completely without dumping/stitching baseband
    --disable-bbupdate        Disable bbupdate and enable dumping/stitching baseband
    --ipsw-actrec=<0/1>       Disable/Enable dumping/stitching activation records for IPSW
    --ipsw-cydia=<0/1>        Disable/Enable Install Cydia for IPSW
    --ipsw-debs=<0/1>         Disable/Enable Install additional DEB Packages for IPSW
    --ipsw-debs-path=<path>   Specify DEB folder path for IPSW
    --ipsw-hacktivate=<0/1>   Disable/Enable Hacktivate Option for IPSW
    --ipsw-jailbreak=<0/1>    Disable/Enable Jailbreak Option for IPSW
    --ipsw-melder=<0/1>       Disable/Enable Install Melder for IPSW
    --ipsw-memory=<0/1>       Disable/Enable Memory Option for IPSW
    --ipsw-openssh=<0/1>      Disable/Enable Install OpenSSH for IPSW
    --ipsw-stashing=<0/1>     Disable/Enable Cydia Stashing for IPSW
    --ipsw-verbose=<0/1>      Disable/Enable Verbose Boot for IPSW (3GS and powdersn0w only)
    --just-boot               Tether boot the device (requires --build-id)
    --multipatch              Enable multipatch to get past "gas gauge" error (aka error 29 in iTunes)
                              This patch also attempts to get past "invalid ticket" error
    --pwned-dfu               Assume that device is in pwned DFU mode
    --pwned-recovery          Assume that device is in pwned recovery mode (experimental)
    --ra1n-timeout=<value>    Set RA1N_ABORT_TIMEOUT for litera1n A6(X) (recommended: 1000000)

For 64-bit checkm8 devices compatible with pwned restores:
    --skip-blob               Enable futurerestore skip blob option for OTA/onboard/factory blobs
    --use-pwndfu              Enable futurerestore pwned restore option

    * Default IPSW path: <script location>/<name of IPSW file>.ipsw
    * Default SHSH path: <script location>/saved/shsh/<name of SHSH file>.shsh(2)
    '
}

tar2="$(command -v tar)"
[[ $OSTYPE == "darwin"* ]] && tar2="/usr/bin/tar"
unzip2="$(command -v unzip)"
zip2="$(command -v zip)"

tar() {
    $tar2 "$@" || error "An error occurred with the tar operation: $*"
}

unzip() {
    $unzip2 "$@" || error "An error occurred with the unzip operation: $*"
}

zip() {
    $zip2 "$@" || error "An error occurred with the zip operation: $*"
}

file_extract() {
    local archive="$1"
    local dest="$2"
    local arr=()

    if [[ $platform == "macos" ]]; then
        arr+=("-xzvf" "$archive")
        [[ -n $dest ]] && arr+=("-C" "$dest")
    else
        arr+=("-o" "$archive")
        [[ -n $dest ]] && arr+=("-d" "$dest")
    fi

    if [[ $3 == "exclude" ]]; then
        shift 3
        if [[ $platform != "macos" ]]; then
            arr+=("-x")
        fi
        for exclude in "$@"; do
            if [[ $platform == "macos" ]]; then
                arr+=("--exclude=$exclude")
            else
                arr+=("$exclude")
            fi
        done
    fi

    if [[ $platform == "macos" ]]; then
        tar "${arr[@]}"
    else
        unzip "${arr[@]}"
    fi
}

file_extract_from_archive() {
    local archive="$1"
    local file="$2"
    local dest="$3"
    [[ -z $dest ]] && dest=.
    local arr=()
    if [[ $platform == "macos" && $file != *"/"* ]]; then
        arr+=("-xzvOf" "$archive")
        arr+=("$file")
        tar "${arr[@]}" > "$dest/$file"
        return
    fi
    arr+=("-o" "-j" "$archive" "$file")
    [[ -n $dest ]] && arr+=("-d" "$dest")
    unzip "${arr[@]}"
}

# from https://unix.stackexchange.com/questions/146570/arrow-key-enter-menu#415155
select_option() {
    if [[ $menu_old == 1 ]]; then
        select opt in "$@"; do
            selected=$((REPLY-1))
            break
        done
        return $selected
    fi

    # clear input buffer to prevent error
    if (( bash_ver > 3 )); then
        while read -s -t 0.01 -n 1; do :; done
    else
        local old=$(stty -g)
        stty -icanon -echo min 0 time 1
        dd bs=1 count=1000 if=/dev/tty of=/dev/null 2>/dev/null
        stty "$old"
    fi

    # little helpers for terminal print control and key input
    ESC=$( printf "\033")
    cursor_blink_on()  { printf "$ESC[?25h"; }
    cursor_blink_off() { printf "$ESC[?25l"; }
    cursor_to()        { printf "$ESC[$1;${2:-1}H"; }
    print_option()     { printf "   $1  "; }
    print_selected()   { printf " ->$ESC[7m $1 $ESC[27m"; }
    get_cursor_row()   { IFS=';' read -sdR -p $'\E[6n' ROW COL; echo ${ROW#*[}; }
    key_input()        { read -s -n3 key 2>/dev/null >&2
                         if [[ $key = $ESC[A ]]; then echo up;    fi
                         if [[ $key = $ESC[B ]]; then echo down;  fi
                         if [[ $key = ""     ]]; then echo enter; fi; }

    # initially print empty new lines (scroll down if at bottom of screen)
    for opt; do printf "\n"; done

    # determine current screen position for overwriting the options
    local lastrow=`get_cursor_row`
    local startrow=$(($lastrow - $#))

    # ensure cursor and input echoing back on upon a ctrl+c during read -s
    trap "cursor_blink_on; stty echo; printf '\n'; exit" 2
    cursor_blink_off

    local selected=${menu_keep_selection:-0}
    menu_keep_selection=
    if (( selected < 0 || selected >= $# )); then
        selected=0
    fi
    while true; do
        # print options by overwriting the last lines
        local idx=0
        for opt; do
            cursor_to $(($startrow + $idx))
            if [ $idx -eq $selected ]; then
                print_selected "$opt"
            else
                print_option "$opt"
            fi
            ((idx++))
        done

        # user key control
        case `key_input` in
            enter) break;;
            up)    ((selected--));
                   if [ $selected -lt 0 ]; then selected=$(($# - 1)); fi;;
            down)  ((selected++));
                   if [ $selected -ge $# ]; then selected=0; fi;;
        esac
    done

    # cursor position back to normal
    cursor_to $lastrow
    printf "\n"
    cursor_blink_on

    return $selected
}

select_yesno() {
    local msg="Do you want to continue?"
    if [[ -n $1 ]]; then
        msg="$1"
    fi
    [[ $2 == 1 ]] && msg+=" (Y/n): " || msg+=" (y/N): "

    if [[ $menu_old == 1 ]]; then
        local opt
        while true; do
            read -p "$(input "$msg")" opt
            case $opt in
                [NnYy] ) break;;
                "" ) # select default if no y/n given
                    [[ $2 == 1 ]] && opt='y' || opt='n'
                    break
                ;;
            esac
        done
        if [[ $2 == 1 ]]; then # default is "yes" if $2 is set to 1
            [[ $opt == [Nn] ]] && return 0 || return 1
        fi
        # default is "no" otherwise
        [[ $opt == [Yy] ]] && return 1 || return 0
    fi

    local yesno=("No" "Yes") # default is "no" by default
    if [[ $2 == 1 ]]; then # default is "yes" if $2 is set to 1
        yesno=("Yes" "No")
    fi
    input "$msg"
    select_option "${yesno[@]}"
    local res=$?
    if [[ $2 == 1 ]]; then
        [[ $res == 0 ]] && return 1 || return 0
    fi
    return $res
}

set_tool_paths() {
    : '
    sets variables: platform, platform_ver, dir
    also checks architecture (linux) and macos version
    also set distro, debian_ver, ubuntu_ver, fedora_ver variables for linux

    list of tools set here:
    bspatch, jq, scp, ssh, sha1sum (for macos: shasum -a 1), zenity

    tools set here will be executed using:
    $name_of_tool

    the rest of the tools not listed here will be executed using:
    "$dir/$name_of_tool"
    '

    if [[ $OSTYPE == "linux"* ]]; then
        source /etc/os-release
        platform="linux"
        platform_ver="$PRETTY_NAME"
        dir="../bin/linux/"

        # architecture check
        platform_arch="$(uname -m)"
        if [[ $platform_arch == "aarch64" ]]; then
            platform_arch="arm64"
        elif [[ $platform_arch != "x86_64" ]]; then
            error "Your architecture ($platform_arch) is not supported."
        fi
        dir+="$platform_arch"

        platform_cpu="$(awk -F': ' '/model name/{print $2; exit}' /proc/cpuinfo)"

        # version check
        if [[ -n $UBUNTU_CODENAME ]]; then
            case $UBUNTU_CODENAME in
                "jammy" | "kinetic"     ) ubuntu_ver=22;;
                "lunar" | "mantic"      ) ubuntu_ver=23;;
                "noble" | "oracular"    ) ubuntu_ver=24;;
                "plucky" | "questing"   ) ubuntu_ver=25;;
                "resolute" | "stonking" ) ubuntu_ver=26;;
                "tenacious"             ) ubuntu_ver=27;;
            esac
            if [[ -z $ubuntu_ver ]]; then
                source /etc/upstream-release/lsb-release 2>/dev/null
                ubuntu_ver="$(echo "$DISTRIB_RELEASE" | cut -c -2)"
            fi
            if [[ -z $ubuntu_ver ]]; then
                ubuntu_ver="$(echo "$VERSION_ID" | cut -c -2)"
            fi
        elif [[ -e /etc/debian_version ]]; then
            debian_ver=$(cat /etc/debian_version)
            case $debian_ver in
                *"sid" | "kali"* ) debian_ver="sid";;
                * ) debian_ver="$(echo "$debian_ver" | cut -c -2)";;
            esac
        elif [[ $ID == "fedora" || $ID_LIKE == "fedora" || $ID == "nobara" ]]; then
            fedora_ver=$VERSION_ID
        fi

        # distro check
        if [[ $ID == "steamos" ]]; then
            distro="steamos"
        elif [[ $ID == "arch" || $ID_LIKE == "arch" || $ID == "artix" || $ID == "cachyos" ]]; then
            distro="arch"
        elif (( ubuntu_ver >= 22 )) || (( debian_ver >= 12 )) || [[ $debian_ver == "sid" ]]; then
            distro="debian"
        elif (( fedora_ver >= 36 )); then
            distro="fedora"
            if [[ $(command -v rpm-ostree) ]]; then
                distro="fedora-atomic"
            fi
        elif [[ $ID == "opensuse-tumbleweed" ]]; then
            distro="opensuse"
        elif [[ $ID == "gentoo" || $ID_LIKE == "gentoo" || $ID == "pentoo" ]]; then
            distro="gentoo"
        elif [[ $ID == "void" ]]; then
            distro="void"
        elif [[ -n $ubuntu_ver || -n $debian_ver || -n $fedora_ver ]]; then
            error "Your distro version ($platform_ver - $platform_arch) is not supported. See the repo README for supported OS versions/distros"
        else
            warn "Your distro ($platform_ver - $platform_arch) is not detected/supported. See the repo README for supported OS versions/distros"
            print "* You may still continue, but you will need to install required packages and libraries manually as needed."
            sleep 5
            pause
        fi
        bspatch="$dir/bspatch"
        PlistBuddy="$dir/PlistBuddy"
        PlistSet="$dir/PlistSet"
        sha1sum="$(command -v sha1sum)"
        tsschecker="$dir/tsschecker"
        zenity="$(command -v zenity)"
        scp2="$dir/scp"
        ssh2="$dir/ssh"
        cp $ssh2 . 2>/dev/null
        chmod +x ssh 2>/dev/null
        export LD_LIBRARY_PATH="$dir/lib"

        # live cd/usb check
        if [[ $(id -u $USER) == 999 || $USER == "liveuser" || $(df | grep -c "/cow") != 0 ]] ||
           [[ $(hostname 2>/dev/null) == *"ubuntu" && $USER == *"ubuntu" ]] ||
           [[ $(hostname 2>/dev/null) == "mint" && $USER == "mint" ]]; then
            live_session=1
            live_session_str="Live session"
            log "Linux Live session detected."
            if [[ $(pwd) == "/home/"* ]]; then
                df . -h # just display items
                if [[ $(lsblk -o label | grep -c "casper-rw") == 1 || $(lsblk -o label | grep -c "persistence") == 1 ]]; then
                    log "Detected Legacy iOS Kit running on persistent storage."
                    live_session_str+=" - Persistent storage"
                else
                    warn "Detected Legacy iOS Kit running on temporary storage."
                    print "* You may run out of space and get errors during the restore process."
                    print "* Please move Legacy iOS Kit to a drive that is NOT used for the live USB."
                    print "* This may mean using another external HDD/flash drive to store Legacy iOS Kit on."
                    print "* To use one USB drive only, create the live USB using Rufus with Persistent Storage enabled."
                    sleep 5
                    pause
                    live_session_str+=" - Temporary storage"
                fi
            fi
        fi

        # if "/media/" is detected in pwd, warn user of possible permission issues
        if [[ $(pwd) == *"/media/"* ]]; then
            warn "You might get permission errors like \"Permission denied\" on getting device info."
            print "* If this is the case, try moving Legacy iOS Kit to the Desktop or Documents folder."
            live_session_str+=" - External storage"
        fi

        if [[ $device_argmode == "none" ]]; then
            device_disable_sudoloop=1
            device_disable_usbmuxd=1
        fi
        if [[ -z $device_disable_sudoloop || $live_session == 1 ]]; then
            device_sudoloop=1 # Run some tools as root for device detection if set to 1. (for Linux)
            trap "clean_sudo" EXIT
        fi

        sudo="/usr/bin/sudo"
        local sudo_version="$("$sudo" -V 2>&1)"
        use_doas=

        if [[ "$sudo_version" == sudo-rs* ]]; then
            if [[ -s "$sudo.ws" ]]; then
                log "sudo-rs detected. Switching to sudo.ws"
                sudo="${sudo}.ws"
            else
                warn "sudo-rs detected and no sudo.ws. Hopefully your sudo-rs is 0.2.12 or newer"
            fi
        elif [[ "$sudo_version" == *"Sudo version"* ]]; then
            : # good, this is sudo.ws
        elif command -v doas >/dev/null 2>&1; then
            log "doas detected. Switching to doas"
            sudo="$(command -v doas)"
            use_doas=1
        fi

        if [[ $device_sudoloop == 1 ]]; then
            if [[ $live_session != 1 ]]; then
                print "* Enter your user password when prompted"
                print "* Your password input may not be visible, but it is still being entered."
            fi
            $sudo true
            #(while true; do $sudo true; sleep 60; done) &
            sudoloop_pid=$!
            futurerestore="$sudo LD_LIBRARY_PATH=$LD_LIBRARY_PATH "
            idevicerestore="$sudo LD_LIBRARY_PATH=$LD_LIBRARY_PATH "
            irecovery="$sudo "
            pwnagetool="$sudo "
        fi
        if [[ $(command -v gio) && ! -e ../resources/new && $device_argmode != "none" ]]; then
            log "gio detected. Unmounting all iOS devices with it"
            gio mount -l | awk '/gphoto2:\/\/Apple_Inc|afc:\/\// {print $NF}' | while read -r m; do gio mount -u "$m"; done
        fi
        if [[ $device_argmode != "none" && $device_disable_usbmuxd != 1 && ! -e ../resources/new ]]; then
            trap "clean_usbmuxd" EXIT
            if [[ $othertmp == 0 ]]; then
                if [[ $live_session != 1 && $device_disable_sudoloop == 1 ]]; then
                    print "* Enter your user password when prompted"
                    print "* Your password input may not be visible, but it is still being entered."
                fi
                if [[ $(command -v systemctl) ]]; then
                    $sudo systemctl stop usbmuxd 2>/dev/null
                elif [[ $(command -v rc-service) ]]; then
                    $sudo rc-service usbmuxd stop 2>/dev/null || $sudo rc-service usbmuxd zap 2>/dev/null
                else
                    $sudo killall -9 usbmuxd 2>/dev/null
                fi
                #$sudo killall usbmuxd 2>/dev/null
                #sleep 1
                log "Running usbmuxd"
                if [[ $use_doas == 1 ]]; then
                    doas sh -c 'exec "$1/usbmuxd" -pf >../saved/usbmuxd.log 2>&1 &' _ "$dir"
                else
                    $sudo -b "$dir/usbmuxd" -pf &>../saved/usbmuxd.log
                fi
                echo Y | $sudo tee /sys/module/usbcore/parameters/old_scheme_first >/dev/null # for pwnagetool
            else
                warn "Detected existing tmp folder(s), there might be other Legacy iOS Kit instance(s) running"
                warn "Not running usbmuxd"
            fi
        fi
        if [[ ! -e ../resources/new ]]; then
            install_udev_rules
        fi

    elif [[ $(uname -m) == "iP"* ]]; then
        error "Running Legacy iOS Kit on iOS is not supported (yet)" \
              "* Supported platforms: Linux, macOS"

    elif [[ $OSTYPE == "darwin"* ]]; then
        platform="macos"
        platform_ver="${1:-$(sw_vers -productVersion)}"
        IFS='.' read -r mac_majver mac_minver mac_patch <<< "$platform_ver"
        dir="../bin/macos"

        platform_arch="$(uname -m)"
        [[ $(sysctl -in hw.optional.arm64) == 1 ]] && platform_arch="arm64"

        # macos checks
        if [[ $mac_majver == 10 ]]; then
            if (( mac_minver < 11 )); then
                error "Your macOS version ($platform_ver - $platform_arch) is not supported." \
                      "* Supported macOS versions are 10.11 and newer."
            elif [[ $mac_minver == 11 ]]; then
                mac_cocoa=1
            fi
            case $mac_minver in
                11 ) mac_name="El Capitan";;
                12 ) mac_name="Sierra";;
                13 ) mac_name="High Sierra";;
                14 ) mac_name="Mojave";;
                15 ) mac_name="Catalina";;
            esac
        fi
        case $mac_majver in
            11 ) mac_name="Big Sur";;
            12 ) mac_name="Monterey";;
            13 ) mac_name="Ventura";;
            14 ) mac_name="Sonoma";;
            15 ) mac_name="Sequoia";;
            26 ) mac_name="Tahoe";;
            27 ) mac_name="Golden Gate";;
        esac
        platform_ver="$(sysctl -n hw.model) - $mac_name $platform_ver"
        if [[ $(xcode-select -p 1>/dev/null; echo $?) != 0 ]]; then
            local error_msg="* You need to install Xcode Command Line Tools with this command: xcode-select --install"
            error_msg+=$'\n* If the above command does not work, try this: sudo xcode-select --reset'
            error_msg+=$'\n* Please read the wiki and install the requirements needed: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/How-to-Use'
            xcode-select --install
            error "Xcode Command Line Tools not installed, cannot continue." "$error_msg"
        fi
        /usr/bin/xattr -cr ../bin/macos

        bspatch="$(command -v bspatch)"
        PlistBuddy="/usr/libexec/PlistBuddy"
        PlistSet="$PlistBuddy"
        sha1sum="$(command -v shasum) -a 1"
        tsschecker="../bin/macos/tsschecker"
        zenity="$dir/zenity"
        [[ $mac_minver == 11 ]] && zenity="$dir/x86_64/zenity"
        scp2="/usr/bin/scp"
        ssh2="/usr/bin/ssh"

        # kill macos daemons
        killall -STOP AMPDevicesAgent AMPDeviceDiscoveryAgent MobileDeviceUpdater 2>/dev/null

    else
        error "Your platform ($OSTYPE) is not supported." \
              "* Supported platforms: Linux, macOS"
    fi
    log "Running on platform: $platform ($platform_ver - $platform_arch)"
    if [[ $platform == "macos" && $platform_arch == "arm64" ]]; then
        if (( mac_majver == 12 && mac_minver < 6 )) || (( mac_majver < 12 )); then
            warn "Updating to macOS 12.6 or newer is recommended for Apple Silicon Macs."
        fi
    fi
    if [[ ! -d $dir ]]; then
        error "Failed to find bin directory ($dir), cannot continue." \
              "* Re-download Legacy iOS Kit from releases (or do a git clone/reset)"
    fi
    if [[ $device_sudoloop == 1 ]]; then
        $sudo chmod +x $dir/*
        if [[ $? != 0 ]]; then
            error "Failed to set up execute permissions of binaries, cannot continue. Try to move Legacy iOS Kit somewhere else."
        fi
    else
        chmod +x $dir/*
    fi

    aria2c="$(command -v aria2c)"
    [[ -z $aria2c ]] && aria2c="$dir/aria2c"
    aria2c+=" --no-conf --download-result=hide --timeout=15 --connect-timeout=15"
    curl="$(command -v curl)"
    futurerestore+="$dir/futurerestore"
    ideviceactivation+="$dir/ideviceactivation"
    idevicediagnostics+="$dir/idevicediagnostics"
    ideviceinfo="$dir/ideviceinfo"
    ideviceinstaller+="$dir/ideviceinstaller"
    idevicerestore+="$dir/idevicerestore"
    irecovery+="$dir/irecovery"
    jq="$dir/jq"
    pwnagetool+="$dir/pwnagetool"
    sshfs="$(command -v sshfs)"

    local ssh_v="$($ssh2 -V 2>&1)"
    local re='OpenSSH_([0-9]+)\.([0-9]+)'
    cp ../resources/ssh_config ssh_config
    if [[ "$ssh_v" =~ $re ]]; then
        local major="${BASH_REMATCH[1]}"
        local minor="${BASH_REMATCH[2]}"
        # OpenSSH 8.5 or newer
        if (( major > 8 || (major == 8 && minor >= 5) )); then
            echo "    PubkeyAcceptedAlgorithms +ssh-rsa" >> ssh_config
        # OpenSSH 7.1 or older
        elif (( major < 7 || (major == 7 && minor <= 1) )); then
            sed -e 's,Add,#Add,g' -e 's,HostKeyA,#HostKeyA,g' ../resources/ssh_config > ssh_config
        fi
    fi

    scp2+=" -F ./ssh_config"
    [[ $platform == "linux" ]] && scp2+=" -S ./ssh"
    ssh2+=" -F ./ssh_config"
}

install_udev_rules() {
    local rule="/etc/udev/rules.d/99-libirecovery.rules"
    local content='SUBSYSTEM=="usb", ATTR{idVendor}=="05ac", MODE:="0666", TAG+="uaccess"'

    [[ -f $rule ]] && cmp -s "$rule" <(echo "$content") && return

    log "Setting up udev rules..."
    if [[ $live_session != 1 && $device_disable_usbmuxd == 1 ]]; then
        print "* Enter your user password when prompted"
        print "* Your password input may not be visible, but it is still being entered."
    fi
    $sudo mkdir -p "$(dirname "$rule")"
    echo "$content" | $sudo tee "$rule"
    $sudo udevadm control --reload-rules
    $sudo udevadm trigger -s usb
}

install_depends() {
    rm -f "../saved/firstrun"

    if [[ $platform == "linux" ]]; then
        print "* Legacy iOS Kit will be installing dependencies from your distribution's package manager"
        print "* Enter your user password when prompted"
        print "* Your password input may not be visible, but it is still being entered."

        if [[ $distro != "debian" && $distro != "fedora-atomic" ]]; then
            echo
            warn "Before continuing, make sure that your system is fully updated first!"
            echo "${color_Y}* This operation can result in a partial upgrade and may cause breakage if your system is not updated${color_N}"
            echo
        fi
        pause
    fi

    log "Installing dependencies..."
    if [[ $distro == "arch" ]]; then
        $sudo pacman -Sy --noconfirm --needed aria2 base-devel ca-certificates ca-certificates-mozilla curl git libimobiledevice openssh python sshfs udev unzip usbmuxd usbutils vim zenity zip zstd

    elif [[ $distro == "debian" ]]; then
        if [[ -n $ubuntu_ver ]]; then
            $sudo add-apt-repository -y universe
        fi
        $sudo apt update
        $sudo apt install -m -y aria2 ca-certificates curl git libssl3 libzstd1 openssh-client patch python3 sshfs unzip usbmuxd usbutils xxd zenity zip zlib1g
        if [[ $(command -v systemctl 2>/dev/null) ]]; then
            $sudo systemctl enable --now udev systemd-udevd usbmuxd 2>/dev/null
        fi

    elif [[ $distro == "fedora" ]]; then
        $sudo dnf install -y aria2 ca-certificates git libimobiledevice libzstd openssl patch python3 sshfs systemd udev usbmuxd vim-common zenity zip
        $sudo ln -sf /etc/pki/tls/certs/ca-bundle.crt /etc/pki/tls/certs/ca-certificates.crt

    elif [[ $distro == "fedora-atomic" ]]; then
        local packages=(patch sshfs vim-common zenity)
        for package in "${packages[@]}"; do
            rpm-ostree install $package
        done
        print "* You may need to reboot to apply changes with rpm-ostree. Perform a reboot after this before running the script again."

    elif [[ $distro == "opensuse" ]]; then
        $sudo zypper -n install aria2 ca-certificates curl git libimobiledevice-1_0-6 libzstd1 openssl-3 patch python3 sshfs usbmuxd unzip vim zenity zip

    elif [[ $distro == "gentoo" ]]; then
        $sudo emerge -av --noreplace app-arch/zstd app-misc/ca-certificates libimobiledevice net-fs/sshfs net-misc/aria2 net-misc/curl openssh python udev app-arch/unzip usbmuxd usbutils vim zenity app-arch/zip

    elif [[ $distro == "void" ]]; then
        $sudo xbps-install aria2 curl git patch openssh python3 unzip xxd zenity zip
    fi

    if [[ $platform == "linux" ]]; then
        install_udev_rules
    fi
    echo "$platform_ver" > "../saved/firstrun"

    log "Install script done! Please run the script again to proceed"
    log "If your iOS device is plugged in, you may need to unplug and replug your device"
    exit
}

download_from_url() {
    local url="$1"
    local file="$2"
    local extra
    if [[ $file == *".ipsw" ]]; then
        extra="-c -s 16 -x 16 -k 1M -j 1"
    fi
    if [[ -n "$file" ]]; then
        rm -f "$file"
        $aria2c "$url" $extra -o "$file" || \
        $curl -L "$url" -o "$file" || \
        wget -O "$file" "$url"
        return
    fi
    $aria2c "$url" || \
    $curl -LO "$url" || \
    wget "$url"
}

version_update_check() {
    pushd "tmp$$" >/dev/null
    if [[ $platform == "macos" && ! -s ../saved/firstrun ]]; then
        /usr/bin/xattr -cr ../bin/macos
    fi
    log "Checking for updates..."
    if [[ $branch_current == "main" || -z $branch_current ]]; then
        download_from_url "https://api.github.com/repos/LukeZGD/Legacy-iOS-Kit/releases/latest" latest
        github_api=$(cat latest 2>/dev/null)
        version_latest=$(echo "$github_api" | $jq -r '.name')
        version_latest=${version_latest#Latest-}
        git_hash_latest=$(echo "$github_api" | $jq -r '.target_commitish')
    else
        local response=$($curl -sS -D - "https://api.github.com/repos/LukeZGD/Legacy-iOS-Kit/commits?sha=$branch_current&per_page=1&page=1")
        git_hash_latest=$(printf '%s\n' "$response" | awk 'BEGIN { found = 0 } found { print; next } /^(\r)?$/ { found = 1 }' | $jq -r '.[0].sha')
        commits_latest=$(printf '%s\n' "$response" | sed -n 's/.*[Ll]ink:.*page=\([0-9][0-9]*\)>; rel="last".*/\1/p')
    fi
    git_hash_latest=${git_hash_latest:0:7}
    popd >/dev/null
}

version_update() {
    select_yesno "Do you want to update now?" 1
    if [[ $? != 1 ]]; then
        log "User selected N, cannot continue. Exiting."
        exit
    fi
    if [[ -d .git ]]; then
        log "Running git reset..."
        git reset --hard
        log "Running git pull..."
        git pull origin "$branch_current" --rebase
        pushd "tmp$$" >/dev/null
        log "Done! Please run the script again"
        exit
    fi
    pushd "tmp$$" >/dev/null
    log "Downloading..."
    git clone --filter=blob:none "https://github.com/LukeZGD/Legacy-iOS-Kit"
    if [[ $? != 0 ]]; then
        git clone "https://github.com/LukeZGD/Legacy-iOS-Kit"
        if [[ $? != 0 ]]; then
            local error_msg=$'* If you have not installed/updated git, please install git from your package manager.'
            if [[ $platform == "macos" ]]; then
                error_msg+=$'\n* On macOS, you may just need to install Xcode Command Line Tools with this command: xcode-select --install'
                error_msg+=$'\n* If the above command does not work, try this: sudo xcode-select --reset'
                xcode-select --install
            fi
            error "git clone failed. Please run the script again" "$error_msg"
        fi
    fi
    popd >/dev/null
    log "Updating..."
    rm -rf bin/ LICENSE README.md restore.sh
    if [[ $device_sudoloop == 1 ]]; then
        $sudo rm -rf resources/
    fi
    rm -rf resources/
    mv tmp$$/Legacy-iOS-Kit/* tmp$$/Legacy-iOS-Kit/.git* .
    pushd "tmp$$" >/dev/null
    log "Done! Please run the script again"
    exit
}

version_get() {
    pushd .. >/dev/null
    if [[ -e .git ]]; then
        if [[ $(git rev-parse --is-shallow-repository) == true ]]; then
            log "Shallow git repository detected. Unshallowing..."
            git fetch --unshallow --filter=blob:none
            if [[ $? != 0 ]]; then
                git fetch --unshallow
                if [[ $? != 0 ]]; then
                    error "git fetch failed. Please run the script again" \
                          "* If you have not installed/updated git, please install git from your package manager."
                fi
            fi
        fi
        git_hash=$(git rev-parse HEAD | cut -c -7)
        [[ -n $(git status --porcelain --untracked-files=no) ]] && git_hash+="-dirty"

        export TZ=UTC
        local ts=$(git log -1 --format=%ct)
        local yy
        local mm
        local month_start
        if [[ $(uname) == Darwin ]]; then
            yy=$(date -r "$ts" +%y)
            mm=$(date -r "$ts" +%m)
            month_start=$(date -j -f "%Y-%m-%d %H:%M:%S" "20$yy-$mm-01 00:00:00" +%s)
        else
            yy=$(date -d "@$ts" +%y)
            mm=$(date -d "@$ts" +%m)
            month_start=$(date -d "20$yy-$mm-01 00:00:00" +%s)
        fi
        local count=$(git rev-list --count HEAD --since="$month_start")
        version_current="v$yy.$mm.$(printf "%02d" "$count")"
        unset TZ

        branch_current="$(git rev-parse --abbrev-ref HEAD 2>/dev/null)"
        if [[ -n $branch_current && $branch_current != "main" ]]; then
            commits_current="$(git rev-list --count HEAD)"
        fi

    elif [[ -e ./resources/git_hash ]]; then
        version_current="$(cat ./resources/version)"
        git_hash="$(cat ./resources/git_hash)"
    elif [[ -e ./resources/new ]]; then
        :
    else
        log ".git directory and git_hash file not found, cannot determine version."
        if [[ $no_version_check != 1 ]]; then
            warn "Your copy of Legacy iOS Kit is downloaded incorrectly. Do not use the \"Code\" button in GitHub."
            print "* Please download Legacy iOS Kit using git clone or from GitHub releases: https://github.com/LukeZGD/Legacy-iOS-Kit/releases"
        fi
    fi
    if [[ -n $commits_current ]]; then
        print "* Version: $version_current-$commits_current ($git_hash $branch_current)"
    elif [[ -n $version_current ]]; then
        print "* Version: $version_current ($git_hash $branch_current)"
    fi
    popd >/dev/null
}

version_check() {
    if [[ $no_version_check == 1 && ! -e ../resources/new ]]; then
        warn "No version check flag detected, update check is disabled and no support will be provided."
        return
    fi
    pushd .. >/dev/null
    version_update_check
    if [[ -z $git_hash_latest || $git_hash_latest == "null" ]]; then
        warn "Failed to check for updates. GitHub may be down or blocked by your network."
    elif [[ $git_hash_latest != "$git_hash" ]]; then
        if [[ -z $branch_current ]]; then
            print "* Latest version: $version_latest ($git_hash_latest)"
            print "* Please download/pull the latest version before proceeding."
            version_update
        elif [[ $branch_current != "main" ]]; then
            if (( commits_current >= commits_latest )); then
                warn "Current version differs from remote: $commits_latest ($git_hash_latest)"
            else
                print "* A newer version of Legacy iOS Kit is available."
                print "* Current branch: $commits_current ($git_hash)"
                print "* Latest branch:  $commits_latest ($git_hash_latest)"
                print "* Please pull the latest version before proceeding."
                version_update
            fi
        elif (( $(echo "$version_current" | cut -c 2- | sed -e 's/\.//g') >= $(echo "$version_latest" | cut -c 2- | sed -e 's/\.//g') )); then
            warn "Current version differs from remote: $version_latest ($git_hash_latest)"
        else
            print "* A newer version of Legacy iOS Kit is available."
            print "* Current version: $version_current ($git_hash)"
            print "* Latest version:  $version_latest ($git_hash_latest)"
            print "* Please download/pull the latest version before proceeding."
            version_update
        fi
    fi
    popd >/dev/null
}

device_entry() {
    # enable manual entry
    log "Manual device/ECID entry is enabled."
    until [[ -n $device_type ]] && [[ $device_type == "iP"* || $device_type == "AppleTV"* ]]; do
        read -p "$(input 'Enter device type (eg. iPad2,1): ')" device_type_entry
        device_type="$device_type_entry"
    done
    case $device_type in
        iPad6,1[12] | iPhone8,* )
            local valid
            local allowed
            case $device_type in
                iPhone8,1 ) allowed="n71 n71m";;
                iPhone8,2 ) allowed="n66 n66m";;
                iPhone8,4 ) allowed="n69 n69u";;
                iPad6,11  ) allowed="j71s j71t";;
                iPad6,12  ) allowed="j72s j72t";;
            esac
            for m in $allowed; do
                [[ $device_model == "$m" ]] && valid=1
            done
            until [[ $valid == 1 ]]; do
                read -p "$(input 'Enter device model (without ap, eg. n71): ')" device_model
                for m in $allowed; do
                    [[ $device_model == "$m" ]] && valid=1 && break
                done
            done
        ;;
    esac

    if [[ $main_argmode == "device_justboot"* || $main_argmode == "device_enter_ramdisk"* ]]; then
        :
    elif [[ -n $device_ecid ]]; then
        :
    elif [[ $device_type != "iPhone1,"* && $device_type != "iPod1,1" &&
            $device_type != AppleTV* && $device_mode != "Normal" ]]; then
        until [[ -n $device_ecid_entry ]] && [ "$device_ecid_entry" -eq "$device_ecid_entry" ]; do
            read -p "$(input 'Enter device ECID (must be decimal): ')" device_ecid_entry
        done
        device_ecid="$device_ecid_entry"
    fi
    if [[ -n $device_ecid_entry && $main_argmode == "device_justboot"* ]]; then
        cat "$device_rd_build" > "../saved/$device_type/justboot_${device_ecid_entry}"
    fi
}

device_entry_s5l8900() {
    device_argmode="entry"
    log "Found a device in $device_mode mode."
    print "* Device Type Option"
    print "* Select your device in the options below. Make sure to select correctly."
    local selection=("iPhone 2G" "iPhone 3G" "iPod touch 1")
    [[ -n $device_protocol ]] && selection+=("iPod touch 2")
    input "Select your option:"
    select_option "${selection[@]}"
    local opt2="${selection[$?]}"
    case $opt2 in
        "iPhone 2G"    ) device_type="iPhone1,1";;
        "iPhone 3G"    ) device_type="iPhone1,2";;
        "iPod touch 1" ) device_type="iPod1,1";;
        "iPod touch 2" ) device_type="iPod2,1";;
    esac
    device_model=
}

device_get_name() {
    # all devices that run iOS/iPhoneOS/iPadOS
    # adding more entries here is no longer necessary since AppleDB is now used as fallback
    case $device_type in
        "iPhone1,1") device_name="iPhone 2G";;
        "iPhone1,2") device_name="iPhone 3G";;
        "iPhone2,1") device_name="iPhone 3GS";;
        "iPhone3,1") device_name="iPhone 4 (GSM)";;
        "iPhone3,2") device_name="iPhone 4 (GSM, Rev A)";;
        "iPhone3,3") device_name="iPhone 4 (CDMA)";;
        "iPhone4,1") device_name="iPhone 4S";;
        "iPhone5,1") device_name="iPhone 5 (GSM)";;
        "iPhone5,2") device_name="iPhone 5 (Global)";;
        "iPhone5,3") device_name="iPhone 5C (GSM)";;
        "iPhone5,4") device_name="iPhone 5C (Global)";;
        "iPhone6,1") device_name="iPhone 5S (GSM)";;
        "iPhone6,2") device_name="iPhone 5S (Global)";;
        "iPhone7,1") device_name="iPhone 6 Plus";;
        "iPhone7,2") device_name="iPhone 6";;
        "iPhone8,1") device_name="iPhone 6S";;
        "iPhone8,2") device_name="iPhone 6S Plus";;
        "iPhone8,4") device_name="iPhone SE 2016";;
        "iPhone9,1") device_name="iPhone 7 (Global)";;
        "iPhone9,2") device_name="iPhone 7 Plus (Global)";;
        "iPhone9,3") device_name="iPhone 7 (GSM)";;
        "iPhone9,4") device_name="iPhone 7 Plus (GSM)";;
        "iPhone10,1") device_name="iPhone 8 (Global)";;
        "iPhone10,2") device_name="iPhone 8 Plus (Global)";;
        "iPhone10,3") device_name="iPhone X (Global)";;
        "iPhone10,4") device_name="iPhone 8 (GSM)";;
        "iPhone10,5") device_name="iPhone 8 Plus (GSM)";;
        "iPhone10,6") device_name="iPhone X (GSM)";;
        "iPhone11,2") device_name="iPhone XS";;
        "iPhone11,4") device_name="iPhone XS Max (China)";;
        "iPhone11,6") device_name="iPhone XS Max";;
        "iPhone11,8") device_name="iPhone XR";;
        "iPhone12,1") device_name="iPhone 11";;
        "iPhone12,3") device_name="iPhone 11 Pro";;
        "iPhone12,5") device_name="iPhone 11 Pro Max";;
        "iPhone12,8") device_name="iPhone SE 2020";;
        "iPhone13,1") device_name="iPhone 12 mini";;
        "iPhone13,2") device_name="iPhone 12";;
        "iPhone13,3") device_name="iPhone 12 Pro";;
        "iPhone13,4") device_name="iPhone 12 Pro Max";;
        "iPhone14,2") device_name="iPhone 13 Pro";;
        "iPhone14,3") device_name="iPhone 13 Pro Max";;
        "iPhone14,4") device_name="iPhone 13 mini";;
        "iPhone14,5") device_name="iPhone 13";;
        "iPhone14,6") device_name="iPhone SE 2022";;
        "iPhone14,7") device_name="iPhone 14";;
        "iPhone14,8") device_name="iPhone 14 Plus";;
        "iPhone15,2") device_name="iPhone 14 Pro";;
        "iPhone15,3") device_name="iPhone 14 Pro Max";;
        "iPhone15,4") device_name="iPhone 15";;
        "iPhone15,5") device_name="iPhone 15 Plus";;
        "iPhone16,1") device_name="iPhone 15 Pro";;
        "iPhone16,2") device_name="iPhone 15 Pro Max";;
        "iPhone17,1") device_name="iPhone 16 Pro";;
        "iPhone17,2") device_name="iPhone 16 Pro Max";;
        "iPhone17,3") device_name="iPhone 16";;
        "iPhone17,4") device_name="iPhone 16 Plus";;
        "iPhone17,5") device_name="iPhone 16e";;
        "iPad1,1") device_name="iPad 1";;
        "iPad2,1") device_name="iPad 2 (Wi-Fi)";;
        "iPad2,2") device_name="iPad 2 (GSM)";;
        "iPad2,3") device_name="iPad 2 (CDMA)";;
        "iPad2,4") device_name="iPad 2 (Wi-Fi, Rev A)";;
        "iPad2,5") device_name="iPad mini 1 (Wi-Fi)";;
        "iPad2,6") device_name="iPad mini 1 (GSM)";;
        "iPad2,7") device_name="iPad mini 1 (Global)";;
        "iPad3,1") device_name="iPad 3 (Wi-Fi)";;
        "iPad3,2") device_name="iPad 3 (CDMA)";;
        "iPad3,3") device_name="iPad 3 (GSM)";;
        "iPad3,4") device_name="iPad 4 (Wi-Fi)";;
        "iPad3,5") device_name="iPad 4 (GSM)";;
        "iPad3,6") device_name="iPad 4 (Global)";;
        "iPad4,1") device_name="iPad Air 1 (Wi-Fi)";;
        "iPad4,2") device_name="iPad Air 1 (Cellular)";;
        "iPad4,3") device_name="iPad Air 1 (China)";;
        "iPad4,4") device_name="iPad mini 2 (Wi-Fi)";;
        "iPad4,5") device_name="iPad mini 2 (Cellular)";;
        "iPad4,6") device_name="iPad mini 2 (China)";;
        "iPad4,7") device_name="iPad mini 3 (Wi-Fi)";;
        "iPad4,8") device_name="iPad mini 3 (Cellular)";;
        "iPad4,9") device_name="iPad mini 3 (China)";;
        "iPad5,1") device_name="iPad mini 4 (Wi-Fi)";;
        "iPad5,2") device_name="iPad mini 4 (Cellular)";;
        "iPad5,3") device_name="iPad Air 2 (Wi-Fi)";;
        "iPad5,4") device_name="iPad Air 2 (Cellular)";;
        "iPad6,3") device_name="iPad Pro 9.7\" (Wi-Fi)";;
        "iPad6,4") device_name="iPad Pro 9.7\" (Cellular)";;
        "iPad6,7") device_name="iPad Pro 12.9\" (Wi-Fi)";;
        "iPad6,8") device_name="iPad Pro 12.9\" (Cellular)";;
        "iPad6,11") device_name="iPad 5 (Wi-Fi)";;
        "iPad6,12") device_name="iPad 5 (Cellular)";;
        "iPad7,1") device_name="iPad Pro 12.9\" (2nd gen, Wi-Fi)";;
        "iPad7,2") device_name="iPad Pro 12.9\" (2nd gen, Cellular)";;
        "iPad7,3") device_name="iPad Pro 10.5\" (Wi-Fi)";;
        "iPad7,4") device_name="iPad Pro 10.5\" (Cellular)";;
        "iPad7,5") device_name="iPad 6 (Wi-Fi)";;
        "iPad7,6") device_name="iPad 6 (Cellular)";;
        "iPad7,11") device_name="iPad 7 (Wi-Fi)";;
        "iPad7,12") device_name="iPad 7 (Cellular)";;
        "iPad8,1") device_name="iPad Pro 11\" (Wi-Fi)";;
        "iPad8,2") device_name="iPad Pro 11\" (Wi-Fi, 6GB RAM)";;
        "iPad8,3") device_name="iPad Pro 11\" (Cellular)";;
        "iPad8,4") device_name="iPad Pro 11\" (Cellular, 6GB RAM)";;
        "iPad8,5") device_name="iPad Pro 12.9\" (3rd gen, Wi-Fi)";;
        "iPad8,6") device_name="iPad Pro 12.9\" (3rd gen, Wi-Fi, 6GB RAM)";;
        "iPad8,7") device_name="iPad Pro 12.9\" (3rd gen, Cellular)";;
        "iPad8,8") device_name="iPad Pro 12.9\" (3rd gen, Cellular, 6GB RAM)";;
        "iPad8,9") device_name="iPad Pro 11\" (2nd gen, Wi-Fi)";;
        "iPad8,10") device_name="iPad Pro 11\" (2nd gen, Cellular)";;
        "iPad8,11") device_name="iPad Pro 12.9\" (4th gen, Wi-Fi)";;
        "iPad8,12") device_name="iPad Pro 12.9\" (4th gen, Cellular)";;
        "iPad11,1") device_name="iPad mini 5 (Wi-Fi)";;
        "iPad11,2") device_name="iPad mini 5 (Cellular)";;
        "iPad11,3") device_name="iPad Air 3 (Wi-Fi)";;
        "iPad11,4") device_name="iPad Air 3 (Cellular)";;
        "iPad11,6") device_name="iPad 8 (Wi-Fi)";;
        "iPad11,7") device_name="iPad 8 (Cellular)";;
        "iPad12,1") device_name="iPad 9 (Wi-Fi)";;
        "iPad12,2") device_name="iPad 9 (Cellular)";;
        "iPad13,1") device_name="iPad Air 4 (Wi-Fi)";;
        "iPad13,2") device_name="iPad Air 4 (Cellular)";;
        "iPad13,4") device_name="iPad Pro 11\" (3rd gen, Wi-Fi)";;
        "iPad13,5") device_name="iPad Pro 11\" (3rd gen, Wi-Fi, 16GB RAM)";;
        "iPad13,6") device_name="iPad Pro 11\" (3rd gen, Cellular)";;
        "iPad13,7") device_name="iPad Pro 11\" (3rd gen, Cellular, 16GB RAM)";;
        "iPad13,8") device_name="iPad Pro 12.9\" (5th gen, Wi-Fi)";;
        "iPad13,9") device_name="iPad Pro 12.9\" (5th gen, Wi-Fi, 16GB RAM)";;
        "iPad13,10") device_name="iPad Pro 12.9\" (5th gen, Cellular)";;
        "iPad13,11") device_name="iPad Pro 12.9\" (5th gen, Cellular, 16GB RAM)";;
        "iPad13,16") device_name="iPad Air 5 (Wi-Fi)";;
        "iPad13,17") device_name="iPad Air 5 (Cellular)";;
        "iPad13,18") device_name="iPad 10 (Wi-Fi)";;
        "iPad13,19") device_name="iPad 10 (Cellular)";;
        "iPad14,1") device_name="iPad mini 6 (Wi-Fi)";;
        "iPad14,2") device_name="iPad mini 6 (Cellular)";;
        "iPad14,3") device_name="iPad Pro 11\" (4th gen, Wi-Fi)";;
        "iPad14,4") device_name="iPad Pro 11\" (4th gen, Cellular)";;
        "iPad14,5") device_name="iPad Pro 12.9\" (6th gen, Wi-Fi)";;
        "iPad14,6") device_name="iPad Pro 12.9\" (6th gen, Cellular)";;
        "iPad14,8") device_name="iPad Air 11\" (M2, Wi-Fi)";;
        "iPad14,9") device_name="iPad Air 11\" (M2, Cellular)";;
        "iPad14,10") device_name="iPad Air 13\" (M2, Wi-Fi)";;
        "iPad14,11") device_name="iPad Air 13\" (M2, Cellular)";;
        "iPad16,1") device_name="iPad mini (A17 Pro, Wi-Fi)";;
        "iPad16,2") device_name="iPad mini (A17 Pro, Cellular)";;
        "iPad16,3") device_name="iPad Pro 11\" (M4, Wi-Fi)";;
        "iPad16,4") device_name="iPad Pro 11\" (M4, Cellular)";;
        "iPad16,5") device_name="iPad Pro 12.9\" (M4, Wi-Fi)";;
        "iPad16,6") device_name="iPad Pro 12.9\" (M4, Cellular)";;
        "iPod1,1") device_name="iPod touch 1";;
        "iPod2,1") device_name="iPod touch 2";;
        "iPod3,1") device_name="iPod touch 3";;
        "iPod4,1") device_name="iPod touch 4";;
        "iPod5,1") device_name="iPod touch 5";;
        "iPod7,1") device_name="iPod touch 6";;
        "iPod9,1") device_name="iPod touch 7";;
        "AppleTV2,1") device_name="Apple TV (2nd gen)";;
        "AppleTV3,1") device_name="Apple TV (3rd gen)";;
        "AppleTV3,2") device_name="Apple TV (3rd gen, Rev A)";;
        "AppleTV5,3") device_name="Apple TV HD (4th gen)";;
    esac
    if [[ -z $device_name && -n $device_type ]]; then
        log "Getting device name"
        download_appledb "device/$device_type"
        device_name="$(cat tmp.json | $jq -r ".name")"
    fi
}

device_udid_arg() {
    if [[ -n $device_udid ]]; then
        echo "--udid $device_udid"
    fi
}

device_ecid_arg() {
    if [[ -n $device_ecid && $device_ecid != 0 ]]; then
        echo "--ecid $device_ecid"
    fi
}

device_idevicerestore_pin_arg() {
    if [[ $device_mode == "Normal" && -n $device_udid ]]; then
        echo "--udid $device_udid"
    elif [[ -n $device_ecid ]]; then
        echo "--ecid $device_ecid"
    fi
}

device_type_from_model() {
    local device_model="$(echo "$1" | tr '[:upper:]' '[:lower:]')"
    device_model="${device_model%ap}"
    case $device_model in
        k66  ) echo "AppleTV2,1";;
        j33  ) echo "AppleTV3,1";;
        j33i ) echo "AppleTV3,2";;
        j42d ) echo "AppleTV5,3";;
        k48  ) echo "iPad1,1";;
        k93  ) echo "iPad2,1";;
        k94  ) echo "iPad2,2";;
        k95  ) echo "iPad2,3";;
        k93a ) echo "iPad2,4";;
        p105 ) echo "iPad2,5";;
        p106 ) echo "iPad2,6";;
        p107 ) echo "iPad2,7";;
        j1   ) echo "iPad3,1";;
        j2   ) echo "iPad3,2";;
        j2a  ) echo "iPad3,3";;
        p101 ) echo "iPad3,4";;
        p102 ) echo "iPad3,5";;
        p103 ) echo "iPad3,6";;
        j71  ) echo "iPad4,1";;
        j72  ) echo "iPad4,2";;
        j73  ) echo "iPad4,3";;
        j85  ) echo "iPad4,4";;
        j86  ) echo "iPad4,5";;
        j87  ) echo "iPad4,6";;
        j85m ) echo "iPad4,7";;
        j86m ) echo "iPad4,8";;
        j87m ) echo "iPad4,9";;
        j96  ) echo "iPad5,1";;
        j97  ) echo "iPad5,2";;
        j81  ) echo "iPad5,3";;
        j82  ) echo "iPad5,4";;
        j127 ) echo "iPad6,3";;
        j128 ) echo "iPad6,4";;
        j98a ) echo "iPad6,7";;
        j99a ) echo "iPad6,8";;
        j71s ) echo "iPad6,11";;
        j71t ) echo "iPad6,11";;
        j72s ) echo "iPad6,12";;
        j72t ) echo "iPad6,12";;
        j120 ) echo "iPad7,1";;
        j121 ) echo "iPad7,2";;
        j207 ) echo "iPad7,3";;
        j208 ) echo "iPad7,4";;
        j71b ) echo "iPad7,5";;
        j72b ) echo "iPad7,6";;
        j171 ) echo "iPad7,11";;
        j172 ) echo "iPad7,12";;
        j317 ) echo "iPad8,1";;
        j317x) echo "iPad8,2";;
        j318 ) echo "iPad8,3";;
        j318x) echo "iPad8,4";;
        j320 ) echo "iPad8,5";;
        j320x) echo "iPad8,6";;
        j321 ) echo "iPad8,7";;
        j321x) echo "iPad8,8";;
        j417 ) echo "iPad8,9";;
        j418 ) echo "iPad8,10";;
        j420 ) echo "iPad8,11";;
        j421 ) echo "iPad8,12";;
        j210 ) echo "iPad11,1";;
        j211 ) echo "iPad11,2";;
        j217 ) echo "iPad11,3";;
        j218 ) echo "iPad11,4";;
        j171a) echo "iPad11,6";;
        j172a) echo "iPad11,7";;
        j181 ) echo "iPad12,1";;
        j182 ) echo "iPad12,2";;
        m68  ) echo "iPhone1,1";;
        n82  ) echo "iPhone1,2";;
        n88  ) echo "iPhone2,1";;
        n90  ) echo "iPhone3,1";;
        n90b ) echo "iPhone3,2";;
        n92  ) echo "iPhone3,3";;
        n94  ) echo "iPhone4,1";;
        n41  ) echo "iPhone5,1";;
        n42  ) echo "iPhone5,2";;
        n48  ) echo "iPhone5,3";;
        n49  ) echo "iPhone5,4";;
        n51  ) echo "iPhone6,1";;
        n53  ) echo "iPhone6,2";;
        n56  ) echo "iPhone7,1";;
        n61  ) echo "iPhone7,2";;
        n71  ) echo "iPhone8,1";;
        n71m ) echo "iPhone8,1";;
        n66  ) echo "iPhone8,2";;
        n66m ) echo "iPhone8,2";;
        n69  ) echo "iPhone8,4";;
        n69u ) echo "iPhone8,4";;
        d10  ) echo "iPhone9,1";;
        d11  ) echo "iPhone9,2";;
        d101 ) echo "iPhone9,3";;
        d111 ) echo "iPhone9,4";;
        d20  ) echo "iPhone10,1";;
        d21  ) echo "iPhone10,2";;
        d22  ) echo "iPhone10,3";;
        d201 ) echo "iPhone10,4";;
        d211 ) echo "iPhone10,5";;
        d221 ) echo "iPhone10,6";;
        d321 ) echo "iPhone11,2";;
        d331 ) echo "iPhone11,4";;
        d331p) echo "iPhone11,6";;
        n841 ) echo "iPhone11,8";;
        n104 ) echo "iPhone12,1";;
        d421 ) echo "iPhone12,3";;
        d431 ) echo "iPhone12,5";;
        d79  ) echo "iPhone12,8";;
        n45  ) echo "iPod1,1";;
        n72  ) echo "iPod2,1";;
        n18  ) echo "iPod3,1";;
        n81  ) echo "iPod4,1";;
        n78  ) echo "iPod5,1";;
        n102 ) echo "iPod7,1";;
        n112 ) echo "iPod9,1";;
    esac
}

device_model_from_type() {
    local device_type="$1"
    case $device_type in
        AppleTV2,1 ) echo "k66";;
        AppleTV3,1 ) echo "j33";;
        AppleTV3,2 ) echo "j33i";;
        AppleTV5,3 ) echo "j42d";;
        iPad1,1  ) echo "k48";;
        iPad2,1  ) echo "k93";;
        iPad2,2  ) echo "k94";;
        iPad2,3  ) echo "k95";;
        iPad2,4  ) echo "k93a";;
        iPad2,5  ) echo "p105";;
        iPad2,6  ) echo "p106";;
        iPad2,7  ) echo "p107";;
        iPad3,1  ) echo "j1";;
        iPad3,2  ) echo "j2";;
        iPad3,3  ) echo "j2a";;
        iPad3,4  ) echo "p101";;
        iPad3,5  ) echo "p102";;
        iPad3,6  ) echo "p103";;
        iPad4,1  ) echo "j71";;
        iPad4,2  ) echo "j72";;
        iPad4,3  ) echo "j73";;
        iPad4,4  ) echo "j85";;
        iPad4,5  ) echo "j86";;
        iPad4,6  ) echo "j87";;
        iPad4,7  ) echo "j85m";;
        iPad4,8  ) echo "j86m";;
        iPad4,9  ) echo "j87m";;
        iPad5,1  ) echo "j96";;
        iPad5,2  ) echo "j97";;
        iPad5,3  ) echo "j81";;
        iPad5,4  ) echo "j82";;
        iPad6,3  ) echo "j127";;
        iPad6,4  ) echo "j128";;
        iPad6,7  ) echo "j98a";;
        iPad6,8  ) echo "j99a";;
        #iPad6,11 ) device_model="j71s";;
        #iPad6,12 ) device_model="j72s";;
        iPad7,1  ) echo "j120";;
        iPad7,2  ) echo "j121";;
        iPad7,3  ) echo "j207";;
        iPad7,4  ) echo "j208";;
        iPad7,5  ) echo "j71b";;
        iPad7,6  ) echo "j72b";;
        iPad7,11 ) echo "j171";;
        iPad7,12 ) echo "j172";;
        iPad8,1  ) echo "j317";;
        iPad8,2  ) echo "j317x";;
        iPad8,3  ) echo "j318";;
        iPad8,4  ) echo "j318x";;
        iPad8,5  ) echo "j320";;
        iPad8,6  ) echo "j320x";;
        iPad8,7  ) echo "j321";;
        iPad8,8  ) echo "j321x";;
        iPad8,9  ) echo "j417";;
        iPad8,10 ) echo "j418";;
        iPad8,11 ) echo "j420";;
        iPad8,12 ) echo "j421";;
        iPad11,1 ) echo "j210";;
        iPad11,2 ) echo "j211";;
        iPad11,3 ) echo "j217";;
        iPad11,4 ) echo "j218";;
        iPad11,6 ) echo "j171a";;
        iPad11,7 ) echo "j172a";;
        iPad12,1 ) echo "j181";;
        iPad12,2 ) echo "j182";;
        iPhone1,1) echo "m68";;
        iPhone1,2) echo "n82";;
        iPhone2,1) echo "n88";;
        iPhone3,1) echo "n90";;
        iPhone3,2) echo "n90b";;
        iPhone3,3) echo "n92";;
        iPhone4,1) echo "n94";;
        iPhone5,1) echo "n41";;
        iPhone5,2) echo "n42";;
        iPhone5,3) echo "n48";;
        iPhone5,4) echo "n49";;
        iPhone6,1) echo "n51";;
        iPhone6,2) echo "n53";;
        iPhone7,1) echo "n56";;
        iPhone7,2) echo "n61";;
        #iPhone8,1) device_model="n71";;
        #iPhone8,2) device_model="n66";;
        #iPhone8,4) device_model="n69";;
        iPhone9,1) echo "d10";;
        iPhone9,2) echo "d11";;
        iPhone9,3) echo "d101";;
        iPhone9,4) echo "d111";;
        iPhone10,1) echo "d20";;
        iPhone10,2) echo "d21";;
        iPhone10,3) echo "d22";;
        iPhone10,4) echo "d201";;
        iPhone10,5) echo "d211";;
        iPhone10,6) echo "d221";;
        iPhone11,2) echo "d321";;
        iPhone11,4) echo "d331";;
        iPhone11,6) echo "d331p";;
        iPhone11,8) echo "n841";;
        iPhone12,1) echo "n104";;
        iPhone12,3) echo "d421";;
        iPhone12,5) echo "d431";;
        iPhone12,8) echo "d79";;
        iPod1,1 ) echo "n45";;
        iPod2,1 ) echo "n72";;
        iPod3,1 ) echo "n18";;
        iPod4,1 ) echo "n81";;
        iPod5,1 ) echo "n78";;
        iPod7,1 ) echo "n102";;
        iPod9,1 ) echo "n112";;
    esac
}

device_get_connected_udids() {
    "$dir/idevice_id" -l 2>/dev/null | while IFS= read -r udid; do
        [[ -n $udid ]] && echo "$udid"
    done
}

device_get_normal_candidates() {
    local udid info type ecid model
    while IFS= read -r udid; do
        [[ -n $udid ]] || continue
        info="$($ideviceinfo --udid "$udid" -s 2>/dev/null)"
        [[ -z $info ]] && info="$($ideviceinfo --udid "$udid" 2>/dev/null)"
        [[ -n $info ]] || continue
        type="$(echo "$info" | awk '/^ProductType/ {print $2; exit}')"
        ecid="$(echo "$info" | awk '/^UniqueChipID/ {print $2; exit}')"
        model="$(echo "$info" | awk '/^HardwareModel/ {print $2; exit}')"
        [[ -z $type ]] && type="$(device_type_from_model "$model")"
        [[ -z $model ]] && model="$(device_model_from_type "$type")"
        echo "${type:-Unknown}|Normal|$ecid|$udid|$model"
    done < <(device_get_connected_udids)
}

device_get_recovery_candidates() {
    local type mode ecid model display_name mode_lower
    while IFS='|' read -r type mode ecid model display_name; do
        [[ -n $mode ]] || continue
        mode_lower="$(echo "$mode" | tr '[:upper:]' '[:lower:]')"
        case $mode_lower in
            normal   ) mode="Normal";;
            recovery ) mode="Recovery";;
            dfu      ) mode="DFU";;
            wtf      ) mode="WTF";;
            restore  ) mode="Restore";;
            ""       ) mode="Unknown";;
        esac
        [[ -z $type ]] && type="$(device_type_from_model "$model")"
        [[ -z $type ]] && type="$model"
        [[ -z $type ]] && type="$display_name"
        [[ -z $type ]] && type="Unknown"
        echo "${type}|${mode}|${ecid}||${model}"
    done < <("$dir/irecoverycheck" 2>/dev/null | $jq -r '.[]? | select((.status // "connected") == "connected") | [(.product_type // ""), (.mode // ""), ((.ecid // "") | tostring), (.hardware_model // ""), (.display_name // "")] | join("|")' 2>/dev/null)
}

device_get_candidates() {
    device_get_normal_candidates
    device_get_recovery_candidates
}

device_select_target() {
    local candidates=()
    local labels=()
    local candidate
    local c_type c_mode c_ecid c_udid c_model
    local idx=0

    log "Checking for devices..."
    while IFS= read -r candidate; do
        [[ -n $candidate ]] && candidates+=("$candidate")
    done < <(device_get_candidates)
    (( ${#candidates[@]} == 0 )) && return

    for candidate in "${candidates[@]}"; do
        IFS='|' read -r c_type c_mode c_ecid c_udid c_model <<< "$candidate"
        labels+=("${c_type:-Unknown} | ${c_mode:-Unknown} | ${c_ecid:-Unknown}")
    done

    if (( ${#candidates[@]} > 1 )); then
        log "Multiple devices detected."
        print "* Multiple devices detected. Please select the device to use."
        input "Select a device:"
        select_option "${labels[@]}"
        idx=$?
        device_multiple=1
    fi

    IFS='|' read -r c_type c_mode c_ecid c_udid c_model <<< "${candidates[$idx]}"
    log "Selected device: ${labels[$idx]}"
    device_type="$c_type"
    device_ecid="$c_ecid"
    device_udid="$c_udid"
    device_selected_mode="$c_mode"
    if [[ $c_mode == "WTF" && -z $c_ecid && -z $c_udid ]]; then
        device_selected_wtf=1
    fi
}

device_get_udid_from_ecid() {
    local ecid="$1"
    local udid
    local chip_id
    [[ -n $ecid ]] || return 1

    while IFS= read -r udid; do
        [[ -n $udid ]] || continue
        chip_id="$($ideviceinfo --udid "$udid" -s -k UniqueChipID 2>/dev/null)"
        [[ -z $chip_id ]] && chip_id="$($ideviceinfo --udid "$udid" -k UniqueChipID 2>/dev/null)"
        if [[ $chip_id == "$ecid" ]]; then
            echo "$udid"
            return 0
        fi
    done < <(device_get_connected_udids)
    return 1
}

device_get_paired_info() {
    local idi_output="$($ideviceinfo $(device_udid_arg))"
    device_model="$(echo "$idi_output" | awk '/^HardwareModel/ {print $2}')"
    device_model="$(echo $device_model | tr '[:upper:]' '[:lower:]')"
    device_model="${device_model%ap}" # remove "ap" from the end
    device_serial="$(echo "$idi_output" | awk '/^SerialNumber/ {print $2}' | cut -c 3- | cut -c -3)"
    device_unactivated=$(echo "$idi_output" | awk '/^ActivationState/ {print $2}' | grep -c "Unactivated")
    device_imei=$(echo "$idi_output" | awk '/^InternationalMobileEquipmentIdentity/ {print $2}')
}

device_manufacturing() {
    if (( device_proc > 10 )) || [[ $device_proc != 1 && $device_argmode == "none" ]]; then
        return
    fi
    if [[ $device_type == "iPhone2,1" && $device_mode != "DFU" ]]; then
        local week=$(echo "$device_serial" | cut -c 2-)
        local year=$(echo "$device_serial" | cut -c 1)
        year=$((year+2010))
        [[ $year == 2019 ]] && year=2009
        if [[ $year != 2009 ]] || (( week >= 46 )); then
            device_newbr=1
        elif [[ $year == 2009 ]] && (( week >= 40 )); then
            device_newbr=2 # gray area
        else
            device_newbr=0
        fi
    elif [[ $device_type == "iPod2,1" && $device_mode == "Recovery" ]]; then
        device_newbr=2
        print "* Cannot check $device_name bootrom model in Recovery mode. Enter DFU mode to get bootrom model"
        return
    elif [[ $device_type != "iPhone2,1" && $device_type != "iPod2,1" ]]; then
        if [[ $device_type == "DFU" ]]; then
            print "* Cannot check for manufacturing date in DFU mode"
            return
        fi
        local fourth="${device_serial:1:1}"
        local year_half
        case $fourth in
            C ) year_half="1st half 2010";;
            D ) year_half="2nd half 2010";;
            F ) year_half="1st half 2011";;
            G ) year_half="2nd half 2011";;
            H ) year_half="1st half 2012";;
            J ) year_half="2nd half 2012";;
            K ) year_half="1st half 2013";;
            L ) year_half="2nd half 2013";;
            M ) year_half="1st half 2014";;
            N ) year_half="2nd half 2014";;
            P ) year_half="1st half 2015";;
            Q ) year_half="2nd half 2015";;
            R ) year_half="1st half 2016";;
            S ) year_half="2nd half 2016";;
            T ) year_half="1st half 2017";;
            V ) year_half="2nd half 2017";;
            W ) year_half="1st half 2018";;
            X ) year_half="2nd half 2018";;
            Y ) year_half="1st half 2019";;
            Z ) year_half="2nd half 2019";;
        esac
        if [[ -n $year_half ]]; then
            print "* Manufactured in $year_half"
        elif [[ $device_mode == "Normal" ]] && (( device_proc >= 5 )); then
            print "* Select Pair Device to get more device information"
            if [[ -n $device_use_bb && $device_9900candidate == 1 ]]; then
                print "* This will also check if your device is affected by the 9900 IMEI activation issue"
            fi
        fi
    fi
    case $device_newbr in
        0 ) print "* This $device_name is an old bootrom model";;
        1 ) print "* This $device_name is a new bootrom model";;
        2 ) print "* This $device_name bootrom model cannot be determined. Enter DFU mode to get bootrom model";;
    esac
    if [[ $device_type == "iPhone2,1" && $device_mode == "DFU" ]]; then
        print "* Cannot check for manufacturing date in DFU mode"
    elif [[ $device_type == "iPhone2,1" ]]; then
        print "* Manufactured in Week $week - $year"
    fi
}

device_s5l8900xall() {
    local wtf_sha="cb96954185a91712c47f20adb519db45a318c30f"
    local wtf_saved="../saved/WTF.s5l8900xall.RELEASE.dfu"
    local wtf_patched="$wtf_saved.patched"
    local wtf_patch="../resources/patch/WTF.s5l8900xall.RELEASE.patch"
    local wtf_sha_local="$($sha1sum "$wtf_saved" 2>/dev/null | awk '{print $1}')"
    mkdir -p ../saved
    if [[ $wtf_sha_local != "$wtf_sha" ]]; then
        download_with_pzb "http://appldnld.apple.com/iPhone/061-7481.20100202.4orot/iPhone1,1_3.1.3_7E18_Restore.ipsw" "Firmware/dfu/WTF.s5l8900xall.RELEASE.dfu" WTF.s5l8900xall.RELEASE.dfu $wtf_sha
        rm -f "$wtf_saved"
        mv WTF.s5l8900xall.RELEASE.dfu $wtf_saved
    fi
    rm -f "$wtf_patched"
    log "Patching WTF.s5l8900xall"
    $bspatch $wtf_saved $wtf_patched $wtf_patch
    log "Sending patched WTF.s5l8900xall (Pwnage 2.0)"
    $irecovery -f "$wtf_patched"
    if [[ $platform == "macos" ]]; then
        print "* If your device is unable to be detected in DFU mode, try switching to a USB-C to USB-A dongle instead of USB-C dock/hub. (for S5L8900 devices only)"
    fi
    device_find_mode DFU
    local idi_output="$($irecovery $(device_ecid_arg) -q)"
    device_srtg="$(echo "$idi_output" | awk '/^SRTG/ {print $2}')"
    log "SRTG: $device_srtg"
    if [[ $device_srtg == "iBoot-636.66.3x" ]]; then
        device_argmode=
        device_type=$(echo "$idi_output" | awk '/^PRODUCT/ {print $2}')
        device_model=$(echo "$idi_output" | awk '/^MODEL/ {print $2}')
        device_model="${device_model%??}"
        device_get_name
        device_pwnd="Pwnage 2.0"
    fi
}

device_get_info() {
    : '
    usage: device_get_info (no arguments)
    sets the variables: device_mode, device_type, device_ecid, device_vers, device_udid, device_model, device_fw_dir,
    device_use_vers, device_use_build, device_use_bb, device_use_bb_sha1, device_latest_vers, device_latest_build,
    device_latest_bb, device_latest_bb_sha1, device_proc
    '
    local idi_output
    local idi_output2

    if [[ ! -s $ideviceinfo ]]; then
        error "ideviceinfo not found. Make sure to update the script and/or check your Internet connection."
    fi
    if [[ $device_argmode != "none" && -n $device_ecid && -z $device_udid ]]; then
        local matched_udid="$(device_get_udid_from_ecid "$device_ecid")"
        [[ -n $matched_udid ]] && device_udid="$matched_udid"
    fi
    if [[ $device_argmode != "none" && $device_argmode != "entry" &&
          $main_argmode != "device_enter_ramdisk_menu" &&
          -z $device_ecid && -z $device_udid && -z $device_selected_mode ]]; then
        device_select_target
        if [[ -n $device_selected_mode && -z $device_ecid && -z $device_udid ]]; then
            device_mode="$device_selected_mode"
        fi
    fi
    if [[ $device_argmode == "none" ]]; then
        log "No device mode is enabled."
        device_mode="none"
        device_vers="Unknown"
    elif [[ $main_argmode == "device_enter_ramdisk_menu" ]]; then
        log "sshrd-menu flag detected, assuming device is in SSH ramdisk mode"
        device_mode="Normal"
    elif [[ -z $device_mode && ( -z $device_ecid || -n $device_udid ) ]]; then
        log "Finding device in Normal mode..."
        if [[ $platform == "linux" ]]; then
            print "* If it gets stuck here, try to restart your PC"
            if [[ $othertmp != 0 ]]; then
                print "* If it fails to detect devices, try to delete all \"tmp\" folders in your Legacy iOS Kit folder"
            fi
        fi
        idi_output="$($ideviceinfo $(device_udid_arg) -s)"
        if [[ $? == 0 ]]; then
            device_mode="Normal"
        else
            idi_output2="$($ideviceinfo $(device_udid_arg))"
            if [[ $? == 0 ]]; then
                device_mode="Normal"
                idi_output="$idi_output2"
            fi
        fi
    elif [[ $device_selected_wtf != 1 ]]; then
        log "No Normal mode device found with ECID $device_ecid, checking Recovery/DFU mode..."
    fi

    if [[ -z $device_mode && ( -z $device_udid || -n $device_ecid ) ]]; then
        log "Finding device in Recovery/DFU mode..."
        device_mode="$($irecovery $(device_ecid_arg) -q | awk '/^MODE:/ {print $2}')"
    fi

    if [[ $device_mode == "Recovery" && $device_pwnrec == 1 ]]; then
        device_mode="DFU"
    fi

    if [[ -z $device_mode ]]; then
        local error_msg=$'* Make sure to trust this computer by selecting "Trust" at the pop-up.'
        if [[ $platform == "macos" ]]; then
            error_msg+=$'\n* Make sure to have the initial setup dependencies installed before retrying.'
            error_msg+=$'\n* Double-check if the device is being detected by iTunes/Finder.'
        else
            error_msg+=$'\n* If your device in normal mode is not being detected, this is likely a usbmuxd issue.'
            error_msg+=$'\n* You may also try again in a live USB.'
        fi
        if [[ -n $device_udid && -z $device_ecid ]]; then
            error_msg+=$'\n* A device with UDID '"$device_udid"' was not found in Normal mode.'
            error_msg+=$'\n* If the device is in Recovery/DFU mode, specify its ECID with --ecid=<ecid> instead.'
        fi
        error_msg+=$'\n* Try restarting your PC/Mac as well as using different USB ports/cables.'
        error_msg+=$'\n* For more details, read the "Troubleshooting" wiki page in GitHub.\n* Troubleshooting link: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Troubleshooting'
        error "No device found! Please connect the iOS device to proceed." "$error_msg"
    fi

    if [[ $device_selected_wtf == 1 && $device_multiple == 1 ]] ||
       { [[ $device_multiple == 1 ]] && [[ $device_type == iPhone1,* || $device_type == iPod1,1 ]]; }; then
        warn "Unplug all other iOS devices before continuing."
        print "* S5L8900 devices cannot be reliably pinned by ECID, so only the target device should remain connected."
        pause
    fi

    log "Getting device info..."
    case $device_mode in
        "WTF" | "DFU" | "Recovery" )
            if [[ $device_selected_wtf == 1 ]]; then
                device_entry_s5l8900
            else
                if [[ -n $device_argmode ]]; then
                    device_entry
                else
                    idi_output="$($irecovery $(device_ecid_arg) -q)"
                    device_type=$(echo "$idi_output" | awk '/^PRODUCT/ {print $2}')
                    device_ecid=$(printf "%d" "$(echo "$idi_output" | awk '/^ECID/ {print $2}')") # converts hex ecid to dec
                fi
                [[ -z $idi_output ]] && idi_output="$($irecovery $(device_ecid_arg) -q)"
                device_model=$(echo "$idi_output" | awk '/^MODEL/ {print $2}')
                if [[ $device_mode != "DFU" && $device_argmode != "entry" && $device_model == "m68ap" ]]; then
                    device_entry_s5l8900
                fi
            fi
            if [[ $device_mode == "Recovery" ]]; then
                device_vers=$(echo "/exit" | $irecovery $(device_ecid_arg) -s | grep -a "iBoot-" | awk '{print $3}')
            fi
            if [[ -z $device_vers ]]; then
                device_vers="Unknown"
                if [[ $device_mode == "Recovery" ]]; then
                    device_vers+=". Re-enter recovery mode to get iBoot version"
                fi
            fi
            device_serial="$(echo "$idi_output" | awk '/^SRNM/ {print $2}' | cut -c 3- | cut -c -3)"
            device_get_name
            print "* Device: $device_name (${device_type} - ${device_model}) in $device_mode mode"
            print "* iOS Version: $device_vers"
            print "* ECID: $device_ecid"
            case $device_type in
                iPhone2,1 | iPod2,1 ) device_manufacturing;;
            esac
            if [[ $device_type == "iPod2,1" && $device_newbr != 2 ]]; then
                device_newbr="$(echo "$idi_output" | grep -c '240.5.1')"
            elif [[ $device_type == "iPhone2,1" ]]; then
                device_newbr="$(echo "$idi_output" | grep -c '359.3.2')"
            fi
            device_pwnd="$(echo "$idi_output" | awk '/^PWND/ {print $2}')"
            device_srtg="$(echo "$idi_output" | awk '/^SRTG/ {print $2}')"
        ;;

        "Normal" )
            if [[ -n $device_argmode ]]; then
                device_entry
            elif [[ -z $device_type ]]; then
                [[ -z $idi_output2 ]] && idi_output2="$($ideviceinfo $(device_udid_arg))"
                device_type=$(echo "$idi_output" | awk '/^ProductType/ {print $2}')
                [[ -z $device_type ]] && device_type=$(echo "$idi_output2" | awk '/^ProductType/ {print $2}')
            fi
            if [[ $main_argmode != "device_enter_ramdisk_menu" ]]; then
                [[ -z $idi_output2 ]] && idi_output2="$($ideviceinfo $(device_udid_arg))"
                local queried_ecid="$(echo "$idi_output" | awk '/^UniqueChipID/ {print $2}')"
                [[ -z $queried_ecid ]] && queried_ecid="$(echo "$idi_output2" | awk '/^UniqueChipID/ {print $2}')"
                [[ -n $queried_ecid ]] && device_ecid="$queried_ecid"
                device_model=$(echo "$idi_output" | awk '/^HardwareModel/ {print $2}')
                [[ -z $device_model ]] && device_model=$(echo "$idi_output2" | awk '/^HardwareModel/ {print $2}')
                device_vers=$(echo "$idi_output" | awk '/^ProductVersion/ {print $2}')
                [[ -z $device_vers ]] && device_vers=$(echo "$idi_output2" | awk '/^ProductVersion/ {print $2}')
                device_vers_maj=$(echo "$device_vers" | cut -d. -f1)
                device_vers_min=$(echo "$device_vers" | cut -d. -f2)
                device_build=$(echo "$idi_output" | awk '/^BuildVersion/ {print $2}')
                [[ -z $device_build ]] && device_build=$(echo "$idi_output2" | awk '/^BuildVersion/ {print $2}')
                local queried_udid="$(echo "$idi_output" | awk '/^UniqueDeviceID/ {print $2}')"
                [[ -z $queried_udid ]] && queried_udid="$(echo "$idi_output2" | awk '/^UniqueDeviceID/ {print $2}')"
                [[ -n $queried_udid ]] && device_udid="$queried_udid"
                if [[ $device_type == "iPod2,1" ]]; then
                    device_newbr="$(echo "$idi_output2" | awk '/^ModelNumber/ {print $2}' | grep -c 'C')"
                fi
                device_firmwareversion="$(echo "$idi_output2" | awk '/^FirmwareVersion/ {print $2}')"
                # i'd like to force pair for all it but would prob get annoying quick especially on linux
                device_get_paired_info
                device_protocol=$(echo "$idi_output" | awk '/^ProtocolVersion/ {print $2}')
                if [[ $device_protocol == 1 && -z $device_type ]]; then
                    device_entry_s5l8900
                fi
            fi
        ;;
    esac

    if [[ $device_argmode == "none" ]]; then
        device_entry
    fi

    device_model="$(echo $device_model | tr '[:upper:]' '[:lower:]')"
    device_model="${device_model%ap}" # remove "ap" from the end
    # workaround for https://github.com/LukeZGD/Legacy-iOS-Kit/issues/932, hopefully this is the only case where this is needed
    if [[ $device_type == "iPad2,1" ]]; then
        device_model="k93"
    fi
    # device_model fallback/failsafe (this will be up to checkm8/a12/a13 devices only)
    local mapped_type="$(device_type_from_model "$device_model")"
    [[ -n $mapped_type ]] && device_type="$mapped_type"
    device_type_lower="$(echo "$device_type" | tr '[:upper:]' '[:lower:]')"
    # device_model fallback/failsafe
    local mapped_model="$(device_model_from_type "$device_type")"
    [[ -n $mapped_model ]] && device_model="$mapped_model"

    if [[ $device_mode == "Normal" && -z $device_model ]] &&
       [[ $device_type == "iPhone8,"* || $device_type == "iPad6,1"* ]]; then
        device_pair
        device_get_paired_info
    fi

    device_fw_dir="../saved/firmware/$device_type"
    mkdir -p $device_fw_dir 2>/dev/null
    all_flash="Firmware/all_flash/all_flash.${device_model}ap.production"
    device_use_bb=0
    device_latest_bb=0

    device_proc_32bit=6
    device_proc_checkm8=11
    device_proc_unsupported=14
    # set device_proc (what processor the device has)
    case $device_type in
        iPhone1,* | iPod1,1 )
            device_proc=1;; # S5L8900
        iPad1,1 | iPhone[23],* | iPod[234],1 )
            device_proc=4;; # A4/S5L8720/8920/8922
        iPad2,* | iPad3,[123] | iPhone4,1 | iPod5,1 )
            device_proc=5;; # A5
        iPad3,* | iPhone5,* )
            device_proc=6;; # A6
        iPad4,* | iPhone6,* )
            device_proc=7;; # A7
        iPad5,* | iPhone7,* | iPod7,1 )
            device_proc=8;; # A8
        iPad6,* | iPhone8,* )
            device_proc=9;; # A9
        iPad7,* | iPhone9,* | iPod9,1 )
            device_proc=10;; # A10
        iPhone10,* )
            device_proc=11;; # A11
        iPad8,* | iPad11,* | iPhone11,* )
            device_proc=12;; # A12
        iPad12,* | iPhone12,* )
            device_proc=13;; # A13
        iPad* | iPhone* | AppleTV* | Watch* )
            device_proc=$device_proc_unsupported;; # Newer/unsupported devices
    esac
    case $device_type in
        iPad[67],* ) device_checkm8ipad=1;;
    esac
    if [[ $device_proc == 1[23] && $device_type != iPad8,* ]]; then
        device_usbliter8=1
    fi

    # ipod nano
    if [[ $device_firmwareversion == "xboot-n31-0.1" ]]; then
        device_type="iPod"
        device_model="n31"
        device_proc=$device_proc_unsupported
        device_name="iPod nano (7th gen)"
    fi

    device_get_name
    if [[ $device_mode == "Normal" && -z $device_ecid && $main_argmode != "device_enter_ramdisk"* ]]; then
        warn "Unable to detect device type/ECID. Is your device on 2.x or lower?"
        warn "Limited support for iOS versions lower than 3.x. Expect features to not work properly."
        print "* For better support, enter Recovery/DFU mode and/or update your device to iOS 3.x or newer."
        if [[ $device_proc == 1 && -z $device_vers ]]; then
            print "* For iOS 1.x support, use Antares and PXLInstaller:"
            print "  - https://ios.cfw.guide/installing-antares"
            print "  - https://ios.cfw.guide/installing-antares/using-pxlinstaller.html"
        fi
        pause
        [[ -z $device_vers_maj ]] && device_vers_maj=1
    fi
    if [[ -z $device_name || -z $device_proc ]]; then
        error "Unrecognized device $device_type. Enter the device type properly."
    fi
    if (( device_proc >= device_proc_unsupported )) && [[ $device_type != AppleTV[23]* ]]; then
        print "* Device: $device_name (${device_type} - ${device_model}ap) in $device_mode mode"
        print "* iOS Version: $device_vers"
        print "* ECID: $device_ecid"
        echo
        warn "This device is mostly not supported by Legacy iOS Kit."
        print "* You may still continue but options will be limited to sideloading and other basic features."
        pause
    fi

    if [[ $device_proc == 1 && $device_mode == "DFU" ]]; then
        log "SRTG: $device_srtg"
        if [[ $device_srtg == "iBoot-636.66.3x" ]]; then
            device_pwnd="Pwnage 2.0"
        else
            log "S5L8900 detected in DFU mode. WTF mode is required."
            print "* Force restart your device, then re-enter WTF mode by doing the DFU mode procedure."
            warn "It is recommended to re-enter WTF mode as continuing in DFU may cause unexpected issues."
            pause
        fi
    fi

    # set device_use_vers, device_use_build (where to get the baseband and manifest from for ota/other)
    # for a7/a8 other restores 11.3+, device_latest_vers and device_latest_build are used
    # these latest versions are not expected to change anymore (maybe except for 18.x)
    case $device_type in
        iPhone1,1 | iPod1,1 )
            device_use_vers="3.1.3"
            device_use_build="7E18"
        ;;
        iPhone1,2 | iPod2,1 )
            device_use_vers="4.2.1"
            device_use_build="8C148"
        ;;
        iPad1,1 | iPod3,1 )
            device_use_vers="5.1.1"
            device_use_build="9B206"
        ;;
        iPhone2,1 | iPod4,1 )
            device_use_vers="6.1.6"
            device_use_build="10B500"
        ;;
        iPhone3,[123] )
            device_use_vers="7.1.2"
            device_use_build="11D257"
        ;;
        iPad2,[1245] | iPad3,1 | iPod5,1 )
            device_use_vers="9.3.5"
            device_use_build="13G36"
        ;;
        iPad2,[367] | iPad3,[23] | iPhone4,1 )
            device_use_vers="9.3.6"
            device_use_build="13G37"
        ;;
        iPad3,[456] | iPhone5,[1234] ) # 10.3.4 works for ALL A6(X) devices
            device_use_vers="10.3.4"
            device_use_build="14G61"
        ;;
        iPad4,[12345] | iPhone6,[12] )
            device_use_vers="10.3.3"
            device_use_build="14G60"
        ;;
        AppleTV2,1 )
            device_use_vers="7.1.2"
            device_use_build="11D258"
        ;;
        AppleTV3,[12] )
            device_use_vers="8.4.4"
            device_use_build="12H1006"
        ;;
        AppleTV5,3 )
            device_use_vers="26.6.1"
            device_use_build="23L781"
        ;;
    esac
    case $device_type in
        iPad4,* | iPhone[67],* | iPod7,1 )
            device_latest_vers="12.5.8"
            device_latest_build="16H88"
        ;;
        iPad5,* | iPhone[89],* | iPod9,1 )
            device_latest_vers="15.8.8"
            device_latest_build="19H422"
        ;;
        iPad6,* | iPhone10,* )
            device_latest_vers="16.7.16"
            device_latest_build="20H392"
        ;;
        iPad7,[123456] )
            device_latest_vers="17.7.12"
            device_latest_build="21H472"
        ;;
        iPad7,1[12] | iPhone11,* )
            device_latest_vers="18.7.13"
            device_latest_build="22H401"
        ;;
        iPad8,[12345678] | iPad11,* )
            device_latest_vers="26.7.5"
            device_latest_build="23H250"
        ;;
    esac
    # if latest vers is not set, copy use vers to latest
    if [[ -z $device_latest_vers ]]; then
        device_latest_vers="$device_use_vers"
        device_latest_build="$device_use_build"
    fi
    # if still not set, get from ipsw.me
    if [[ -z $device_latest_vers && $device_name != "iPod nano"* ]]; then
        log "Getting latest iOS version for $device_type"
        download_from_url "https://api.ipsw.me/v4/device/$device_type?type=ipsw" tmp.json
        local latestver="$(cat tmp.json | $jq -j ".firmwares[0]")"
        device_latest_vers="$(echo "$latestver" | $jq -j ".version")"
        device_latest_build="$(echo "$latestver" | $jq -j ".buildid")"
    fi
    # set device_use_bb, device_use_bb_sha1 (what baseband to use for ota/other)
    # for a7/a8 other restores 11.3+, device_latest_bb and device_latest_bb_sha1 are used instead
    case $device_type in
        iPhone4,1 ) # MDM6610
            device_use_bb="Trek-6.7.00.Release.bbfw"
            device_use_bb_sha1="22a35425a3cdf8fa1458b5116cfb199448eecf49"
        ;;
        iPad2,[67] ) # MDM9615 9.3.6 (32bit)
            device_use_bb="Mav5-11.80.00.Release.bbfw"
            device_use_bb_sha1="aa52cf75b82fc686f94772e216008345b6a2a750"
        ;;
        iPhone5,[12] | iPad3,[56] ) # MDM9615 10.3.4 (32bit)
            device_use_bb="Mav5-11.80.00.Release.bbfw"
            device_use_bb_sha1="8951cf09f16029c5c0533e951eb4c06609d0ba7f"
        ;;
        iPad4,[235] | iPhone5,[34] | iPhone6,[12] ) # MDM9615 10.3.3 (5C, 5S, air, mini2)
            device_use_bb="Mav7Mav8-7.60.00.Release.bbfw"
            device_use_bb_sha1="f397724367f6bed459cf8f3d523553c13e8ae12c"
        ;;
        iPad1,1 | iPhone[123],* ) device_use_bb2=1;;
        iPad[23],[23] ) device_use_bb2=2;;
    esac
    case $device_type in
        iPad4,[235689] | iPhone6,[12] ) # MDM9615 12.4-latest
            device_latest_bb="Mav7Mav8-10.80.02.Release.bbfw"
            device_latest_bb_sha1="f5db17f72a78d807a791138cd5ca87d2f5e859f0"
        ;;
    esac
    # if use bb is not set but latest bb is set, copy latest bb to use
    if [[ -z $device_use_bb && -n $device_latest_bb ]]; then
        device_use_bb="$device_latest_bb"
        device_use_bb_sha1="$device_latest_bb_sha1"
    fi
    # disable baseband update if var is set to 1 (manually disabled w/ --disable-bbupdate arg)
    if [[ $device_disable_bbupdate == 1 && $device_use_bb != 0 ]] && (( device_proc <= device_proc_32bit )); then
        device_disable_bbupdate="$device_type"
    fi
    # activation issue stuff
    case $device_type in
        iPhone4,1 | iPhone5,2 | iPad2,7 | iPad3,[26] ) device_9900candidate=1;;
        iPhone[123],[12] ) ipsw_canhacktivate=1;;
    esac
    # enable activation records flag if device is a5(x)/a6(x), normal mode, and activated
    if [[ $ipsw_cli_actrec == 1 ]]; then
        :
    elif [[ $device_proc == 5 || $device_proc == 6 ]] &&
       [[ $device_9900candidate == 1 && $device_mode == "Normal" && $device_unactivated != 1 ]]; then
        ipsw_actrec=1
        device_auto_actrec=1
    elif [[ -s ../saved/$device_type/activation-$device_ecid.tar ]] && (( device_proc <= device_proc_32bit )); then
        ipsw_actrec=1
        device_auto_actrec=2
    elif [[ $device_activationissue == 1 && $device_mode == "Normal" && $device_unactivated != 1 ]]; then
        ipsw_actrec=1
        device_auto_actrec=3
    fi

    if [[ $device_argmode == "none" ]]; then
        device_mode="none"
        device_vers="Unknown"
    fi

    # powdersn0w device and base version support
    case $device_type in
        iPhone[345],* | iPad1,1 | iPad[23],* | iPod[35],1 ) device_can_powder=1;;
    esac
    check_vers="7"
    case $device_type in
        iPad3,[123] | iPhone4,1 ) check_vers="7.1";;
    esac
    base_vers="$check_vers.x"
    if [[ $device_proc == 4 ]]; then
        check_vers="$device_latest_vers"
        base_vers="$device_latest_vers"
    fi

    # dra v6 support
    case $device_type in
        iPad2,[123] | iPhone4,1 | iPod4,1 ) device_can_drav6=1;;
    esac
}

device_find_mode() {
    # usage: device_find_mode {DFU,Recovery,Restore} {Timeout (default: 24 for linux, 4 for other)}
    # finds device in given mode, and sets the device_mode variable
    local usb
    local timeout=4
    local i=0
    local device_in
    local mode="$1"
    local mode2

    if [[ $mode == "Recovery" ]]; then
        usb=1281
    elif [[ $device_proc == 1 ]]; then
        usb=1222
        if [[ $mode == "DFU" ]]; then
            usb=1227
        fi
    else
        usb=1227
    fi

    if [[ -n $2 ]]; then
        timeout=$2
    elif [[ $platform == "linux" ]]; then
        timeout=24
    fi

    log "Finding device in $mode mode..."
    while (( i < timeout )); do
        if [[ $platform == "linux" ]]; then
            device_in=$(lsusb | grep -c "05ac:$usb")
        fi
        if [[ $mode == "Recovery" && $timeout == 50 ]]; then # find recovery/dfu instead of just recovery, only if timeout is 50
            mode2="$($irecovery $(device_ecid_arg) -q 2>/dev/null | awk '/^MODE:/ {print $2}')"
            if [[ -n $mode2 ]]; then
                device_in=1
                mode="$mode2"
            fi
        elif [[ $platform != "linux" ]]; then
            mode2="$($irecovery $(device_ecid_arg) -q 2>/dev/null | awk '/^MODE:/ {print $2}')"
            if [[ $mode2 == "$mode" ]]; then
                device_in=1
            fi
        fi

        if [[ $device_in == 1 ]]; then
            log "Found device in $mode mode."
            device_mode="$mode"
            break
        fi
        sleep 1
        ((i++))
    done

    if [[ $device_in != 1 ]]; then
        case $timeout in
            [123] ) return 1;;
            * ) error "Failed to find device in $mode mode (Timed out). Please run the script again.";;
        esac
    fi
}

device_sshpass() {
    # ask for device password and use sshpass for scp and ssh
    ssh_user="root"
    if (( device_vers_maj >= 15 )) && [[ $mode != "device_enter_ramdisk" ]]; then
        log "iOS 15+ device detected. Connecting to device SSH as mobile..."
        ssh_user="mobile"
    fi
    local pass="$1"
    if [[ -z $pass ]]; then
        read -s -p "$(input "Enter the SSH $ssh_user password of your iOS device: ")" pass
        echo
    fi
    if [[ -z $pass ]]; then
        log "User did not enter a password. Setting to default: alpine"
        pass="alpine"
    fi
    export SSHPASS="$pass"
    if [[ "$SSHPASS" == *" "* ]]; then
        warn "Your SSH password contains spaces. sshpass will not be used for this session"
        print "* It is recommended to change your password to remove spaces"
    else
        scp="$dir/sshpass -p$SSHPASS "
        ssh="$scp"
    fi
    scp+="$scp2"
    ssh+="$ssh2"
}

device_iproxy() {
    if [[ $device_mode == "none" ]]; then
        return
    fi
    local port=22
    log "Running iproxy for SSH..."
    if [[ -n $2 ]]; then
        port=$2
    fi
    if [[ $1 == "no-logging" && $debug_mode != 1 ]]; then
        "$dir/iproxy" $(device_udid_arg) $ssh_port $port -s 127.0.0.1 >/dev/null &
        iproxy_pid=$!
    else
        "$dir/iproxy" $(device_udid_arg) $ssh_port $port -s 127.0.0.1 &
        iproxy_pid=$!
    fi
    log "iproxy PID: $iproxy_pid"
    sleep 1
}

device_find_all() {
    # find device stuff from palera1n legacy
    local opt
    if [[ $1 == "norec" || $mode == "device_dfuhelper" ]]; then
        return
    fi
    if [[ $platform == "macos" ]]; then
        opt="$(ioreg -p IOUSB -l 2>/dev/null | awk -F'= ' '/idVendor/ {v=$2} /idProduct/ {p=$2; if (v == 1452) printf "%04x\n", p}' | grep '^12')"
    elif [[ $platform == "linux" ]]; then
        opt="$(lsusb | cut -d' ' -f6 | grep '05ac:' | cut -d: -f2)"
    fi
    case $opt in
        1227 ) return 1;; # dfu
        1281 ) return 2;; # recovery
        1222 ) return 3;; # wtf
        12[9a][0123456789abcdef] ) return 4;; # normal
    esac
}

device_dfuhelper() {
    local opt sec top home rec found_dfu use_legacy target_code mode_name arg1
    rec=" recovery mode"
    arg1="$1"

    case $device_type in
        iPhone1,* | iPod1,1 ) :;;
        iPad1,1 | iPad1[12]* ) :;;
        iPhone1* | iPad[81]* ) device_enter_mode Recovery;;
    esac

    if [[ $1 == "norec" || $mode == "device_dfuhelper" ]]; then
        rec=""
    fi

    target_code=1
    mode_name="DFU"
    if [[ $device_proc == 1 ]]; then
        target_code=3
        mode_name="WTF"
    fi

    if [[ $device_mode == "$mode_name" && $mode != "device_dfuhelper" ]]; then
        log "Device is already in $mode_name mode"
        return
    fi

    # steps from https://blog.elcomsoft.com/2022/10/how-to-put-apple-tv-3-2012-2013-apple-tv-hd-2015-and-apple-tv-4k-2017-into-dfu/
    if [[ $device_type == AppleTV[23]* ]]; then
        print "* Do the following steps for entering DFU mode for Apple TV."
        print "1. Make sure the device is connected to power and is turned on"
        print "2. Make sure the device is connected to the computer using a micro-USB cable"
        print "3. Press and hold Down and Menu button until the LED starts flashing very quickly (6 seconds)"
        print "4. Release both buttons"
        print "5. Quickly press and hold Play and Menu button until the LED starts flashing very quickly (6 seconds)"
        print "6. Release both buttons"
        device_find_mode DFU 50
    elif [[ $device_type == "AppleTV5,3" ]]; then
        print "* Do the following steps for entering DFU mode for Apple TV."
        print "1. Make sure the device is connected to power and is turned on"
        print "2. Connect the device to the computer using a USB-C cable"
        print "3. Press and hold the Menu and Play buttons until the LED starts flashing rapidly (6 seconds)"
        print "4. Release both buttons"
        device_find_mode DFU 50
    fi

    print "* DFU Mode Helper - Get ready to enter DFU mode."
    print "* If you already know how to enter DFU mode, you may do so right now before continuing."

    select_yesno "Select Y to continue, N to exit$rec" 1
    if [[ $? != 1 ]]; then
        if [[ -z $1 && $device_mode == "Recovery" ]]; then
            log "Attempting to exit Recovery mode."
            $irecovery $(device_ecid_arg) -n
        fi
        exit
    fi

    # Check whether the device has entered the target mode
    _check_target() {
        local status
        device_find_all "$arg1"
        status=$?
        if [[ $status == $target_code ]]; then
            echo
            log "Found device in $mode_name mode."
            device_mode="$mode_name"
            found_dfu=1
            return 0
        fi
        return 1
    }

    # Countdown with continuous target mode detection
    _step() {
        local count=$1 poll=${2:-1} i
        for (( i=count; i>0; i-- )); do
            echo -n "$i "
            if [[ $poll == 1 ]] && _check_target; then
                echo
                return 0
            fi
            sleep 1
        done

        # Check once more after the final second
        if [[ $poll == 1 ]] && _check_target; then
            echo
            return 0
        fi
        return 1
    }

    while true; do
        found_dfu=0
        use_legacy=0

        print "* Get ready..."
        device_mode="$($irecovery $(device_ecid_arg) -q 2>/dev/null | awk '/^MODE:/ {print $2}')"

        if [[ $device_mode == "$mode_name" && $mode != "device_dfuhelper" ]]; then
            log "Found device in $mode_name mode."
            break
        elif [[ -n $device_mode ]]; then
            for i in {3..1}; do
                echo -n "$i "
                sleep 1
            done
        fi

        case $device_type in
            iPhone1,* | iPod1,1 )
                sec=10

                echo -e "\n$(print "* Hold TOP and HOME buttons.")"
                _step $sec && break

                echo -e "\n$(print "* Release TOP button and keep holding HOME button.")"
                _step 15 && break
                echo
            ;;

            iPad1,1 | iPad1[12]* )
                use_legacy=1
            ;;

            iPhone1* | iPad[81]* )
                top="SIDE"
                [[ $device_type == "iPad"* ]] && top="TOP"
                echo

                if [[ $device_mode == "Recovery" ]]; then
                    print "* Press and hold VOL DOWN and $top buttons."
                    for i in {4..1}; do
                        [[ $i == 2 ]] && $irecovery $(device_ecid_arg) -n
                        echo -n "$i "
                        sleep 1
                    done

                    echo -e "\n$(print "* Release $top button and keep holding VOL DOWN button.")"
                    _step 8 && break
                    echo

                else
                    print "* Press the VOL UP button now."
                    sleep 1
                    print "* Press the VOL DOWN button now."
                    sleep 1

                    print "* Press and hold the $top button."
                    _step 11 && break

                    echo -e "\n$(print "* Press and hold VOL DOWN and $top buttons.")"
                    _step 5 && break

                    echo -e "\n$(print "* Release $top button and keep holding VOL DOWN button.")"
                    _step 8 && break
                    echo
                fi
            ;;

            * )
                use_legacy=1
            ;;
        esac

        if [[ $use_legacy == 1 ]]; then
            top="TOP"
            home="HOME"
            case $device_type in
                iPhone[79],* | iPhone8,[12] ) top="SIDE";;
            esac
            if [[ $device_type == "iPhone9,"* || $device_type == "iPod9,1" ]]; then
                home="VOL DOWN"
            fi

            sec=10
            [[ $device_mode == "Recovery" ]] && sec=8

            echo -e "\n$(print "* Hold $top and $home buttons.")"
            _step $sec && break

            echo -e "\n$(print "* Release $top button and keep holding $home button.")"
            _step 8 && break
            echo
        fi

        # Final target mode verification
        _check_target && break
        device_find_mode "$mode_name" 3 && break

        # Target mode detection failed - prompt retry
        warn "Failed to detect $mode_name mode."
        if (( device_proc <= device_proc_32bit )); then
            print "* If you are having issues with entering $mode_name mode, check if DFU IPSW is an option for you."
            print "* For more details, go to: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Restore-Downgrade"
        fi
        echo

        select_yesno "Failed to detect $mode_name mode. Would you like to retry?" 1
        if [[ $? != 1 ]]; then
            if [[ -z $1 && $device_mode == "Recovery" ]]; then
                log "Attempting to exit Recovery mode."
                $irecovery $(device_ecid_arg) -n
            fi
            break
        fi
    done

    unset -f _check_target _step

    # Return if target mode was detected; otherwise exit after user declines retry
    if [[ $found_dfu == 1 || $device_mode == "$mode_name" ]]; then
        return 0
    fi
    exit
}

device_enter_mode() {
    # usage: device_enter_mode {Recovery, DFU, kDFU, pwnDFU}
    # attempt to enter given mode, and device_find_mode function will then set device_mode variable
    local opt
    case $1 in
        "WTF" )
            if [[ $device_mode == "WTF" ]]; then
                return
            elif [[ $device_mode == "Normal" ]]; then
                device_enter_mode Recovery
            fi
            if [[ $device_mode == "Recovery" ]]; then
                device_dfuhelper norec
            elif [[ $device_mode == "DFU" ]]; then
                log "S5L8900 detected in DFU mode. WTF mode is required."
                print "* Force restart your device, then re-enter WTF mode by doing the DFU mode procedure."
                warn "It is recommended to re-enter WTF mode as continuing in DFU may cause unexpected issues."
                pause
            fi
        ;;

        "Recovery" )
            if [[ $device_mode == "Normal" ]]; then
                device_pair
                if [[ $mode != "enterrecovery" ]]; then
                    print "* The device needs to be in Recovery/DFU mode before proceeding."
                    select_yesno "Send device to recovery mode?" 1
                    if [[ $? != 1 ]]; then
                        log "User selected N, cannot continue. Exiting."
                        exit
                    fi
                fi
                log "Entering recovery mode..."
                print "* If the device does not enter recovery mode automatically, try putting the device in Recovery/DFU mode manually. You may also press Ctrl+C to cancel"
                "$dir/ideviceenterrecovery" "$device_udid" >/dev/null
                device_find_mode Recovery 50
            fi
        ;;

        "DFU" )
            if [[ $device_mode == "Normal" ]]; then
                device_enter_mode Recovery
            elif [[ $device_mode == "WTF" ]]; then
                device_s5l8900xall
                return
            elif [[ $device_mode == "DFU" ]]; then
                return
            fi
            device_dfuhelper
            if [[ $device_proc == 1 ]]; then
                device_s5l8900xall
            fi
        ;;

        "kDFU" )
            local sendfiles=()
            local ip="127.0.0.1"
            local attempt=1
            local attempts=5
            local device_in
            local port
            local check

            if [[ $device_mode != "Normal" ]]; then
                device_enter_mode pwnDFU
                return
            fi

            patch_ibss
            echo "chmod +x /tmp/kloader*" > kloaders
            opt="kloader"
            if (( device_vers_maj <= 5 )); then
                warn "Expect lower success rates entering kDFU mode on iOS 5 and lower."
                attempts=10
                opt="kloader_axi0mX"
                if [[ $device_type == "iPad3,"* ]]; then
                    opt="kloader5"
                fi
            fi
            echo "/tmp/$opt /tmp/pwnediBSS" >> kloaders
            sendfiles+=("../resources/kloader/$opt" "kloaders" "pwnediBSS")

            device_iproxy
            if [[ $device_jailbrokenselected != 1 ]]; then
                device_ssh_message
                print "3. On entering kDFU mode, the device will disconnect."
                print "  - Proceed to unplug and replug the device when prompted."
                print "  - Alternatively, press the TOP or HOME button."
                device_sshpass
            fi

            log "Entering kDFU mode..."
            print "* This may take a while, but should not take longer than a minute."
            log "Sending files to device: ${sendfiles[*]}"
            if [[ $device_vers_maj == 10 ]]; then
                for file in "${sendfiles[@]}"; do
                    cat $file | $ssh -p $ssh_port root@127.0.0.1 "cat > /tmp/$(basename $file)" &>scp.log &
                done
                sleep 3
                cat scp.log
                check="$(cat scp.log | grep -c "Connection reset")"
            else
                $scp -P $ssh_port ${sendfiles[@]} root@127.0.0.1:/tmp
                check=$?
            fi
            if [[ $check == 0 ]]; then
                log "Running kloader"
                $ssh -t -p $ssh_port root@127.0.0.1 "bash /tmp/kloaders"
                if [[ $opt != "kloader_axi0mX" ]]; then
                    print "* Unplug and replug your device now (or press home/power button)"
                fi
            else
                warn "Failed to connect to device via USB SSH."
                if [[ $device_vers_maj == 10 ]]; then
                    print "* Try to re-install both OpenSSH and Dropbear, reboot, re-jailbreak, and try again."
                    error "Failed to connect to device via SSH, cannot continue."
                else
                    print "* Try to re-install OpenSSH, reboot, re-jailbreak if needed, and try again."
                fi
                input "Press Enter/Return to try again with Wi-Fi SSH (or press Ctrl+C to cancel and try again)"
                read -s
                log "Trying again with Wi-Fi SSH..."
                print "* Make sure that your iOS device and PC/Mac are on the same network."
                print "* To get your iOS device's IP Address, go to: Settings -> Wi-Fi/WLAN -> tap the 'i' or '>' next to your network name"
                ip=
                until [[ -n $ip ]]; do
                    read -p "$(input 'Enter the IP Address of your device: ')" ip
                done
                log "Sending files to device: ${sendfiles[*]}"
                $scp ${sendfiles[@]} root@$ip:/tmp
                if [[ $? != 0 ]]; then
                    error "Failed to connect to device via SSH, cannot continue."
                fi
                log "Running kloader"
                $ssh -t root@$ip "bash /tmp/kloaders"
            fi

            if [[ $ip == "127.0.0.1" ]]; then
                port="-p $ssh_port"
            fi
            while (( attempt <= attempts )); do
                log "Finding device in kDFU mode... (Attempt $attempt of $attempts)"
                if [[ $($irecovery $(device_ecid_arg) -q 2>/dev/null | awk '/^MODE:/ {print $2}') == "DFU" ]]; then
                    device_in=1
                fi
                if [[ $device_in == 1 ]]; then
                    log "Found device in kDFU mode."
                    device_mode="DFU"
                    break
                fi
                if [[ $opt != "kloader_axi0mX" ]]; then
                    print "* Unplug and replug your device now (or press home/power button)"
                else
                    print "* Keep the device plugged in"
                    $ssh -t $port root@$ip "bash /tmp/kloaders"
                fi
                ((attempt++))
            done
            if (( attempt > 5 )); then
                error "Failed to find device in kDFU mode. Please run the script again" \
                      "* You may also need to force restart the device before retrying."
            fi
            kill $iproxy_pid
        ;;

        "pwnDFU" )
            local irec_pwned
            local tool_pwned
            local device_proc=$device_proc
            case $device_type in
                AppleTV2,1 ) device_proc=4;;
                AppleTV3,1 ) device_proc=5;;
                AppleTV3,2 ) device_proc=6;; # not actually a6, just a dummy
            esac

            if [[ $device_pwnrec == 1 ]]; then
                warn "Pwned recovery flag detected, skipping pwned DFU check. Proceed with caution"
                return
            elif [[ $device_proc == 1 ]]; then
                device_enter_mode DFU
                return
            fi

            if [[ $device_mode == "DFU" ]]; then
                local idi_output="$($irecovery $(device_ecid_arg) -q)"
                device_pwnd="$(echo "$idi_output" | awk '/^PWND/ {print $2}')"
                device_srtg="$(echo "$idi_output" | awk '/^SRTG/ {print $2}')"
            fi
            if [[ -n $device_pwnd ]]; then
                log "Device seems to be already in pwned DFU mode"
                print "* Pwned: $device_pwnd"
                case $device_proc in
                    [56] ) device_send_unpacked_ibss;;
                    [789] | 1[01] )
                        if [[ $device_pwnd == "gaster" ]]; then
                            log "gaster reset"
                            $gaster reset
                        fi
                    ;;
                esac
                return
            elif [[ $device_mode == "DFU" && $device_srtg != "iBoot"* && $device_type != AppleTV[23]* ]] &&
                 (( device_proc <= device_proc_32bit )); then
                log "No SRTG for device in DFU mode! Already pwned iBSS mode?"
                print "* If your device is not in pwnDFU/kDFU mode, sending iBEC will fail."
                return
            fi

            if [[ $device_pwndfu == 1 ]]; then
                warn "Pwned DFU flag detected, skipping pwned DFU check. Proceed with caution"
                return
            fi

            if [[ $device_proc == 5 || $device_usbliter8 == 1 ]]; then
                local exploit="checkm8-a5"
                local processor="A5(X)"
                local hardware="RP2040/Pi Pico"
                if [[ $device_usbliter8 == 1 ]]; then
                    exploit="usbliter8"
                    processor="A12/A13"
                    hardware="RP2350/Pi Pico 2"
                fi
                if [[ $device_mode != "DFU" ]]; then
                    device_enter_mode DFU
                    log "Device is now in DFU mode. Now put your device in PWNED DFU mode using $exploit."
                fi
                echo
                print "* DFU mode for $processor device - Make sure that your device is in PWNED DFU mode."
                print "* You need to have a compatible $hardware board for $exploit."
                print "* For more details, go to: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/$exploit"
                if [[ $device_proc == 5 ]]; then
                    echo
                    print "* As much as possible, RESTART YOUR DEVICE IN NORMAL MODE AND USE THE JAILBREAK/KDFU METHOD INSTEAD."
                    echo
                fi
                log "After putting your device in PWNED DFU, plug it back in your PC/Mac before pressing Enter/Return."
                pause
                echo
                log "Checking for device"
                device_pwnd="$($irecovery $(device_ecid_arg) -q | awk '/^PWND/ {print $2}')"
                if [[ -n $device_pwnd ]]; then
                    log "Found device in pwned DFU mode."
                    print "* Pwned: $device_pwnd"
                elif [[ $device_usbliter8 == 1 ]]; then
                    error "$processor device is NOT in PWNED DFU mode. Cannot continue."
                else
                    local error_msg=$'* If you have just used checkm8-a5, it may have just failed. Just re-enter DFU and retry.'
                    if [[ $mode != "device_justboot" && $device_target_tethered != 1 ]]; then
                        error_msg+=$'\n\n* As much as possible, RESTART YOUR DEVICE IN NORMAL MODE AND USE THE JAILBREAK/KDFU METHOD INSTEAD.'
                        error_msg+=$'\n* You just need to have OpenSSH installed from Cydia/Melder.'
                        error_msg+=$'\n    - https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Restore-32-bit-Device'
                    fi
                    error_msg+=$'\n* Exit DFU mode first by holding the TOP and HOME buttons for about 10 seconds.'
                    error_msg+=$'\n* For more info about kDFU/pwnDFU, read the "Troubleshooting" wiki page in GitHub'
                    error_msg+=$'\n* Troubleshooting link: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Troubleshooting'
                    error "$processor device is NOT in PWNED DFU mode. Already pwned iBSS mode?" "$error_msg"
                fi
                [[ $device_proc == 5 ]] && device_send_unpacked_ibss
                return
            fi

            device_enter_mode DFU

            if [[ $platform == "linux" ]]; then
                log "CPU: $platform_cpu"
                print "* Include this in your log/screenshot for pwning assistance if needed."
            fi

            log "Placing device to pwnDFU mode using pwnagetool"
            print "* If pwning fails and gets stuck, you can press Ctrl+C to cancel, then re-enter DFU and retry."
            $pwnagetool $(device_ecid_arg) -p
            tool_pwned=$?

            log "Checking for device"
            local idi_output="$($irecovery $(device_ecid_arg) -q)"
            irec_pwned=$(echo "$idi_output" | grep -c "PWND")
            device_pwnd="$(echo "$idi_output" | awk '/^PWND/ {print $2}')"
            # irec_pwned is instances of "PWND" in serial, must be 1
            # tool_pwned is error code of pwning tool, must be 0
            if [[ $irec_pwned != 1 && $tool_pwned != 0 ]]; then
                device_pwnerror
            fi
            if [[ -n $device_pwnd ]]; then
                log "Found device in pwned DFU mode."
                print "* Pwned: $device_pwnd"
                if [[ $device_proc == 6 ]]; then
                    device_send_unpacked_ibss
                fi
            elif [[ $device_proc == 6 ]]; then
                device_srtg="$(echo "$idi_output" | awk '/^SRTG/ {print $2}')"
                if [[ $device_srtg != "iBoot"* ]]; then
                    log "Found device in pwned iBSS mode."
                else
                    device_pwnerror
                fi
            else
                device_pwnerror
            fi
        ;;
    esac
}

device_pwnerror() {
    local error_msg=$'* Exit DFU mode first by holding the TOP and HOME buttons for about 10 seconds.'
    if [[ $platform == "linux" ]]; then
        [[ $platform_cpu == "AMD"* ]] && error_msg+=$'\n\n* Unfortunately, pwning may have low success rates on AMD desktop systems if you have one.'
        if [[ $device_proc == 6 || $device_proc == 7 || $device_type == "AppleTV3,2" ]]; then
            error_msg+=$'\n* Also, success rates for pwning this device are lower on Linux.'
        fi
        error_msg+=$'\n* Pwning using an Intel PC or another Mac or iOS device may be better options if needed.'
        if [[ $device_proc == 6 && $mode != "device_justboot" && $device_target_tethered != 1 ]]; then
            error_msg+=$'\n\n* As much as possible, RESTART YOUR DEVICE IN NORMAL MODE AND USE THE JAILBREAK/KDFU METHOD INSTEAD.'
            error_msg+=$'\n* You just need to have OpenSSH (and Dropbear if on iOS 10) installed from Cydia/Melder/Zebra.'
            error_msg+=$'\n    - https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Restore-32-bit-Device'
        fi
    fi
    error_msg+=$'\n\n* For more details, read the "Troubleshooting" wiki page in GitHub'
    error_msg+=$'\n* Troubleshooting links:
    - https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Troubleshooting
    - https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Pwning-Using-Another-iOS-Device'
    [[ $platform == "linux" ]] && log "CPU: $platform_cpu"
    error "Failed to enter pwnDFU mode. Please run the script again." "$error_msg"
}

device_send_unpacked_ibss() {
    case $device_proc in
        [56] ) :;;
        * ) return;;
    esac
    local tool_pwned
    patch_ibss
    if [[ $device_pwnd == *"wnder" ]]; then
        log "Sending packed iBSS..."
        $pwnagetool $(device_ecid_arg) -l pwnediBSS.dfu
        tool_pwned=$?
    elif [[ $device_proc == 6 && $device_pwnd == "meowing" ]]; then
        log "Sending iBSS..."
        $irecovery $(device_ecid_arg) -f pwnediBSS.dfu
        tool_pwned=$?
    else
        log "Sending unpacked iBSS..."
        $pwnagetool $(device_ecid_arg) -l pwnediBSS
        tool_pwned=$?
    fi
    rm -f pwnediBSS
    if [[ $tool_pwned != 0 ]]; then
        error "Failed to send iBSS. Your device has likely failed to enter PWNED DFU mode." \
              "* You might need to exit DFU and (re-)enter PWNED DFU mode before retrying."
    fi
    sleep 1
    log "Checking for device"
    local idi_output="$($irecovery $(device_ecid_arg) -q 2>&1)"
    device_pwnd="$(echo "$idi_output" | awk '/^PWND/ {print $2}')"
    if [[ -z $device_pwnd && $idi_output != "ERROR"* ]]; then
        log "Device should now be in pwned iBSS mode."
    elif [[ $device_proc == 5 ]]; then
        error "Device failed to enter pwned iBSS mode." \
              "* If you are using Arduino for checkm8-a5, make sure you are using my (LukeZGD) or synackuk fork of checkm8-a5. Do not use a1exdandy checkm8-a5."
    else
        error "Device failed to enter pwned iBSS mode."
    fi
}

ipwndfu_init() {
    local ipwndfu_comm="58effb3826e0b668073317b81aa36074f1a6af74"
    local ipwndfu_sha1="8ebf65d3ab5928aff4557124873922d5f51f986a"
    ipwndfu="ipwndfu_python3"
    if [[ $device_sudoloop == 1 ]]; then
        psudo="$sudo"
    fi
    if [[ $platform == "macos" ]] && (( mac_majver <= 11 )); then
        ipwndfu="ipwndfu"
        ipwndfu_comm="8c83fbb56845228cdf41cd5dc2f442e8cc7d71b8"
        ipwndfu_sha1="f6602dc798ace85709411d7a3c97d07e88f0a3b1"
    fi
    if [[ ! -s ../saved/$ipwndfu/ipwndfu || $(cat ../saved/$ipwndfu/sha1check) != "$ipwndfu_sha1" ]]; then
        rm -rf ../saved/$ipwndfu
        file_download https://github.com/LukeZGD/ipwndfu/archive/$ipwndfu_comm.zip ipwndfu.zip $ipwndfu_sha1
        file_extract ipwndfu.zip
        mv ipwndfu-* ../saved/$ipwndfu
        echo "$ipwndfu_sha1" > ../saved/$ipwndfu/sha1check
    fi
}

kuroutadori_init() {
    local comm="https://sep.lol/files/legacypreviews/v1.0.2/a3ad4e6e525393239b3ac4ad58499f25a336b03b97cba6fba4f3a273c8505653548f2c7ad37fc18b1e69e0fddb5b73a3/kurouta_dori_v1.0.2_75aab959_legacymacosx.tar.gz"
    local sha1="61d3d964d194fd9a2084045c3cd95dc3e7920015"
    kuroutadori="kuroutadori_${platform}"
    if [[ $device_sudoloop == 1 ]]; then
        psudo="$sudo"
        [[ -n $device_ra1n_timeout ]] && psudo+=" RA1N_ABORT_TIMEOUT=$device_ra1n_timeout"
    elif [[ -n $device_ra1n_timeout ]]; then
        psudo="env RA1N_ABORT_TIMEOUT=$device_ra1n_timeout"
    fi
    if [[ $platform == "linux" ]]; then
        kuroutadori+="-${platform_arch}"
        comm="https://sep.lol/files/legacypreviews/v1.0.2/37daa814d98a38640813527be6c82ec1ee0561923b543c2290a0d519e9b2e7f7b73147a26e38d7f8a849fd70e0713125/kurouta_dori_v1.0.2_75aab959_linux-amd64.tar.gz"
        sha1="6d801a59979c64ff73015a8bfc950518dc043525"
        if [[ $platform_arch == "arm64" ]]; then
            comm="https://sep.lol/files/legacypreviews/v1.0.2/e04e9d27bcb8339e2e876ad92cc751b1e679b1ce91d2807b13ff1bc820d97349ee5ce5d1c58e61ec062e1a6b7bc2b726/kurouta_dori_v1.0.2_75aab959_linux-arm64.tar.gz"
            sha1="1dea1e3e5c7ca921ea6f6380ed0261d9c36a0165"
        fi
    fi
    if [[ ! -s ../saved/$kuroutadori/bin/litera1n || $(cat ../saved/$kuroutadori/sha1check) != "$sha1" ]]; then
        rm -rf ../saved/$kuroutadori
        file_download "$comm" kuroutadori.tar.gz $sha1
        mkdir -p ../saved/$kuroutadori
        tar -xvf kuroutadori.tar.gz -C ../saved/$kuroutadori
        echo "$sha1" > ../saved/$kuroutadori/sha1check
    fi
    kuroutadori="$psudo ../saved/$kuroutadori/bin"
}

kuroutadori_litera1n() {
    local tool_pwned
    kuroutadori_init
    print "* If pwning fails, try to rerun the script with --ra1n-timeout=1000000 (or adjust the value as needed)"
    print "* If it gets stuck at \"checkm8 reset/setup stage\", unplug and replug the device."
    print "* If it gets stuck at \"Checkmate?\", press Ctrl+C to cancel, then re-enter DFU and retry."
    for i in {1..3}; do
        log "Running litera1n (attempt $i): $kuroutadori/litera1n $1"
        $kuroutadori/litera1n $1
        tool_pwned=$?
        [[ $tool_pwned == 0 || $tool_pwned == 30 ]] && break
    done
    return $tool_pwned
}

device_alloc8() {
    local tool_pwned=0
    device_enter_mode pwnDFU
    ipwndfu_init

    if [[ ! -s ../saved/n88ap-iBSS-4.3.5.img3 ]]; then
        local ibss_sha="eb90af5310a958e6186f32c1440002962d1f975d"
        log "Downloading iOS 4.3.5 iBSS"
        download_with_pzb "http://appldnld.apple.com/iPhone4/041-1965.20110721.gxUB5/iPhone2,1_4.3.5_8L1_Restore.ipsw" "Firmware/dfu/iBSS.n88ap.RELEASE.dfu" n88ap-iBSS-4.3.5.img3 $ibss_sha
        mv n88ap-iBSS-4.3.5.img3 ../saved/
    fi
    cp ../saved/n88ap-iBSS-4.3.5.img3 ../saved/$ipwndfu/

    pushd ../saved/$ipwndfu/ >/dev/null
    log "Installing alloc8 to device"
    $psudo ./ipwndfu -x
    tool_pwned=$?
    if [[ $device_sudoloop == 1 ]]; then
        $sudo rm -rf __pycache__/ *.pyc libusbfinder/*.pyc usb/*.pyc usb/backend/*.pyc
    fi
    popd >/dev/null

    if [[ $tool_pwned == 0 ]]; then
        log "Done!"
    else
        warn "ipwndfu alloc8 seems to have failed. Just force restart the device, enter DFU, and try again."
        print "* You may also need to force restart the device and re-enter DFU mode before retrying."
        print "* To retry, just go back to: Useful Utilities -> Install alloc8 Exploit"
    fi
}

file_download() {
    # usage: file_download {link} {target location} {sha1}
    local filename="$(basename $2)"
    log "Downloading $filename..."
    download_from_url "$1" "$2"
    if [[ ! -s $2 ]]; then
        error "Downloading $2 failed. Please run the script again"
    fi
    if [[ -z $3 ]]; then
        return
    fi
    local sha1=$($sha1sum $2 | awk '{print $1}')
    if [[ $sha1 != "$3" ]]; then
        error "Verifying $filename failed. The downloaded file may be corrupted or incomplete. Please run the script again" \
              "* SHA1sum mismatch. Expected $3, got $sha1"
    fi
}

python3_init() {
    python_minver=$(python3 -c 'import sys; print(sys.version_info[1])')
    if [[ -z $python_minver ]]; then
        if [[ $platform == "macos" ]]; then
            error_msg=$'* If you get the "python3: command not found" error, download and install Python 3 from the official website.\n'
        fi
        error_msg+='* For more troubleshooting steps, go to the "Python 3 on older macOS" wiki page in GitHub.'
        error_msg+=$'\n* Troubleshooting link: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Python-3-on-older-macOS'
        error "Failed to initialize Python 3." "$error_msg"
    fi
}

device_fw_key_server() {
    local wikiproxy="wikiproxy-go_$platform-$(uname -m)"
    [[ $platform == "macos" ]] && wikiproxy="wikiproxy-go_macos"
    local port=8889
    local current="$(cat ../saved/$wikiproxy-version 2>/dev/null)"
    local latest="0995d66"

    if [[ $current != "$latest" ]]; then
        rm -rf ../saved/wikiproxy-*
    fi

    if [[ ! -s ../saved/$wikiproxy ]]; then
        file_download https://github.com/LukeZGD/wikiproxy-go/releases/download/latest/$wikiproxy.zip $wikiproxy.zip
        file_extract $wikiproxy.zip
        if [[ ! -s main ]]; then
            error "wikiproxy failed to download. Please run the script again"
        fi
        mv main ../saved/$wikiproxy
        echo "$latest" > ../saved/$wikiproxy-version
    fi

    if [[ -n $httpserver_pid ]]; then
        kill $httpserver_pid
    fi

    log "Running wikiproxy..."
    ../saved/$wikiproxy $port &
    httpserver_pid=$!

    log "Waiting for local server"
    while true; do
        if $curl -sS http://127.0.0.1:$port >/dev/null 2>&1; then
            break
        fi

        if ! kill -0 "$httpserver_pid" 2>/dev/null; then
            log "wikiproxy exited before becoming ready"
            wait "$httpserver_pid"
            local check=$?
            log "Error code: $check"
            return $check
        fi

        sleep 1
    done
}

ipsw_bm_identity() {
    # usage: ipsw_bm_identity <BuildManifest.plist>
    # prints the index of the first build identity for this device, 0 if none match (single-device manifests)
    local identity=0
    local class
    while true; do
        class=$($PlistBuddy -c "Print BuildIdentities:$identity:Info:DeviceClass" "$1" 2>/dev/null | tr -d '"')
        if [[ -z $class ]]; then
            identity=0
            break
        fi
        [[ $class == "${device_model}ap" ]] && break
        identity=$((identity + 1))
    done
    echo "$identity"
}

device_fw_key_generate() {
    # usage: device_fw_key_generate <build> <keys_path>
    # A6 iOS 10 images are unencrypted, so a key page only needs the filenames from the BuildManifest
    local build="$1"
    local keys_path="$2"
    local ipsw="$ipsw_path.ipsw"
    local keydir="fwkeys-$build"
    local identity image comp path entries=
    [[ $build == "14"* && $device_proc == 6 && $build == "$device_target_build" && -s $ipsw ]] || return 1

    mkdir -p "$keydir"
    file_extract_from_archive "$ipsw" BuildManifest.plist "$keydir"
    file_extract_from_archive "$ipsw" Restore.plist "$keydir"
    identity=$(ipsw_bm_identity "$keydir/BuildManifest.plist")
    if [[ $($PlistBuddy -c "Print BuildIdentities:$identity:Info:DeviceClass" "$keydir/BuildManifest.plist" 2>/dev/null | tr -d '"') != "${device_model}ap" ]]; then
        rm -rf "$keydir"
        return 1
    fi
    for comp in iBSS iBEC iBoot LLB DeviceTree KernelCache:Kernelcache RestoreRamDisk:RestoreRamdisk OS:RootFS \
                AppleLogo BatteryCharging0 BatteryCharging1 BatteryFull BatteryLow0 BatteryLow1 \
                BatteryPlugin:GlyphPlugin RecoveryMode; do
        image="${comp#*:}"
        path=$($PlistBuddy -c "Print BuildIdentities:$identity:Manifest:${comp%%:*}:Info:Path" "$keydir/BuildManifest.plist" 2>/dev/null | tr -d '"')
        [[ -z $path ]] && continue
        entries+="{\"image\":\"$image\",\"filename\":\"$(basename "$path")\",\"iv\":\"\",\"key\":\"\",\"date\":\"$(date -u +%FT%T)\"},"
    done
    path=$($PlistBuddy -c "Print RestoreRamDisks:Update" "$keydir/Restore.plist" 2>/dev/null | tr -d '"')
    [[ -n $path ]] && entries+="{\"image\":\"UpdateRamdisk\",\"filename\":\"$path\",\"iv\":\"\",\"key\":\"\",\"date\":\"$(date -u +%FT%T)\"},"
    rm -rf "$keydir"
    [[ -z $entries ]] && return 1

    log "Generating firmware key page for unencrypted $device_type-$build"
    mkdir -p "$keys_path"
    echo "{\"identifier\":\"$device_type\",\"buildid\":\"$build\",\"keys\":[${entries%,}]}" > "$keys_path/index.html"
}

device_fw_key_check() {
    # check and download keys for device_target_build, then set the variable device_fw_key (or device_fw_key_base)
    local key
    local build="$device_target_build"
    case $1 in
        base ) build="$device_base_build";;
        temp ) build="$2";;
    esac
    local keys_path="$device_fw_dir/$build"

    # do not continue if ipados/ios 18
    if [[ $build == "22"* ]]; then
        log "iOS 18 detected, skipping firmware key check"
        return
    fi

    log "Checking firmware keys in $keys_path"
    if [[ $(cat "$keys_path/index.html" 2>/dev/null | grep -c "$build") != 1 ]]; then
        rm -f "$keys_path/index.html"
    fi
    grep -Eq '20(2[6-9]|[3-9][0-9])-' "$keys_path/index.html" 2>/dev/null || rm -f "$keys_path/index.html"

    if [[ ! -e "$keys_path/index.html" ]]; then
        device_fw_key_generate "$build" "$keys_path"
    fi
    if [[ ! -e "$keys_path/index.html" ]]; then
        mkdir -p "$keys_path"
        local try=("https://raw.githubusercontent.com/LukeZGD/Legacy-iOS-Kit-Keys/033cbc09511de587e1ea4255e26662be543cbb51/$device_type/$build/index.html"
                   "http://127.0.0.1:8889/firmware/$device_type/$build"
                   "http://127.0.0.1:8888/firmware/$device_type/$build")
        for i in "${try[@]}"; do
            local url="$i"
            # if wikiproxy-go will be used, initialize it
            [[ $url == *"127.0.0.1:8889"* ]] && device_fw_key_server

            log "Getting firmware keys for $device_type-$build: $url"
            download_from_url "$url" index.html
            if [[ $(cat index.html | grep -c "$build") == 1 ]]; then
                break
            fi
            rm -f index.html
        done
        if [[ $(cat index.html | grep -c "$build") != 1 ]]; then
            local error_msg=
            error_msg+='* For more troubleshooting steps, go to the "Running wikiproxy" wiki page in GitHub.'
            error_msg+=$'\n* Troubleshooting link: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/running-wikiproxy'
            error "Failed to download firmware keys." "$error_msg"
        fi
        mv index.html "$keys_path/"
        if [[ -n $httpserver_pid ]]; then
            log "Stopping wikiproxy server"
            kill $httpserver_pid && wait $httpserver_pid
        fi
    fi
    # workaround for some futurerestore/libipatcher issue/feature
    mkdir -p "$device_fw_dir/${device_model}ap/$build/" "$device_fw_dir/$device_type/$build/"
    cp -R "$keys_path"/* "$device_fw_dir/${device_model}ap/$build/"
    cp -R "$keys_path"/* "$device_fw_dir/$device_type/$build/"

    if [[ $1 == "base" ]]; then
        device_fw_key_base="$(cat $keys_path/index.html)"
    elif [[ $1 == "temp" ]]; then
        device_fw_key_temp="$(cat $keys_path/index.html)"
    else
        device_fw_key="$(cat $keys_path/index.html)"
    fi
}

ipsw_get_url() {
    local build_id="$1"
    local device_type="$device_type"
    local device_fw_dir="$device_fw_dir"
    if [[ -n $2 ]]; then
        device_type="$2"
        device_fw_dir="../saved/firmware/$device_type"
    fi
    local version="$3"
    local url="$(cat "$device_fw_dir/$build_id/url" 2>/dev/null)"
    local url_local="$url"
    local ipg_url
    ipsw_url=
    log "Checking URL in $device_fw_dir/$build_id/url"
    if [[ $(echo "$url" | grep -c '<') != 0 || $url != *"$build_id"* ]]; then
        rm -f "$device_fw_dir/$build_id/url"
        url=
    fi
    case $device_type in
        iPod1,1 ) [[ $build_id == "5"* || $build_id == "7"* ]] && ipg_url=1;;
        iPod2,1 ) [[ $build_id == "7"* ]] && ipg_url=1;;
    esac
    if [[ $ipg_url == 1 ]]; then
        if [[ -z $version ]]; then
            download_appledb ios $build_id
            version="$(cat tmp.json | $jq -r ".version")"
        fi
        url="https://invoxiplaygames.uk/ipsw/${device_type}_${version}_${build_id}_Restore.ipsw"
    fi
    if [[ -z $url ]]; then
        log "Getting URL for $device_type-$build_id"
        download_appledb ios $build_id
        url="$(cat tmp.json | $jq -r ".sources[] | select(.type == \"ipsw\" and any(.deviceMap[]; . == \"$device_type\")) | .links[0].url")"
        local url2="$(echo "$url" | tr '[:upper:]' '[:lower:]')"
        local build_id2="$(echo "$build_id" | tr '[:upper:]' '[:lower:]')"
        if [[ $(echo "$url" | grep -c '<') != 0 || $url2 != *"$build_id2"* ]]; then
            if [[ -n $url_local ]]; then
                url="$url_local"
                log "Using saved URL for this IPSW: $url"
                echo "$url" > $device_fw_dir/$build_id/url
                ipsw_url="$url"
                return
            fi
            if [[ $ipsw_isbeta != 1 ]]; then
                error "Unable to get URL for $device_type-$build_id"
            fi
        fi
        mkdir -p $device_fw_dir/$build_id
        echo "$url" > $device_fw_dir/$build_id/url
    fi
    ipsw_url="$url"
}

download_appledb() {
    local query="$1"
    if [[ $query == "ios" ]]; then
        local phone="iOS" # iOS
        local build_id="$2"
        case $build_id in
            [23][0123456789]* | 7B405 | 7B500 ) :;;
            1[AC]* | [2345]* ) phone="iPhone%20Software";; # iPhone Software
            7* ) phone="iPhone%20OS";; # iPhone OS
        esac
        if [[ $device_type == "iPad"* ]]; then
            case $build_id in
                1[789]* | [23]* ) phone="iPadOS";; # iPadOS
            esac
        elif [[ $device_type == "AppleTV"* ]]; then
            case $build_id in
                [89]* | 1[012]* ) phone="Apple%20TV%20Software";;
                * ) phone="tvOS";;
            esac
        fi
        query="ios/${phone};${build_id}"
    fi

    local try=("https://api.appledb.dev/${query}.json"
               "https://raw.githubusercontent.com/littlebyteorg/appledb/gh-pages/${query}.json")
    for request in "${try[@]}"; do
        log "AppleDB request: $request"
        download_from_url "$request" tmp.json
        [[ -s tmp.json ]] && break
    done
    if [[ ! -s tmp.json ]]; then
        error "Failed to get AppleDB request. Please run the script again"
    fi
}

download_comp() {
    # usage: download_comp [build_id] [comp]
    local build_id="$1"
    local comp="$2"
    ipsw_get_url $build_id
    local hwmodel="$device_model"
    case $build_id in
        14[EFG]* )
            case $device_type in
                iPhone5,[12] ) hwmodel="iphone5";;
                iPhone5,[34] ) hwmodel="iphone5b";;
                iPad3,[456]  ) hwmodel="ipad3b";;
            esac
        ;;
        1[234]* ) :;;
        * ) hwmodel+="ap";;
    esac
    download_targetfile="$comp.$hwmodel.RELEASE"
    rm -f "$comp"

    if [[ -s "../saved/$device_type/${comp}_$build_id.dfu" ]]; then
        cp "../saved/$device_type/${comp}_$build_id.dfu" "$comp"
    elif [[ "$(ls ../${device_type}*${build_id}_Restore.ipsw 2>/dev/null)" ]]; then
        log "Extracting $comp from $build_id IPSW..."
        file_extract_from_archive "$(ls ../${device_type}*${build_id}_Restore.ipsw)" "Firmware/dfu/$download_targetfile.dfu"
        mv "$download_targetfile.dfu" $comp
        cp "$comp" "../saved/$device_type/${comp}_$build_id.dfu"
    fi

    if [[ ! -s $comp ]]; then
        download_with_pzb "$ipsw_url" "Firmware/dfu/$download_targetfile.dfu" "$comp"
        cp "$comp" "../saved/$device_type/${comp}_$build_id.dfu"
    fi

    if [[ ! -s $comp ]]; then
        error "Downloading $comp failed. Please run the script again"
    fi
}

img3_decrypt_args() {
    # usage: img3_decrypt_args <file> <iv> <key>
    # A4 img3s are decrypted with the GID key, only for images of the same device
    if [[ $(head -c 4 "$1") == "3gmI" ]]; then
        "$dir/reimagine" "$1" -b >/dev/null 2>&1 || return 0
        [[ $device_type == iPhone3,* || $device_type == iPad1,1 || $device_type == iPod4,1 ]] && echo "--8930-gid" && return
    fi
    [[ -n $2 && -n $3 ]] && echo "-iv $2 -k $3"
}

img3_kernel_repack() {
    # usage: img3_kernel_repack <kernel> <output> <template>
    # -t alone leaves the kernel uncompressed
    "$dir/reimagine" "$1" "$2.raw" -t "$3" && "$dir/reimagine" "$2.raw" "$2" -c
    local ret=$?
    rm -f "$2.raw"
    return $ret
}

patch_ibss() {
    # creates file pwnediBSS to be sent to device
    local build_id
    case $device_proc in
        4 ) build_id="$device_latest_build";;
        * ) build_id="12H321";;
    esac
    if [[ $device_type == AppleTV[23]* ]]; then
        build_id="10B809"
    fi
    download_comp $build_id iBSS
    device_fw_key_check temp $build_id
    local iv=$(echo $device_fw_key_temp | $jq -j '.keys[] | select(.image == "iBSS") | .iv')
    local key=$(echo $device_fw_key_temp | $jq -j '.keys[] | select(.image == "iBSS") | .key')
    log "Decrypting iBSS..."
    "$dir/reimagine" iBSS iBSS.dec $(img3_decrypt_args iBSS $iv $key) -r
    log "Patching iBSS..."
    "$dir/kairos" iBSS.dec pwnediBSS --rsa
    "$dir/reimagine" pwnediBSS pwnediBSS.dfu -t iBSS
    cp -v pwnediBSS pwnediBSS.dfu ../saved/$device_type/
}

patch_ibec() {
    # creates file pwnediBEC to be sent to device for blob dumping
    local build_id
    case $device_proc in
        4 ) build_id="$device_latest_build";;
        * ) build_id="12H321";;
    esac
    download_comp $build_id iBEC
    device_fw_key_check temp $build_id
    local name="iBEC"
    local iv=$(echo $device_fw_key_temp | $jq -j '.keys[] | select(.image == "iBEC") | .iv')
    local key=$(echo $device_fw_key_temp | $jq -j '.keys[] | select(.image == "iBEC") | .key')
    local address="0x80000000"
    if [[ $device_proc == 4 ]]; then
        address="0x40000000"
    fi
    mv iBEC $name.orig
    log "Decrypting iBEC..."
    "$dir/reimagine" $name.orig $name.dec $(img3_decrypt_args $name.orig $iv $key) -r
    log "Patching iBEC..."
    "$dir/kairos" $name.dec $name.patched --rsa --ticket -b "rd=md0 serial=3 amfi=0xff cs_enforcement_disable=1" -c "go" $address
    "$dir/reimagine" $name.patched pwnediBEC.dfu -t $name.orig
    rm $name.dec $name.orig $name.patched
    cp -v pwnediBEC.dfu ../saved/$device_type/
}

ipsw_nojailbreak_message() {
    local hac
    local tohac
    case $device_type in
        iPhone[23],1 ) hac=" (and hacktivate)"; tohac=1;;
    esac
    log "Jailbreak option is not available for this version. You may jailbreak$hac later after the restore"
    print "* To jailbreak after the restore, select \"Jailbreak Device\" in the main menu"
    if [[ $tohac == 1 ]]; then
        print "* To hacktivate, go to \"Useful Utilities -> Hacktivate Device\" after jailbreaking"
    fi
    echo
}

ipsw_preference_menu() {
    local menu_items
    local selected
    local menu_keep_selection=0

    while true; do
        menu_items=()

        if [[ $ipsw_can_toggle_jailbreak == 1 ]]; then
            if [[ $ipsw_jailbreak == 1 ]]; then
                menu_items+=("[x] Jailbreak Option")
            else
                menu_items+=("[ ] Jailbreak Option")
            fi
        fi

        if [[ $ipsw_jailbreak == 1 && $ipsw_can_toggle_hacktivate == 1 ]]; then
            if [[ $ipsw_hacktivate == 1 ]]; then
                menu_items+=("[x] Hacktivate Option")
            else
                menu_items+=("[ ] Hacktivate Option")
            fi
        fi

        if [[ $ipsw_can_toggle_memory == 1 ]]; then
            if [[ $ipsw_memory == 1 ]]; then
                menu_items+=("[x] Memory Option")
            else
                menu_items+=("[ ] Memory Option")
            fi
        fi

        if [[ $ipsw_can_toggle_verbose == 1 ]]; then
            if [[ $ipsw_verbose == 1 ]]; then
                menu_items+=("[x] Verbose Boot")
            else
                menu_items+=("[ ] Verbose Boot")
            fi
        fi

        if [[ $ipsw_jailbreak == 1 ]]; then
            if [[ $ipsw_can_toggle_cydia == 1 ]]; then
                if [[ $ipsw_install_cydia == 1 ]]; then
                    menu_items+=("[x] Install Cydia")
                else
                    menu_items+=("[ ] Install Cydia")
                fi
            fi

            if [[ $ipsw_can_toggle_melder == 1 ]]; then
                if [[ $ipsw_install_melder == 1 ]]; then
                    menu_items+=("[x] Install Melder")
                else
                    menu_items+=("[ ] Install Melder")
                fi
            fi

            if [[ $ipsw_can_toggle_openssh == 1 ]]; then
                if [[ $ipsw_openssh == 1 ]]; then
                    menu_items+=("[x] Install OpenSSH")
                else
                    menu_items+=("[ ] Install OpenSSH")
                fi
            fi
        fi

        if [[ $ipsw_jailbreak == 1 && $ipsw_can_toggle_stashing == 1 && $ipsw_install_cydia == 1 ]]; then
            if [[ $ipsw_stashing == 1 ]]; then
                menu_items+=("[x] Cydia Stashing")
            else
                menu_items+=("[ ] Cydia Stashing")
            fi
        fi

        if [[ $ipsw_can_toggle_actrec == 1 ]]; then
            if [[ $ipsw_actrec == 1 ]]; then
                menu_items+=("[x] Activation Stitching")
            else
                menu_items+=("[ ] Activation Stitching")
            fi
        fi

        if [[ $ipsw_jailbreak == 1 && $ipsw_can_toggle_debs == 1 ]]; then
            menu_items+=("Additional DEB Packages >")
        fi

        if [[ $ipsw_can_toggle_systempartition == 1 ]]; then
            menu_items+=("System Partition Size (+$system_partition_add MB)")
        fi

        menu_items+=("Help / Option Descriptions" "(*) Continue")

        menu_print_info

        print "* Select the options you want to enable or disable."
        print "* If unsure, refer to Help / Option Descriptions or keep the default settings."
        echo

        input "Select an option:"
        select_option "${menu_items[@]}"
        menu_keep_selection=$?
        selected="${menu_items[$menu_keep_selection]}"

        case $selected in
            "[x] Jailbreak Option"      ) ipsw_jailbreak=0;;
            "[ ] Jailbreak Option"      ) ipsw_jailbreak=1;;
            "[x] Hacktivate Option"     ) ipsw_hacktivate=;;
            "[ ] Hacktivate Option"     ) ipsw_hacktivate=1;;
            "[x] Memory Option"         ) ipsw_memory=0;;
            "[ ] Memory Option"         ) ipsw_memory=1;;
            "[x] Verbose Boot"          ) ipsw_verbose=0;;
            "[ ] Verbose Boot"          ) ipsw_verbose=1;;
            "System Partition Size"*    ) ipsw_preference_systempartition;;
            "[x] Cydia Stashing"        ) ipsw_stashing=;;
            "[ ] Cydia Stashing"        ) ipsw_stashing=1;;
            "[x] Install Cydia" )
                if [[ $ipsw_install_melder != 1 ]]; then
                    warn "At least one package manager must be enabled."
                    pause
                else
                    ipsw_install_cydia=0
                fi
            ;;
            "[ ] Install Cydia"  ) ipsw_install_cydia=1;;
            "[x] Install Melder" )
                if [[ $ipsw_install_cydia != 1 ]]; then
                    warn "At least one package manager must be enabled."
                    pause
                else
                    ipsw_install_melder=0
                fi
            ;;
            "[ ] Install Melder" ) ipsw_install_melder=1;;
            "[x] Install OpenSSH"        ) ipsw_openssh=0;;
            "[ ] Install OpenSSH"        ) ipsw_openssh=1;;
            "[x] Activation Stitching"   )
                if [[ $device_imei == "9900"* || $device_activationissue == 1 ]]; then
                    warn "This device has known activation issues. Disabling this option could mean you will be unable to activate after the restore."
                    pause
                fi
                ipsw_actrec=
            ;;
            "[ ] Activation Stitching"   ) ipsw_actrec=1;;
            "Additional DEB Packages >"  ) ipsw_debs_menu;;
            "Help / Option Descriptions" ) ipsw_preference_help;;
            "(*) Continue"               ) break;;
        esac
    done
}

ipsw_preference_apply() {
    # Apply dependent options only when jailbreak is enabled.
    if [[ $ipsw_jailbreak != 1 ]]; then
        ipsw_hacktivate=
        ipsw_stashing=
        ipsw_install_cydia=0
        ipsw_install_melder=0
    fi

    if [[ $ipsw_jailbreak == 1 && $ipsw_install_cydia != 1 && $ipsw_install_melder != 1 ]]; then
        warn "At least one package manager must be enabled. Enabling both Cydia and Melder."
        ipsw_install_cydia=1
        ipsw_install_melder=1
    fi

    # Log the final preferences.
    [[ $ipsw_can_toggle_jailbreak == 1 ]] && {
        [[ $ipsw_jailbreak == 1 ]] && log "Jailbreak option enabled." ||
            log "Jailbreak option disabled by user."
    }

    [[ $ipsw_can_toggle_hacktivate == 1 ]] && {
        [[ $ipsw_hacktivate == 1 ]] && log "Hacktivate option enabled by user." ||
            log "Hacktivate option disabled."
    }

    [[ $ipsw_can_toggle_memory == 1 ]] && {
        [[ $ipsw_memory == 1 ]] && log "Memory option enabled." ||
            log "Memory option disabled by user."
    }

    [[ $ipsw_can_toggle_verbose == 1 ]] && {
        [[ $ipsw_verbose == 1 ]] && log "Verbose boot option enabled." ||
            log "Verbose boot option disabled by user."
    }

    if [[ $ipsw_can_toggle_systempartition == 1 ]]; then
        log "System partition size: +$system_partition_add MB"
    fi

    if [[ $ipsw_install_cydia != 1 && $ipsw_stashing == 1 ]]; then
        warn "Cydia is required for stashing. Disabling stashing."
        ipsw_stashing=
    fi

    [[ $ipsw_can_toggle_stashing == 1 ]] && {
        [[ $ipsw_stashing == 1 ]] && log "Stashing option enabled by user." ||
            log "Stashing disabled."
    }

    [[ $ipsw_install_cydia == 1 ]] && log "Cydia installation enabled." ||
        log "Cydia installation disabled."

    [[ $ipsw_install_melder == 1 ]] && log "Melder installation enabled." ||
        log "Melder installation disabled."

    if [[ $ipsw_jailbreak == 1 ]]; then
        [[ $ipsw_openssh == 1 ]] && log "OpenSSH installation enabled." ||
            log "OpenSSH installation disabled."
    fi

    if [[ $ipsw_install_debs == 1 ]] && ! ipsw_debs_validate; then
        error "Invalid DEB folder: ${ipsw_debs_path:-None}" \
              "* Make sure the folder exists and contains at least one .deb file."
    elif [[ $ipsw_install_debs == 1 ]]; then
        log "Installing additional DEB packages from: $ipsw_debs_path"
    fi

    if [[ $ipsw_hacktivate == 1 && $ipsw_actrec == 1 ]]; then
        log "Activation Records stitching disabled."
        ipsw_actrec=
    fi
}

ipsw_preference_help() {
    menu_print_info

    print " > IPSW Options > Help"
    print

    if [[ $ipsw_can_toggle_jailbreak == 1 ]]; then
        print "Jailbreak Option"
        print "* Recommended setting: Enabled (Y) for jailbreak and Cydia/Melder to be pre-installed."
        print "* Select this option if unsure."
        echo
    fi

    if [[ $ipsw_can_toggle_hacktivate == 1 ]]; then
        print "Hacktivate Option"
        print "* When enabled, your device will be hacktivated on restore."
        print "* Enable this option if you do not have a valid SIM card for activation."
        print "* Disable this option if you have a working SIM card and want cellular services."
        print "* Some devices may experience activation issues without hacktivation."
        echo
    fi

    if [[ $ipsw_can_toggle_memory == 1 ]]; then
        print "Memory Option"
        print "* Uses system RAM during IPSW creation, which can speed up the process."
        print "* Disable this option if your PC/Mac has less than 8 GB of RAM."
        echo
    fi

    if [[ $ipsw_can_toggle_verbose == 1 ]]; then
        print "Verbose Boot"
        print "* When enabled, the device will have verbose boot on restore."
        echo
    fi

    if [[ $ipsw_can_toggle_systempartition == 1 ]]; then
        print "System Partition Size"
        print "* Sets how much additional space (in MB) to add to the system partition when creating the custom IPSW."
        print "* Minimum value: 50 MB. Default value: 500 MB."
        print "* Current value: +$system_partition_add MB"
        echo
    fi

    if [[ $ipsw_can_toggle_stashing == 1 ]]; then
        print "Cydia Stashing"
        print "* When enabled, Cydia will move some components to the data partition on its first run."
        print "* This frees up more space on the system partition for installing tweaks."
        print "* However, this process can be unstable and may lead to issues."
        print "* Not recommended, as the system partition is already expanded by $system_partition_add MB."
        echo
    fi

    if [[ $ipsw_can_toggle_actrec == 1 ]]; then
        print "Activation Stitching"
        print "* When enabled, activation records will be dumped and stitched to the custom IPSW."
        print "* This is required for devices affected by activation issues to retain activation after restore."
        echo
    fi

    print "Install Cydia / Melder"
    print "* Installs the selected package manager(s) into the custom IPSW."
    echo

    if [[ $ipsw_can_toggle_openssh == 1 ]]; then
        print "Install OpenSSH"
        print "* Installs OpenSSH for SSH access to the device."
        echo
    fi

    if [[ $ipsw_can_toggle_debs == 1 ]]; then
        print "Additional DEB Packages"
        print "* Installs additional DEB packages from a selected folder during restore."
        echo
    fi

    pause
}

ipsw_preference_systempartition() {
    local value

    input "System Partition Size"
    print "* Sets how much additional space (in MB) to add to the system partition when creating the custom IPSW."
    print "* Minimum value: 50 MB. Default value: 500 MB."
    print "* Current value: +$system_partition_add MB"
    echo

    while true; do
        read -r -p "$(input "Enter value in MB (minimum 50, leave blank to cancel): ")" value || return
        [[ -z $value ]] && return
        if [[ $value =~ ^[1-9][0-9]*$ ]] && (( value >= 50 )); then
            system_partition_add=$value
            log "System partition size set to: +$system_partition_add MB"
            echo
            return
        fi
        warn "Invalid value: $value. Must be a number of 50 or greater."
    done
}

ipsw_debs_validate() {
    local path="${1-$ipsw_debs_path}"
    local deb

    [[ -n $path && -d $path ]] || return 1
    for deb in "$path"/*.deb; do
        [[ -f $deb ]] && return 0
    done
    return 1
}

tar_root() {
    # usage: tar_root <output tar> <tar args...>; hfsplus untar also applies the owner to folders that already exist
    if [[ $platform == "macos" ]]; then
        tar --uid 0 --gid 0 --uname root --gname wheel -cf "$@"
    else
        tar --owner=root:0 --group=wheel:0 -cf "$@"
    fi
}

ipsw_debs_prepare() {
    [[ $ipsw_install_debs == 1 ]] || return 0

    if ! ipsw_debs_validate; then
        error "Invalid DEB folder: ${ipsw_debs_path:-None}" \
              "* Make sure the folder exists and contains at least one .deb file."
    fi

    log "Adding additional DEB packages from: $ipsw_debs_path"
    local stage="ipsw_debs_stage"
    local dest="$stage/private/var/root/Media/Cydia/AutoInstall"
    local deb
    rm -rf "$stage" ipsw_debs.tar
    mkdir -p "$dest"
    for deb in "$ipsw_debs_path"/*.deb; do
        [[ -f $deb ]] || continue
        cp "$deb" "$dest/" || error "Failed to copy DEB package: $deb"
    done
    tar_root ipsw_debs.tar -C "$stage" ./private || error "Failed to create DEB package archive."
    rm -rf "$stage"
}

dpkg_status_filter() {
    local infile="$1"
    local outfile="$2"
    local remove="$3"

    awk -v remove=" $remove " '
        BEGIN { RS=""; ORS="\n\n" }
        {
            pkg=""
            n=split($0, lines, "\n")
            for (i=1; i<=n; i++) {
                if (lines[i] ~ /^Package: /) {
                    pkg=substr(lines[i], 10)
                    break
                }
            }
            if (pkg != "" && index(remove, " " pkg " ") > 0) next
            print $0
        }
    ' "$infile" > "$outfile"
}

status_prepare() {
    local base="$1"
    local out="$2"
    local remove_patcyh="${3:-0}"
    local include_cydia="${4-$ipsw_install_cydia}"
    local include_melder="${5-$ipsw_install_melder}"
    local lib_layout="${6:-0}"
    local stage="status_stage"
    local dpkg_rel="private/var/lib/dpkg"
    local status_out
    local tmp
    local remove_status=("cydia-lproj" "cydia" "com.koutsie.melder")

    if [[ $lib_layout == 1 ]]; then
        dpkg_rel="private/lib/dpkg"
    fi
    status_out="$stage/$dpkg_rel/status"

    rm -rf "$stage" "$out"
    mkdir -p "$stage/$dpkg_rel"
    tar -xOf "$base" ./private/var/lib/dpkg/status > "$status_out" || \
        error "Failed to extract dpkg status from $base"

    if [[ $remove_patcyh == 1 ]]; then
        remove_status+=("com.saurik.patcyh")
    fi

    tmp="$stage/status.tmp"
    dpkg_status_filter "$status_out" "$tmp" "${remove_status[*]}"
    mv "$tmp" "$status_out"

    if [[ $include_cydia == 1 ]]; then
        cat "$jelbrek/cydia.status" >> "$status_out"
        printf '\n' >> "$status_out"
    fi
    if [[ $include_melder == 1 ]]; then
        cat "$jelbrek/melder.status" >> "$status_out"
        printf '\n' >> "$status_out"
    fi

    chmod 644 "$status_out"
    chmod 755 "$stage" "$stage/private"
    if [[ $lib_layout == 1 ]]; then
        chmod 755 "$stage/private/lib" "$stage/private/lib/dpkg"
    else
        chmod 755 "$stage/private/var" "$stage/private/var/lib" "$stage/private/var/lib/dpkg"
    fi
    if [[ $platform == "macos" ]]; then
        tar --uid 0 --gid 0 --uname root --gname wheel -cf "$out" -C "$stage" ./private
    else
        tar --owner=root:0 --group=wheel:0 -cf "$out" -C "$stage" ./private
    fi
    rm -rf "$stage"
}

ipsw_debs_send() {
    local target="$1"
    [[ $ipsw_install_debs == 1 ]] || return 0

    if ! ipsw_debs_validate; then
        error "Invalid DEB folder: ${ipsw_debs_path:-None}" \
              "* Make sure the folder exists and contains at least one .deb file."
    fi

    log "Copying additional DEB packages to device: $target"
    $ssh -p $ssh_port root@127.0.0.1 "mkdir -p \"$target\"" || error "Failed to create DEB installation folder on device."
    local deb
    for deb in "$ipsw_debs_path"/*.deb; do
        [[ -f $deb ]] || continue
        $scp -P $ssh_port "$deb" "root@127.0.0.1:$target/" || error "Failed to copy DEB package: $(basename "$deb")"
    done
}

ipsw_debs_menu() {
    local menu_items
    local selected
    local menu_keep_selection=0

    while true; do
        menu_items=()

        if [[ $ipsw_install_debs == 1 ]]; then
            menu_items+=("[x] Install all DEBs from folder")
        else
            menu_items+=("[ ] Install all DEBs from folder")
        fi

        menu_items+=("Select DEB Folder")
        menu_items+=("Go Back")

        menu_print_info

        print " > IPSW Options > Additional DEB Packages"
        print
        print "* Install additional DEB packages during restore."
        print "* Selected folder: ${ipsw_debs_path:-None}"
        echo

        input "Select an option:"
        select_option "${menu_items[@]}"
        menu_keep_selection=$?
        selected="${menu_items[$menu_keep_selection]}"

        case $selected in
            "[x] Install all DEBs from folder" ) ipsw_install_debs=0;;
            "[ ] Install all DEBs from folder" ) ipsw_install_debs=1;;
            "Select DEB Folder" ) ipsw_debs_browse;;
            "Go Back" )
                if [[ $ipsw_install_debs == 1 ]] && ! ipsw_debs_validate; then
                    warn "Please select a valid DEB folder containing .deb files first."
                    pause
                    continue
                fi
                break
            ;;
        esac
    done
}

ipsw_debs_browse() {
    local newpath

    input "Select the folder containing your DEB packages."
    menu_zenity_check

    newpath="$($zenity --file-selection --directory --title="Select DEB folder" 2>/dev/null)"

    [[ -z $newpath ]] && read -r -p "$(input "Enter path to DEB folder (or press Enter/Return or Ctrl+C to cancel): ")" newpath
    [[ -z $newpath ]] && return

    if [[ ! -d $newpath ]]; then
        warn "Invalid folder: $newpath"
        return
    fi
    if ! ipsw_debs_validate "$newpath"; then
        warn "No .deb files found in folder: $newpath"
        return
    fi

    ipsw_debs_path="$newpath"
    log "DEB folder selected: $ipsw_debs_path"
}

ipsw_preference_reset() {
    ipsw_configured_options=
    [[ $ipsw_cli_gasgauge == 1 ]] || ipsw_gasgauge_patch=
    ipsw_nskip=
    ipsw_nskip_latest=
    ipsw_canjailbreak=
    ipsw_canmemory=
    ipsw_canverbose=
    ipsw_can_toggle_jailbreak=
    ipsw_can_toggle_hacktivate=
    ipsw_can_toggle_memory=
    ipsw_can_toggle_verbose=
    ipsw_can_toggle_stashing=
    ipsw_can_toggle_cydia=
    ipsw_can_toggle_melder=
    ipsw_can_toggle_openssh=
    ipsw_can_toggle_debs=
    ipsw_can_toggle_actrec=
    ipsw_can_toggle_systempartition=

    system_partition_add=500
    [[ $ipsw_cli_jailbreak == 1 ]] || ipsw_jailbreak=
    [[ $ipsw_cli_hacktivate == 1 ]] || ipsw_hacktivate=
    [[ $ipsw_cli_memory == 1 ]] || ipsw_memory=
    [[ $ipsw_cli_verbose == 1 ]] || ipsw_verbose=
    [[ $ipsw_cli_stashing == 1 ]] || ipsw_stashing=
    [[ $ipsw_cli_cydia == 1 ]] || ipsw_install_cydia=1
    [[ $ipsw_cli_melder == 1 ]] || ipsw_install_melder=1
    [[ $ipsw_cli_openssh == 1 ]] || ipsw_openssh=1
    [[ $ipsw_cli_debs == 1 ]] || ipsw_install_debs=
    [[ $ipsw_cli_debs_path == 1 ]] || ipsw_debs_path=
    if [[ $ipsw_cli_actrec != 1 ]]; then
        [[ -n $device_auto_actrec ]] && ipsw_actrec=1 || ipsw_actrec=
    fi
}

ipsw_preference_set() {
    local ipsw_can_toggle_jailbreak
    local ipsw_can_toggle_hacktivate
    local ipsw_can_toggle_memory
    local ipsw_can_toggle_verbose
    local ipsw_can_toggle_stashing
    local ipsw_can_toggle_cydia
    local ipsw_can_toggle_melder
    local ipsw_can_toggle_openssh
    local ipsw_can_toggle_debs
    local ipsw_can_toggle_actrec
    local ipsw_can_toggle_systempartition

    # sets ipsw variables: ipsw_jailbreak, ipsw_memory, ipsw_verbose
    case $device_latest_vers in
        [876543]* | 9.3.[56] | 10.3.[34] ) ipsw_canjailbreak=1;;
    esac
    if [[ $device_type == "AppleTV2,1" && $device_target_vers == "$device_latest_vers" ]]; then
        return
    fi
    if [[ $device_target_vers == "$device_latest_vers" && $device_deadbb == 1 ]] ||
       [[ $device_proc == 6 && $target_vers_maj == 10 && $device_target_other == 1 ]] ||
       [[ $device_proc == 5 && $target_vers_maj == 5 && $device_target_powder == 1 ]]; then
        ipsw_gasgauge_patch=1
    fi
    if [[ $device_target_tethered == 1 && $ipsw_gasgauge_patch == 1 &&
          $device_proc == 6 && $target_vers_maj == 10 ]]; then
        warn "multipatch is not supported on A6(X) tethered iOS 10, so it will be disabled."
        ipsw_gasgauge_patch=
    fi
    if [[ $device_type == AppleTV[23]* ]]; then
        :
    elif (( device_proc > device_proc_32bit )) ||
         [[ $device_target_vers == "$device_latest_vers" &&
            $ipsw_canjailbreak != 1 && $ipsw_gasgauge_patch != 1 &&
            $device_target_powder != 1 ]]; then
        return
    fi

    # jailbreak option: available for versions 3.1.3 to 9.3.4, with some exceptions:
    # 3.1-4.1: option is disabled due to an issue with putting .launchd_use_gmalloc in the correct partition.
    # it should be in system, but restore puts it in data instead due to it being in var.
    # for some reason though, it does it correctly on 4.x for 3gs and touch 2, so its enabled for those.
    # it also does it correctly on 3.1.3-4.x for s5l8900 devices, so its also enabled there.
    # for 3.x 3gs, and old br 3.1.3 touch 2, kernel is patched so its also supposed to be enabled for those
    # but since there is an issue with ios 3 asr when fs is modified, they are disabled for now
    # update: should be fixed after updating xpwn ipsw, will revert if reports say otherwise or if other issues pop up
    # 9.3.5-9.3.6 (iocaste) and 10.3.3-10.3.4 (procyon): the untether is installed by the ramdisk's reboot hook (untether.c)
    ipsw_canjailbreak=
    case $device_target_vers in
        9.3.[4321] | 9.3 | 9.[210]* | [8765432].* ) ipsw_canjailbreak=1;;
        9.3.[56] | 10.3.[34] ) ipsw_canjailbreak=1;;
    esac
    if [[ $device_target_powder == 1 ]]; then
        ipsw_canjailbreak=1 # jailbroken by kernel patches, any target version
    elif [[ $ipsw_gasgauge_patch == 1 || $device_target_tethered == 1 ]] &&
         [[ $device_target_vers == "9.3."[56] || $target_vers_maj == 10 ]]; then
        # multipatch swaps in an older restore ramdisk and kernel, which cannot run the untether installer
        if [[ $ipsw_jailbreak == 1 ]]; then
            error "Cannot use --ipsw-jailbreak=1 with multipatch or a tethered restore on iOS $device_target_vers."
        fi
        ipsw_canjailbreak=
        ipsw_nojailbreak_message
    elif [[ $device_type == "iPod2,1" && $ipsw_24o != 1 ]]; then
        case $device_target_vers in
        3.1* )
            ipsw_canjailbreak=
            ipsw_nojailbreak_message
        ;;
        esac
    fi

    # ipsw_nskip being 1 means that it will always create/use a custom ipsw.
    # useful for disabling baseband update and for not having to use futurerestore for 32-bit devices
    case $device_type in
        iPad[23],[23] | "$device_disable_bbupdate" ) ipsw_nskip=1;;
    esac
    if [[ $ipsw_gasgauge_patch != 1 && $ipsw_jailbreak != 1 && $device_target_vers == "$device_latest_vers" ]]; then
        ipsw_nskip=
    elif [[ $ipsw_gasgauge_patch == 1 ]] || [[ $device_proc == [56] && $ipsw_jailbreak != 1 ]]; then
        ipsw_nskip=1
    fi
    if [[ $device_target_vers == "$device_latest_vers" ]]; then
        case $device_type in
            iPhone3,[12] ) ipsw_nskip=1; ipsw_nskip_latest=1;;
        esac
    fi

    # exit this function if ipsw_canjailbreak is not set to 1 and/or other options will not be used.
    if [[ $device_target_powder != 1 && $device_target_other == 1 && $ipsw_canjailbreak != 1 && $ipsw_nskip != 1 ]]; then
        return
    fi

    # the untethers have no offsets for ios 8 betas 1-2 and betas below ios 6; powdersn0w jailbreaks are kernel patches instead
    if [[ $ipsw_isbeta == 1 && $device_target_powder != 1 ]]; then
        case $device_target_vers in
            8* )
                if [[ $device_target_build == "12A4265u" || $device_target_build == "12A4297e" ]]; then
                    warn "iOS 8 beta 1-2 detected. Disabling jailbreak option"
                    ipsw_canjailbreak=
                    ipsw_jailbreak=
                fi
            ;;
            9.[123]* | [76]* ) :;;
            * )
                warn "iOS beta detected. Disabling jailbreak option"
                ipsw_canjailbreak=
                ipsw_jailbreak=
            ;;
        esac
        if [[ $ipsw_canjailbreak == 1 ]]; then
            warn "iOS beta detected. Jailbreak option might not work properly"
        fi
    fi

    if [[ $ipsw_fourthree == 1 ]]; then
        ipsw_jailbreak=1
    elif [[ $ipsw_cli_jailbreak == 1 ]]; then
        [[ $ipsw_configured_options != 1 && $ipsw_jailbreak == 1 ]] &&
            warn "Jailbreak flag detected, jailbreak option enabled by user."
    elif [[ $ipsw_canjailbreak == 1 ]]; then
        ipsw_can_toggle_jailbreak=1
        [[ -z $ipsw_jailbreak ]] && ipsw_jailbreak=1
    fi

    if [[ $ipsw_canhacktivate == 1 && $ipsw_cli_hacktivate != 1 ]]; then
        ipsw_can_toggle_hacktivate=1
    fi

    # only SundanceInH2A uses this
    ipsw_canmemory=
    if [[ -n $device_type_special && $target_vers_maj != 7 ]]; then
        ipsw_canmemory=1
    fi

    if [[ $ipsw_canmemory == 1 && $ipsw_cli_memory != 1 ]]; then
        ipsw_can_toggle_memory=1
        [[ -z $ipsw_memory ]] && ipsw_memory=1
    fi

    ipsw_canverbose=
    if [[ $device_target_powder == 1 ]] ||
       [[ -n $device_type_special && $device_type == "iPod4,1" ]]; then
        ipsw_canverbose=1
    elif [[ $device_type == "iPhone2,1" && $device_target_other != 1 ]]; then
        case $device_target_vers in
            6.1.6 | 4.1 ) log "3GS verbose boot is not supported on 6.1.6 and 4.1";;
            3.0*        ) log "3GS verbose boot is always enabled on 3.0.x";;
            * ) ipsw_canverbose=1;;
        esac
    fi

    if [[ $ipsw_canverbose == 1 && $ipsw_cli_verbose != 1 ]]; then
        ipsw_can_toggle_verbose=1
        [[ -z $ipsw_verbose ]] && ipsw_verbose=1
    fi

    if [[ $ipsw_cli_stashing != 1 ]]; then
        ipsw_can_toggle_stashing=1
    fi

    if [[ $ipsw_jailbreak == 1 ]]; then
        if [[ $ipsw_cli_cydia != 1 && -z $ipsw_install_cydia ]]; then
            ipsw_install_cydia=1
        fi
        if [[ $ipsw_cli_melder != 1 && -z $ipsw_install_melder ]]; then
            ipsw_install_melder=1
        fi
    fi

    if [[ $ipsw_cli_cydia != 1 ]]; then
        ipsw_can_toggle_cydia=1
    fi
    if [[ $ipsw_cli_melder != 1 ]]; then
        ipsw_can_toggle_melder=1
    fi
    if [[ $ipsw_cli_openssh != 1 ]]; then
        ipsw_can_toggle_openssh=1
        [[ -z $ipsw_openssh ]] && ipsw_openssh=1
    fi

    if [[ $ipsw_cli_debs != 1 ]]; then
        ipsw_can_toggle_debs=1
        [[ -z $ipsw_install_debs ]] && ipsw_install_debs=0
    fi

    if [[ $ipsw_cli_actrec != 1 ]]; then
        ipsw_can_toggle_actrec=1
    fi

    ipsw_can_toggle_systempartition=1

    if [[ $ipsw_can_toggle_jailbreak == 1 ]] ||
       [[ $ipsw_jailbreak == 1 && $ipsw_can_toggle_hacktivate == 1 ]] ||
       [[ $ipsw_can_toggle_memory == 1 ]] ||
       [[ $ipsw_can_toggle_verbose == 1 ]] ||
       [[ $ipsw_can_toggle_systempartition == 1 ]] ||
       [[ $ipsw_jailbreak == 1 && $ipsw_can_toggle_stashing == 1 && $ipsw_install_cydia == 1 ]] ||
       [[ $ipsw_jailbreak == 1 && $ipsw_can_toggle_cydia == 1 ]] ||
       [[ $ipsw_jailbreak == 1 && $ipsw_can_toggle_melder == 1 ]] ||
       [[ $ipsw_jailbreak == 1 && $ipsw_can_toggle_openssh == 1 ]] ||
       [[ $ipsw_jailbreak == 1 && $ipsw_can_toggle_debs == 1 ]] ||
       [[ $ipsw_can_toggle_actrec == 1 ]]; then
        ipsw_preference_menu
    fi

    ipsw_preference_apply
    ipsw_custom_set
}

shsh_save() {
    # usage: shsh_save {apnonce (optional)}
    # sets variable shsh_path
    local version=$device_target_vers
    local build_id=$device_target_build
    local shsh_check
    local buildmanifest="../resources/manifest/BuildManifest_${device_type}_${version}.plist"
    local ExtraArgs=
    local bbcheck=
    local generator cryptex_generator apnonce cryptex_apnonce

    case $1 in
        "apnonce" ) apnonce="$($irecovery $(device_ecid_arg) -q | awk '/^NONC/ {print $2}')";;
        "version" ) version=$2;;
        "bbcheck" ) bbcheck=1;;
    esac

    if [[ $version == "$device_latest_vers" || $version == "4.1" || $version == "6.1.4" || $version == "27.2" || $version == "18.7.11" ]]; then
        if [[ $version == "$device_latest_vers" ]]; then
            build_id="$device_latest_build"
        fi
        buildmanifest="../saved/$device_type/$build_id.plist"
        local bm_version="$($PlistBuddy -c "Print ProductVersion" "$buildmanifest" 2>/dev/null | tr -d '"')"
        if [[ $bm_version != "$version" ]]; then
            rm -f $buildmanifest
        fi

        if [[ ! -s $buildmanifest ]]; then
            ipsw_latest_set
            if [[ -s "$(ls ../${ipsw_prefix}*${build_id}_Restore.ipsw 2>/dev/null)" ]]; then
                log "Extracting BuildManifest from $version IPSW..."
                file_extract_from_archive "$(ls ../${ipsw_prefix}*${build_id}_Restore.ipsw)" BuildManifest.plist
            fi

            if [[ ! -s BuildManifest.plist ]]; then
                ipsw_get_url $build_id
                download_with_pzb "$ipsw_url" BuildManifest.plist
            fi

            if [[ ! -s BuildManifest.plist ]]; then
                error "Downloading BuildManifest.plist failed. Please run the script again"
            fi

            mv -v BuildManifest.plist $buildmanifest
        fi
    elif [[ $device_target_drav6 == 1 && $device_proc == 5 ]]; then
        buildmanifest="../resources/manifest/BuildManifest_${device_type}_${version}.plist"
    fi
    local type="$device_type"
    # apple tv blobs are saved as Appletv, so make the string lowercase, then first character uppercase
    if [[ $type == AppleTV* ]]; then
        type=$(printf '%s' "$type" | tr '[:upper:]' '[:lower:]')
        type=$(printf '%s' "${type:0:1}" | tr '[:lower:]' '[:upper:]')${type:1}
    fi
    shsh_check=${device_ecid}_${type}_${device_model}ap_${version}-*_${apnonce}*.shsh*

    if [[ $(ls ../saved/shsh/$shsh_check 2>/dev/null) && -z $apnonce && $bbcheck != 1 ]]; then
        shsh_path="$(ls ../saved/shsh/$shsh_check)"
        log "Found existing saved $version blobs: $shsh_path"
        return
    fi
    rm -f *.shsh*

    ExtraArgs="-d $device_type -i $version -e $device_ecid -m $buildmanifest -o -s -B ${device_model}ap "
    if [[ $bbcheck == 1 ]]; then
        local bbserial=
        if [[ $device_argmode != "none" && $device_mode == "Normal" ]]; then
            bbserial="$($ideviceinfo $(device_udid_arg) -k BasebandSerialNumber)"
        else
            warn "Device is not normal mode. Cannot get BasebandSerialNumber."
        fi
        if [[ -n $bbserial ]]; then
            ExtraArgs+="-c $bbserial "
        else
            warn "Unable to get BasebandSerialNumber. Will use dummy serial that does not match yours to continue"
            ExtraArgs+="-c L4dVPzuyJ3EAAAAA "
        fi

    else
        ExtraArgs+="-b "
    fi

    if [[ -n $apnonce ]]; then
        ExtraArgs+="--apnonce $apnonce"

    elif [[ -z $mode ]] && { (( device_proc > device_proc_checkm8 )) || [[ $device_latest_vers == "16"* || $device_checkm8ipad == 1 ]]; }; then
        if (( device_proc > device_proc_checkm8 )); then
            log "A12+ device detected. Additional arguments are required; this process is more advanced than regular blob saving."
        else
            log "Need cryptex generator and nonce using 0x8A4 and aes_cryptex_nonce."
            print "* No need for 0x8A3 and entangled nonce, that is for A12+ only."
        fi
        print "* Please see the instructions here: https://github.com/LukeZGD/aes_nonce-go"

        generator="0x1111111111111111"
        cryptex_generator="0x11111111111111111111111111111111"

        if (( device_proc > device_proc_checkm8 )); then
            read -r -p "$(input 'Enter generator (press Enter/Return to default to all 1s): ')" generator
            generator="${generator:-0x1111111111111111}"
            log "Generator: $generator"

            until [[ -n $apnonce ]]; do
                read -r -p "$(input 'Enter entangled nonce (output from aes_nonce): ')" apnonce || return
                if [[ -z $apnonce ]]; then
                    log "No input provided. Canceling."
                    return
                fi
            done

            ExtraArgs+="-8 $apnonce "
        fi

        read -r -p "$(input 'Enter cryptex generator (press Enter/Return to default to all 1s): ')" cryptex_generator
        cryptex_generator="${cryptex_generator:-0x11111111111111111111111111111111}"
        log "Cryptex Generator: $cryptex_generator"

        until [[ -n $cryptex_apnonce ]]; do
            read -r -p "$(input 'Enter entangled cryptex nonce (output from aes_cryptex_nonce): ')" cryptex_apnonce || return
            if [[ -z $cryptex_apnonce ]]; then
                log "No input provided. Canceling."
                return
            fi
        done

        ExtraArgs+="-g $generator -x $cryptex_generator -t $cryptex_apnonce"

    else
        ExtraArgs+="-g 0x1111111111111111"
    fi

    log "Running tsschecker with command: $tsschecker $ExtraArgs"
    $tsschecker $ExtraArgs

    shsh_path="$(ls $shsh_check)"
    if [[ -z "$shsh_path" && $bbcheck == 1 ]]; then
        warn "Saving $version blobs failed."
        return
    elif [[ -z "$shsh_path" ]]; then
        error "Saving $version blobs failed. Please run the script again"
    fi
    if [[ $1 != "apnonce" ]]; then
        cp "$shsh_path" ../saved/shsh/
    fi
    log "Successfully saved $version blobs: $shsh_path"
}

ipsw_download() {
    local version="$device_target_vers"
    local build_id="$device_target_build"
    local type="$device_type"
    local role
    if [[ -n $2 && -n $3 ]]; then
        version="$2"
        build_id="$3"
    elif [[ $2 == "base" ]]; then
        role="base"
        version="$device_base_vers"
        build_id="$device_base_build"
    elif [[ $2 == "latest" ]]; then
        role="base"
        version="$device_latest_vers"
        build_id="$device_latest_build"
    elif [[ $2 == "special" ]]; then
        type="$device_type_special"
        role="special"
    fi
    local ipsw_dl="$1"
    ipsw_get_url $build_id $type $version
    if [[ -z $ipsw_dl ]]; then
        ipsw_dl="../${ipsw_url##*/}"
        ipsw_dl="${ipsw_dl%?????}"
    fi
    if [[ ! -e "$ipsw_dl.ipsw" ]]; then
        if [[ -n $version ]]; then
            print "* The script will now proceed to download iOS $version IPSW."
        fi
        print "* If you want to download it yourself, here is the link: $ipsw_url"
        log "Downloading IPSW... (Press Ctrl+C to cancel)"
        download_from_url "$ipsw_url" temp.ipsw
        mv temp.ipsw "$ipsw_dl.ipsw"
    fi
    ipsw_verify "$ipsw_dl" "$build_id" "$role"
}

ipsw_verify() {
    # Base and target can share a build number but refer to different files.
    if [[ $3 == "base" ]]; then
        ipsw_base_validate=
        device_base_sha1=
    else
        ipsw_validate=
        device_target_sha1=
        ipsw_isbeta=
    fi
    local ipsw_dl="$1"
    local build_id="$2"
    local IPSWSHA1
    local IPSWSHA1E=$(cat "$device_fw_dir/$build_id/sha1sum" 2>/dev/null)
    local IPSWSHA1L
    local type="$device_type"
    [[ $3 == "special" ]] && type="$device_type_special"
    if [[ $ipsw_skip_verify == 1 ]] && (( device_proc > device_proc_32bit )); then
        if [[ $3 == "base" ]]; then
            ipsw_base_validate=0
        else
            ipsw_isbeta=
            ipsw_validate=0
        fi
        return
    fi

    log "Getting SHA1 hash for $ipsw_dl.ipsw..."
    IPSWSHA1L=$($sha1sum "${ipsw_dl//\\//}.ipsw" | awk '{print $1}')
    case $build_id in
        *[bcdefgkmpquv] )
            log "Beta IPSW detected, skip verification"
            if [[ $3 == "base" ]]; then
                device_base_sha1="$IPSWSHA1L"
            else
                ipsw_isbeta=1
                device_target_sha1="$IPSWSHA1L"
            fi
            return
        ;;
    esac

    if [[ $(echo "$IPSWSHA1E" | grep -c '<') != 0 ]]; then
        rm "$device_fw_dir/$build_id/sha1sum"
    fi

    log "Getting SHA1 hash from AppleDB..."
    download_appledb ios $build_id
    IPSWSHA1="$(cat tmp.json | $jq -r ".sources[] | select(.type == \"ipsw\" and any(.deviceMap[]; . == \"$type\")) | .hashes.sha1")"
    mkdir -p $device_fw_dir/$build_id

    if [[ -n $IPSWSHA1 && -n $IPSWSHA1E && $IPSWSHA1 == "$IPSWSHA1E" ]]; then
        log "Using saved SHA1 hash for this IPSW: $IPSWSHA1"
    elif [[ -z $IPSWSHA1 && -n $IPSWSHA1E ]]; then
        warn "No SHA1 hash from AppleDB, using local hash"
        IPSWSHA1="$IPSWSHA1E"
    elif [[ -z $IPSWSHA1 && -z $IPSWSHA1E ]]; then
        warn "No SHA1 hash from either AppleDB or local hash, cannot verify IPSW."
        pause
        if [[ $3 == "base" ]]; then
            device_base_sha1="$IPSWSHA1L"
        else
            device_target_sha1="$IPSWSHA1L"
        fi
        return
    elif [[ -n $IPSWSHA1E ]]; then
        warn "Local SHA1 hash mismatch. Overwriting local hash."
        echo "$IPSWSHA1" > $device_fw_dir/$build_id/sha1sum
    elif [[ -z $IPSWSHA1E ]]; then
        log "Local SHA1 hash does not exist. Saving local hash."
        echo "$IPSWSHA1" > $device_fw_dir/$build_id/sha1sum
    fi

    if [[ $IPSWSHA1L != "$IPSWSHA1" ]]; then
        rm "$device_fw_dir/$build_id/sha1sum"
        if [[ $3 != "nopause" ]]; then
            log "SHA1sum mismatch. Expected $IPSWSHA1, got $IPSWSHA1L"
            warn "Verifying IPSW failed. Your IPSW may be corrupted or incomplete. Make sure to download and select the correct IPSW."
            pause
        fi
        if [[ $3 == "base" ]]; then
            ipsw_base_validate=1
        else
            ipsw_validate=1
        fi
        return 1
    fi
    log "IPSW SHA1sum matches"
    if [[ $3 == "base" ]]; then
        device_base_sha1="$IPSWSHA1"
        ipsw_base_validate=0
    else
        ipsw_isbeta=
        device_target_sha1="$IPSWSHA1"
        ipsw_validate=0
    fi
}

ipsw_prepare_1033() {
    # patch iBSS, iBEC, iBSSb, iBECb and set variables
    iBSS="ipad4"
    if [[ $device_type == "iPhone6"* ]]; then
        iBSS="iphone6"
    fi
    iBEC="iBEC.${iBSS}.RELEASE"
    iBSSb="iBSS.${iBSS}b.RELEASE"
    iBECb="iBEC.${iBSS}b.RELEASE"
    iBSS="iBSS.$iBSS.RELEASE"

    log "Patching iBSS and iBEC..."
    file_extract_from_archive "$ipsw_path.ipsw" Firmware/dfu/$iBSS.im4p
    file_extract_from_archive "$ipsw_path.ipsw" Firmware/dfu/$iBEC.im4p
    mv $iBSS.im4p $iBSS.orig
    mv $iBEC.im4p $iBEC.orig
    $bspatch $iBSS.orig $iBSS.im4p ../resources/patch/1033/$iBSS.patch
    $bspatch $iBEC.orig $iBEC.im4p ../resources/patch/1033/$iBEC.patch
    if [[ $device_type == "iPad4,"* ]]; then
        file_extract_from_archive "$ipsw_path.ipsw" Firmware/dfu/$iBSSb.im4p
        file_extract_from_archive "$ipsw_path.ipsw" Firmware/dfu/$iBECb.im4p
        mv $iBSSb.im4p $iBSSb.orig
        mv $iBECb.im4p $iBECb.orig
        $bspatch $iBSSb.orig $iBSSb.im4p ../resources/patch/1033/$iBSSb.patch
        $bspatch $iBECb.orig $iBECb.im4p ../resources/patch/1033/$iBECb.patch
    fi
    case $device_type in
        iPad4,[45] ) cp $iBSSb.im4p $iBECb.im4p ../saved/$device_type;;
        * ) cp $iBSS.im4p $iBEC.im4p ../saved/$device_type;;
    esac
    log "Pwned iBSS and iBEC saved at: saved/$device_type"
}

ipsw_prepare_rebootsh() {
    log "Generating reboot.sh"
    echo '#!/bin/bash' | tee reboot.sh
    # restored sets auto-boot=true only when the restore finishes, skip the jailbreak otherwise
    echo 'autoboot="$(nvram auto-boot 2>/dev/null)"; autoboot="${autoboot##*[[:space:]]}"' | tee -a reboot.sh
    echo 'status="$(nvram restored-exit-status 2>/dev/null)"; status="${status##*[[:space:]]}"' | tee -a reboot.sh
    echo 'if [[ ( -n $autoboot && $autoboot != "true" ) || ( -n $status && ! $status =~ ^(0x)?0+$ ) ]]; then echo "Restore did not finish, skipping jailbreak"; /sbin/reboot_; exit 1; fi' | tee -a reboot.sh
    echo "mount_hfs /dev/disk0s1s1 /mnt1; mount_hfs /dev/disk0s1s2 /mnt2; nvram -c" | tee -a reboot.sh
    if [[ $1 == "aquila" ]]; then
        echo "mv /mnt1/System/Library/LaunchDaemons/com.apple.mDNSResponder.plist_ /mnt1/Library/LaunchDaemons/com.apple.mDNSResponder.plist" | tee -a reboot.sh
        echo "mv /mnt1/Library/LaunchDaemons/com.apple.sandboxd.plist /mnt1/System/Library/LaunchDaemons/" | tee -a reboot.sh
        echo "mv /mnt1/Library/LaunchDaemons/com.saurik.Cydia.Startup.plist /mnt1/System/Library/LaunchDaemons/" | tee -a reboot.sh
        echo "mv /mnt1/usr/libexec/CrashHousekeeping_o /mnt1/usr/libexec/CrashHousekeeping.backup" | tee -a reboot.sh
        echo "ln -sf /aquila /mnt1/usr/libexec/CrashHousekeeping" | tee -a reboot.sh
        echo "/sbin/reboot_" | tee -a reboot.sh
    else
        echo "/usr/bin/haxx_overwrite --${device_type}_${device_target_build}" | tee -a reboot.sh
    fi
}

ipsw_prepare_logos_convert() {
    local fourcc="logo"
    if [[ -n $ipsw_customlogo ]]; then
        log "Converting custom logo"
        logoname=$(echo "$device_fw_key" | $jq -j '.keys[] | select(.image == "AppleLogo") | .filename')
        if [[ $device_target_powder == 1 ]]; then
            fourcc="logb"
        fi
        "$dir/ibootim" "$ipsw_customlogo" logo.raw
        "$dir/img3maker" -f logo.raw -o logo.img3 -t $fourcc
        if [[ ! -s logo.img3 ]]; then
            error "Converting custom logo failed. Check your image"
        fi
        mkdir -p $all_flash
        mv logo.img3 $all_flash/$logoname
    fi
    if [[ -n $ipsw_customrecovery ]]; then
        log "Converting custom recovery"
        recmname=$(echo "$device_fw_key" | $jq -j '.keys[] | select(.image == "RecoveryMode") | .filename')
        fourcc="recm"
        [[ $device_target_powder == 1 ]] && fourcc="recb"
        "$dir/ibootim" "$ipsw_customrecovery" recovery.raw
        "$dir/img3maker" -f recovery.raw -o recovery.img3 -t $fourcc
        if [[ ! -s recovery.img3 ]]; then
            error "Converting custom recovery failed. Check your image"
        fi
        mkdir -p $all_flash
        mv recovery.img3 $all_flash/$recmname
    fi
}

ipsw_prepare_logos_add() {
    if [[ -n $ipsw_customlogo ]]; then
        log "Adding custom logo to IPSW"
        zip -r0 temp.ipsw $all_flash/$logoname
    fi
    if [[ -n $ipsw_customrecovery ]]; then
        log "Adding custom recovery to IPSW"
        zip -r0 temp.ipsw $all_flash/$recmname
    fi
}

ipsw_prepare_jailbreak() {
    if [[ -s "$ipsw_custom.ipsw" ]]; then
        log "Found existing Custom IPSW. Skipping IPSW creation."
        return
    fi
    local JBFiles=()
    ipsw_xpwn_punchd=
    # custom bootchains (powdersn0w, alloc8/24kpwn downgrades) boot a patched kernel, so no untether
    local kjb=
    if [[ $ipsw_jailbreak == 1 ]]; then
        if [[ $device_target_powder == 1 ]]; then
            kjb=1
        elif [[ $1 == "old" && $device_type == "iPhone2,1" ]] ||
             [[ $1 == "old" && $device_type == "iPod2,1" && ( $ipsw_24o == 1 || $device_target_vers != "3.1.3" ) ]]; then
            case $device_target_vers in
                $device_latest_vers | 4.1 ) :;;
                * ) kjb=1;;
            esac
        fi
    fi
    ipsw_powder_fsjb=$kjb

    if [[ $ipsw_jailbreak == 1 ]]; then
        [[ $kjb != 1 ]] && case $device_target_vers in
            6.1.[3456] ) JBFiles=("p0sixspwn.tar");;
            6.*  ) JBFiles=("evasi0n6-untether.tar");;
            5.*  ) JBFiles=("g1lbertJB/${device_type}_${device_target_build}.tar");; # temporary measure for ios 5
            4.3* ) JBFiles=("aquila_4.tar");;
            4.[10]* | 3.2* ) JBFiles=("greenpois0n/${device_type}_${device_target_build}.tar");;
        esac
        if [[ -n ${JBFiles[0]} ]]; then
            JBFiles[0]=$jelbrek/${JBFiles[0]}
        fi
        case $device_target_vers in
            [432].* ) JBFiles+=("$jelbrek/fstab_old.tar");;
            *       ) JBFiles+=("$jelbrek/fstab_rw.tar");;
        esac
        JBFiles+=("bootstrap.tar")
        if [[ $ipsw_install_cydia == 1 ]]; then
            JBFiles+=("$jelbrek/cydia.tar")
        fi
        if (( target_vers_maj >= 3 )) && [[ $ipsw_install_melder == 1 ]]; then
            JBFiles+=("$jelbrek/melder.tar")
        fi
        ipsw_debs_prepare
        if [[ $ipsw_install_debs == 1 ]]; then
            JBFiles+=("ipsw_debs.tar")
        fi
        if [[ $ipsw_stashing != 1 ]]; then
            JBFiles+=("$jelbrek/nostash.tar")
        fi
        [[ $kjb != 1 ]] && case $device_target_vers in
            4.2.[8761] )
                if [[ $device_proc != 1 ]]; then
                    ipsw_xpwn_punchd=1
                    JBFiles+=("$jelbrek/greenpois0n/${device_type}_${device_target_build}.tar")
                fi
            ;;
            3.1.3 )
                if [[ $device_proc != 1 && $device_type != "iPhone2,1" && $ipsw_24o != 1 ]]; then
                    JBFiles+=("$jelbrek/greenpois0n/${device_type}_${device_target_build}.tar")
                fi
            ;;
        esac
        case $device_target_vers in
            [543].* ) JBFiles+=("$jelbrek/cydiasubstrate5.tar");;
            [6789].* | 10.* ) JBFiles+=("$jelbrek/mobilesubstrate.tar");;
        esac
        if [[ $target_vers_maj == 3 && $ipsw_install_cydia == 1 ]]; then
            JBFiles+=("$jelbrek/cydiahttpatch.tar")
        fi
        if [[ $ipsw_openssh == 1 ]]; then
            cp $jelbrek/openssh.tar.gz $jelbrek/openssl.tar.gz .
            gzip -d openssh.tar.gz
            gzip -d openssl.tar.gz
            JBFiles+=("$jelbrek/sshdeb.tar" "openssh.tar" "openssl.tar")
        fi
        case $device_target_vers in
            [432]* ) :;;
            * ) JBFiles+=("$jelbrek/LukeZGD.tar");;
        esac
        status_prepare "$jelbrek/bootstrap.tar.gz" status.tar 0 "$ipsw_install_cydia" "$ipsw_install_melder"
        JBFiles+=("status.tar")
        cp $jelbrek/bootstrap.tar.gz .
        gzip -d bootstrap.tar.gz
    fi
    ipsw_xpwn_size_add=$system_partition_add
    if [[ $ipsw_hacktivate == 1 ]]; then
        hacktivate_prepare
    fi

    ipsw_prepare_bundle $1
    ipsw_prepare_logos_convert

    ipsw_xpwn_bbupdate=
    if [[ $device_use_bb != 0 && $device_type != "$device_disable_bbupdate" ]]; then
        ipsw_xpwn_bbupdate=1
    elif [[ $device_type == "$device_disable_bbupdate" && $device_deadbb != 1 ]]; then
        JBFiles+=("../saved/$device_type/baseband-$device_ecid.tar")
    fi
    if [[ $ipsw_actrec == 1 ]]; then
        JBFiles+=("../saved/$device_type/activation-$device_ecid.tar")
    fi
    if [[ $1 == "iboot" ]]; then
        JBFiles+=("iBoot.tar")
    fi
    if [[ $ipsw_isbeta == 1 ]]; then
        ipsw_prepare_systemversion
        JBFiles+=("systemversion.tar")
    fi
    if [[ $hacktivate_dap == 1 ]]; then
        JBFiles+=("$jelbrek/hacktivate_dap.tar")
    elif [[ -s "$hacktivate_patch" ]]; then
        cp "$hacktivate_patch" "$FirmwareBundle/lockdownd.patch"
    fi

    log "Preparing custom IPSW: ${JBFiles[*]}"
    ipsw_xpwn_build "${JBFiles[@]}"

    if [[ ! -e temp.ipsw ]]; then
        error "Failed to find custom IPSW. Please run the script again"
    fi

    if [[ $kjb == 1 ]]; then
        local kc
        for kc in $($unzip2 -Z1 "$ipsw_path.ipsw" | grep '^kernelcache'); do
            log "Patch kernelcache (-a -j): $kc"
            file_extract_from_archive "$ipsw_path.ipsw" $kc
            mv $kc krnl.orig
            ipsw_powder_kernel krnl.orig $kc -a -j
            rm -f krnl.orig
            zip -r0 temp.ipsw $kc
            rm -f $kc
        done
    fi
    ipsw_prepare_logos_add
    ipsw_bbreplace
    if [[ $device_type == "iPhone2,1" ]] && (( target_vers_maj >= 5 )); then
        ipsw_prepare_ios4patches
        log "Add all to custom IPSW"
        zip -r0 temp.ipsw Firmware/dfu/*
    fi

    mv temp.ipsw "$ipsw_custom.ipsw"
}

ipsw_prepare_keys() {
    local comp="$1"
    local getcomp="$1"
    case $comp in
        "RestoreLogo"       ) getcomp="AppleLogo";;
        *"KernelCache"      ) getcomp="Kernelcache";;
        "RestoreDeviceTree" ) getcomp="DeviceTree";;
    esac

    local getcomp_bm="$comp"
    case $comp in
        "RestoreRamdisk" ) getcomp_bm="RestoreRamDisk";;
    esac

    local fw_key="$device_fw_key"
    if [[ $2 == "base" ]]; then
        fw_key="$device_fw_key_base"
    fi

    local name
    local name_bm=
    [[ -s BuildManifest.plist ]] && name_bm=$($PlistBuddy -c "Print BuildIdentities:0:Manifest:$getcomp_bm:Info:Path" BuildManifest.plist | tr -d '"')
    if [[ -n $name_bm ]]; then
        name=$(basename $name_bm)
    else
        name=$(echo $fw_key | $jq -j '.keys[] | select(.image == "'$getcomp'") | .filename')
    fi
    [[ $name == *".dmg" ]] && name="${name%%.dmg*}.dmg"

    local iv=$(echo $fw_key | $jq -j '.keys[] | select(.image == "'$getcomp'") | .iv')
    local key=$(echo $fw_key | $jq -j '.keys[] | select(.image == "'$getcomp'") | .key')

    if [[ $comp == iB* && -z $name ]]; then
        local ext="dfu"
        local vers_maj=$target_vers_maj
        local model="${device_model}ap"
        if [[ $comp == "iBoot" ]]; then
            ext="img3"
        fi
        if [[ $2 == "base" ]]; then
            vers_maj=$(echo "$device_base_vers" | cut -d. -f1)
        fi
        if (( vers_maj >= 8 )); then
            model="$device_model"
        fi
        name="$getcomp.$model.RELEASE.$ext"
    fi

    case $comp in
        "iBSS" | "iBEC" )
            echo "<key>$comp</key><dict><key>File</key><string>Firmware/dfu/$name</string>" >> $NewPlist
            if [[ -n $iv && -n $key ]]; then
                echo "<key>IV</key><string>$iv</string><key>Key</key><string>$key</string>" >> $NewPlist
            fi
            if [[ -s $FirmwareBundle/$comp.${device_model}ap.RELEASE.patch ]]; then
                echo "<key>Patch</key><string>$comp.${device_model}ap.RELEASE.patch</string>" >> $NewPlist
            elif [[ -s $FirmwareBundle/$comp.${device_model}.RELEASE.patch ]]; then
                echo "<key>Patch</key><string>$comp.${device_model}.RELEASE.patch</string>" >> $NewPlist
            fi
        ;;

        "iBoot" )
            echo "<key>$comp</key><dict><key>File</key><string>$all_flash/$name</string><key>IV</key><string>$iv</string><key>Key</key><string>$key</string>" >> $NewPlist
            echo "<key>Patch</key><string>$comp.${device_model}ap.RELEASE.patch</string>" >> $NewPlist
        ;;

        "RestoreRamdisk" )
            [[ -s Restore.plist && -z $name ]] && name="$($PlistBuddy -c "Print RestoreRamDisks:User" Restore.plist | tr -d '"')"
            echo "<key>Restore Ramdisk</key><dict><key>File</key><string>$name</string><key>IV</key><string>$iv</string><key>Key</key><string>$key</string>" >> $NewPlist
        ;;

        "RestoreDeviceTree" ) # | "RestoreLogo" )
            [[ -z $name ]] && name="DeviceTree.${device_model}ap.img3"
            echo "<key>$comp</key><dict><key>File</key><string>$all_flash/$name</string><key>IV</key><string>$iv</string><key>Key</key><string>$key</string><key>DecryptPath</key><string>Downgrade/$comp</string>" >> $NewPlist
        ;;

        "RestoreKernelCache" )
            echo "<key>$comp</key><dict><key>File</key><string>$name</string><key>IV</key><string>$iv</string><key>Key</key><string>$key</string><key>DecryptPath</key><string>Downgrade/$comp</string>" >> $NewPlist
        ;;

        "KernelCache" )
            echo "<key>$comp</key><dict><key>File</key><string>$name</string><key>IV</key><string>$iv</string><key>Key</key><string>$key</string>" >> $NewPlist
            if [[ -e $FirmwareBundle/kernelcache.release.patch ]]; then
                echo "<key>Patch</key><string>kernelcache.release.patch</string>" >> $NewPlist
            fi
        ;;

        "LLB" )
            name="LLB.${device_model}ap.RELEASE"
            echo "<key>$comp</key><dict><key>File</key><string>$all_flash/$name.img3</string><key>Patch</key><string>$name.patch</string>" >> $NewPlist
        ;;

        "WTF2" )
            echo "<key>WTF 2</key><dict><key>File</key><string>Firmware/dfu/WTF.s5l8900xall.RELEASE.dfu</string><key>Patch</key><string>WTF.s5l8900xall.RELEASE.patch</string>" >> $NewPlist
        ;;
    esac
    if [[ $2 != "old" ]]; then
        echo "<key>Decrypt</key><true/>" >> $NewPlist
    fi
    echo "</dict>" >> $NewPlist
}

ipsw_prepare_systemversion() {
    local sysplist="SystemVersion.plist"
    log "Beta iOS detected, preparing modified $sysplist"
    echo '<plist><dict>' > $sysplist
    echo "<key>ProductBuildVersion</key><string>$device_target_build</string>" >> $sysplist
    local copyright="<key>ProductCopyright</key><string>1983-201"
    case $device_target_vers in
        3* ) copyright+="0";;
        4* ) copyright+="1";;
        5* ) copyright+="2";;
        6* ) copyright+="3";;
        7* ) copyright+="4";;
        8* ) copyright+="5";;
        9* ) copyright+="6";;
    esac
    copyright+=" Apple Inc.</string>"
    echo "$copyright" >> $sysplist # idk if the copyright key is actually needed but whatever
    echo "<key>ProductName</key><string>iPhone OS</string>" >> $sysplist
    echo "<key>ProductVersion</key><string>$device_target_vers</string>" >> $sysplist
    echo "</dict></plist>" >> $sysplist
    cat $sysplist
    mkdir -p System/Library/CoreServices
    mv SystemVersion.plist System/Library/CoreServices
    tar_root systemversion.tar System
}

hfs_grow() {
    # usage: hfs_grow <hfs image> <bytes>; hfsplus exits 0 even when the volume did not grow, so read its header back
    "$dir/hfsplus" "$1" grow $2
    local b=($(od -An -tu1 -j1064 -N8 "$1"))
    local bs=$(( b[0]<<24 | b[1]<<16 | b[2]<<8 | b[3] )) total=$(( b[4]<<24 | b[5]<<16 | b[6]<<8 | b[7] ))
    if (( bs == 0 || bs * total + bs <= $2 )); then
        error "Failed to grow $1 to $2 bytes, it is $((bs * total))."
    fi
}

ipsw_patch_asr() {
    # usage: ipsw_patch_asr <asr> <output> [nosign]; re-signed with the original entitlements, which needs an AMFI-patched
    # restore kernel; nosign keeps Apple's now stale signature like xpwn's asr.patch did, for stock restore kernels
    rm -f "$2" asr.ent
    "$dir/asr64_patcher" "$1" "$2"
    [[ -s $2 ]] || error "Failed to patch ASR."
    [[ $3 == "nosign" ]] && return
    "$dir/ldid" -e "$1" > asr.ent 2>/dev/null
    if [[ -s asr.ent ]]; then
        "$dir/ldid" -Sasr.ent "$2"
    else
        "$dir/ldid" -S "$2"
    fi
    rm -f asr.ent
}

ipsw_xpwn_patch_payload() {
    # usage: ipsw_xpwn_patch_payload <file> <bspatch> <iv> <key>; patches the decrypted (and decompressed) payload in place
    local file="$1" patch="$2" iv="$3" key="$4"
    local x=
    [[ $(basename "$file") == kernelcache* ]] && x="-x"
    rm -f xp.dec xp.patched
    "$dir/reimagine" "$file" xp.dec $(img3_decrypt_args "$file" $iv $key) $x -r
    $bspatch xp.dec xp.patched "$patch" || error "Failed to patch $file with $patch."
    if [[ -n $x ]]; then
        img3_kernel_repack xp.patched "$file.new" "$file"
    else
        "$dir/reimagine" xp.patched "$file.new" -t "$file"
    fi
    [[ -s $file.new ]] || error "Failed to repack $file."
    mv "$file.new" "$file"
    rm -f xp.dec xp.patched
}

jetsam_allow_daemons() {
    # usage: jetsam_allow_daemons <jetsamproperties plist>; returns 1 if it needs no change
    # iOS 10 launchd refuses to run any daemon not listed in this plist, sshd and every other jailbreak daemon included
    local key=":Version4:Daemon:Default:Global:ExecuteAllowed"
    case $($PlistBuddy -c "Print $key" "$1" 2>/dev/null) in
        false | NO ) ;;
        * ) return 1;;
    esac
    $PlistBuddy -c "Delete $key" "$1" && $PlistBuddy -c "Add $key bool true" "$1"
}

rootfs_allow_daemons() {
    # usage: rootfs_allow_daemons <rootfs hfs image>
    local img="$1" ld="System/Library/LaunchDaemons" name
    while read -r name; do
        rm -f jetsam.plist
        "$dir/hfsplus" "$img" extract "$ld/$name" jetsam.plist >/dev/null 2>&1
        [[ -s jetsam.plist ]] || error "Failed to extract $name from the RootFS."
        jetsam_allow_daemons jetsam.plist || continue
        log "RootFS: allow all daemons in $name"
        "$dir/hfsplus" "$img" rm "$ld/$name"
        "$dir/hfsplus" "$img" add jetsam.plist "$ld/$name" || error "Failed to add $name to the RootFS."
        "$dir/hfsplus" "$img" chmod 644 "$ld/$name"
        "$dir/hfsplus" "$img" chown 0:0 "$ld/$name"
    done < <("$dir/hfsplus" "$img" ls "$ld" | grep -o 'com\.apple\.jetsamproperties\..*\.plist$')
    rm -f jetsam.plist
}

dpkg_status_add() {
    # usage: dpkg_status_add <dpkg status file> <stanza file>; returns 1 if the package is already in it
    local pkg="$(sed -n 's/^Package: //p' "$2" | head -1)"
    grep -qx "Package: $pkg" "$1" && return 1
    awk '{ l[NR] = $0 } END { n = NR; while (n > 0 && l[n] == "") n--; for (i = 1; i <= n; i++) print l[i]; print "" }' "$1" > "$1.new"
    awk 'NF' "$2" >> "$1.new"
    echo >> "$1.new"
    mv "$1.new" "$1"
}

rootfs_dpkg_register() {
    # usage: rootfs_dpkg_register <rootfs hfs image> <tars...>; adds <tar>.status of every tar that has one to dpkg
    # the untethers are untarred, not installed with dpkg: without this their Conflicts and prerm do nothing
    local img="$1" tar stanza status=private/var/lib/dpkg/status
    shift
    for tar in "$@"; do
        stanza="${tar%.tar}.status"
        [[ -s $stanza ]] || continue
        rm -f dpkg.status
        "$dir/hfsplus" "$img" extract $status dpkg.status >/dev/null 2>&1
        [[ -s dpkg.status ]] || error "Failed to find the dpkg status in the RootFS."
        dpkg_status_add dpkg.status "$stanza" || continue
        log "RootFS: register $(basename "${tar%.tar}") with dpkg"
        "$dir/hfsplus" "$img" rm $status
        "$dir/hfsplus" "$img" add dpkg.status $status || error "Failed to add the dpkg status to the RootFS."
        "$dir/hfsplus" "$img" chmod 644 $status
        "$dir/hfsplus" "$img" chown 0:0 $status
    done
    rm -f dpkg.status
}

device_dpkg_register() {
    # usage: device_dpkg_register <tar name in $jelbrek>; rootfs_dpkg_register for a device on the SSH ramdisk,
    # after the data partition is mounted (the untether is extracted before it, which hides its dpkg info files)
    local stanza="$jelbrek/${1%.tar}.status" status=/mnt1/private/var/lib/dpkg/status
    [[ -s $stanza ]] || return
    device_send_rdtar $1
    rm -f dpkg.status
    $ssh -p $ssh_port root@127.0.0.1 "cat $status" > dpkg.status
    if [[ ! -s dpkg.status ]]; then
        warn "Failed to read the dpkg status, ${1%.tar} will not be registered with dpkg."
    elif dpkg_status_add dpkg.status "$stanza"; then
        log "Registering ${1%.tar} with dpkg"
        $scp -P $ssh_port dpkg.status root@127.0.0.1:$status || warn "Failed to send the dpkg status."
    fi
    rm -f dpkg.status
}

device_allow_daemons() {
    # rootfs_allow_daemons for a device on the SSH ramdisk, with the system partition mounted rw on /mnt1
    local ld=/mnt1/System/Library/LaunchDaemons name
    for name in $($ssh -p $ssh_port root@127.0.0.1 "ls $ld" | grep -o 'com\.apple\.jetsamproperties\..*\.plist$'); do
        rm -f jetsam.plist
        $ssh -p $ssh_port root@127.0.0.1 "cat $ld/$name" > jetsam.plist
        jetsam_allow_daemons jetsam.plist || continue
        log "Allowing all daemons in $name"
        $scp -P $ssh_port jetsam.plist root@127.0.0.1:$ld/$name || warn "Failed to send $name, daemons such as sshd will not start."
    done
    rm -f jetsam.plist
}

ipsw_xpwn_build() {
    # usage: ipsw_xpwn_build <rootfs tars...>; builds temp.ipsw from $FirmwareBundle/Info.plist like xpwn's ipsw,
    # with ipsw_xpwn_punchd, ipsw_xpwn_bbupdate and ipsw_xpwn_size_add; patched images are written decrypted
    local tars=("$@")
    local info="$FirmwareBundle/info.json"
    local out="xpwn_out"
    local comp file patch iv key decrypt dpath tar target
    local changed=()
    "$dir/plistutil" -i "$FirmwareBundle/Info.plist" -o "$info" -f json || error "Failed to read the firmware bundle."
    rm -rf temp.ipsw xpwn.ipsw $out
    for tar in "${tars[@]}"; do
        [[ -s $tar ]] || error "Failed to find $tar for the RootFS."
    done
    cp "$ipsw_path.ipsw" xpwn.ipsw || error "Failed to copy $ipsw_path.ipsw."
    mkdir -p $out

    local ramdisk_name= ramdisk_iv= ramdisk_key= pass_delete=
    while read -r comp; do
        file=$($jq -r --arg c "$comp" '.FirmwarePatches[$c].File // empty' "$info")
        patch=$($jq -r --arg c "$comp" '.FirmwarePatches[$c].Patch // empty' "$info")
        iv=$($jq -r --arg c "$comp" '.FirmwarePatches[$c].IV // empty' "$info")
        key=$($jq -r --arg c "$comp" '.FirmwarePatches[$c].Key // empty' "$info")
        decrypt=$($jq -r --arg c "$comp" '.FirmwarePatches[$c].Decrypt // false' "$info")
        dpath=$($jq -r --arg c "$comp" '.FirmwarePatches[$c].DecryptPath // empty' "$info")
        [[ -z $file ]] && continue
        if [[ ! -s $out/$file ]]; then
            mkdir -p $out/xp_extract
            file_extract_from_archive "$ipsw_path.ipsw" "$file" $out/xp_extract
            mkdir -p "$out/$(dirname "$file")"
            mv "$out/xp_extract/$(basename "$file")" "$out/$file" || error "Failed to extract $file."
            rm -rf $out/xp_extract
        fi
        if [[ $comp == "Restore Ramdisk" ]]; then
            ramdisk_name="$file"
            ramdisk_iv="$iv"
            ramdisk_key="$key"
            continue
        fi
        [[ $comp == "WTF 2" ]] && pass_delete=1
        if [[ -n $patch ]]; then
            log "$comp: $file ($patch)"
            ipsw_xpwn_patch_payload "$out/$file" "$FirmwareBundle/$patch" "$iv" "$key"
            [[ $comp == "WTF 2" ]] && "$dir/reimagine" "$out/$file" --pwnage --in-place
            changed+=("$file")
        fi
        if [[ $decrypt == "true" || -n $dpath ]]; then
            target="${dpath:-$file}"
            mkdir -p "$out/$(dirname "$target")"
            if [[ -z $patch ]]; then
                log "$comp: decrypt $file${dpath:+ -> $dpath}"
                "$dir/reimagine" "$out/$file" xp.raw $(img3_decrypt_args "$out/$file" $iv $key) -r
                "$dir/reimagine" xp.raw "$out/$target.new" -t "$out/$file"
                rm -f xp.raw
                mv "$out/$target.new" "$out/$target"
            elif [[ -n $dpath ]]; then
                cp "$out/$file" "$out/$target"
            fi
            changed+=("$target")
            if [[ -n $dpath ]] && $unzip2 -l "$ipsw_path.ipsw" BuildManifest.plist >/dev/null 2>&1; then
                [[ -s $out/BuildManifest.plist ]] || file_extract_from_archive "$ipsw_path.ipsw" BuildManifest.plist $out
                local i=0
                while $PlistBuddy -c "Print BuildIdentities:$i" $out/BuildManifest.plist >/dev/null 2>&1; do
                    $PlistSet -c "Set BuildIdentities:$i:Manifest:$comp:Info:Path $dpath" $out/BuildManifest.plist 2>/dev/null
                    i=$((i+1))
                done
                [[ -s $out/BuildManifest.plist ]] && changed+=("BuildManifest.plist")
            fi
        fi
    done < <($jq -r '.FirmwarePatches // {} | keys_unsorted[]' "$info")

    local asr_sign=nosign
    if [[ $device_type == "iPhone2,1" && -s $out/Downgrade/RestoreKernelCache ]]; then
        log "Patch restore kernelcache (-a)"
        if ipsw_patch_kernel_img3 $out/Downgrade/RestoreKernelCache -a; then
            asr_sign=
        else
            warn "Failed to patch the restore kernelcache, keeping the original ASR signature."
        fi
    fi

    local rootfs_name=$($jq -r '.RootFilesystem' "$info")
    local root_size=$($jq -r '.RootFilesystemSize' "$info")
    for tar in "${tars[@]}"; do
        root_size=$((root_size + ($(wc -c < "$tar") + 1048575) / 1048576))
    done
    local root_min=$root_size
    root_size=$((root_size + ${ipsw_xpwn_size_add:-0}))
    log "RootFS: $rootfs_name"
    file_extract_from_archive "$ipsw_path.ipsw" "$rootfs_name" $out
    rm -f rootfs.dec
    "$dir/dmg" extract "$out/$rootfs_name" rootfs.dec -k "$($jq -r '.RootFilesystemKey' "$info")"
    rm -f "$out/$rootfs_name"
    [[ -s rootfs.dec ]] || error "Failed to decrypt the RootFS."
    # a full rootfs has no room to extend its allocation file in one large grow
    log "RootFS: growing to $root_min MB, then $root_size MB"
    hfs_grow rootfs.dec $((root_min*1024*1024))
    if (( root_size > root_min )); then
        hfs_grow rootfs.dec $((root_size*1024*1024))
    fi
    while read -r file; do
        [[ -z $file ]] && continue
        patch=$($jq -r --arg f "$file" '[.FilesystemPatches[][] | select(.File == $f and .Action == "Patch")][0].Patch' "$info")
        log "RootFS: patching $file ($patch)"
        rm -f fsp.orig fsp.patched
        "$dir/hfsplus" rootfs.dec extract "$file" fsp.orig
        [[ -s fsp.orig ]] || error "Failed to find $file in the RootFS."
        $bspatch fsp.orig fsp.patched "$FirmwareBundle/$patch" || error "Failed to patch $file."
        "$dir/hfsplus" rootfs.dec rm "$file"
        "$dir/hfsplus" rootfs.dec add fsp.patched "$file" || error "Failed to add $file to the RootFS."
        "$dir/hfsplus" rootfs.dec chmod 755 "$file"
        "$dir/hfsplus" rootfs.dec chown 0:0 "$file"
        rm -f fsp.orig fsp.patched
    done < <($jq -r '.FilesystemPatches // {} | [.[][] | select(.Action == "Patch") | .File] | unique[]' "$info")
    if [[ $ipsw_xpwn_punchd == 1 ]]; then
        log "RootFS: launchd -> punchd"
        "$dir/hfsplus" rootfs.dec mv sbin/launchd sbin/punchd || error "Failed to move launchd."
    fi
    for tar in "${tars[@]}"; do
        log "RootFS: untar $tar"
        "$dir/hfsplus" rootfs.dec untar "$tar" || error "Failed to add $tar to the RootFS."
    done
    if [[ $ipsw_jailbreak == 1 ]]; then
        rootfs_allow_daemons rootfs.dec
        rootfs_dpkg_register rootfs.dec "${tars[@]}"
    fi
    if [[ $ipsw_xpwn_punchd == 1 ]]; then
        local f
        for f in punchd launchd; do
            rm -f launchd.check
            "$dir/hfsplus" rootfs.dec extract sbin/$f launchd.check >/dev/null 2>&1
            [[ -s launchd.check ]] || error "No sbin/$f in the RootFS after adding the tars, it would not boot."
        done
        rm -f launchd.check
    fi

    log "Ramdisk: $ramdisk_name"
    [[ -n $ramdisk_name ]] || error "The firmware bundle has no Restore Ramdisk."
    rm -f rd.dec
    "$dir/reimagine" "$out/$ramdisk_name" rd.dec $(img3_decrypt_args "$out/$ramdisk_name" $ramdisk_iv $ramdisk_key) -r
    [[ -s rd.dec ]] || error "Failed to decrypt the ramdisk."
    local rdfile rd_add=0
    while read -r rdfile; do
        [[ -n $rdfile ]] && rd_add=$((rd_add + 1048576))
    done < <($jq -r '.RamdiskPatches // {} | .[].File' "$info")
    local nvram_reboot=
    if [[ $device_target_powder != 1 && $device_proc != 1 ]] && (( target_vers_maj >= 3 )); then
        nvram_reboot=1
        rd_add=$((rd_add + $(wc -c < ../resources/firmware/src/reboot) + 4096))
    fi
    "$dir/hfsplus" rd.dec grow $(( $(wc -c < rd.dec) + 10*4096 + rd_add ))
    while read -r rdfile; do
        [[ -z $rdfile ]] && continue
        patch=$($jq -r --arg f "$rdfile" '[.RamdiskPatches[] | select(.File == $f)][0].Patch' "$info")
        rm -f rdp.orig rdp.patched
        "$dir/hfsplus" rd.dec extract "$rdfile" rdp.orig
        [[ -s rdp.orig ]] || error "Failed to find $rdfile in the ramdisk."
        if [[ $rdfile == "usr/sbin/asr" && $device_proc != 1 && $device_type != "iPod2,1" ]]; then
            log "Ramdisk: patching asr"
            ipsw_patch_asr rdp.orig rdp.patched $asr_sign
        else
            log "Ramdisk: patching $rdfile ($patch)"
            $bspatch rdp.orig rdp.patched "$FirmwareBundle/$patch" || error "Failed to patch $rdfile."
        fi
        "$dir/hfsplus" rd.dec rm "$rdfile"
        "$dir/hfsplus" rd.dec add rdp.patched "$rdfile" || error "Failed to add $rdfile to the ramdisk."
        "$dir/hfsplus" rd.dec chmod 755 "$rdfile"
        "$dir/hfsplus" rd.dec chown 0:0 "$rdfile"
        rm -f rdp.orig rdp.patched
    done < <($jq -r '.RamdiskPatches // {} | .[].File' "$info")
    [[ $pass_delete == 1 ]] && "$dir/hfsplus" rd.dec rm usr/local/share/restore/PASS.png
    local options="$($jq -r '.RamdiskOptionsPath // "/usr/local/share/restore/options.plist"' "$info")"
    options="${options#/}"
    rm -f options.plist
    "$dir/hfsplus" rd.dec extract "$options" options.plist >/dev/null 2>&1
    if [[ -s options.plist ]]; then
        for key in CreateFilesystemPartitions SystemPartitionSize UpdateBaseband MinimumSystemPartition; do
            $PlistBuddy -c "Delete :$key" options.plist >/dev/null 2>&1
        done
        $PlistBuddy -c "Add :MinimumSystemPartition integer $root_size" options.plist
    else
        printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict/></plist>\n' > options.plist
    fi
    $PlistBuddy -c "Add :CreateFilesystemPartitions bool true" options.plist
    $PlistBuddy -c "Add :SystemPartitionSize integer $root_size" options.plist
    if [[ $ipsw_xpwn_bbupdate == 1 ]]; then
        $PlistBuddy -c "Add :UpdateBaseband bool true" options.plist
    else
        $PlistBuddy -c "Add :UpdateBaseband bool false" options.plist
    fi
    "$dir/hfsplus" rd.dec rm "$options" >/dev/null 2>&1
    "$dir/hfsplus" rd.dec add options.plist "$options" || error "Failed to add $options to the ramdisk."
    if [[ $nvram_reboot == 1 ]]; then
        ipsw_prepare_reboot_nvram_add rd.dec
    fi
    "$dir/reimagine" rd.dec "$out/$ramdisk_name.new" -t "$out/$ramdisk_name"
    [[ -s $out/$ramdisk_name.new ]] || error "Failed to repack the ramdisk."
    mv "$out/$ramdisk_name.new" "$out/$ramdisk_name"
    rm -f rd.dec options.plist
    changed+=("$ramdisk_name")

    log "RootFS: building dmg"
    "$dir/dmg" build rootfs.dec "$out/$rootfs_name"
    [[ -s $out/$rootfs_name ]] || error "Failed to build dmg. Please run the script again"
    rm -f rootfs.dec
    changed+=("$rootfs_name")

    log "Add all to custom IPSW"
    local abs="$PWD/xpwn.ipsw"
    (cd $out && zip -r0 "$abs" $(printf '%s\n' "${changed[@]}" | sort -u)) || error "Failed to add the patched files to the custom IPSW."
    rm -rf $out
    mv xpwn.ipsw temp.ipsw
}

ipsw_prepare_bundle() {
    device_fw_key_check $1
    local ipsw_p="$ipsw_path"
    local key="$device_fw_key"
    local vers="$device_target_vers"
    local build="$device_target_build"
    local root_size=1000
    FirmwareBundle="FirmwareBundles/"

    mkdir -p FirmwareBundles
    local FirmwareBundle2="../resources/firmware/FirmwareBundles/Down_${device_type}_${vers}_${build}.bundle"
    if [[ -d $FirmwareBundle2 ]]; then
        FirmwareBundle+="Down_"
    fi
    FirmwareBundle+="${device_type}_${vers}_${build}.bundle"
    local NewPlist=$FirmwareBundle/Info.plist
    mkdir -p $FirmwareBundle

    log "Generating firmware bundle for $device_type-$vers ($build) $1..."

    if [[ $device_proc != 1 && $device_type != "iPod2,1" ]] || (( target_vers_maj >= 4 )); then
        log "Extract BuildManifest.plist"
        file_extract_from_archive "$ipsw_p.ipsw" BuildManifest.plist
    fi
    log "Extract Restore.plist and manifest"
    file_extract_from_archive "$ipsw_p.ipsw" Restore.plist
    file_extract_from_archive "$ipsw_p.ipsw" $all_flash/manifest
    mv manifest $FirmwareBundle/

    log "Extract and decrypt ramdisk"
    local ramdisk_name="$($PlistBuddy -c "Print RestoreRamDisks:User" Restore.plist | tr -d '"')"
    local RamdiskIV=$(echo "$key" | $jq -j '.keys[] | select(.image == "RestoreRamdisk") | .iv')
    local RamdiskKey=$(echo "$key" | $jq -j '.keys[] | select(.image == "RestoreRamdisk") | .key')
    file_extract_from_archive "$ipsw_p.ipsw" $ramdisk_name
    "$dir/reimagine" $ramdisk_name Ramdisk.raw $(img3_decrypt_args $ramdisk_name $RamdiskIV $RamdiskKey) -r

    if (( target_vers_maj <= 3 )); then
        root_size=750
        [[ $device_proc == 1 ]] && root_size=420
        [[ $device_type == "iPod2,1" ]] && root_size=450

    else
        log "Get options.$device_model.plist"
        "$dir/hfsplus" Ramdisk.raw extract usr/local/share/restore/options.$device_model.plist options.$device_model.plist
        if [[ ! -s options.$device_model.plist ]]; then
            log "No options.$device_model.plist. Fallback: Get options.plist"
            rm -f options.$device_model.plist
            "$dir/hfsplus" Ramdisk.raw extract usr/local/share/restore/options.plist options.plist
            mv options.plist options.$device_model.plist
        fi
        if [[ -s options.$device_model.plist ]]; then
            root_size="$($PlistBuddy -c "Print SystemPartitionSize" options.$device_model.plist | tr -d '"')"
        else
            warn "No options.plist. Using fallback root size"
        fi
    fi

    log "root_size: $root_size"
    local rootfs_name="$($PlistBuddy -c "Print SystemRestoreImages:User" Restore.plist | tr -d '"')"
    local rootfs_key="$(echo "$key" | $jq -j '.keys[] | select(.image == "RootFS") | .key')"
    if [[ -z $rootfs_key ]]; then
        error "Issue with firmware keys: Failed getting RootFS key."
    fi
    echo '<plist><dict>' > $NewPlist
    echo "<key>Filename</key><string>$ipsw_p.ipsw</string>" >> $NewPlist
    echo "<key>RootFilesystem</key><string>$rootfs_name</string>" >> $NewPlist
    echo "<key>RootFilesystemKey</key><string>$rootfs_key</string>" >> $NewPlist
    echo "<key>RootFilesystemSize</key><integer>$root_size</integer>" >> $NewPlist
    printf "<key>RamdiskOptionsPath</key><string>/usr/local/share/restore/options" >> $NewPlist
    if (( target_vers_maj >= 5 )) ||
       [[ $device_type == "iPad1,1" && $target_vers_maj == 4 ]]; then
        printf ".%s" "$device_model" >> $NewPlist
    fi
    echo ".plist</string>" >> $NewPlist
    echo "<key>SHA1</key><string>$device_target_sha1</string>" >> $NewPlist

    if [[ $ipsw_isbeta == 1 ]]; then
        warn "iOS 4.1 beta or older detected. Attempting workarounds"
        cp $FirmwareBundle2/* $FirmwareBundle
        echo "<key>RamdiskPatches</key><dict/>" >> $NewPlist
        echo "<key>FilesystemPatches</key><dict/>" >> $NewPlist
        ipsw_isbeta_needspatch=1
    elif [[ -d $FirmwareBundle2 && -s $FirmwareBundle2/asr.patch ]]; then
        cp $FirmwareBundle2/* $FirmwareBundle
        echo "<key>RamdiskPatches</key><dict>" >> $NewPlist
        echo "<key>asr</key><dict>" >> $NewPlist
        echo "<key>File</key><string>usr/sbin/asr</string><key>Patch</key><string>asr.patch</string></dict>" >> $NewPlist
        if [[ -s $FirmwareBundle/restoredexternal.patch ]]; then
            echo "<key>restoredexternal</key><dict>" >> $NewPlist
            echo "<key>File</key><string>usr/local/bin/restored_external</string><key>Patch</key><string>restoredexternal.patch</string></dict>" >> $NewPlist
        fi
        echo "</dict>" >> $NewPlist
    elif [[ -d $FirmwareBundle2 ]]; then
        cp $FirmwareBundle2/* $FirmwareBundle
        echo "<key>RamdiskPatches</key><dict/>" >> $NewPlist
    fi
    echo "<key>FilesystemPatches</key><dict>" >> $NewPlist # ipsw segfaults if this is missing lol
    if [[ $ipsw_hacktivate == 1 && $hacktivate_dap != 1 ]]; then
        echo "<key>Hacktivation</key><array><dict>" >> $NewPlist
        echo "<key>Action</key><string>Patch</string><key>File</key><string>usr/libexec/lockdownd</string>" >> $NewPlist
        echo "<key>Patch</key><string>lockdownd.patch</string></dict></array>" >> $NewPlist
    fi
    if [[ $device_type == "iPhone3,3" && $vers == "4.2"* && $device_target_other != 1 ]]; then
        # fix activation with the ios 7 baseband: https://github.com/tuanemss/BSPQMIShim
        local commcenter="8E401"
        [[ $build == "8E200" || $build == "8E303" ]] && commcenter="8E200"
        cp ../resources/patch/CommCenter.n92.$commcenter.patch $FirmwareBundle/CommCenter.patch
        echo "<key>CommCenter</key><array><dict><key>Action</key><string>Patch</string>" >> $NewPlist
        echo "<key>File</key><string>System/Library/Frameworks/CoreTelephony.framework/Support/CommCenter</string>" >> $NewPlist
        echo "<key>Patch</key><string>CommCenter.patch</string></dict></array>" >> $NewPlist
    fi
    echo "</dict>" >> $NewPlist

    if [[ $ipsw_isbeta_needspatch == 1 ]]; then
        echo "<key>FirmwarePatches</key><dict>" >> $NewPlist
        ipsw_prepare_keys RestoreDeviceTree $1
        ipsw_prepare_keys RestoreKernelCache $1
        ipsw_prepare_keys RestoreRamdisk $1
        echo "</dict>" >> $NewPlist
    elif [[ $device_target_build == "14"* ]]; then
        echo "<key>Firmware</key><dict>" >> $NewPlist
        ipsw_prepare_keys iBSS
        ipsw_prepare_keys iBEC
        ipsw_prepare_keys RestoreRamdisk
    else
        echo "<key>FirmwarePatches</key><dict>" >> $NewPlist
        ipsw_prepare_keys iBSS $1
        # ios 4 and lower do not need ibec patches. the exception is the ipad lineup
        if [[ $vers != "3."* && $vers != "4."* ]] || [[ $device_type == "iPad1,1" || $device_type == "iPad2"* ]]; then
            ipsw_prepare_keys iBEC $1
        fi
        if (( target_vers_maj >= 3 )); then
            ipsw_prepare_keys RestoreDeviceTree $1
        fi

        if [[ $ipsw_24o == 1 || $device_target_vers == "8.4.4" || $device_target_vers == "3.0"* ]]; then
            : # skip restorekernelcache for these
        elif (( target_vers_maj >= 3 )); then
            ipsw_prepare_keys RestoreKernelCache $1
        fi

        ipsw_prepare_keys RestoreRamdisk $1
        if [[ $1 == "old" ]]; then
            if [[ $ipsw_24o == 1 ]]; then # old bootrom ipod2,1 3.1.x
                ipsw_prepare_keys iBoot $1
                ipsw_prepare_keys KernelCache $1
            elif [[ $device_type == "iPod2,1" && $device_target_vers == "3.1.3" ]]; then
                : # dont patch iboot/kcache for new bootrom ipod2,1 3.1.3
            elif [[ $device_proc == 1 ]]; then
                if [[ $device_target_vers == "3.1"* || $target_vers_maj == 4 ]]; then
                    ipsw_prepare_keys KernelCache $1
                fi
                if [[ $target_vers_maj == 3 ]]; then
                    ipsw_prepare_keys iBoot $1
                    ipsw_prepare_keys LLB $1
                fi
                if (( target_vers_maj <= 3 )); then
                    ipsw_prepare_keys WTF2 $1
                fi
            else
                case $device_target_vers in
                    $device_latest_vers | 4.1 ) :;;
                    3.0* ) ipsw_prepare_keys iBoot $1;;
                    * )
                        ipsw_prepare_keys iBoot $1
                        ipsw_prepare_keys KernelCache $1
                    ;;
                esac
            fi
        fi
        echo "</dict>" >> $NewPlist
    fi

    echo "</dict></plist>" >> $NewPlist
    cat $NewPlist
}

ipsw_prepare_atv() {
    atv="../saved/atv"
    rev="rev2"
    local atv_url="https://github.com/LukeZGD/Legacy-iOS-Kit-Keys/releases/download/a/atv.zip"
    if [[ ! -e $atv/$rev ]]; then
        rm -rf $atv/
        file_download "$atv_url" atv.zip
        file_extract atv.zip
        mkdir -p $atv/
        mv atv-* $atv/
        touch $atv/$rev
    fi
}

ipsw_prepare_32bit() {
    local tars=()
    local JBFiles=()
    local kjb=
    ipsw_powder_daibutsu=
    ipsw_powder_punchd=
    ipsw_powder_untether=
    [[ $ipsw_jailbreak == 1 && $device_target_powder == 1 ]] && kjb=1
    # redirect to ipsw_prepare_jailbreak for 4.1 and lower
    case $device_target_vers in
        [23]* | 4.[01]* ) ipsw_prepare_jailbreak $1; return;;
        10* )
            if [[ $ipsw_jailbreak != 1 ]]; then
                if [[ ! -s "$ipsw_custom.ipsw" && $ipsw_gasgauge_patch == 1 ]]; then
                    log "Copying custom IPSW..."
                    cp "$ipsw_path.ipsw" "$ipsw_custom.ipsw"
                fi
                return
            fi
        ;;
    esac
    # use everuntether+jsc_untether instead of everuntether+dsc haxx for a5(x) 8.0-8.2
    if [[ $ipsw_jailbreak == 1 && $device_proc == 5 ]]; then
        case $device_target_vers in
            8.[012]* )
                ipsw_everuntether=1
                JBFiles=("everuntether.tar")
            ;;
        esac
    fi
    if [[ -s "$ipsw_custom.ipsw" ]]; then
        log "Found existing Custom IPSW. Skipping IPSW creation."
        return
    elif [[ $ipsw_jailbreak == 1 && $kjb != 1 && $ipsw_everuntether != 1 && $device_type != AppleTV[23]* ]]; then
        if [[ $target_vers_maj == 8 ]]; then
            ipsw_powder_daibutsu=1
            cp $jelbrek/daibutsu/bin.tar $jelbrek/daibutsu/untether.tar .
            ipsw_prepare_rebootsh
        elif [[ $target_vers_maj == 7 ]]; then
            ipsw_powder_daibutsu=1
            cp $jelbrek/daibutsu/bin.tar .
            cp $jelbrek/aquila_7.tar untether.tar
            ipsw_prepare_rebootsh aquila
        fi
    elif [[ $ipsw_nskip == 1 ]]; then
        :
    elif [[ $ipsw_jailbreak != 1 && $device_target_build != "9A406" && # 9a406 needs custom ipsw
            $device_proc != 4 && $ipsw_actrec != 1 && $device_target_tethered != 1 && $ipsw_isbeta != 1 ]]; then
        log "No need to create custom IPSW for non-jailbroken restores on $device_type-$device_target_build"
        return
    fi
    if [[ $ipsw_hacktivate == 1 ]]; then
        hacktivate_prepare
    fi
    ipsw_powder_bbupdate=
    if [[ $device_use_bb != 0 && $device_type != "$device_disable_bbupdate" ]]; then
        ipsw_powder_bbupdate=1
    fi

    if [[ $ipsw_jailbreak == 1 && $device_type == AppleTV[23]* ]]; then
        ipsw_prepare_atv
        JBFiles=("$atv/atv-bootstrap.tar" "$atv/atv-setup.tar")
        case $device_target_vers in
            8.* ) JBFiles+=("$atv/atv-etason.tar" "$jelbrek/fstab8.tar");;
            6.* ) JBFiles+=("$atv/atv-p0sixspwn.tar" "$jelbrek/fstab_rw.tar");;
        esac
        if [[ $ipsw_openssh == 1 ]]; then
            cp $jelbrek/openssh.tar.gz $jelbrek/openssl.tar.gz .
            gzip -d openssh.tar.gz
            gzip -d openssl.tar.gz
            JBFiles+=("$jelbrek/sshdeb.tar" "openssh.tar" "openssl.tar")
        fi

    elif [[ $ipsw_jailbreak == 1 ]]; then
        [[ $kjb != 1 ]] && case $device_target_vers in
            9.3.[56] ) JBFiles=("iocaste.tar"); ipsw_powder_untether=1;;
            10.* ) JBFiles=("procyon.tar"); ipsw_powder_untether=1;;
            9.*  ) JBFiles=("everuntether.tar");;
            6.1.[3456] ) JBFiles=("p0sixspwn.tar");;
            6.*  ) JBFiles=("evasi0n6-untether.tar");;
            5.*  ) JBFiles=("g1lbertJB/${device_type}_${device_target_build}.tar");; # temporary measure for ios 5
            4.3* ) JBFiles=("aquila_4.tar");;
            4.2.9 | 4.2.10 ) JBFiles=("aquila_4_cdma.tar");;
            4.2.[8761] )
                ipsw_powder_punchd=1
                JBFiles=("greenpois0n/${device_type}_${device_target_build}.tar")
            ;;
        esac

        if [[ -n ${JBFiles[0]} ]]; then
            JBFiles[0]=$jelbrek/${JBFiles[0]}
        fi
        case $device_target_vers in
            10.* | [98].* ) JBFiles+=("$jelbrek/fstab8.tar");;
            7.*    ) JBFiles+=("$jelbrek/fstab7.tar");;
            4.*    ) JBFiles+=("$jelbrek/fstab_old.tar");;
            *      ) JBFiles+=("$jelbrek/fstab_rw.tar");;
        esac
        JBFiles+=("bootstrap.tar")
        if [[ $ipsw_install_cydia == 1 ]]; then
            JBFiles+=("$jelbrek/cydia.tar")
        fi
        if [[ $ipsw_install_melder == 1 ]]; then
            JBFiles+=("$jelbrek/melder.tar")
        fi
        ipsw_debs_prepare
        if [[ $ipsw_install_debs == 1 ]]; then
            JBFiles+=("ipsw_debs.tar")
        fi
        if [[ $ipsw_stashing != 1 ]]; then
            JBFiles+=("$jelbrek/nostash.tar")
        fi
        case $device_target_vers in
            10.* | 9.* ) JBFiles+=("$jelbrek/launchctl.tar");;
        esac
        case $device_target_vers in
            5.* ) JBFiles+=("$jelbrek/cydiasubstrate5.tar");;
            [6789].* | 10.* ) JBFiles+=("$jelbrek/mobilesubstrate.tar");;
        esac
        if [[ $ipsw_openssh == 1 ]]; then
            cp $jelbrek/openssh.tar.gz $jelbrek/openssl.tar.gz .
            gzip -d openssh.tar.gz
            gzip -d openssl.tar.gz
            JBFiles+=("$jelbrek/sshdeb.tar" "openssh.tar" "openssl.tar")
        fi

        # temporary measure for ios 5
        if [[ $target_vers_maj == 5 && $device_target_tethered == 1 ]]; then
            JBFiles+=("$jelbrek/g1lbertJB/install.tar")
        fi

        case $device_target_vers in
            [432]* ) :;;
            * ) JBFiles+=("$jelbrek/LukeZGD.tar");;
        esac
        if [[ $device_type == "iPhone3,3" && $device_target_vers == "4.2"* && $device_target_other == 1 ]]; then
            JBFiles+=("$jelbrek/bspqmishim.tar")
        fi
        status_prepare "$jelbrek/bootstrap.tar.gz" status.tar 0 "$ipsw_install_cydia" "$ipsw_install_melder"
        JBFiles+=("status.tar")
        cp $jelbrek/bootstrap.tar.gz .
        gzip -d bootstrap.tar.gz
    fi

    if [[ $ipsw_isbeta == 1 ]]; then
        ipsw_prepare_systemversion
        tars+=("systemversion.tar")
    fi
    if [[ $1 == "iboot" ]]; then
        tars+=("iBoot.tar")
    fi
    if [[ $device_type == "$device_disable_bbupdate" && $device_deadbb != 1 ]]; then
        tars+=("../saved/$device_type/baseband-$device_ecid.tar")
    fi
    if [[ $ipsw_actrec == 1 ]]; then
        tars+=("../saved/$device_type/activation-$device_ecid.tar")
    fi
    if [[ $device_type == "iPhone4,1" && $target_vers_maj == 5 && $device_type != "$device_disable_bbupdate" ]]; then
        # ios 5 looks for the personalized baseband firmware here, the restore writes it to the ios 6+ path
        mkdir -p usr/standalone/firmware
        ln -s ../../local/standalone/firmware/Baseband/Trek/Trek-personalized.zip usr/standalone/firmware/Trek-personalized.zip
        tar_root trek-personalized.tar usr/standalone/firmware
        JBFiles+=("trek-personalized.tar")
    fi
    if [[ $hacktivate_dap == 1 ]]; then
        tars+=("$jelbrek/hacktivate_dap.tar")
    fi

    local bootargs="$device_bootargs_default"
    if [[ $ipsw_verbose == 1 ]]; then
        bootargs="pio-error=0 -v"
    fi
    [[ -n $device_bootargs ]] && bootargs+=" $device_bootargs"
    ipsw_powder_bootargs="$bootargs"
    ipsw_powder_fsjb=$kjb
    ipsw_powder_single=1
    local all_flash_save="$all_flash"
    # ios 10 has no all_flash.<model>ap.production folder
    [[ $device_target_build == "14"* ]] && all_flash="Firmware/all_flash"
    ipsw_prepare_powder_build "${tars[@]}" "${JBFiles[@]}"
    all_flash="$all_flash_save"
    ipsw_powder_single=

    if [[ ! -e temp.ipsw ]]; then
        if [[ $platform == "macos" && $platform_arch == "arm64" ]]; then
            warn "Updating to macOS 12.6 or newer is recommended for Apple Silicon Macs to resolve issues."
        fi
        error "Failed to find custom IPSW. Please run the script again"
    fi

    [[ $ipsw_fourthree == 1 ]] && ipsw_prepare_fourthree
    ipsw_bbreplace

    mv temp.ipsw "$ipsw_custom.ipsw" || error "Failed to save $ipsw_custom.ipsw."
}

replace_plist_data() {
    local key="$1"
    local value="$2"

    awk -v key="$key" -v value="$value" '
    $0 ~ "<key>" key "</key>" {
        print
        getline
        if ($0 ~ /<data>/) {
            print
            print "\t\t\t\t\t" value

            while (getline) {
                if ($0 ~ /<\/data>/) {
                    print
                    break
                }
            }
            next
        }
    }
    { print }
    ' BuildManifest.plist > tmp.plist &&
    mv tmp.plist BuildManifest.plist
}

ipsw_bbdigest() {
    # assume target_identity is already set since this is only used in ipsw_bbreplace
    local loc="BuildIdentities:$target_identity:"
    if [[ $2 != "UniqueBuildID" ]]; then
        loc+="Manifest:BasebandFirmware:"
    fi
    loc+="$2"
    local out="$1"
    log "Replacing $2"
    if [[ $platform == "macos" ]]; then
        echo $out | base64 --decode > t
        $PlistBuddy -c "Import $loc t" BuildManifest.plist
        rm t
        return
    fi
    in=$($PlistBuddy -c "Print $loc" BuildManifest.plist | tr -d "<>" | xxd -r -p | base64)
    in="${in}<"
    in="$(echo "$in" | sed -e 's,AAAAAAAAAAAAAAAAAAAAAAA<,==,' \
                           -e 's,AAAAAAAAAAAAA<,=,' \
                           -e 's,AAAAAAAAA<,=,')"
    case $2 in
        *"PartialDigest" )
            in="${in%????????????}"
            in=$(grep -m1 "$in" BuildManifest.plist)
            sed "s,$in,replace," BuildManifest.plist | \
            awk 'f{f=0; next} /replace/{f=1} 1' | \
            awk '/replace$/{printf "%s", $0; next} 1' > tmp.plist
            in="replace"
        ;;
        * ) mv BuildManifest.plist tmp.plist;;
    esac
    sed "s,$in,$out," tmp.plist > BuildManifest.plist
    rm tmp.plist
}

ipsw_bbreplace() {
    local rsb1
    local sbl1
    local path
    local rsb_latest
    local sbl_latest
    local bbfw
    local ubid
    if [[ $device_use_bb == 0 || $device_target_vers == "$device_latest_vers" ||
          $device_type == "$device_disable_bbupdate" ]] || (( device_proc < 5 )); then
        return
    fi

    if [[ $1 != "exist" ]]; then
        log "Extracting BuildManifest from IPSW"
        file_extract_from_archive temp.ipsw BuildManifest.plist
    fi
    ipsw_get_ramdisk_identity Erase BuildManifest.plist
    bbfw="Print BuildIdentities:$target_identity:Manifest:BasebandFirmware"
    mkdir -p Firmware
    restore_download_bbsep
    cp $restore_baseband Firmware/$device_use_bb

    case $device_type in
        iPhone4,1 ) ubid="d9Xbp0xyiFOxDvUcKMsoNjIvhwQ=";;
        iPhone5,1 ) ubid="IcrFKRzWDvccKDfkfMNPOPYHEV0=";;
        iPhone5,2 ) ubid="lnU0rtBUK6gCyXhEtHuwbEz/IKY=";;
        iPhone5,3 ) ubid="dwrol4czV3ijtNHh3w1lWIdsNdA=";;
        iPhone5,4 ) ubid="Z4ST0TczwAhpfluQFQNBg7Y3BVE=";;
        iPad2,6 ) ubid="L73HfN42pH7qAzlWmsEuIZZg2oE=";;
        iPad2,7 ) ubid="z/vJsvnUovZ+RGyXKSFB6DOjt1k=";;
        iPad3,5 ) ubid="849RPGQ9kNXGMztIQBhVoU/l5lM=";;
        iPad3,6 ) ubid="cO+N+Eo8ynFf+0rnsIWIQHTo6rg=";;
    esac
    ipsw_bbdigest $ubid UniqueBuildID

    case $device_type in
        iPhone4,1 )
            rsb1=$($PlistBuddy -c "$bbfw:eDBL-Version" BuildManifest.plist)
            sbl1=$($PlistBuddy -c "$bbfw:RestoreDBL-Version" BuildManifest.plist)
            path=$($PlistBuddy -c "$bbfw:Info:Path" BuildManifest.plist | tr -d '"')
            rsb_latest="-1577031936"
            sbl_latest="-1575983360"
            ipsw_bbdigest XAAAAADHAQCqerR8d+PvcfusucizfQ4ECBI0TA== RestoreDBL-PartialDigest
            ipsw_bbdigest Q1TLjk+/PjayCzSJJo68FTtdhyE= AMSS-HashTableDigest
            ipsw_bbdigest KkJI7ufv5tfNoqHcrU7gqoycmXA= OSBL-DownloadDigest
            ipsw_bbdigest eAAAAADIAQDxcjzF1q5t+nvLBbvewn/arYVkLw== eDBL-PartialDigest
            ipsw_bbdigest 3CHVk7EmtGjL14ApDND81cqFqhM= AMSS-DownloadDigest
        ;;
        iPhone5,[12] | iPad2,[67] | iPad3,[56] )
            rsb1=$($PlistBuddy -c "$bbfw:RestoreSBL1-Version" BuildManifest.plist)
            sbl1=$($PlistBuddy -c "$bbfw:SBL1-Version" BuildManifest.plist)
            path=$($PlistBuddy -c "$bbfw:Info:Path" BuildManifest.plist | tr -d '"')
            rsb_latest="-1559114512"
            sbl_latest="-1560163088"
            ipsw_bbdigest 2bmJ7Vd+WAmogV+hjq1a86UlBvA= APPS-DownloadDigest
            ipsw_bbdigest oNmIZf39zd94CPiiKOpKvhGJbyg= APPS-HashTableDigest
            ipsw_bbdigest dFi5J+pSSqOfz31fIvmah2GJO+E= DSP1-DownloadDigest
            ipsw_bbdigest HXUnmGmwIHbVLxkT1rHLm5V6iDM= DSP1-HashTableDigest
            ipsw_bbdigest oA5eQ8OurrWrFpkUOhD/3sGR3y8= DSP2-DownloadDigest
            ipsw_bbdigest L7v8ulq1z1Pr7STR47RsNbxmjf0= DSP2-HashTableDigest
            ipsw_bbdigest MZ1ERfoeFcbe79pFAl/hbWUSYKc= DSP3-DownloadDigest
            ipsw_bbdigest sKmLhQcjfaOliydm+iwxucr9DGw= DSP3-HashTableDigest
            ipsw_bbdigest oiW/8qZhN0r9OaLdUHCT+MMGknY= RPM-DownloadDigest
            ipsw_bbdigest fAAAAEAQAgAH58t5X9KETIPrycULi8dg7b2rSw== RestoreSBL1-PartialDigest
            ipsw_bbdigest ZAAAAIC9AQAfgUcPMN/lMt+U8s6bxipdy6td6w== SBL1-PartialDigest
            ipsw_bbdigest kHLoJsT9APu4Xwu/aRjNK10Hx84= SBL2-DownloadDigest
        ;;
        iPhone5,[34] )
            rsb1=$($PlistBuddy -c "$bbfw:RestoreSBL1-Version" BuildManifest.plist)
            sbl1=$($PlistBuddy -c "$bbfw:SBL1-Version" BuildManifest.plist)
            path=$($PlistBuddy -c "$bbfw:Info:Path" BuildManifest.plist | tr -d '"')
            rsb_latest="-1542379296"
            sbl_latest="-1543427872"
            ipsw_bbdigest TSVi7eYY4FiAzXynDVik6TY2S1c= APPS-DownloadDigest
            ipsw_bbdigest xd/JBOTxYJWmLkTWqLWl8GeINgU= APPS-HashTableDigest
            ipsw_bbdigest RigCEz69gUymh2UdyJdwZVx74Ic= DSP1-DownloadDigest
            ipsw_bbdigest a3XhREtzynTWtyQGqi/RXorXSVE= DSP1-HashTableDigest
            ipsw_bbdigest 3JTgHWvC+XZYWa5U5MPvle+imj4= DSP2-DownloadDigest
            ipsw_bbdigest Hvppb92/1o/cWQbl8ftoiW5jOLg= DSP2-HashTableDigest
            ipsw_bbdigest R60ZfsOqZX+Pd/UnEaEhWfNvVlY= DSP3-DownloadDigest
            ipsw_bbdigest DFQWkktFWNh90G2hOfwO14oEbrI= DSP3-HashTableDigest
            ipsw_bbdigest Rsn+u2mOpYEmdrw98yA8EDT5LiE= RPM-DownloadDigest
            ipsw_bbdigest cAAAAIC9AQBLeCHzsjHo8Q7+IzELZTV/ri/Vow== RestoreSBL1-PartialDigest
            ipsw_bbdigest eAAAAEBsAQB9b44LqXjR3izAYl5gB4j3Iqegkg== SBL1-PartialDigest
            ipsw_bbdigest iog3IVe+8VqgQzP2QspgFRUNwn8= SBL2-DownloadDigest
        ;;
    esac

    log "Replacing $rsb1 with $rsb_latest"
    log "Replacing $sbl1 with $sbl_latest"
    log "Replacing $path with Firmware/$device_use_bb"
    sed -e "s,$rsb1,$rsb_latest," \
        -e "s,$sbl1,$sbl_latest," \
        -e "s,$path,Firmware/$device_use_bb," BuildManifest.plist > tmp.plist
    mv tmp.plist BuildManifest.plist

    zip -r0 temp.ipsw Firmware/$device_use_bb BuildManifest.plist
}

ipsw_nand_chips_flag() {
    case $device_type in
        iPhone3,* | iPod4,1 ) [[ $target_vers_maj == 4 ]] && echo "--nand-chips";;
        iPad2,[123] ) [[ $device_target_vers == "4.3"* || $device_target_vers == "5.0"* ]] && echo "--nand-chips";;
    esac
}

ipsw_ppn_pools_flag() {
    case $device_type in
        iPhone4,1 | iPad2,* | iPad3,[123] ) [[ $target_vers_maj == 5 ]] && echo "--ppn-pools";;
    esac
}

ipsw_ppn_reformat_flag() {
    case $device_type in
        iPhone3,* | iPod4,1 ) [[ $target_vers_maj == 4 ]] && echo "--ppn-reformat";;
    esac
}

ipsw_patch_kernel_img3() {
    # usage: ipsw_patch_kernel_img3 <decrypted kernelcache img3> <Kernel64Patcher flags...>
    local img3="$1"
    shift
    rm -f kernelcache.img3.dec kernelcache.img3.patched
    "$dir/reimagine" "$img3" kernelcache.img3.dec -x -r
    "$dir/Kernel64Patcher" kernelcache.img3.dec kernelcache.img3.patched "$@"
    local ret=1
    if [[ -s kernelcache.img3.patched ]] && img3_kernel_repack kernelcache.img3.patched "$img3.new" "$img3"; then
        mv "$img3.new" "$img3"
        ret=0
    fi
    rm -f kernelcache.img3.dec kernelcache.img3.patched
    return $ret
}

ipsw_patch_kernel_ppn_reformat() {
    # usage: ipsw_patch_kernel_ppn_reformat <decrypted kernelcache img3>
    [[ -z $(ipsw_ppn_reformat_flag) ]] && return
    log "Patch kernelcache for newer PPN NAND signatures"
    ipsw_patch_kernel_img3 "$1" $(ipsw_ppn_reformat_flag) ||
        warn "Failed to patch kernelcache for newer PPN NAND signatures, restoring later hardware may fail."
}

ipsw_powder_restore_flags() {
    # the restore kernel has no amfi/cs boot-args; the post-restore steps need LwVM writes and no sandbox (in -j)
    # $1 is the restore kernel's version (default the target)
    echo "-a"
    case ${1:-$device_target_vers} in
        9.* | 10.* ) echo "-j";;
    esac
    ipsw_ppn_reformat_flag
}

ipsw_powder_marker() {
    # usage: ipsw_powder_marker <ramdisk>; iOS 8+ launchd skips /Library/LaunchDaemons, /jbloader makes reboot run /reloader
    [[ $ipsw_powder_fsjb == 1 ]] && (( target_vers_maj >= 8 )) || return 0
    printf "A" > jbloader
    "$dir/hfsplus" "$1" add jbloader jbloader
    rm -f jbloader
}

ipsw_prepare_later_nand() {
    local flags="$(ipsw_nand_chips_flag) $(ipsw_ppn_pools_flag)"
    local ibec="Firmware/dfu/iBEC.${device_model}ap.RELEASE.dfu"
    local iv
    local key
    if [[ -n ${flags// } ]]; then
        log "Patch restore iBEC for later NAND: $flags"
        iv=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "iBEC") | .iv')
        key=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "iBEC") | .key')
        file_extract_from_archive temp.ipsw $ibec
        mv $(basename $ibec) iBEC.orig
        "$dir/reimagine" iBEC.orig iBEC.dec $(img3_decrypt_args iBEC.orig $iv $key) -r
        "$dir/kairos" iBEC.dec iBEC.nand $flags || warn "Failed to patch restore iBEC for later NAND."
        if [[ -s iBEC.nand ]]; then
            mkdir -p Firmware/dfu
            "$dir/reimagine" iBEC.nand $ibec -t iBEC.orig
            zip -r0 temp.ipsw $ibec
        fi
    fi
    [[ -z $(ipsw_ppn_pools_flag) ]] && return
    local kernel_name=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "Kernelcache") | .filename')
    iv=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "Kernelcache") | .iv')
    key=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "Kernelcache") | .key')
    log "Patch kernelcache for later PPN NAND"
    file_extract_from_archive temp.ipsw $kernel_name
    mv $kernel_name kernelcache.orig
    "$dir/reimagine" kernelcache.orig kernelcache.dec $(img3_decrypt_args kernelcache.orig $iv $key) -x -r
    "$dir/Kernel64Patcher" kernelcache.dec kernelcache.patched --ppn-pools || warn "Failed to patch kernelcache for later PPN NAND."
    if [[ -s kernelcache.patched ]]; then
        img3_kernel_repack kernelcache.patched $kernel_name kernelcache.orig
        zip -r0 temp.ipsw $kernel_name
    fi
}

ibss_loads_kernel() {
    # usage: ibss_loads_kernel <decrypted iBSS>; ios 5+ iBSS only loads iBEC, so kairos rejects --debug and -b for it
    local vers=$(grep -aoE 'iBoot-[0-9]+' "$1" | head -1)
    vers=${vers#iBoot-}
    [[ -n $vers ]] && (( vers < 1219 ))
}

ipsw_patch_ibec_nand() {
    # usage: ipsw_patch_ibec_nand <comp> <kairos args...>
    local comp=$1
    local nand=
    shift
    [[ $comp == "iBSS" ]] && ! ibss_loads_kernel iBSS.dec && set -- --rsa
    [[ $comp == "iBEC" ]] && nand=$(ipsw_nand_chips_flag)
    rm -f $comp.patched
    "$dir/kairos" $comp.dec $comp.patched "$@" $nand
    if [[ ! -s $comp.patched && -n $nand ]]; then
        warn "No room for later NAND chips in $comp, restoring later hardware may fail."
        "$dir/kairos" $comp.dec $comp.patched "$@"
    fi
}

patch_iboot() {
    device_fw_key_check
    local iboot_name=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "iBoot") | .filename')
    local iboot_iv=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "iBoot") | .iv')
    local iboot_key=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "iBoot") | .key')
    if [[ -z $iboot_name ]]; then
        error "Issue with firmware keys: Failed getting iBoot. Check The Apple Wiki or your wikiproxy"
    fi
    local rsa="--rsa"
    log "Patch iBoot: $*"
    if [[ $1 == "--retag" || $1 == "--debug" ]]; then
        # already patched by powdersn0w
        iboot_name="${iboot_name/iBoot/iBoot2}"
        rsa=
        file_extract_from_archive temp.ipsw $all_flash/$iboot_name
    else
        file_extract_from_archive "$ipsw_path.ipsw" $all_flash/$iboot_name
    fi
    mv $iboot_name iBoot.orig
    "$dir/reimagine" iBoot.orig iBoot.dec $(img3_decrypt_args iBoot.orig $iboot_iv $iboot_key) -r
    "$dir/kairos" iBoot.dec iBoot.pwned $rsa "$@" $(ipsw_nand_chips_flag)
    if [[ ! -s iBoot.pwned ]]; then
        error "Failed to patch iBoot."
    fi
    if [[ -n $(ipsw_ppn_pools_flag) ]]; then
        "$dir/kairos" iBoot.pwned iBoot.nand --ppn-pools || warn "Failed to patch iBoot for later PPN NAND."
        [[ -s iBoot.nand ]] && mv iBoot.nand iBoot.pwned
    fi
    "$dir/reimagine" iBoot.pwned iBoot -t iBoot.orig
    if [[ $device_type == "iPad1,1" || $device_type == "iPhone5,"* ]] && [[ $ipsw_powder_5c70 != 1 ]]; then
        # ibec
        echo "0000010: 6365" | xxd -r - iBoot
        echo "0000020: 6365" | xxd -r - iBoot
    elif [[ $device_type != "iPhone2,1" ]]; then
        # ibob
        echo "0000010: 626F" | xxd -r - iBoot
        echo "0000020: 626F" | xxd -r - iBoot
    fi
    "$dir/reimagine" iBoot.pwned $iboot_name -t iBoot
}

ipsw_patch_file() {
    # usage: ipsw_patch_file <ramdisk/fs> <location> <filename> <patchfile>
    "$dir/hfsplus" "$1" extract "$2"/"$3" "$3"
    "$dir/hfsplus" "$1" rm "$2"/"$3"
    $bspatch "$3" "$3".patched "$4"
    "$dir/hfsplus" "$1" add "$3".patched "$2"/"$3"
    "$dir/hfsplus" "$1" chmod 755 "$2"/"$3"
    "$dir/hfsplus" "$1" chown 0:0 "$2"/"$3"
}

file_le32_read() {
    od -An -tu4 -j $2 -N4 "$1" | tr -d ' '
}

file_le32_write() {
    local v=$3
    printf "$(printf '\\%03o\\%03o\\%03o\\%03o' $((v & 255)) $((v >> 8 & 255)) $((v >> 16 & 255)) $((v >> 24 & 255)))" |
        dd of="$1" bs=1 seek=$2 conv=notrunc 2>/dev/null
}

ipsw_img3_pad() {
    # 4.x NOR drivers reject images of 4 KB or less
    local img
    local size
    for img in "$@"; do
        size=$(wc -c < "$img")
        if [[ $(head -c 4 "$img") == "3gmI" ]] && (( size <= 0x1000 )); then
            head -c $((0x1200 - size)) /dev/zero >> "$img"
            file_le32_write "$img" 4 $((0x1200))
        fi
    done
}

ipsw_scab_pad() {
    # pads inside the DATA tag so the unsigned SCAB stays well formed
    local img=$1
    local size=$(wc -c < "$img")
    local end=$((20 + $(file_le32_read "$img" 8)))
    local o=20
    local last
    [[ $(head -c 4 "$img") == "3gmI" ]] && (( size <= 0x1000 )) || return 0
    while (( o < end )); do
        last=$o
        (( o += $(file_le32_read "$img" $((o + 4))) ))
    done
    if (( o != end || end > size )) || [[ $(dd if="$img" bs=1 skip=$last count=4 2>/dev/null) != "ATAD" ]]; then
        error "Failed to pad APTicket image."
    fi
    head -c $((0x1200 - size)) /dev/zero >> "$img"
    file_le32_write "$img" $((last + 4)) $(( $(file_le32_read "$img" $((last + 4))) + 0x1200 - end ))
    file_le32_write "$img" 4 $((0x1200))
    file_le32_write "$img" 8 $((0x1200 - 20))
}

ipsw_prepare_ios4single() {
    local stage="ios4single"
    local all_flash2="$stage/$all_flash"
    local iboot

    if [[ -s "$ipsw_custom.ipsw" ]] && $unzip2 -l "$ipsw_custom.ipsw" $ipsw_marker &>/dev/null; then
        log "Found existing Custom IPSW. Skipping IPSW creation."
        return
    elif [[ -s "$ipsw_custom.ipsw" ]]; then
        log "Found existing Custom IPSW without metadata. Recreating it."
        rm -f "$ipsw_custom.ipsw"
    fi

    log "Extract all_flash from $device_base_vers base"
    rm -rf $stage
    mkdir -p $all_flash2
    file_extract_from_archive "$ipsw_base_path.ipsw" Firmware/all_flash/\* $all_flash2

    log "Add $device_target_vers DeviceTree to all_flash"
    rm -f $all_flash2/DeviceTree.${device_model}ap.img3
    file_extract_from_archive "$ipsw_path.ipsw" $all_flash/DeviceTree.${device_model}ap.img3 $all_flash2

    # the 4.x NOR driver only takes images under 512 KB
    local img
    local repl
    cp $all_flash2/manifest manifest.base
    while read -r img; do
        [[ -z $img || ! -s $all_flash2/$img ]] && continue
        (( $(wc -c < $all_flash2/$img) < 0x80000 )) && continue
        repl="$($unzip2 -Z1 "$ipsw_path.ipsw" "$all_flash/${img%%[-@.]*}[-@.]*" 2>/dev/null | head -1)"
        rm $all_flash2/$img
        if [[ -n $repl ]]; then
            log "Replace $img with $device_target_vers ${repl##*/} (too large for NOR flash)"
            file_extract_from_archive "$ipsw_path.ipsw" "$repl" $all_flash2
            sed -i.bak "s|^$img\$|${repl##*/}|" $all_flash2/manifest
        else
            warn "Removing $img, which is too large for NOR flash"
            sed -i.bak "/^$img\$/d" $all_flash2/manifest
        fi
        rm -f $all_flash2/manifest.bak
    done < manifest.base
    rm -f manifest.base

    local ExtraArr=("--boot-partition" "--boot-ramdisk")
    local comps=()
    # the 5.1.1 iBoot HFS exploit on ipad 1 hangs with extra images in NOR, which shift its heap
    if [[ $device_type != "iPad1,1" ]]; then
        ExtraArr+=("--retag" "logo" "logb" "--retag" "recm" "recb")
        comps=(AppleLogo RecoveryMode)
    fi
    case $device_target_vers in
        4.2.9 | 4.2.10 ) :;;
        * ) ExtraArr+=("--433");;
    esac
    local bootargs="$device_bootargs_default"
    if [[ $ipsw_verbose == 1 ]]; then
        bootargs="pio-error=0 -v"
    fi
    [[ -n $device_bootargs ]] && bootargs+=" $device_bootargs"
    bootargs+=" $device_bootargs_csbypass"
    ExtraArr+=("--debug" "-b" "$bootargs")
    patch_iboot "${ExtraArr[@]}"
    if [[ $device_type == "iPad1,1" ]]; then
        cp iBoot iBEC
        tar -cvf iBoot.tar iBEC
        iboot="iboot"
    else
        log "Add $device_target_vers iBoot to all_flash"
        cp iBoot $all_flash2/iBoot2.img3
        echo "iBoot2.img3" >> $all_flash2/manifest
    fi

    [[ -n ${comps[*]} ]] && ipsw_prepare_logos_convert
    local comp
    local name
    local custom
    local nor
    for comp in "${comps[@]}"; do
        log "Add $device_target_vers $comp to all_flash"
        name="$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "'$comp'") | .filename')"
        if [[ $comp == "AppleLogo" ]]; then
            custom="$ipsw_customlogo"
            nor="applelogob.img3"
        else
            custom="$ipsw_customrecovery"
            nor="recoverymodeb.img3"
        fi
        if [[ -n $custom ]]; then
            mv $all_flash/$name $name
        else
            file_extract_from_archive "$ipsw_path.ipsw" $all_flash/$name
            echo "0000010: 62" | xxd -r - $name
            echo "0000020: 62" | xxd -r - $name
        fi
        mv $name $all_flash2/$nor
        echo "$nor" >> $all_flash2/manifest
    done
    ipsw_img3_pad $all_flash2/*.img3

    ipsw_prepare_32bit $iboot
    ipsw_prepare_multipatch

    log "Add $device_base_vers all_flash to $ipsw_custom.ipsw"
    pushd $stage >/dev/null
    zip -r0 "../$ipsw_custom.ipsw" Firmware
    popd >/dev/null
    rm -rf $stage
}

ipsw_marker_add() {
    [[ -s "$ipsw_custom.ipsw" ]] || return
    $unzip2 -l "$ipsw_custom.ipsw" $ipsw_marker &>/dev/null && return
    local v
    {
        if [[ $ipsw_actrec == 1 ]] || [[ $device_type == "$device_disable_bbupdate" && $device_deadbb != 1 ]]; then
            echo "device_ecid=$device_ecid"
        fi
        for v in "${ipsw_marker_vars[@]}"; do
            echo "$v=${!v}"
        done
    } > $ipsw_marker
    zip -0 "$ipsw_custom.ipsw" $ipsw_marker
    rm -f $ipsw_marker
}

ipsw_marker_load() {
    # usage: ipsw_marker_load <ipsw path without extension>
    local marker="$($unzip2 -p "$1.ipsw" $ipsw_marker 2>/dev/null)"
    local k
    local v
    [[ -z $marker ]] && return 1
    while IFS='=' read -r k v; do
        [[ $v =~ ^[A-Za-z0-9.,_-]*$ ]] || continue
        case $k in
            device_ecid ) [[ $v == "$device_ecid" ]] || error "Selected IPSW was made for a different device (ECID $v)." \
                              "* It contains activation records or baseband of that device.";;
            * ) [[ " ${ipsw_marker_vars[*]} " == *" $k "* ]] && printf -v "$k" '%s' "$v";;
        esac
    done <<< "$marker"
}

ipsw_base_signed() {
    [[ $device_base_vers == "$device_latest_vers" ]] && return 0
    [[ -n $device_base_vers && -s ../resources/manifest/BuildManifest_${device_type}_${device_base_vers}.plist ]]
}

ipsw_personalize_apticket() {
    local ecid_le
    local ecid_be=
    local i

    log "Preparing APTicket from $shsh_path for NOR flash"
    ipsw_nor_image="applelogoT.img3"
    rm -f $ipsw_nor_image
    awk '/<key>APTicket<\/key>/{f=1;next} f{print; if(/<\/data>/) exit}' "$shsh_path" | sed 's/<[^>]*>//g' | tr -d '[:space:]' | base64 --decode > apticket.der
    if [[ ! -s apticket.der ]]; then
        error "Failed to get APTicket from $shsh_path"
    fi
    # ECID is stored little-endian under tag 0x81
    ecid_le="$(xxd -p apticket.der | tr -d '\n' | grep -o '8108[0-9a-f]\{16\}' | head -1)"
    ecid_le="${ecid_le:4}"
    for ((i = 14; i >= 0; i -= 2)); do
        ecid_be+="${ecid_le:i:2}"
    done
    if [[ $((16#$ecid_be)) != "$device_ecid" ]]; then
        error "APTicket ECID ($((16#$ecid_be))) does not match device ECID ($device_ecid)."
    fi

    "$dir/reimagine" apticket.der $ipsw_nor_image -t ../resources/firmware/src/scab_template.img3
    ipsw_scab_pad $ipsw_nor_image
    rm -f apticket.der
}

download_with_pzb() {
    local url="$1"
    local file="$2"
    local file_out="$3"
    local sha="$4"
    if [[ -z $file_out ]]; then
        file_out="$file"
    fi
    log "Downloading $file from: $url"
    "$dir/pzb" -g "$file" -o "$file_out" "$url"
    if [[ -n $sha ]]; then
        local sha_local="$($sha1sum "$file_out" | awk '{print $1}')"
        if [[ $sha_local != "$sha" ]]; then
            error "SHA1sum mismatch. Expected $sha, got $sha_local. Please run the script again"
        fi
    fi
}

ipsw_prepare_specialios7() {
    local all_flash2="$ipsw_custom/$all_flash"
    local patches="../resources/patch/touch4-ios7"
    local saves="../saved/touch4-ios7"
    local ipad1ios7="../saved/ipad1-ios7/repo"
    local kc="../saved/ipad1-ios7/kernelcache.release.n90" # iPhone3,1 7.1.2
    local ramdisk6="../saved/ipad1-ios7/048-2516-005.dmg" # iPad2,1 6.1.3

    source "../resources/modules/touch4-ios7-repairs.sh"
    if [[ $device_type == "iPod4,1" ]]; then
        touch4_ios7_resources
    fi

    if [[ -e "$ipsw_custom.ipsw" ]]; then
        if [[ $device_type != "iPod4,1" ]] || touch4_ios7_cached_ipsw "$ipsw_custom.ipsw"; then
            log "Found existing Custom IPSW. Skipping IPSW creation."
            return
        fi
        log "Rebuilding cached iPod4,1 IPSW with the current iOS 7 repairs"
    fi

    if [[ $device_type == "iPad1,1" ]]; then
        log "Preparing files"
        mkdir -p $ipad1ios7
        if [[ ! -s $kc ]]; then
            local sha="b7b8771c6b54f472b1342f5cb92e3cf730ac9ef7"
            log "Downloading iPhone3,1 7.1.2 kernelcache"
            download_with_pzb "https://secure-appldnld.apple.com/iOS7.1/031-4812.20140627.cq6y8/iPhone3,1_7.1.2_11D257_Restore.ipsw" $(basename $kc) kc $sha
            mv kc $kc
        fi
        if [[ ! -s $ramdisk6 ]]; then
            local sha="dcb5760e02a2abc4cfec610cca8c359179c3eebc"
            log "Downloading iPad2,1 6.1.3 ramdisk"
            download_with_pzb "https://secure-appldnld.apple.com/iOS6.1/091-2397.20130319.EEae9/iPad2,1_6.1.3_10B329_Restore.ipsw" $(basename $ramdisk6) ramdisk6 $sha
            mv ramdisk6 $ramdisk6
        fi

        log "Preparing ipad-1-ios-7"
        if [[ ! -s $ipad1ios7/run.tool ]]; then
            local repo="https://github.com/amy-and-nicole/ipad-1-ios-7"
            rm -rf $ipad1ios7
            log "git clone: $repo"
            git clone $repo $ipad1ios7
        fi
        download_sundancerepo

    else # iPod4,1
        mkdir -p $saves/$device_target_build
    fi

    log "Preparing custom IPSW..."
    mkdir -p $ipsw_custom/Firmware/dfu $ipsw_custom/Downgrade $all_flash2

    local comps=("iBSS" "iBEC" "DeviceTree" "Kernelcache" "RestoreRamdisk"
        "AppleLogo" "BatteryCharging0" "BatteryCharging1" "BatteryFull" "BatteryLow0" "BatteryLow1"
        "GlyphCharging" "GlyphPlugin" "iBoot" "LLB" "RecoveryMode")
    local name
    local iv
    local key
    local path
    device_fw_key_check base

    log "Getting base ($device_base_vers) restore components"
    for getcomp in "${comps[@]}"; do
        name=$(echo $device_fw_key_base | $jq -j '.keys[] | select(.image == "'$getcomp'") | .filename')
        iv=$(echo $device_fw_key_base | $jq -j '.keys[] | select(.image == "'$getcomp'") | .iv')
        key=$(echo $device_fw_key_base | $jq -j '.keys[] | select(.image == "'$getcomp'") | .key')
        case $getcomp in
            "iBSS" | "iBEC" ) path="Firmware/dfu/";;
            "Kernelcache" | "RestoreRamdisk" ) path="";;
            * ) path="$all_flash/";;
        esac
        log "$getcomp"
        file_extract_from_archive "$ipsw_base_path.ipsw" ${path}$name
        case $getcomp in
            "DeviceTree" )
                cp $name $all_flash2/
                "$dir/reimagine" $name $ipsw_custom/Downgrade/RestoreDeviceTree $(img3_decrypt_args $name $iv $key)
            ;;
            "Kernelcache" )
                "$dir/reimagine" $name $ipsw_custom/Downgrade/RestoreKernelCache $(img3_decrypt_args $name $iv $key)
            ;;
            "AppleLogo" )
                cp $name $all_flash2/
                "$dir/reimagine" $name $ipsw_custom/Downgrade/RestoreLogo $(img3_decrypt_args $name $iv $key)
            ;;
            "iBSS" | "iBEC" | "iBoot" | "RestoreRamdisk" )
                [[ $getcomp == "iBoot" ]] && cp $name $all_flash2/
                mv $name $getcomp.orig
                "$dir/reimagine" $getcomp.orig $getcomp.dec $(img3_decrypt_args $getcomp.orig $iv $key) -r
            ;;
            * ) mv $name $all_flash2/;;
        esac
    done

    log "manifest"
    file_extract_from_archive "$ipsw_base_path.ipsw" $all_flash/manifest
    mv manifest $all_flash2/

    log "Patch iBSS"
    "$dir/kairos" iBSS.dec iBSS.patched --rsa
    "$dir/reimagine" iBSS.patched $ipsw_custom/Firmware/dfu/iBSS.${device_model}ap.RELEASE.dfu -t iBSS.orig

    if [[ $device_type == "iPad1,1" ]]; then
        log "Patch iBEC"
        $bspatch iBEC.dec iBEC.patched $patches/iBEC.k48ap.RELEASE.patch
        "$dir/reimagine" iBEC.patched $ipsw_custom/Firmware/dfu/iBEC.${device_model}ap.RELEASE.dfu -t iBEC.orig
    else # iPod4,1
        log "Patch restore iBEC"
        "$dir/kairos" iBEC.dec iBEC.patched --rsa --debug --ticket -b "rd=md0 serial=3 nand-enable-reformat=1 amfi=0xff cs_enforcement_disable=1"
        "$dir/img3maker" -f iBEC.patched -o $ipsw_custom/Firmware/dfu/iBEC.${device_model}ap.RELEASE.dfu -t ibec
        local bootargs="pio-error=0"
        [[ $ipsw_verbose == 1 ]] && bootargs+=" -v"
        log "Patch tether boot iBEC"
        "$dir/kairos" iBEC.dec iBEC.patched --rsa --debug --ticket -b "$bootargs"
        "$dir/img3maker" -f iBEC.patched -o $saves/pwnediBEC.dfu -t ibec
        log "Patch iBoot"
        "$dir/kairos" iBoot.dec iBoot.patched --rsa --debug --boot-partition --boot-ramdisk -b "$bootargs"
        "$dir/img3maker" -f iBoot.patched -o $all_flash2/iBoot2.img3 -t ibob
        echo "iBoot2.img3" >> $all_flash2/manifest
    fi

    log "Base manifest plist"
    file_extract_from_archive "$ipsw_base_path.ipsw" BuildManifest.plist
    $PlistSet -c "Set BuildIdentities:0:Manifest:RestoreDeviceTree:Info:Path Downgrade/RestoreDeviceTree" BuildManifest.plist
    $PlistSet -c "Set BuildIdentities:0:Manifest:RestoreKernelCache:Info:Path Downgrade/RestoreKernelCache" BuildManifest.plist
    $PlistSet -c "Set BuildIdentities:0:Manifest:RestoreLogo:Info:Path Downgrade/RestoreLogo" BuildManifest.plist
    $PlistSet -c "Set ProductBuildVersion $device_target_build" BuildManifest.plist
    $PlistSet -c "Set ProductVersion $device_target_vers" BuildManifest.plist
    cp BuildManifest.plist $ipsw_custom/

    local ramdisk_name=$(echo $device_fw_key_base | $jq -j '.keys[] | select(.image == "RestoreRamdisk") | .filename')
    log "Restore Ramdisk: $ramdisk_name"
    if [[ $device_type == "iPad1,1" ]]; then
        # iPad2,1 6.1.3
        "$dir/reimagine" $ramdisk6 ramdisk.dec -iv 8775b711d2e09e332f8ebfbebe63cce7 -k d406dc4343eedf9d6567e8303ba39a21f81f99bf701840c888963af58a84fb8f -r
    else # iPod4,1
        mv RestoreRamdisk.dec ramdisk.dec
    fi
    "$dir/hfsplus" ramdisk.dec grow 18000000

    log "Patch ASR"
    ipsw_patch_file ramdisk.dec usr/sbin asr $patches/asr.${device_model}.patch

    log "Modify options.plist"
    [[ $device_type == "iPod4,1" ]] && "$dir/hfsplus" ramdisk.dec rm usr/local/share/restore/options.${device_model}.plist
    "$dir/hfsplus" ramdisk.dec add $patches/options.plist usr/local/share/restore/options.${device_model}.plist

    if [[ $device_type == "iPad1,1" ]]; then # NyanSatan rc.boot and exploit
        log "Add exploit stuff from SundanceInH2A"
        "$dir/hfsplus" ramdisk.dec rm private/etc/rc.boot
        "$dir/hfsplus" ramdisk.dec add $sundance/rc_boot/rc.boot private/etc/rc.boot
        "$dir/hfsplus" ramdisk.dec chmod 755 private/etc/rc.boot
        "$dir/hfsplus" ramdisk.dec chown 0:0 private/etc/rc.boot
        "$dir/hfsplus" ramdisk.dec add $sundance/exploit/exploit-k48.dmg exploit.dmg
    elif [[ $device_type == "iPod4,1" ]]; then # Mandatory AMFI support for the repaired BTServer
        touch ios7
        "$dir/hfsplus" ramdisk.dec add ios7 ios7
    fi

    if [[ $device_type == "iPod4,1" ]]; then # dra v6 to untether
        log "Adding exploit and partition stuff"
        ipsw_prepare_powder_exploit
        cp -R ../resources/firmware/src .
        ipsw_prepare_reboot
        ipsw_prepare_reboot_add ramdisk.dec
    fi

    log "Repack Restore Ramdisk"
    "$dir/reimagine" ramdisk.dec $ipsw_custom/$ramdisk_name -t RestoreRamdisk.orig

    local rootfs_name=$(echo $device_fw_key_base | $jq -j '.keys[] | select(.image == "RootFS") | .filename')
    log "Base RootFS: $rootfs_name"

    log "Target manifest plist"
    rm BuildManifest.plist
    file_extract_from_archive "$ipsw_path.ipsw" BuildManifest.plist
    local rootfs_target_name=$($PlistBuddy -c "Print BuildIdentities:0:Manifest:OS:Info:Path" BuildManifest.plist | tr -d '"')
    local rootfs_target_key
    local kc_iv
    local kc_key
    case $device_type_special in
        iPad2,1 )
            # iPad2,1 7.1.2
            rootfs_target_key="2ce48d3e6cbd6fd68c775f2f0261e205f27c78280035bb6bffadccfbec44f4d890bd34b9"
            # iPad1,1 5.1.1
            kc_iv="140984858e5c7fe245a43596f5370a0e"
            kc_key="fc6733108c9bd4b2179257102f81998089437c2c58cbdb8752fd40a442bd9434"
        ;;
        iPhone3,3 )
            # iPhone3,3 7.1.2
            rootfs_target_key="423b3503689b7058d1398d1b5d56a7b1ccf4d79e1c3e6ba853122b4f86820a9e3bc911f6"
            kc_iv="b84212f017d5ffd962db0bbe050581dc"
            kc_key="92e5720cadf724cdf428d44119b634ab3346aef1ab4e3e20abc8ecb73f7f8642"
        ;;
    esac
    local rootfs_target_size=1589
    rootfs_target_size=$((rootfs_target_size*1024*1024))

    if [[ $device_type == "iPad1,1" ]]; then
        log "Target kernelcache"
        cp $kc $ipsw_custom/kernelcache.release.k48
        log "Restore kernelcache"
        file_extract_from_archive "$ipsw_base_path.ipsw" kernelcache.release.k48
        img3_kernel_repack $sundance/artifacts/kernelcache.k48ap.bin $ipsw_custom/Downgrade/RestoreKernelCache kernelcache.release.k48
        log "Target devicetree"
        cp $ipad1ios7/artifacts/DeviceTree.k48ap.img3 $all_flash2/
        log "Restore devicetree"
        "$dir/img3maker" -f $sundance/artifacts/DeviceTree.k48ap.bin -o $ipsw_custom/Downgrade/RestoreDeviceTree -t dtre

    else # iPod4,1
        log "Target kernelcache"
        file_extract_from_archive "$ipsw_path.ipsw" kernelcache.release.$device_model_special
        mv kernelcache.release.$device_model_special kc
        "$dir/reimagine" kc kc.new $(img3_decrypt_args kc $kc_iv $kc_key)
        touch4_ios7_kernel kc.new "$saves/$device_target_build/kernelcache"
        cp "$saves/$device_target_build/kernelcache" "$ipsw_custom/kernelcache.release.$device_model"
        log "Target devicetree"
        cp $patches/DeviceTree.n81ap.img3 $all_flash2/
    fi

    log "Target RootFS: extracting dmg from ipsw"
    file_extract_from_archive "$ipsw_path.ipsw" $rootfs_target_name
    log "Target RootFS: extracting dmg with key $rootfs_target_key"
    "$dir/dmg" extract $rootfs_target_name rootfs.dec -k $rootfs_target_key
    if [[ $? != 0 || ! -s rootfs.dec ]]; then
        error "Failed to extract dmg. Please run the script again"
    fi
    rm $rootfs_target_name
    log "Target RootFS: growing $rootfs_target_size"
    hfs_grow rootfs.dec $rootfs_target_size

    log "Target RootFS: untar firmwares"
    "$dir/hfsplus" rootfs.dec untar $patches/wifi.$device_model.tar

    local gestalt="private/var/mobile/Library/Caches/com.apple.MobileGestalt.plist"
    log "Target RootFS: adding gestalt"
    "$dir/hfsplus" rootfs.dec add $patches/gestalt.$device_model.plist $gestalt

    if [[ $device_type == "iPad1,1" ]]; then
        local compass="System/Library/HIDPlugins/CompassPlugIn.plugin"
        log "Target RootFS: remove CompassPlugIn"
        "$dir/hfsplus" rootfs.dec rm $compass/CompassPlugIn

        local dsc="System/Library/Caches/com.apple.dyld/dyld_shared_cache_armv7"
        log "Target RootFS: extracting dsc, this will take a while"
        "$dir/hfsplus" rootfs.dec extract $dsc dyld_shared_cache_armv7
        log "Patching dsc, this will take a while"
        xxd dyld_shared_cache_armv7 > dyld_shared_cache_armv7.hex
        if [[ $(head -n1 dyld_shared_cache_armv7.hex | grep 00000000) ]]; then
            git apply $patches/dyld_shared_cache_armv7.patch
        else
            git apply $patches/dyld_shared_cache_armv7-oldxxd.patch
        fi
        xxd -r dyld_shared_cache_armv7.hex > dyld_shared_cache_armv7.patched
        log "Target RootFS: replacing dsc, this will take a while"
        "$dir/hfsplus" rootfs.dec rm $dsc
        "$dir/hfsplus" rootfs.dec add dyld_shared_cache_armv7.patched $dsc
        "$dir/hfsplus" rootfs.dec chmod 755 $dsc
        "$dir/hfsplus" rootfs.dec chown 0:0 $dsc
        rm dyld_shared_cache_armv7*

        local db="System/Library/Extensions/IMGSGX535GLDriver.bundle"
        log "Target RootFS: adding iphone graphics drivers"
        "$dir/hfsplus" rootfs.dec mkdir $db
        "$dir/hfsplus" rootfs.dec add $ipad1ios7/artifacts/IMGSGX535GLDriver $db/IMGSGX535GLDriver
        "$dir/hfsplus" rootfs.dec add $ipad1ios7/artifacts/H264H2.videodecoder System/Library/VideoDecoders/H264H2.videodecoder
        "$dir/hfsplus" rootfs.dec add $ipad1ios7/artifacts/MP4VH2.videodecoder System/Library/VideoDecoders/MP4VH2.videodecoder
    fi

    if [[ $device_type == "iPod4,1" && $ipsw_jailbreak != 1 ]]; then
        log "Target RootFS: adding runtime support for the repaired Bluetooth service"
        "$dir/hfsplus" rootfs.dec untar $jelbrek/aquila_7_old.tar || error "Cannot add iOS 7 runtime support."
    fi

    if [[ $ipsw_jailbreak == 1 ]]; then
        log "Target RootFS: untar jailbreak bootstrap"
        cp $jelbrek/bootstrap.tar.gz .
        gzip -d bootstrap.tar.gz
        "$dir/hfsplus" rootfs.dec untar bootstrap.tar
        if [[ $ipsw_install_cydia == 1 ]]; then
            "$dir/hfsplus" rootfs.dec untar $jelbrek/cydia.tar
        fi
        if [[ $ipsw_install_melder == 1 ]]; then
            "$dir/hfsplus" rootfs.dec untar $jelbrek/melder.tar
        fi
        ipsw_debs_prepare
        if [[ $ipsw_install_debs == 1 ]]; then
            "$dir/hfsplus" rootfs.dec untar ipsw_debs.tar
        fi
        if [[ $ipsw_stashing != 1 ]]; then
            "$dir/hfsplus" rootfs.dec untar $jelbrek/nostash.tar
        fi
        "$dir/hfsplus" rootfs.dec untar $jelbrek/LukeZGD.tar
        "$dir/hfsplus" rootfs.dec untar $jelbrek/mobilesubstrate.tar

        log "Target RootFS: untar jailbreak untether"
        "$dir/hfsplus" rootfs.dec untar $jelbrek/aquila_7_old.tar
        if [[ $device_type == "iPad1,1" ]]; then
            "$dir/hfsplus" rootfs.dec rm usr/lib/libmis.dylib
            "$dir/hfsplus" rootfs.dec mv aquila usr/libexec/dirhelper
        fi

        if [[ $ipsw_openssh == 1 ]]; then
            log "Target RootFS: untar jailbreak openssh"
            cp $jelbrek/openssh.tar.gz $jelbrek/openssl.tar.gz .
            gzip -d openssh.tar.gz
            gzip -d openssl.tar.gz
            "$dir/hfsplus" rootfs.dec untar $jelbrek/sshdeb.tar
            "$dir/hfsplus" rootfs.dec untar openssh.tar
            "$dir/hfsplus" rootfs.dec untar openssl.tar
        fi
        status_prepare "$jelbrek/bootstrap.tar.gz" status.tar 0 "$ipsw_install_cydia" "$ipsw_install_melder"
        "$dir/hfsplus" rootfs.dec untar status.tar
    fi

    [[ $device_type == "iPod4,1" ]] && touch4_ios7_rootfs

    log "Target RootFS: building dmg as $rootfs_name"
    "$dir/dmg" build rootfs.dec $ipsw_custom/$rootfs_name
    if [[ $? != 0 || ! -s $ipsw_custom/$rootfs_name ]]; then
        error "Failed to build dmg. Please run the script again"
    fi

    log "Creating $ipsw_custom.ipsw..."
    pushd $ipsw_custom >/dev/null
    if [[ $device_type == "iPod4,1" ]]; then
        rm -f "$ipsw_custom.new.ipsw"
        zip -r0 "$ipsw_custom.new.ipsw" * || error "Failed to create Custom IPSW."
        mv "$ipsw_custom.new.ipsw" "$ipsw_custom.ipsw" || error "Cannot replace Custom IPSW."
    else
        zip -r0 $ipsw_custom.ipsw *
    fi
    popd >/dev/null
    [[ $device_type == "iPod4,1" ]] && touch4_ios7_record_ipsw "$ipsw_custom.ipsw"

    if [[ $device_type == "iPod4,1" ]]; then
        echo "device_target_build=$device_target_build" > $saves/$device_ecid
    fi
}

download_sundancerepo() {
    local sr="../saved/SundanceResources.b64"
    local sr_sha1="ebf508aff198fa80204bf3d6df0114e9b645f1c0"
    local sr_url="https://gist.githubusercontent.com/NyanSatan/1cf6921821484a2f8f788e567b654999/raw/54c6ad7554710af454c87ec2d99f869e6e669c99/SundanceResources.b64"

    log "Preparing SundanceInH2A"

    if [[ $($sha1sum $sundance/resources/Cydia.tar | awk '{print $1}') != "567467e4b7e5a67fa01fdd7698ea3cba30684fc3" ]]; then
        rm -rf $sundance
    elif [[ -s $sundance/Sundancer ]]; then
        pushd $sundance >/dev/null
        git reset --hard
        git checkout master
        git pull --rebase
        popd >/dev/null
    fi

    if [[ ! -s $sundance/Sundancer ]]; then
        local repo="https://github.com/LukeZGD/SundanceInH2A"
        rm -rf $sundance
        log "git clone: $repo"
        git clone $repo $sundance
    fi

    if [[ -s $sr ]]; then
        if [[ $($sha1sum $sr 2>/dev/null | awk '{print $1}') != "$sr_sha1" ]]; then
            rm $sr
        fi
    fi

    if [[ ! -s $sr ]]; then
        log "Downloading resources: $(basename $sr)"
        download_from_url "$sr_url" "$sr"
    fi

    if [[ $($sha1sum $sr 2>/dev/null | awk '{print $1}') != "$sr_sha1" ]]; then
        rm $sr
        error "Downloading/verifying resources failed. Please run the script again"
    fi

    log "Preparing resources"
    if [[ $platform == "macos" ]]; then
        cat $sr | base64 --decode | tar -xvf -
    else
        base64 --decode $sr | xz -d | tar -xvf -
    fi
    mv artifacts/* $sundance/artifacts/
    mv resources/* $sundance/resources/
}

ipsw_prepare_sundanceinh2a() {
    local ipsw_path2="${device_type_special}_${device_target_vers}_${device_target_build}_Restore"
    local ipsw_base_path2="${device_type}_${device_base_vers}_${device_base_build}_Restore"
    local ipsw_custom2="${device_type}_${device_target_vers}_${device_target_build}_Custom"
    local jb
    [[ $ipsw_jailbreak == 1 ]] && jb="-j"

    if [[ -e "$ipsw_custom.ipsw" ]]; then
        log "Found existing Custom IPSW. Skipping IPSW creation."
        return
    fi

    python3_init
    download_sundancerepo
    if [[ $ipsw_memory != 1 ]]; then
        sed 's/tempfile\.TemporaryDirectory()/tempfile.TemporaryDirectory(dir=".")/g' $sundance/Sundancer > Sundancer
        mv Sundancer $sundance/
    fi

    log "Copying IPSWs..."
    cp "$ipsw_path.ipsw" "$sundance/$ipsw_path2.ipsw"
    cp "$ipsw_base_path.ipsw" "$sundance/$ipsw_base_path2.ipsw"
    log "Preparing custom IPSW..."
    pushd $sundance >/dev/null
    rm -rf "$ipsw_custom2" tmp*/
    chmod +x Sundancer
    ./Sundancer $jb "$ipsw_base_path2.ipsw" "$ipsw_path2.ipsw" "$ipsw_custom2"
    rm "$ipsw_path2.ipsw" "$ipsw_base_path2.ipsw"
    if [[ ! -d "$ipsw_custom2" ]]; then
        error "Custom IPSW creation seems to have failed. Please run the script again" \
              "* If you do not have Python 3 installed, install it since SundanceInH2A requires it. You may also try selecting N for memory option"
    fi
    pushd "$ipsw_custom2" >/dev/null
    zip -r0 ../../$ipsw_custom.ipsw *
    popd >/dev/null
    rm -rf "$ipsw_custom2"
    popd >/dev/null

    # ibec ticket patch
    log "Starting iBEC ticket patch"
    mv "$ipsw_custom.ipsw" temp.ipsw
    device_fw_key_check temp $device_base_build
    mkdir -p Firmware/dfu
    local iv=$(echo $device_fw_key_temp | $jq -j '.keys[] | select(.image == "iBEC") | .iv')
    local key=$(echo $device_fw_key_temp | $jq -j '.keys[] | select(.image == "iBEC") | .key')
    local name="iBEC.${device_model}ap.RELEASE.dfu"
    file_extract_from_archive temp.ipsw Firmware/dfu/$name
    "$dir/reimagine" $name ibec $(img3_decrypt_args $name $iv $key) -r
    "$dir/kairos" ibec ibec.patched --ticket
    "$dir/img3maker" -f ibec.patched -o Firmware/dfu/$name -t ibec
    log "Add all to custom IPSW"
    zip -r0 temp.ipsw Firmware/dfu/*
    mv temp.ipsw "$ipsw_custom.ipsw"
}

ipsw_prepare_powder_exploit() {
    local hw="$device_model"
    local base_build="11D257"
    if [[ $device_target_drav6 != 1 ]]; then
        case $device_type in
            iPhone5,[12] ) hw="iphone5";;
            iPhone5,[34] ) hw="iphone5b";;
            iPad2,[123]  ) hw="ipad2";;
            iPad2,[567]  ) hw="ipad2b";;
            iPad3,[123]  ) hw="ipad3";;
            iPad3,[456]  ) hw="ipad3b";;
        esac
    fi
    case $device_base_build in
        11[AB]* ) base_build="11B554a";;
        10*     ) base_build="$device_base_build";;
        9B*     ) base_build="9B206";;
        9A*     ) base_build="9A405";;
    esac
    device_powder_exploit="src/target/$hw/$base_build/exploit"
}

ipsw_prepare_reboot() {
    # post-restore step: see resources/firmware/src/reboot.c, $1 is the target major version
    local exploit_size=524288
    local bootloader_size=0
    local bootloader_first=0
    local auto_boot=0
    local boot_ramdisk="/a/b/c/d/e/f/g/h/i/j/k/l/m/n/o/p/q/r/s/t/u/v/w/x/y/z/0/1/2/3/4/5/6/7/8/9/A/B/C/disk.dmg"
    rm -f powder.conf bootloader
    case $1 in
        3 ) exploit_size=65536; auto_boot=1; boot_ramdisk=;;
        4 ) bootloader_size=8388608; bootloader_first=1;;
    esac
    # ios 4 targets keep 512 KB like TwistedMind2 did, the smaller ios 5 base exploit is for 5+ targets
    if [[ $device_base_vers == "5."* && $1 != 4 ]]; then
        exploit_size=65536
        case $device_type in
            iPad2,[123] | iPhone4,1 ) exploit_size=131072;;
        esac
    fi
    if [[ $device_base_vers == "5."* || $device_type == "iPhone3,1" ]] ||
       [[ $device_target_drav6 == 1 && $device_type == "iPhone4,1" ]]; then
        boot_ramdisk=
    fi
    if [[ $ipsw_powder_ramdiskH == 1 ]]; then
        # the exploit jumps to /iBEC on the bootloader partition
        log "Preparing bootloader partition"
        bootloader_size=8388608
        boot_ramdisk="/a/b/c/d/e/f/g/h/i/j/k/l/m/n/o/p/q/r/s/t/u/v/w/disk.dmg"
        cp src/bootloader.hfs bootloader
        "$dir/hfsplus" bootloader grow $(( ($(wc -c < iBoot) + 2097151) / 1048576 * 1048576 ))
        "$dir/hfsplus" bootloader add iBoot iBEC
    fi
    log "Preparing reboot: exploit $exploit_size, bootloader $bootloader_size, boot-ramdisk $boot_ramdisk"
    printf "exploit_size=%s\nbootloader_size=%s\nbootloader_first=%s\nauto_boot=%s\nboot_ramdisk=%s\n" \
        $exploit_size $bootloader_size $bootloader_first $auto_boot "$boot_ramdisk" > powder.conf
}

ipsw_prepare_reboot_add() {
    local rd="$1"
    if [[ ! -s $device_powder_exploit ]]; then
        error "Failed to find the exploit image ($device_powder_exploit) for the restore ramdisk."
    fi
    "$dir/hfsplus" "$rd" mv sbin/reboot sbin/reboot_
    "$dir/hfsplus" "$rd" add src/reboot sbin/reboot
    "$dir/hfsplus" "$rd" chmod 755 sbin/reboot
    "$dir/hfsplus" "$rd" chown 0:0 sbin/reboot
    "$dir/hfsplus" "$rd" add powder.conf powder.conf
    [[ -s bootloader ]] && "$dir/hfsplus" "$rd" add bootloader bootloader
    "$dir/hfsplus" "$rd" add $device_powder_exploit exploit
}

ipsw_prepare_reboot_nvram_add() {
    # non-powdersn0w restores: only clear nvram, set debug-uarts/auto-boot, and reboot
    local rd="$1"
    local reboot_bin="../resources/firmware/src/reboot"
    if [[ ! -s $reboot_bin ]]; then
        error "Failed to find the reboot binary ($reboot_bin) for the restore ramdisk."
    fi
    log "Adding nvram clear reboot step"
    rm -f powder.conf
    printf "nvram_only=1\n" > powder.conf
    "$dir/hfsplus" "$rd" mv sbin/reboot sbin/reboot_
    "$dir/hfsplus" "$rd" rm powder.conf >/dev/null 2>&1
    "$dir/hfsplus" "$rd" add "$reboot_bin" sbin/reboot
    "$dir/hfsplus" "$rd" chmod 755 sbin/reboot
    "$dir/hfsplus" "$rd" chown 0:0 sbin/reboot
    "$dir/hfsplus" "$rd" add powder.conf powder.conf
    rm -f powder.conf
}

ipsw_prepare_multipatch() {
    local vers
    local build
    local options_plist
    local saved_path
    local url
    local ramdisk_name
    local rootfs_name
    local name
    local iv
    local key
    local comps=("iBSS" "iBEC" "DeviceTree" "Kernelcache" "RestoreRamdisk")
    local use_ticket=1

    log "Starting multipatch"
    mv "$ipsw_custom.ipsw" temp.ipsw
    rm -f asr* iBSS* iBEC* ramdisk* *.dmg
    options_plist="options.$device_model.plist"
    if [[ $device_type == "iPad1,1" && $target_vers_maj == 4 ]]; then
        use_ticket=
    elif [[ $target_vers_maj == 3 || $target_vers_maj == 4 ]]; then
        options_plist="options.plist"
        use_ticket=
    fi

    # for 4.2.1 and lower powdersn0w multipatch
    vers="$device_target_vers"
    build="$device_target_build"
    if [[ $ipsw_isbeta == 1 ]]; then
        vers="4.2.1"
        build="8C148"
    fi
    # for betas multipatch
    case $device_target_vers in
        4.3* ) vers="4.3.5"; build="8L1";;
        5* ) vers="5.1.1"; build="9B206";;
        6* ) vers="6.1.3"; build="10B329";;
        7* ) vers="7.1.2"; build="11D257";;
        8* ) vers="8.4.1"; build="12H321";;
        9* ) vers="9.3.5"; build="13G36";;
    esac
    # for gasgauge multipatch
    if [[ $ipsw_gasgauge_patch == 1 ]]; then
        vers="6.1.3"
        build="10B329"
        case $device_type in
            iPhone5,[34] | iPad3,[456] )
                vers="7.1.2"
                build="11D257"
            ;;
        esac
    fi
    vers_maj=$(echo "$vers" | cut -d. -f1)

    saved_path="../saved/$device_type/$build"
    ipsw_get_url $build
    url="$ipsw_url"
    log "Extracting BuildManifest..."
    file_extract_from_archive temp.ipsw BuildManifest.plist
    ramdisk_name=$($PlistBuddy -c "Print BuildIdentities:0:Manifest:RestoreRamDisk:Info:Path" BuildManifest.plist | tr -d '"')
    rootfs_name=$($PlistBuddy -c "Print BuildIdentities:0:Manifest:OS:Info:Path" BuildManifest.plist | tr -d '"')
    log "ramdisk_name: $ramdisk_name"
    log "rootfs_name: $rootfs_name"

    log "Extracting ramdisk from IPSW"
    file_extract_from_archive temp.ipsw $ramdisk_name
    mv $ramdisk_name ramdisk2.orig
    "$dir/reimagine" ramdisk2.orig ramdisk2.dec $(img3_decrypt_args ramdisk2.orig) -r

    log "Checking multipatch"
    "$dir/hfsplus" ramdisk2.dec extract multipatched multipatched
    if [[ -s multipatched ]]; then
        log "Already multipatched"
        mv temp.ipsw "$ipsw_custom.ipsw"
        return
    fi

    if [[ $(cat BuildManifest.plist | grep -c "Downgrade") == 0 ]]; then
        log "Modifying BuildManifest..."
        ipsw_get_ramdisk_identity Erase BuildManifest.plist
        $PlistSet -c "Set BuildIdentities:$target_identity:Manifest:RestoreDeviceTree:Info:Path Downgrade/RestoreDeviceTree" BuildManifest.plist
        $PlistSet -c "Set BuildIdentities:$target_identity:Manifest:RestoreKernelCache:Info:Path Downgrade/RestoreKernelCache" BuildManifest.plist
        if [[ $device_proc == 6 && $target_vers_maj == 10 && $device_target_vers != "$device_latest_vers" ]]; then
            ipsw_bbreplace exist
        else
            zip -r0 temp.ipsw BuildManifest.plist
        fi
    fi

    mkdir -p $saved_path Downgrade Firmware/dfu
    device_fw_key_check temp $build
    log "Getting $vers restore components"
    for getcomp in "${comps[@]}"; do
        name=$(echo $device_fw_key_temp | $jq -j '.keys[] | select(.image == "'$getcomp'") | .filename')
        iv=$(echo $device_fw_key_temp | $jq -j '.keys[] | select(.image == "'$getcomp'") | .iv')
        key=$(echo $device_fw_key_temp | $jq -j '.keys[] | select(.image == "'$getcomp'") | .key')
        if [[ -z $name && $getcomp == "RestoreRamdisk" ]]; then
            # unencrypted ramdisks have no key entry
            if [[ ! -s $saved_path/BuildManifest.plist ]]; then
                download_with_pzb "$url" BuildManifest.plist
                mv BuildManifest.plist $saved_path/
            fi
            name="$($PlistBuddy -c "Print BuildIdentities:0:Manifest:RestoreRamDisk:Info:Path" $saved_path/BuildManifest.plist | tr -d '"')"
        fi
        case $getcomp in
            "iBSS" | "iBEC" ) path="Firmware/dfu/";;
            "DeviceTree" ) path="$all_flash/";;
            * ) path="";;
        esac
        log "$getcomp"
        if [[ $vers == "$device_target_vers" ]]; then
            file_extract_from_archive "$ipsw_path.ipsw" ${path}$name
        elif [[ -e $saved_path/$name ]]; then
            cp $saved_path/$name .
        else
            download_with_pzb "$url" "${path}$name" "$name"
            cp $name $saved_path/
        fi
        case $getcomp in
            "DeviceTree" )
                "$dir/reimagine" $name Downgrade/RestoreDeviceTree $(img3_decrypt_args $name $iv $key)
                zip -r0 temp.ipsw Downgrade/RestoreDeviceTree
            ;;
            "Kernelcache" )
                "$dir/reimagine" $name Downgrade/RestoreKernelCache $(img3_decrypt_args $name $iv $key)
                if [[ $device_target_powder == 1 ]]; then
                    log "Patch restore kernelcache ($(echo $(ipsw_powder_restore_flags $vers)))"
                    ipsw_patch_kernel_img3 Downgrade/RestoreKernelCache $(ipsw_powder_restore_flags $vers) ||
                        error "Failed to patch the restore kernelcache."
                else
                    ipsw_patch_kernel_ppn_reformat Downgrade/RestoreKernelCache
                fi
                zip -r0 temp.ipsw Downgrade/RestoreKernelCache
            ;;
            * )
                mv $name $getcomp.orig
                "$dir/reimagine" $getcomp.orig $getcomp.dec $(img3_decrypt_args $getcomp.orig $iv $key) -r
            ;;
        esac
        if [[ $getcomp == "iB"* ]]; then
            local ticket=
            if [[ $getcomp == "iBEC" && $use_ticket == 1 ]]; then
                ticket="--ticket"
            fi
            log "Patch $getcomp"
            if [[ $getcomp == "iBSS" ]] && (( vers_maj >= 5 )); then
                "$dir/kairos" iBSS.dec iBSS.patched --rsa
            else
                ipsw_patch_ibec_nand $getcomp --rsa --debug $ticket -b "rd=md0 serial=3 nand-enable-reformat=1 amfi=0xff amfi_get_out_of_my_way=1 cs_enforcement_disable=1 pio-error=0"
            fi
            "$dir/reimagine" $getcomp.patched ${path}$name -t $getcomp.orig
            if [[ $target_vers_maj == 10 ]]; then
                cp ${path}$name ${path}$getcomp.iphone5.RELEASE.dfu
                cp ${path}$name ${path}$getcomp.iphone5b.RELEASE.dfu
                cp ${path}$name ${path}$getcomp.ipad3b.RELEASE.dfu
            fi
            if (( target_vers_maj >= 8 )); then
                cp ${path}$name ${path}$getcomp.$device_model.RELEASE.dfu
            fi
            zip -r0 temp.ipsw ${path}$getcomp*
        fi
    done

    log "Grow ramdisk"
    "$dir/hfsplus" RestoreRamdisk.dec grow 30000000

    log "Patch ASR"
    local asrpatch="../resources/firmware/FirmwareBundles/Down_${device_type}_${vers}_${build}.bundle/asr.patch"
    if [[ -s "$asrpatch" ]]; then
        cp "$asrpatch" .
        ipsw_patch_file RestoreRamdisk.dec usr/sbin asr asr.patch
    elif [[ $ipsw_gasgauge_patch == 1 ]]; then
        "$dir/hfsplus" RestoreRamdisk.dec rm usr/sbin/asr
        "$dir/hfsplus" RestoreRamdisk.dec add ../resources/patch/asr usr/sbin/asr
        "$dir/hfsplus" RestoreRamdisk.dec chmod 755 usr/sbin/asr
        if [[ $vers == "6.1.3" ]]; then
            log "Patch restored_external"
            "$dir/hfsplus" RestoreRamdisk.dec rm usr/local/bin/restored_external
            "$dir/hfsplus" RestoreRamdisk.dec add ../resources/patch/re usr/local/bin/restored_external
            "$dir/hfsplus" RestoreRamdisk.dec chmod 755 usr/local/bin/restored_external
        fi
    else
        "$dir/hfsplus" ramdisk2.dec extract usr/sbin/asr asr
        "$dir/hfsplus" RestoreRamdisk.dec add asr usr/sbin/asr
        "$dir/hfsplus" RestoreRamdisk.dec chmod 755 usr/sbin/asr
    fi

    log "Extract options.plist from $device_target_vers IPSW"
    "$dir/hfsplus" ramdisk2.dec extract usr/local/share/restore/$options_plist $options_plist

    log "Modify options.plist"
    cat $options_plist | sed '$d' | sed '$d' > options2.plist # remove </dict> and </plist>
    if [[ $device_target_tethered == 1 ]]; then
        printf "<key>FlashNOR</key><false/>\n" >> options2.plist
    fi
    if [[ $device_type == "$device_disable_bbupdate" && $(cat options2.plist | grep -c "UpdateBaseband") == 0 ]]; then
        printf "<key>UpdateBaseband</key><false/>\n" >> options2.plist
    fi
    printf "</dict>\n</plist>\n" >> options2.plist
    cat options2.plist # print result
    "$dir/hfsplus" RestoreRamdisk.dec rm usr/local/share/restore/$options_plist
    "$dir/hfsplus" RestoreRamdisk.dec add options2.plist usr/local/share/restore/$options_plist

    if [[ $device_target_powder == 1 ]]; then
        log "Adding exploit and reboot"
        rm -rf src
        cp -R ../resources/firmware/src .
        local powder_file
        rm -f bootloader *.mp
        for powder_file in powder.conf bootloader exploit jbloader; do
            "$dir/hfsplus" ramdisk2.dec extract $powder_file $powder_file.mp >/dev/null 2>&1
        done
        if [[ -s powder.conf.mp ]]; then
            # the builder's ramdisk already has these, carry them to the donor ramdisk
            mv powder.conf.mp powder.conf
            [[ -s bootloader.mp ]] && mv bootloader.mp bootloader
            device_powder_exploit="exploit.mp"
            ipsw_prepare_reboot_add RestoreRamdisk.dec
            [[ -s jbloader.mp ]] && "$dir/hfsplus" RestoreRamdisk.dec add jbloader.mp jbloader
        else
            ipsw_prepare_powder_exploit
            ipsw_prepare_reboot $target_vers_maj
            ipsw_prepare_reboot_add RestoreRamdisk.dec
            ipsw_powder_marker RestoreRamdisk.dec
        fi
        rm -f *.mp
    elif [[ $ipsw_jailbreak == 1 && $target_vers_maj == 8 && $ipsw_everuntether != 1 ]] ||
         [[ $ipsw_jailbreak == 1 && $target_vers_maj == 7 ]]; then
        # daibutsu/everpwnage haxx overwrite and aquila reboot.sh
        "$dir/hfsplus" RestoreRamdisk.dec untar bin.tar
        "$dir/hfsplus" RestoreRamdisk.dec mv sbin/reboot sbin/reboot_
        "$dir/hfsplus" RestoreRamdisk.dec add reboot.sh sbin/reboot
        "$dir/hfsplus" RestoreRamdisk.dec chmod 755 sbin/reboot
        "$dir/hfsplus" RestoreRamdisk.dec chown 0:0 sbin/reboot
    elif [[ $device_proc != 1 && $device_type != "iPod2,1" && $ipsw_powder_untether != 1 && $ipsw_powder_daibutsu != 1 ]] &&
         (( target_vers_maj >= 3 )); then
        ipsw_prepare_reboot_nvram_add RestoreRamdisk.dec
    fi

    echo "multipatched" > multipatched
    "$dir/hfsplus" RestoreRamdisk.dec add multipatched multipatched

    log "Repack Restore Ramdisk"
    "$dir/reimagine" RestoreRamdisk.dec $ramdisk_name -t RestoreRamdisk.orig
    log "Add Restore Ramdisk to IPSW"
    zip -r0 temp.ipsw $ramdisk_name

    mv temp.ipsw "$ipsw_custom.ipsw"
}

ipsw_prepare_tethered() {
    local name
    local iv
    local key
    local options_plist="options.$device_model.plist"
    if [[ $device_type == "iPad1,1" && $target_vers_maj == 4 ]]; then
        :
    elif [[ $target_vers_maj == 3 || $target_vers_maj == 4 ]]; then
        options_plist="options.plist"
    fi

    if [[ -s "$ipsw_custom.ipsw" ]]; then
        log "Found existing Custom IPSW. Skipping IPSW creation."
        return
    fi

    ipsw_prepare_32bit

    log "Extract RestoreRamdisk and options.plist"
    mv "$ipsw_custom.ipsw" temp.ipsw
    file_extract_from_archive temp.ipsw BuildManifest.plist
    name=$($PlistBuddy -c "Print BuildIdentities:0:Manifest:RestoreRamDisk:Info:Path" BuildManifest.plist | tr -d '"')
    file_extract_from_archive temp.ipsw $name
    device_fw_key_check temp $device_target_build
    iv=$(echo $device_fw_key_temp | $jq -j '.keys[] | select(.image == "RestoreRamdisk") | .iv')
    key=$(echo $device_fw_key_temp | $jq -j '.keys[] | select(.image == "RestoreRamdisk") | .key')
    mv $name ramdisk.orig
    "$dir/reimagine" ramdisk.orig ramdisk.dec $(img3_decrypt_args ramdisk.orig $iv $key) -r
    "$dir/hfsplus" ramdisk.dec extract usr/local/share/restore/$options_plist $options_plist

    log "Modify options.plist"
    "$dir/hfsplus" ramdisk.dec rm usr/local/share/restore/$options_plist
    cat $options_plist | sed '$d' | sed '$d' > options2.plist
    printf "<key>FlashNOR</key><false/></dict>\n</plist>\n" >> options2.plist
    cat options2.plist
    "$dir/hfsplus" ramdisk.dec add options2.plist usr/local/share/restore/$options_plist

    log "Repack Restore Ramdisk"
    "$dir/reimagine" ramdisk.dec $name -t ramdisk.orig
    log "Add Restore Ramdisk to IPSW"
    zip -r0 temp.ipsw $name
    mv temp.ipsw "$ipsw_custom.ipsw"
}

ipsw_prepare_ios4patches() {
    local comps=("iBSS" "iBEC")
    local iv
    local key
    local name
    local path="Firmware/dfu/"
    local build_id="$device_target_build"
    local ipsw_path="$ipsw_path"
    local ticket
    if [[ -n $device_type_special ]]; then
        build_id="$device_base_build"
        ipsw_path="$ipsw_base_path"
    fi
    device_fw_key_check temp $build_id
    log "Applying iBSS/iBEC patches"
    mkdir -p $all_flash $path
    for getcomp in "${comps[@]}"; do
        iv=$(echo $device_fw_key_temp | $jq -j '.keys[] | select(.image == "'$getcomp'") | .iv')
        key=$(echo $device_fw_key_temp | $jq -j '.keys[] | select(.image == "'$getcomp'") | .key')
        name="$getcomp.${device_model}ap.RELEASE.dfu"
        log "Patch $getcomp"
        file_extract_from_archive "$ipsw_path.ipsw" ${path}$name
        mv $name $getcomp.orig
        "$dir/reimagine" $getcomp.orig $getcomp.dec $(img3_decrypt_args $getcomp.orig $iv $key) -r
        ticket=
        if [[ $getcomp == "iBEC" ]] && (( target_vers_maj >= 5 )); then
            ticket="--ticket"
        fi
        if [[ $getcomp == "iBSS" ]] && (( target_vers_maj >= 5 )); then
            "$dir/kairos" iBSS.dec iBSS.patched --rsa
        else
            ipsw_patch_ibec_nand $getcomp --rsa --debug $ticket -b "rd=md0 serial=3 nand-enable-reformat=1 amfi=0xff cs_enforcement_disable=1 pio-error=0"
        fi
        "$dir/reimagine" $getcomp.patched ${path}$name -t $getcomp.orig
    done
}

ipsw_prepare_battery_images() {
    [[ $device_target_powder != 1 ]] && return

    log "Restoring base iOS battery images"
    file_extract_from_archive temp.ipsw "$all_flash/manifest"
    file_extract_from_archive "$ipsw_base_path.ipsw" BuildManifest.plist
    mv BuildManifest.plist bm_base.plist
    file_extract_from_archive "$ipsw_path.ipsw" BuildManifest.plist
    mv BuildManifest.plist bm_target.plist
    mkdir -p "$all_flash"
    local battery_comp
    local battery_base_name
    local battery_target_name
    for battery_comp in BatteryCharging0 BatteryCharging1 BatteryFull BatteryLow0 BatteryLow1 BatteryCharging BatteryPlugin; do
        battery_base_name=$($PlistBuddy -c "Print BuildIdentities:$(ipsw_bm_identity bm_base.plist):Manifest:$battery_comp:Info:Path" bm_base.plist 2>/dev/null | tr -d '"')
        battery_target_name=$($PlistBuddy -c "Print BuildIdentities:$(ipsw_bm_identity bm_target.plist):Manifest:$battery_comp:Info:Path" bm_target.plist 2>/dev/null | tr -d '"')
        battery_base_name=$(basename "$battery_base_name")
        battery_target_name=$(basename "$battery_target_name")

        # notably BatteryCharging/GlyphCharging not present on iOS 7+
        if [[ -z $battery_base_name ]]; then
            log "Unable to find base $battery_comp. Leaving existing image unchanged"
            continue
        fi
        if [[ -z $battery_target_name ]]; then
            log "Unable to find target $battery_comp. Adding to manifest"
            echo "$battery_base_name" >> manifest
            battery_target_name="$battery_base_name"
        fi

        rm -f "$battery_base_name" "$battery_target_name"
        file_extract_from_archive "$ipsw_base_path.ipsw" "${all_flash_base:-$all_flash}/$battery_base_name"
        if [[ ! -s $battery_base_name ]]; then
            warn "Failed to extract base $battery_comp ($battery_base_name). Leaving existing image unchanged"
            continue
        fi

        cp "$battery_base_name" "$all_flash/$battery_target_name"
        rm -f "$battery_base_name"
    done
    mv manifest "$all_flash"/
    zip -r0 temp.ipsw "$all_flash"/*
}

ipsw_prepare_ios4powder() {
    local tars=()
    local JBFiles=()

    if [[ -s "$ipsw_custom.ipsw" ]]; then
        log "Found existing Custom IPSW. Skipping IPSW creation."
        return
    fi

    if [[ $ipsw_jailbreak == 1 ]]; then
        JBFiles=("$jelbrek/cydiasubstrate5.tar" "bootstrap.tar")
        if [[ $ipsw_install_cydia == 1 ]]; then
            JBFiles+=("$jelbrek/cydia.tar")
        fi
        if [[ $ipsw_install_melder == 1 ]]; then
            JBFiles+=("$jelbrek/melder.tar")
        fi
        ipsw_debs_prepare
        if [[ $ipsw_install_debs == 1 ]]; then
            JBFiles+=("ipsw_debs.tar")
        fi
        if [[ $ipsw_stashing != 1 ]]; then
            JBFiles+=("$jelbrek/nostash.tar")
        fi
        if [[ $ipsw_openssh == 1 ]]; then
            cp $jelbrek/openssh.tar.gz $jelbrek/openssl.tar.gz .
            gzip -d openssh.tar.gz
            gzip -d openssl.tar.gz
            JBFiles+=("$jelbrek/sshdeb.tar" "openssh.tar" "openssl.tar")
        fi
        status_prepare "$jelbrek/bootstrap.tar.gz" status.tar 0 "$ipsw_install_cydia" "$ipsw_install_melder"
        JBFiles+=("status.tar")
        cp $jelbrek/bootstrap.tar.gz .
        gzip -d bootstrap.tar.gz
    fi

    device_fw_key_check
    ipsw_prepare_logos_convert
    cp -R ../resources/firmware/src .
    ipsw_prepare_powder_exploit
    ipsw_prepare_reboot 4
    ipsw_powder_daibutsu=
    ipsw_powder_punchd=
    ipsw_powder_bbupdate=
    ipsw_powder_fsjb=
    [[ $ipsw_jailbreak == 1 ]] && ipsw_powder_fsjb=1
    if [[ $ipsw_actrec == 1 ]]; then
        tars+=("../saved/$device_type/activation-$device_ecid.tar")
    fi

    local ExtraArr=("--boot-partition" "--boot-ramdisk" "--debug")
    if [[ $device_type != "iPad1,1" ]]; then
        ExtraArr+=("--retag" "logo" "logb" "--retag" "recm" "recb")
    fi
    case $device_target_vers in
        4.3.[45] ) :;;
        * ) ExtraArr+=("--433");;
    esac
    local bootargs="$device_bootargs_default"
    if [[ $ipsw_verbose == 1 ]]; then
        bootargs="pio-error=0 -v"
    fi
    [[ -n $device_bootargs ]] && bootargs+=" $device_bootargs"
    ipsw_powder_bootargs="$bootargs"
    ExtraArr+=("-b" "$bootargs")
    patch_iboot "${ExtraArr[@]}"

    rm -f ibob.img3
    if [[ $device_type == "iPad1,1" ]]; then
        cp iBoot iBEC
        tar -cvf iBoot.tar iBEC
        tars+=("iBoot.tar")
    else
        cp iBoot ibob.img3
    fi
    if [[ $ipsw_isbeta == 1 ]]; then
        ipsw_prepare_systemversion
        tars+=("systemversion.tar")
    fi
    if [[ $ipsw_hacktivate == 1 ]]; then
        hacktivate_prepare
    fi

    ipsw_prepare_powder_build "${tars[@]}" "${JBFiles[@]}"
    ipsw_prepare_battery_images
    ipsw_prepare_logos_add

    mv temp.ipsw "$ipsw_custom.ipsw" || error "Failed to save $ipsw_custom.ipsw."
}

ipsw_powder_bm_name() {
    # usage: ipsw_powder_bm_name <BuildManifest> <component>
    local path=$($PlistBuddy -c "Print BuildIdentities:$(ipsw_bm_identity "$1"):Manifest:$2:Info:Path" "$1" 2>/dev/null | tr -d '"')
    [[ -n $path ]] && basename "$path"
}

ipsw_powder_img3_tag() {
    # usage: ipsw_powder_img3_tag <img3> <leading tag bytes in hex: 62 for logb/recb, 626F for ibob>
    echo "0000010: $2" | xxd -r - "$1"
    echo "0000020: $2" | xxd -r - "$1"
}

ipsw_powder_fw_key() {
    # usage: ipsw_powder_fw_key <image> <iv|key>
    echo "$device_fw_key" | $jq -j '.keys[] | select(.image == "'$1'") | .'$2
}

ipsw_powder_kernel() {
    # usage: ipsw_powder_kernel <in img3> <out img3> <Kernel64Patcher flags...>
    local in="$1" out="$2"
    shift 2
    rm -f kernel.dec kernel.patched
    "$dir/reimagine" "$in" kernel.dec $(img3_decrypt_args "$in" $(ipsw_powder_fw_key Kernelcache iv) $(ipsw_powder_fw_key Kernelcache key)) -x -r
    "$dir/Kernel64Patcher" kernel.dec kernel.patched "$@"
    if [[ ! -s kernel.patched ]]; then
        error "Failed to patch kernelcache ($*)."
    fi
    img3_kernel_repack kernel.patched "$out" "$in"
    rm -f kernel.dec kernel.patched
}

ipsw_powder_daibutsu_rootfs() {
    # launch daemon layout for the daibutsu/aquila untether
    local rd="$1"
    local hwmodel="$(tr '[:lower:]' '[:upper:]' <<< ${device_model:0:1})${device_model:1}"
    local ld="System/Library/LaunchDaemons"
    local pair
    log "RootFS: moving launch daemons for daibutsu untether"
    "$dir/hfsplus" $rd mv usr/libexec/CrashHousekeeping usr/libexec/CrashHousekeeping_o
    "$dir/hfsplus" $rd mv Library/LaunchDaemons/com.saurik.Cydia.Startup.plist $ld/com.saurik.Cydia.Startup.plist
    "$dir/hfsplus" $rd mv Library/LaunchDaemons tmp/.LaunchDaemons
    log "RootFS: untar untether.tar"
    "$dir/hfsplus" $rd untar untether.tar || error "Failed to add untether.tar to the RootFS."
    "$dir/hfsplus" $rd mv $ld Library/LaunchDaemons
    "$dir/hfsplus" $rd mv System/Library/NanoLaunchDaemons Library/NanoLaunchDaemons
    "$dir/hfsplus" $rd mkdir $ld
    "$dir/hfsplus" $rd chmod 755 $ld
    for pair in \
        "Library/LaunchDaemons/bootps.plist $ld/bootps.plist" \
        "Library/LaunchDaemons/com.apple.CrashHousekeeping.plist $ld/com.apple.CrashHousekeeping.plist" \
        "Library/LaunchDaemons/com.apple.MobileFileIntegrity.plist $ld/com.apple.MobileFileIntegrity.plist" \
        "Library/LaunchDaemons/com.apple.mDNSResponder.plist $ld/com.apple.mDNSResponder.plist_" \
        "Library/LaunchDaemons/com.apple.mobile.softwareupdated.plist $ld/com.apple.mobile.softwareupdated.plist_" \
        "Library/LaunchDaemons/com.apple.softwareupdateservicesd.plist $ld/com.apple.softwareupdateservicesd.plist_" \
        "tmp/.LaunchDaemons/com.openssh.sshd.plist Library/LaunchDaemons/com.openssh.sshd.plist" \
        "Library/LaunchDaemons/com.apple.jetsamproperties.$hwmodel.plist $ld/com.apple.jetsamproperties.$hwmodel.plist"; do
        "$dir/hfsplus" $rd mv $pair
    done
    "$dir/hfsplus" $rd chmod 755 usr/libexec/CrashHousekeeping
}

ipsw_set_restore_paths() {
    # Update both erase and update identities for the selected board only.
    local i=0 class comp matched=
    while $PlistBuddy -c "Print BuildIdentities:$i" "$1" >/dev/null 2>&1; do
        class=$($PlistBuddy -c "Print BuildIdentities:$i:Info:DeviceClass" "$1" 2>/dev/null | tr -d '"')
        if [[ $class == "${device_model}ap" ]]; then
            for comp in RestoreDeviceTree RestoreKernelCache; do
                $PlistSet -c "Set BuildIdentities:$i:Manifest:$comp:Info:Path Downgrade/$comp" "$1" ||
                    error "Failed to set $comp for $class in $1."
            done
            matched=1
        fi
        i=$((i+1))
    done
    [[ $matched == 1 ]] || error "No restore identity for ${device_model}ap in $1."
}

ipsw_prepare_powder_build() {
    # usage: ipsw_prepare_powder_build <rootfs tars...>; reads ipsw_powder_{bootargs,fsjb,bbupdate,single,daibutsu,punchd,untether} and ibob.img3
    local tars=("$@")
    local single=$ipsw_powder_single
    local flash="$all_flash"
    local flash_base="${all_flash_base:-$all_flash}"
    local bm=BuildManifest.plist
    local bm_base=bm_base.plist
    local comp name tar

    device_fw_key_check
    rm -f temp.ipsw $bm $bm_base Restore.plist
    cp "$ipsw_path.ipsw" temp.ipsw || error "Failed to copy $ipsw_path.ipsw."
    file_extract_from_archive "$ipsw_path.ipsw" Restore.plist || error "Failed to extract Restore.plist."
    file_extract_from_archive "$ipsw_path.ipsw" $bm || error "Failed to extract $bm."
    mkdir -p "$flash" Firmware/dfu Downgrade
    if [[ $single == 1 ]]; then
        log "Preparing custom IPSW from $ipsw_path.ipsw"
    else
        device_fw_key_check base
        log "Preparing custom IPSW from $ipsw_path.ipsw and base $ipsw_base_path.ipsw"
        mv $bm bm_target.plist
        file_extract_from_archive "$ipsw_base_path.ipsw" BuildManifest.plist
        mv BuildManifest.plist $bm_base
        mv bm_target.plist $bm

        log "NOR: base iOS bootloaders and target images"
        rm -f manifest
        if [[ $device_target_build == "14"* ]]; then
            # ios 10 has no all_flash manifest
            for comp in LLB iBoot DeviceTree AppleLogo RecoveryMode BatteryLow0 BatteryLow1 BatteryCharging0 BatteryCharging1 BatteryPlugin BatteryFull; do
                name=$(ipsw_powder_bm_name $bm $comp)
                [[ -n $name ]] && echo "$name" >> manifest
            done
        else
            file_extract_from_archive "$ipsw_path.ipsw" "$flash/manifest"
        fi
        local logo=$(ipsw_powder_bm_name $bm AppleLogo)
        local recm=$(ipsw_powder_bm_name $bm RecoveryMode)
        local base_name
        for comp in AppleLogo RecoveryMode LLB iBoot; do
            name=$(ipsw_powder_bm_name $bm $comp)
            base_name=$(ipsw_powder_bm_name $bm_base $comp)
            if [[ -z $name || -z $base_name ]]; then
                error "Failed to find $comp in the target or base BuildManifest."
            fi
            rm -f "$base_name"
            file_extract_from_archive "$ipsw_base_path.ipsw" "$flash_base/$base_name"
            case $comp in
                AppleLogo | RecoveryMode )
                    # base image under the "7" name, target image retagged logb/recb
                    local name7="${name/applelogo/applelogo7}"
                    [[ $comp == "RecoveryMode" ]] && name7="${name/recoverymode/recoverymode7}"
                    mv "$base_name" "$flash/$name7"
                    echo "$name7" >> manifest
                    # a custom logo or recovery from ipsw_prepare_logos_convert is already in place and tagged
                    if [[ ! -s $flash/$name ]] ||
                       [[ $comp == "AppleLogo" && -z $ipsw_customlogo ]] || [[ $comp == "RecoveryMode" && -z $ipsw_customrecovery ]]; then
                        file_extract_from_archive "$ipsw_path.ipsw" "$flash/$name"
                        mv "$name" "$flash/$name"
                        ipsw_powder_img3_tag "$flash/$name" 62
                    fi
                ;;
                * ) mv "$base_name" "$flash/$name";;
            esac
        done
        if [[ -s ibob.img3 ]]; then
            name=$(ipsw_powder_bm_name $bm iBoot)
            mv ibob.img3 "$flash/${name/iBoot/iBoot2}"
            echo "${name/iBoot/iBoot2}" >> manifest
        fi
        mv manifest "$flash/"
    fi

    local restore_args="$ipsw_powder_bootargs -progress rd=md0 nand-enable-reformat=1"
    [[ " $ipsw_powder_bootargs " != *" serial=3 "* ]] && restore_args+=" serial=3"
    [[ $device_target_build == "14"* ]] && restore_args="$ipsw_powder_bootargs rd=md0 nand-enable-reformat=1 -progress -restore"
    [[ " $restore_args " != *" serial=3 "* ]] && restore_args+=" serial=3"
    for comp in iBSS iBEC; do
        name=$(ipsw_powder_bm_name $bm $comp)
        log "Patch restore $comp: $name"
        file_extract_from_archive "$ipsw_path.ipsw" Firmware/dfu/$name
        mv $name $comp.orig
        "$dir/reimagine" $comp.orig $comp.dec $(img3_decrypt_args $comp.orig $(ipsw_powder_fw_key $comp iv) $(ipsw_powder_fw_key $comp key)) -r
        if [[ $target_vers_maj == 4 ]]; then
            ipsw_patch_ibec_nand $comp --rsa --debug -b "$restore_args"
        elif [[ $comp == "iBSS" ]]; then
            "$dir/kairos" $comp.dec $comp.patched --rsa
        else
            "$dir/kairos" $comp.dec $comp.patched --rsa --debug --ticket -b "$restore_args"
        fi
        if [[ ! -s $comp.patched ]]; then
            error "Failed to patch $comp."
        fi
        "$dir/reimagine" $comp.patched Firmware/dfu/$name -t $comp.orig
        rm -f $comp.orig $comp.dec $comp.patched
    done

    log "Restore DeviceTree and kernelcache"
    name=$(ipsw_powder_bm_name $bm RestoreDeviceTree)
    file_extract_from_archive "$ipsw_path.ipsw" "$flash/$name"
    mv $name dtre.orig
    "$dir/reimagine" dtre.orig dtre.dec $(img3_decrypt_args dtre.orig $(ipsw_powder_fw_key DeviceTree iv) $(ipsw_powder_fw_key DeviceTree key)) -r
    "$dir/reimagine" dtre.dec Downgrade/RestoreDeviceTree -t dtre.orig
    rm -f dtre.orig dtre.dec
    name=$(ipsw_powder_bm_name $bm RestoreKernelCache)
    file_extract_from_archive "$ipsw_path.ipsw" $name
    mv $name rkrnl.orig
    ipsw_powder_kernel rkrnl.orig Downgrade/RestoreKernelCache $(ipsw_powder_restore_flags)
    rm -f rkrnl.orig
    ipsw_set_restore_paths "$bm"

    local kernel_name=$(ipsw_powder_bm_name $bm KernelCache)
    local kernel_flags="-a"
    if [[ $ipsw_powder_fsjb == 1 ]]; then
        kernel_flags="-a -j"
    elif [[ $ipsw_jailbreak == 1 || $single == 1 ]]; then
        kernel_flags= # the untether patches the kernel, single boot uses the signed one
    fi
    if [[ -n $kernel_flags ]]; then
        log "Patch kernelcache ($kernel_flags): $kernel_name"
        file_extract_from_archive "$ipsw_path.ipsw" $kernel_name
        mv $kernel_name krnl.orig
        ipsw_powder_kernel krnl.orig $kernel_name $kernel_flags
        rm -f krnl.orig
    else
        kernel_name=
    fi

    local ramdisk_name="$($PlistBuddy -c "Print RestoreRamDisks:User" Restore.plist | tr -d '"')"
    local options="usr/local/share/restore/options"
    if (( target_vers_maj >= 5 )) || [[ $device_type == "iPad1,1" && $target_vers_maj == 4 ]]; then
        options+=".$device_model"
    fi
    options+=".plist"
    log "Restore ramdisk: $ramdisk_name"
    file_extract_from_archive "$ipsw_path.ipsw" $ramdisk_name
    mv $ramdisk_name ramdisk.orig
    "$dir/reimagine" ramdisk.orig ramdisk.dec $(img3_decrypt_args ramdisk.orig $(ipsw_powder_fw_key RestoreRamdisk iv) $(ipsw_powder_fw_key RestoreRamdisk key)) -r
    if [[ ! -s ramdisk.dec ]]; then
        error "Failed to extract restore ramdisk."
    fi

    local root_size=1000
    rm -f options.plist
    "$dir/hfsplus" ramdisk.dec extract $options options.plist
    if [[ ! -s options.plist && $options != "usr/local/share/restore/options.plist" ]]; then
        log "No $options. Fallback: options.plist"
        options="usr/local/share/restore/options.plist"
        rm -f options.plist
        "$dir/hfsplus" ramdisk.dec extract $options options.plist
    fi
    if [[ -s options.plist ]]; then
        root_size="$($PlistBuddy -c "Print SystemPartitionSize" options.plist | tr -d '"')"
    else
        warn "No $options. Using fallback root size"
    fi
    for tar in "${tars[@]}"; do
        [[ -s $tar ]] || error "Failed to find $tar for the RootFS."
        root_size=$((root_size + ($(wc -c < "$tar") + 1048575) / 1048576))
    done
    [[ $ipsw_powder_daibutsu == 1 ]] && root_size=$((root_size + ($(wc -c < untether.tar) + 1048575) / 1048576))
    local fspackage=
    if [[ $ipsw_powder_fsjb == 1 ]]; then
        case $device_target_vers in
            [89].* | 10.* ) fspackage="src/ios9.tar";;
        esac
        [[ -n $fspackage ]] && root_size=$((root_size + ($(wc -c < "$fspackage") + 1048575) / 1048576))
    fi
    local root_size_total=$((root_size + system_partition_add))
    log "Root size: $root_size + $system_partition_add MB"

    local nvram_reboot=
    if [[ $device_target_powder != 1 && $ipsw_powder_daibutsu != 1 && $ipsw_powder_untether != 1 ]] &&
       (( target_vers_maj >= 3 )); then
        nvram_reboot=1
    fi
    local rd_grow=$(( $(wc -c < ramdisk.dec) + 4194304 ))
    [[ $single != 1 ]] && rd_grow=$((rd_grow + $(wc -c < src/reboot)))
    [[ $nvram_reboot == 1 ]] && rd_grow=$((rd_grow + $(wc -c < ../resources/firmware/src/reboot) + 4096))
    [[ $ipsw_powder_daibutsu == 1 ]] && rd_grow=$((rd_grow + $(wc -c < bin.tar) * 3 + $(wc -c < reboot.sh)))
    [[ $ipsw_powder_untether == 1 ]] && rd_grow=$((rd_grow + $(wc -c < ../resources/firmware/src/untether)))
    [[ -s $device_powder_exploit ]] && rd_grow=$((rd_grow + $(wc -c < $device_powder_exploit)))
    [[ -s bootloader ]] && rd_grow=$((rd_grow + $(wc -c < bootloader)))
    "$dir/hfsplus" ramdisk.dec grow $rd_grow

    log "Patch ASR"
    rm -f asr asr.patched
    "$dir/hfsplus" ramdisk.dec extract usr/sbin/asr asr
    ipsw_patch_asr asr asr.patched
    "$dir/hfsplus" ramdisk.dec rm usr/sbin/asr
    "$dir/hfsplus" ramdisk.dec add asr.patched usr/sbin/asr
    "$dir/hfsplus" ramdisk.dec chmod 755 usr/sbin/asr
    "$dir/hfsplus" ramdisk.dec chown 0:0 usr/sbin/asr
    rm -f asr asr.patched

    if [[ $ipsw_powder_daibutsu == 1 ]]; then
        log "Ramdisk: daibutsu tools and reboot.sh"
        "$dir/hfsplus" ramdisk.dec untar bin.tar
        "$dir/hfsplus" ramdisk.dec mv sbin/reboot sbin/reboot_
        "$dir/hfsplus" ramdisk.dec add reboot.sh sbin/reboot
        "$dir/hfsplus" ramdisk.dec chmod 755 sbin/reboot
        "$dir/hfsplus" ramdisk.dec chown 0:0 sbin/reboot
    fi
    if [[ $ipsw_powder_untether == 1 ]]; then
        log "Ramdisk: untether installer as reboot hook"
        "$dir/hfsplus" ramdisk.dec mv sbin/reboot sbin/reboot_
        "$dir/hfsplus" ramdisk.dec add ../resources/firmware/src/untether sbin/reboot
        "$dir/hfsplus" ramdisk.dec chmod 755 sbin/reboot
        "$dir/hfsplus" ramdisk.dec chown 0:0 sbin/reboot
    fi
    if [[ $single != 1 ]]; then
        log "Ramdisk: exploit and post-restore step"
        ipsw_prepare_reboot_add ramdisk.dec
        ipsw_powder_marker ramdisk.dec
    elif [[ $nvram_reboot == 1 ]]; then
        ipsw_prepare_reboot_nvram_add ramdisk.dec
    fi

    log "Ramdisk: $options"
    if [[ -s options.plist ]]; then
        $PlistBuddy -c "Delete :MinimumSystemPartition" options.plist >/dev/null 2>&1
        $PlistBuddy -c "Add :MinimumSystemPartition integer $root_size_total" options.plist
    else
        printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict/></plist>\n' > options.plist
    fi
    local key
    for key in CreateFilesystemPartitions SystemPartitionSize UpdateBaseband; do
        $PlistBuddy -c "Delete :$key" options.plist >/dev/null 2>&1
    done
    $PlistBuddy -c "Add :CreateFilesystemPartitions bool true" options.plist
    $PlistBuddy -c "Add :SystemPartitionSize integer $root_size_total" options.plist
    if [[ $ipsw_powder_bbupdate == 1 ]]; then
        $PlistBuddy -c "Add :UpdateBaseband bool true" options.plist
    else
        $PlistBuddy -c "Add :UpdateBaseband bool false" options.plist
    fi
    cat options.plist
    "$dir/hfsplus" ramdisk.dec rm $options >/dev/null 2>&1
    "$dir/hfsplus" ramdisk.dec add options.plist $options
    "$dir/reimagine" ramdisk.dec $ramdisk_name -t ramdisk.orig
    rm -f ramdisk.orig ramdisk.dec options.plist

    local rootfs_name="$($PlistBuddy -c "Print SystemRestoreImages:User" Restore.plist | tr -d '"')"
    local rootfs_key=$(ipsw_powder_fw_key RootFS key)
    log "RootFS: $rootfs_name"
    file_extract_from_archive "$ipsw_path.ipsw" $rootfs_name
    rm -f rootfs.dec
    if [[ -n $rootfs_key ]]; then
        "$dir/dmg" extract $rootfs_name rootfs.dec -k $rootfs_key
    else
        "$dir/dmg" extract $rootfs_name rootfs.dec
    fi
    if [[ $? != 0 || ! -s rootfs.dec ]]; then
        error "Failed to extract dmg. Please run the script again"
    fi
    rm -f $rootfs_name
    # a full rootfs has no room to extend its allocation file in one large grow
    log "RootFS: growing to $root_size MB, then $root_size_total MB"
    hfs_grow rootfs.dec $((root_size*1024*1024))
    if (( root_size_total > root_size )); then
        hfs_grow rootfs.dec $((root_size_total*1024*1024))
    fi
    if [[ $ipsw_hacktivate == 1 && $hacktivate_dap != 1 && -s "$hacktivate_patch" ]]; then
        log "RootFS: patch lockdownd"
        ipsw_patch_file rootfs.dec usr/libexec lockdownd "$hacktivate_patch"
    fi
    if [[ $ipsw_powder_punchd == 1 ]]; then
        log "RootFS: launchd -> punchd"
        "$dir/hfsplus" rootfs.dec mv sbin/launchd sbin/punchd
    fi
    for tar in "${tars[@]}"; do
        log "RootFS: untar $tar"
        "$dir/hfsplus" rootfs.dec untar "$tar" || error "Failed to add $tar to the RootFS."
    done
    [[ $ipsw_powder_daibutsu == 1 ]] && ipsw_powder_daibutsu_rootfs rootfs.dec
    if [[ $ipsw_jailbreak == 1 ]]; then
        rootfs_allow_daemons rootfs.dec
        rootfs_dpkg_register rootfs.dec "${tars[@]}"
    fi
    if [[ $ipsw_powder_fsjb == 1 ]]; then
        log "RootFS: read/write fstab"
        "$dir/hfsplus" rootfs.dec extract private/etc/fstab fstab.orig
        awk '$2 == "/" || $2 == "/private/var" { $4 = "rw" } 1' fstab.orig > fstab
        rm -f fstab.orig
        [[ -s fstab ]] || error "Failed to read the RootFS fstab."
        "$dir/hfsplus" rootfs.dec rm private/etc/fstab
        "$dir/hfsplus" rootfs.dec add fstab private/etc/fstab
        "$dir/hfsplus" rootfs.dec chmod 644 private/etc/fstab
        "$dir/hfsplus" rootfs.dec chown 0:0 private/etc/fstab
        rm -f fstab
        if [[ -n $fspackage ]]; then
            log "RootFS: untar $fspackage"
            "$dir/hfsplus" rootfs.dec untar $fspackage
        fi
        if [[ $target_vers_maj == 10 ]]; then
            log "RootFS: iOS 10 reloader"
            "$dir/hfsplus" rootfs.dec rm reloader
            "$dir/hfsplus" rootfs.dec add src/reloader10 reloader
            "$dir/hfsplus" rootfs.dec chmod 755 reloader
            "$dir/hfsplus" rootfs.dec chown 0:0 reloader
        fi
    fi
    if [[ $single != 1 || $ipsw_jailbreak == 1 ]]; then
        log "RootFS: show non-default system apps"
        local pref="private/var/mobile/Library/Preferences/com.apple.springboard.plist"
        printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>SBShowNonDefaultSystemApps</key><true/></dict></plist>\n' > pref.xml
        "$dir/plistutil" -i pref.xml -o pref.plist -f bin 2>/dev/null || "$dir/plistutil" -i pref.xml -o pref.plist
        "$dir/hfsplus" rootfs.dec rm $pref >/dev/null 2>&1
        "$dir/hfsplus" rootfs.dec add pref.plist $pref
        "$dir/hfsplus" rootfs.dec chmod 600 $pref
        "$dir/hfsplus" rootfs.dec chown 501:501 $pref
        rm -f pref.xml pref.plist
    fi
    log "RootFS: building dmg"
    "$dir/dmg" build rootfs.dec $rootfs_name
    if [[ $? != 0 || ! -s $rootfs_name ]]; then
        error "Failed to build dmg. Please run the script again"
    fi
    rm -f rootfs.dec

    log "Add all to custom IPSW"
    local files=(Firmware/dfu/* Downgrade/* "$bm" "$ramdisk_name" "$rootfs_name")
    [[ -n $kernel_name ]] && files+=("$kernel_name")
    [[ $single != 1 ]] && files+=("$flash"/*)
    zip -MM -r0 temp.ipsw "${files[@]}" || error "Failed to add the patched files to the custom IPSW."
    rm -f $bm_base $rootfs_name
}

ipsw_prepare_powder() {
    local tars=()
    local JBFiles=()

    if [[ -s "$ipsw_custom.ipsw" ]]; then
        log "Found existing Custom IPSW. Skipping IPSW creation."
        return
    fi
    ipsw_powder_daibutsu=
    ipsw_powder_punchd=
    ipsw_powder_ramdiskH=
    ipsw_powder_5c70=
    all_flash_base="Firmware/all_flash/all_flash.${device_model}ap.production"
    all_flash="$all_flash_base"
    if [[ $device_target_build == "14"* ]]; then
        all_flash="Firmware/all_flash"
    fi
    if [[ $ipsw_hacktivate == 1 ]]; then
        hacktivate_prepare
    fi

    device_fw_key_check
    ipsw_prepare_logos_convert
    cp -R ../resources/firmware/src .
    ipsw_prepare_powder_exploit
    ipsw_powder_bbupdate=
    if [[ $device_use_bb != 0 && $device_type != "$device_disable_bbupdate" ]]; then
        ipsw_powder_bbupdate=1
    fi
    # powdersn0w boots its own patched kernel, so the jailbreak is kernel patches with no untether
    ipsw_powder_fsjb=
    if [[ $ipsw_jailbreak == 1 ]]; then
        ipsw_powder_fsjb=1
        JBFiles=()
        case $device_target_vers in
            5.* ) JBFiles+=("$jelbrek/cydiasubstrate5.tar");;
            [6789].* | 10.* ) JBFiles+=("$jelbrek/mobilesubstrate.tar");;
        esac
        JBFiles+=("bootstrap.tar")
        if [[ $ipsw_install_cydia == 1 ]]; then
            JBFiles+=("$jelbrek/cydia.tar")
        fi
        if [[ $ipsw_install_melder == 1 ]]; then
            JBFiles+=("$jelbrek/melder.tar")
        fi
        ipsw_debs_prepare
        if [[ $ipsw_install_debs == 1 ]]; then
            JBFiles+=("ipsw_debs.tar")
        fi
        if [[ $ipsw_stashing != 1 ]]; then
            JBFiles+=("$jelbrek/nostash.tar")
        fi
        if [[ $ipsw_openssh == 1 ]]; then
            cp $jelbrek/openssh.tar.gz $jelbrek/openssl.tar.gz .
            gzip -d openssh.tar.gz
            gzip -d openssl.tar.gz
            JBFiles+=("$jelbrek/sshdeb.tar" "openssh.tar" "openssl.tar")
        fi
        JBFiles+=("$jelbrek/LukeZGD.tar")
        status_prepare "$jelbrek/bootstrap.tar.gz" status.tar 0 "$ipsw_install_cydia" "$ipsw_install_melder"
        JBFiles+=("status.tar")
        cp $jelbrek/bootstrap.tar.gz .
        gzip -d bootstrap.tar.gz
    fi

    local ExtraArr=("--boot-partition" "--boot-ramdisk" "--debug")
    # ios 10 iboot started by the exploit is in remote boot mode, which skips the NOR devicetree and fsboot
    [[ $target_vers_maj == 10 ]] && ExtraArr+=("--local-boot")
    # like powdersn0w for iBoot-2261+: the default environment would replace boot-partition
    [[ $target_vers_maj == 9 ]] && ExtraArr+=("--keep-env-partition")
    local bootargs="$device_bootargs_default"
    if [[ $ipsw_verbose == 1 ]]; then
        bootargs="pio-error=0 -v"
    fi
    [[ -n $device_bootargs ]] && bootargs+=" $device_bootargs"
    ipsw_powder_bootargs="$bootargs"
    case $device_target_vers in
        [789]* | 10.* ) :;;
        * ) ExtraArr+=("--retag" "logo" "logb" "--retag" "recm" "recb");;
    esac
    ExtraArr+=("-b" "$bootargs")
    if [[ $device_type == "iPhone5,3" || $device_type == "iPhone5,4" ]] && [[ $device_base_vers == "7.0"* ]]; then
        ipsw_powder_5c70=1
    fi
    rm -f ibob.img3
    if [[ $device_type == "iPhone5,"* && $ipsw_powder_5c70 != 1 ]]; then
        # do this stuff because these use ramdiskH (jump to /boot/iBEC) instead of ramdiskI (jump ibot to ibob)
        ipsw_powder_ramdiskH=1
        patch_iboot "${ExtraArr[@]}"
    elif [[ $device_type == "iPad1,1" ]]; then
        # ipad 1 ramdiskH jumps to /iBEC instead
        patch_iboot "${ExtraArr[@]}"
        mv iBoot iBEC
        tar -cvf iBoot.tar iBEC
        tars+=("iBoot.tar")
    else
        patch_iboot "${ExtraArr[@]}"
        mv iBoot ibob.img3
        ipsw_powder_img3_tag ibob.img3 626F
    fi

    if [[ $ipsw_isbeta == 1 ]]; then
        ipsw_prepare_systemversion
        tars+=("systemversion.tar")
    fi
    if [[ $device_type == "$device_disable_bbupdate" && $device_deadbb != 1 ]]; then
        tars+=("../saved/$device_type/baseband-$device_ecid.tar")
    fi
    if [[ $ipsw_actrec == 1 ]]; then
        tars+=("../saved/$device_type/activation-$device_ecid.tar")
    fi
    if [[ $device_type == "iPhone4,1" && $target_vers_maj == 5 && $device_type != "$device_disable_bbupdate" ]]; then
        # ios 5 looks for the personalized baseband firmware here, the restore writes it to the ios 6+ path
        mkdir -p usr/standalone/firmware
        ln -s ../../local/standalone/firmware/Baseband/Trek/Trek-personalized.zip usr/standalone/firmware/Trek-personalized.zip
        tar_root trek-personalized.tar usr/standalone/firmware
        JBFiles+=("trek-personalized.tar")
    fi
    ipsw_prepare_reboot $target_vers_maj
    if [[ $hacktivate_dap == 1 ]]; then
        tars+=("$jelbrek/hacktivate_dap.tar")
    fi

    ipsw_prepare_powder_build "${tars[@]}" "${JBFiles[@]}"
    ipsw_prepare_later_nand
    ipsw_prepare_battery_images
    ipsw_prepare_logos_add
    ipsw_bbreplace
    all_flash="$all_flash_base"

    mv temp.ipsw "$ipsw_custom.ipsw" || error "Failed to save $ipsw_custom.ipsw."
}

ipsw_prepare_24kpwn_llb() {
    # 3GS and iPod2,1 LLB: signature checks patched by kairos, wrapped in the 24Kpwn exploit by reimagine
    local name="LLB.${device_model}ap.RELEASE.img3"
    local iv=$(echo "$device_fw_key" | $jq -j '.keys[] | select(.image == "LLB") | .iv')
    local key=$(echo "$device_fw_key" | $jq -j '.keys[] | select(.image == "LLB") | .key')
    log "Patch LLB (24Kpwn)"
    rm -f llb.dec llb.patched llb.24k "$name"
    file_extract_from_archive "$ipsw_path.ipsw" "$all_flash/$name"
    "$dir/reimagine" "$name" llb.dec -iv $iv -k $key -r
    "$dir/kairos" llb.dec llb.patched --rsa
    "$dir/reimagine" llb.patched llb.24k -t "$name" -iv $iv -k $key --24kpwn $device_model
    [[ -s llb.24k ]] || error "Failed to create the 24Kpwn LLB."
    mkdir -p "$all_flash"
    mv llb.24k "$all_flash/$name"
    zip -r0 temp.ipsw "$all_flash/$name"
    rm -f llb.dec llb.patched "$name"
}

ipsw_prepare_patchcomp() {
    if [[ $1 == "LLB" ]] && [[ $device_type == "iPhone2,1" || $device_type == "iPod2,1" ]]; then
        ipsw_prepare_24kpwn_llb
        return
    fi
    local path="$all_flash/"
    local name="LLB.${device_model}ap.RELEASE"
    local ext="img3"
    local patch="../resources/firmware/FirmwareBundles/Down_${device_type}_${device_target_vers}_${device_target_build}.bundle"
    local saved_path="../saved/$device_type/8B117"
    local iv key iv41 key41 name41
    local ivkey
    local restore_ipsw
    local is_4x_legacy=0

    # Use legacy patching for iOS 4.1 and 4.2.1
    case "$device_target_vers" in
        4.1 | 4.2.1 )
            is_4x_legacy=1
        ;;
    esac

    case "$1" in
        WTF2 )
            path="Firmware/dfu/"
            name="WTF.s5l8900xall.RELEASE"
            ext="dfu"
        ;;
        iBoot )
            name="iBoot.${device_model}ap.RELEASE"
        ;;
        iB* )
            path="Firmware/dfu/"
            name="$1.${device_model}ap.RELEASE"
            ext="dfu"
        ;;
        RestoreRamdisk )
            path=
            file_extract_from_archive "$ipsw_path.ipsw" Restore.plist
            name=$($PlistBuddy -c "Print RestoreRamDisks:User" Restore.plist | tr -d '"')
            name="${name%.*}"
            ext="dmg"

            if [[ $target_vers_maj == 4 ]]; then
                name41="018-7079-079"
                iv41=a0fc6ca4ef7ef305d975e7f881ddcc7f
                key41=18eab1ba646ae018b013bc959001fbde
            fi
        ;;
        RestoreDeviceTree )
            name="DeviceTree.${device_model}ap"
        ;;
        RestoreKernelCache | Kernelcache )
            path=
            name="kernelcache.release"
            ext="$device_model"

            if [[ $device_proc == 1 && $target_vers_maj != 4 ]]; then
                ext="s5l8900x"
            fi
        ;;
    esac

    iv=$(echo "$device_fw_key" | $jq -j '.keys[] | select(.image == "'"$1"'") | .iv')
    key=$(echo "$device_fw_key" | $jq -j '.keys[] | select(.image == "'"$1"'") | .key')

    # Find an existing Restore IPSW, if available
    restore_ipsw=""
    for file in ../${device_type}*8B117_Restore.ipsw; do
        if [[ -f $file ]]; then
            restore_ipsw="$file"
            break
        fi
    done

    # Prepare and patch RestoreRamdisk
    if [[ $1 == "RestoreRamdisk" ]]; then
        log "Get options.plist from created ramdisk"
        file_extract_from_archive temp.ipsw "$name.$ext"
        "$dir/reimagine" "$name.$ext" temp.dec $(img3_decrypt_args "$name.$ext" "$iv" "$key") -r
        "$dir/hfsplus" temp.dec extract usr/local/share/restore/options.plist options.plist

        log "Patch $1"

        # Use the 4.1 ramdisk as a base for other iOS 4.x versions
        if [[ $target_vers_maj == 4 && $device_target_vers != "4.1" ]]; then
            patch="../resources/firmware/FirmwareBundles/Down_iPhone1,2_4.1_8B117.bundle"
            mkdir -p "$saved_path"

            if [[ -s $saved_path/$name41.$ext ]]; then
                :
            elif [[ -s ../iPhone1,2_4.1_8B117_Restore.ipsw ]]; then
                file_extract_from_archive "../iPhone1,2_4.1_8B117_Restore.ipsw" "$name41.$ext"
                mv -v "$name41.$ext" "$saved_path/$name41.$ext"
            elif [[ -n $restore_ipsw ]]; then
                file_extract_from_archive "$restore_ipsw" "$name41.$ext"
                mv -v "$name41.$ext" "$saved_path/$name41.$ext"
            else
                ipsw_get_url 8B117
                download_with_pzb "$ipsw_url" "$name41.$ext" "$name.$ext"
                mv -v "$name41.$ext" "$saved_path/$name41.$ext"
            fi

            cp -v "$saved_path/$name41.$ext" "$name.$ext"
        else
            file_extract_from_archive "$ipsw_path.ipsw" "$name.$ext"
            name41="$name"
            iv41="$iv"
            key41="$key"
        fi

        mv -v "$name.$ext" rd.orig
        "$dir/reimagine" rd.orig rd.dec $(img3_decrypt_args rd.orig "$iv41" "$key41") -r
        $bspatch rd.dec rd.patched "$patch/$name41.patch"
        [[ $target_vers_maj == 2 ]] && "$dir/hfsplus" rd.patched grow 26000000
        "$dir/hfsplus" rd.patched rm usr/local/share/restore/options.plist
        "$dir/hfsplus" rd.patched add options.plist usr/local/share/restore/options.plist
        "$dir/reimagine" rd.patched "$name.$ext" -t rd.orig
        zip -r0 temp.ipsw "$name.$ext"
        return
    fi

    log "Patch $1"

    # RestoreDeviceTree / RestoreKernelCache:
    # Use the 4.1 firmware as a base for iOS 4.x versions other than 4.1
    if [[ $target_vers_maj == 4 && $device_target_vers != "4.1" ]] &&
       [[ $1 == "RestoreDeviceTree" || $1 == "RestoreKernelCache" ]]; then

        mkdir -p "$saved_path"

        if [[ -s $saved_path/$name.$ext ]]; then
            cp -v "$saved_path/$name.$ext" "$name.$ext"
        elif [[ -s ../iPhone1,2_4.1_8B117_Restore.ipsw ]]; then
            file_extract_from_archive "../iPhone1,2_4.1_8B117_Restore.ipsw" "${path}$name.$ext"
            cp -v "$name.$ext" "$saved_path/$name.$ext"
        elif [[ -n $restore_ipsw ]]; then
            file_extract_from_archive "$restore_ipsw" "${path}$name.$ext"
            cp -v "$name.$ext" "$saved_path/$name.$ext"
        else
            ipsw_get_url 8B117
            download_with_pzb "$ipsw_url" "${path}$name.$ext" "$name.$ext"
            cp -v "$name.$ext" "$saved_path/$name.$ext"
        fi

        mkdir -p Downgrade

        if [[ $1 == "RestoreKernelCache" ]]; then
            ivkey="$(img3_decrypt_args "$name.$ext" 7238dcea75bf213eff209825a03add51 0295d4ef87b9db687b44f54c8585d2b6)"
            "$dir/reimagine" "$name.$ext" kernelcache $ivkey -x -r
            $bspatch kernelcache kc.patched ../resources/firmware/FirmwareBundles/Down_iPhone1,2_4.1_8B117.bundle/kernelcache.release.patch
            img3_kernel_repack kc.patched "Downgrade/$1" "$name.$ext"
        else
            mv -v "$name.$ext" "Downgrade/$1"
        fi

        zip -r0 temp.ipsw "Downgrade/$1"
        return
    fi

    # Use the saved 4.1 firmware for iBSS on newer iOS 4.x versions
    if [[ $target_vers_maj == 4 && $is_4x_legacy != 1 && $1 == "iBSS" ]]; then
        mkdir -p "$saved_path"

        if [[ -s $saved_path/$name.$ext ]]; then
            cp -v "$saved_path/$name.$ext" "$name.$ext"
        elif [[ -s ../iPhone1,2_4.1_8B117_Restore.ipsw ]]; then
            file_extract_from_archive "../iPhone1,2_4.1_8B117_Restore.ipsw" "${path}$name.$ext"
            cp -v "$name.$ext" "$saved_path/$name.$ext"
        elif [[ -n $restore_ipsw ]]; then
            file_extract_from_archive "$restore_ipsw" "${path}$name.$ext"
            cp -v "$name.$ext" "$saved_path/$name.$ext"
        else
            ipsw_get_url 8B117
            download_with_pzb "$ipsw_url" "${path}$name.$ext" "$name.$ext"
            cp -v "$name.$ext" "$saved_path/$name.$ext"
        fi
    fi

    # Extract from the target IPSW if not already available
    if [[ ! -s $name.$ext ]]; then
        file_extract_from_archive "$ipsw_path.ipsw" "${path}$name.$ext"
    fi

    # Use the 4.1 bundle for WTF2 on newer iOS 4.x versions
    if [[ $target_vers_maj == 4 && $is_4x_legacy != 1 && $1 == "WTF2" ]]; then
        patch="../resources/firmware/FirmwareBundles/Down_iPhone1,2_4.1_8B117.bundle"
    fi

    # Legacy patching for iOS 4.1 and 4.2.1
    if [[ $is_4x_legacy == 1 ]]; then
        $bspatch "$name.$ext" "$name.patched" "$patch/$name.patch"

        [[ -n $path ]] && mkdir -p "$path"
        mv "$name.patched" "${path}$name.$ext"
        zip -r0 temp.ipsw "${path}$name.$ext"
        return
    fi

    # Normal patch handling
    if [[ $target_vers_maj == 2 || $device_target_vers == "3.0"* ]] && [[ $1 != "WTF2" ]]; then
        ivkey="$(img3_decrypt_args "$name.$ext" "$iv" "$key")"
        [[ $1 == "Kernelcache" ]] && ivkey+=" -x"
        "$dir/reimagine" "$name.$ext" "$1.dec" $ivkey -r
        $bspatch "$1.dec" "$1.patch" "$patch/$name.patch"
        if [[ $1 == "Kernelcache" ]]; then
            img3_kernel_repack "$1.patch" "$name.patched" "$name.$ext"
        else
            "$dir/reimagine" "$1.patch" "$name.patched" -t "$name.$ext"
        fi

    elif [[ $1 == iB* ]]; then
        "$dir/reimagine" "$name.$ext" iboot.dec $(img3_decrypt_args "$name.$ext" "$iv" "$key") -r
        "$dir/kairos" iboot.dec iboot.patched --rsa --debug
        "$dir/reimagine" iboot.patched "$name.patched" -t "$name.$ext"

    elif [[ -s "$patch/$name.patch" ]]; then
        $bspatch "$name.$ext" "$name.patched" "$patch/$name.patch"

    else
        warn "Patch for $1 not found: $patch/$name.patch"
        return 1
    fi

    [[ -n $path ]] && mkdir -p "$path"
    mv "$name.patched" "${path}$name.$ext"
    zip -r0 temp.ipsw "${path}$name.$ext"
}

ipsw_prepare_s5l8900() {
    if [[ -e "$ipsw_custom.ipsw" ]]; then
        log "Found existing Custom IPSW. Skipping IPSW creation."
        return
    fi

    ipsw_prepare_jailbreak old

    mv "$ipsw_custom.ipsw" temp.ipsw

    if [[ $target_vers_maj == 2 ]]; then
        ipsw_prepare_patchcomp iBSS
        ipsw_prepare_patchcomp iBoot
        ipsw_prepare_patchcomp Kernelcache
        ipsw_prepare_patchcomp LLB
        ipsw_prepare_patchcomp RestoreRamdisk

    elif [[ $device_target_vers == "3.0"* ]]; then
        ipsw_prepare_patchcomp Kernelcache

    elif [[ $target_vers_maj == 4 ]]; then
        ipsw_prepare_patchcomp iBoot
        ipsw_prepare_patchcomp LLB
        ipsw_prepare_patchcomp WTF2
        if [[ $device_target_vers != "4.1" ]]; then
            ipsw_prepare_patchcomp iBSS
            ipsw_prepare_patchcomp RestoreDeviceTree
            ipsw_prepare_patchcomp RestoreKernelCache
            ipsw_prepare_patchcomp RestoreRamdisk
        fi
    fi

    mv temp.ipsw "$ipsw_custom.ipsw"
}

ipsw_prepare_custom() {
    if [[ -s "$ipsw_custom.ipsw" ]]; then
        log "Found existing Custom IPSW. Skipping IPSW creation."
        return
    elif [[ $device_target_vers == "4.1" && $ipsw_jailbreak != 1 ]]; then
        log "No need to create custom IPSW for non-jailbroken restores on $device_type-$device_target_build"
        return
    fi

    ipsw_prepare_jailbreak old

    mv "$ipsw_custom.ipsw" temp.ipsw
    if [[ $ipsw_24o == 1 ]]; then # old bootrom ipod2,1
        ipsw_prepare_patchcomp LLB
        mv temp.ipsw "$ipsw_custom.ipsw"
        return
    elif [[ $device_type == "iPod2,1" && $device_target_vers == "3.1.3" ]]; then # new bootrom ipod2,1 3.1.3
        mv temp.ipsw "$ipsw_custom.ipsw"
        return
    fi

    case $device_target_vers in
        $device_latest_vers | 4.1 ) :;;
        3.0* )
            ipsw_prepare_patchcomp LLB
            if [[ $ipsw_jailbreak != 1 ]]; then # the jailbreak kernel is already patched with -a -j
                log "Patch Kernelcache"
                file_extract_from_archive "$ipsw_path.ipsw" kernelcache.release.s5l8920x
                mv kernelcache.release.s5l8920x kernelcache.orig
                $bspatch kernelcache.orig kernelcache.release.s5l8920x ../resources/firmware/FirmwareBundles/Down_iPhone2,1_${device_target_vers}_${device_target_build}.bundle/kernelcache.release.patch
                zip -r0 temp.ipsw kernelcache.release.s5l8920x
            fi
        ;;
        * )
            ipsw_prepare_patchcomp LLB
            local bootargs="$device_bootargs_default"
            if [[ $ipsw_verbose == 1 ]]; then
                bootargs="pio-error=0 -v"
            fi
            if [[ $target_vers_maj == 3 ]]; then
                bootargs+=" amfi=0xff cs_enforcement_disable=1"
            fi
            local path="Firmware/all_flash/all_flash.${device_model}ap.production"
            local name="iBoot.${device_model}ap.RELEASE.img3"
            patch_iboot -b "$bootargs"
            mkdir -p $path
            mv $name $path/$name
            zip -r0 temp.ipsw $path/$name
        ;;
    esac
    mv temp.ipsw "$ipsw_custom.ipsw"
}

ipsw_extract() {
    local ipsw="$ipsw_path"
    if [[ $1 == "custom" ]]; then
        ipsw="$ipsw_custom"
    fi
    if [[ ! -d "$ipsw" ]]; then
        mkdir -p "$ipsw"
        log "Extracting IPSW: $ipsw.ipsw"
        file_extract "$ipsw.ipsw" "$ipsw/"
    fi
}

restore_download_bbsep() {
    # Download and check manifest, baseband, and SEP to be used for restoring
    # Sets global variables: restore_manifest, restore_baseband, restore_sep

    local build_id
    local baseband_sha1
    local restore_baseband_check
    local restore_sep_check
    local restore_ipsw

    if [[ $device_proc == 8 || $device_latest_vers == "15"* ||
          $device_latest_vers == "16"* || $device_checkm8ipad == 1 ||
          $device_usbliter8 == 1 ]]; then
        return
    elif [[ $device_latest_vers == "$device_use_vers" || $target_vers_maj == 10 ]]; then
        build_id="$device_use_build"
        restore_baseband="$device_use_bb"
        baseband_sha1="$device_use_bb_sha1"
    else
        build_id="$device_latest_build"
        restore_baseband="$device_latest_bb"
        baseband_sha1="$device_latest_bb_sha1"
    fi

    ipsw_get_url "$build_id"
    mkdir -p tmp

    # Find an existing Restore IPSW, if available
    restore_ipsw=""
    ipsw_latest_set
    for file in ../${ipsw_prefix}*${build_id}_Restore.ipsw; do
        if [[ -f $file ]]; then
            restore_ipsw="$file"
            break
        fi
    done

    if [[ $restore_baseband != 0 ]]; then
        log "Preparing Baseband"
        restore_baseband_check="../saved/baseband/$restore_baseband"

        if [[ -s $restore_baseband_check ]]; then
            if [[ $baseband_sha1 != "$($sha1sum "$restore_baseband_check" | awk '{print $1}')" ]]; then
                rm -f "$restore_baseband_check"
            fi
        fi

        if [[ -s $restore_baseband_check ]]; then
            if ! cp -v "$restore_baseband_check" "$restore_baseband"; then
                error "An error occurred copying baseband. Please run the script again"
            fi
        else
            rm -f "$restore_baseband"

            if [[ $build_id == "$device_target_build" ]]; then
                file_extract_from_archive "$ipsw_path.ipsw" "Firmware/$restore_baseband"
            elif [[ -n $restore_ipsw ]]; then
                file_extract_from_archive "$restore_ipsw" "Firmware/$restore_baseband"
            fi

            if [[ -s $restore_baseband ]]; then
                if [[ $baseband_sha1 != "$($sha1sum "$restore_baseband" | awk '{print $1}')" ]]; then
                    rm -f "$restore_baseband"
                fi
            fi

            if [[ ! -s $restore_baseband ]]; then
                download_with_pzb "$ipsw_url" "Firmware/$restore_baseband" "$restore_baseband"

                if [[ ! -s $restore_baseband || $baseband_sha1 != "$($sha1sum "$restore_baseband" | awk '{print $1}')" ]]; then
                    error "Downloading/verifying baseband failed. Please run the script again"
                fi
            fi

            mkdir -p ../saved/baseband
            if ! cp -v "$restore_baseband" "$restore_baseband_check"; then
                error "An error occurred saving baseband. Please run the script again"
            fi
        fi
    fi

    if (( device_proc > device_proc_32bit )); then
        log "Preparing BuildManifest"
        if [[ -s ../saved/$device_type/$build_id.plist ]]; then
            if ! cp -v "../saved/$device_type/$build_id.plist" BuildManifest.plist; then
                rm -f "../saved/$device_type/$build_id.plist"
                error "An error occurred copying manifest. Please run the script again"
            fi
        else
            rm -f BuildManifest.plist "$build_id.plist"

            if [[ $device_proc == 7 && $target_vers_maj == 10 ]]; then
                cp -v "../resources/manifest/BuildManifest_${device_type}_10.3.3.plist" BuildManifest.plist
            elif [[ $build_id == "$device_target_build" ]]; then
                file_extract_from_archive "$ipsw_path.ipsw" BuildManifest.plist
            elif [[ -n $restore_ipsw ]]; then
                file_extract_from_archive "$restore_ipsw" BuildManifest.plist
            fi

            if [[ ! -s BuildManifest.plist ]]; then
                download_with_pzb "$ipsw_url" BuildManifest.plist "$build_id.plist"
            fi

            if [[ ! -s BuildManifest.plist ]]; then
                error "An error occurred preparing BuildManifest. Please run the script again"
            fi

            if ! cp -v BuildManifest.plist "../saved/$device_type/$build_id.plist"; then
                error "An error occurred saving manifest. Please run the script again"
            fi
        fi
        restore_manifest="BuildManifest.plist"

        log "Preparing SEP"
        restore_sep="sep-firmware.$device_model.RELEASE"
        restore_sep_check="../saved/$device_type/$restore_sep-$build_id.im4p"
        if [[ -s $restore_sep_check ]]; then
            if ! cp -v "$restore_sep_check" "$restore_sep.im4p"; then
                error "An error occurred copying SEP. Please run the script again"
            fi
        else
            rm -f "$restore_sep.im4p"

            if [[ $build_id == "$device_target_build" ]]; then
                file_extract_from_archive "$ipsw_path.ipsw" "Firmware/all_flash/$restore_sep.im4p"
            elif [[ -n $restore_ipsw ]]; then
                file_extract_from_archive "$restore_ipsw" "Firmware/all_flash/$restore_sep.im4p"
            fi

            if [[ ! -s $restore_sep.im4p ]]; then
                download_with_pzb "$ipsw_url" "Firmware/all_flash/$restore_sep.im4p" "$restore_sep.im4p"
            fi

            if [[ ! -s $restore_sep.im4p ]]; then
                error "Downloading SEP failed. Please run the script again"
            fi

            if ! cp -v "$restore_sep.im4p" "$restore_sep_check"; then
                error "An error occurred saving SEP. Please run the script again"
            fi
        fi
        restore_sep="$restore_sep.im4p"
    fi
}

restore_idevicerestore() {
    local ExtraArgs="-ewy --cache-path ."
    local idevicerestore2="$idevicerestore"

    mkdir -p shsh
    cp "$shsh_path" shsh/$device_ecid-$device_type-$device_target_vers.shsh
    if [[ $device_use_bb == 0 || $device_type == "$device_disable_bbupdate" ]]; then
        log "Device $device_type has no baseband/disabled baseband update"
    fi
    case $1 in
        special ) cp "$shsh_path" shsh/$device_ecid-$device_type-$device_base_vers.shsh;;
    esac
    if [[ $device_pwnrec != 1 ]] && [[ $target_vers_maj == 3 || $target_vers_maj == 4 ]] &&
       [[ $device_type == "iPad"* || $device_type == "iPhone3,"* && $device_target_powder == 1 || $device_type == "iPod4,1" && $device_target_powder == 1 ]]; then
        if [[ $device_type != "iPad2,"* ]]; then
            patch_ibss
            log "Sending iBSS..."
            $irecovery $(device_ecid_arg) -f pwnediBSS.dfu
            sleep 1
        fi
        log "Sending iBEC..."
        file_extract_from_archive "$ipsw_custom.ipsw" "Firmware/dfu/iBEC.${device_model}ap.RELEASE.dfu"
        $irecovery $(device_ecid_arg) -f "iBEC.${device_model}ap.RELEASE.dfu"
        device_find_mode Recovery
    fi
    if [[ $debug_mode == 1 ]]; then
        ExtraArgs+="d"
    fi
    if [[ -n $ipsw_nor_image ]]; then
        ExtraArgs+=" --nor-image $ipsw_nor_image"
    fi
    ExtraArgs+=" $(device_idevicerestore_pin_arg)"

    log "Running idevicerestore with command: $idevicerestore2 $ExtraArgs \"$ipsw_custom.ipsw\""
    $idevicerestore2 $ExtraArgs "$ipsw_custom.ipsw"
    opt=$?
    if [[ $1 == "first" ]]; then
        return $opt
    fi
    echo
    log "Restoring done! Read the message below if any error has occurred:"
    print "* For device activation, go to: Main Menu -> Attempt Activation"
    if [[ $platform == "macos" && $platform_arch == "arm64" && $device_proc != 1 ]]; then
        print "* Make sure that you are using a USB dock or hub to connect your device. Do not use USB dongles."
        echo
    fi
    if [[ $device_target_vers == "3.2"* && $device_target_powder != 1 ]]; then
        log "Note: Make sure to do the following below to fix the jailbreak."
        print "* To fix this, go to: Useful Utilities -> Disable/Enable Exploit -> Disable Exploit"
    fi
    print "* Please read the \"Troubleshooting\" wiki page in GitHub before opening any issue!"
    print "* Your problem may have already been addressed within the wiki page."
    print "* If opening an issue in GitHub, please provide a FULL log/output. Otherwise, your issue may be dismissed."
    print "* For device activation, go to: Main Menu -> Attempt Activation"
    if [[ $device_type == AppleTV* ]]; then
        echo
        print "* Unplug the USB cable to allow the Apple TV to boot."
        print "* If the device re-enters Recovery mode, unplug the USB cable and power cycle the device."
    fi
}

futurerestore_update() {
    local futurerestore2="../saved/futurerestore_$platform"
    [[ $platform == "linux" ]] && futurerestore2+="-$platform_arch"
    log "Checking for futurerestore updates..."
    local fr_latest="3ec9e964462580a11a1ddb4a46bf39dc39ff2c25"
    fr_branch="dev"
    local fr_current="$(cat ${futurerestore2}-${fr_branch}_version 2>/dev/null)"
    log "futurerestore $fr_branch branch will be used for this restore"
    if [[ $fr_latest != "$fr_current" ]]; then
        log "futurerestore update detected, downloading."
        rm -f ${futurerestore2}-${fr_branch}*
    fi
    if [[ ! -e ${futurerestore2}-${fr_branch} ]]; then
        local url="https://github.com/LukeZGD/futurerestore/releases/download/latest/"
        local file=
        if [[ $platform == "linux" && $platform_arch == "arm64" ]]; then
            file+="futurerestore_${fr_branch}_$platform-$(uname -m).zip"
            url+="$file"
            file_download "$url" "$file"
            file_extract "$file"
            mv bin/futurerestore ${futurerestore2}-${fr_branch}
        else
            file="futurerestore-"
            case $platform in
                "macos" ) file+="macOS-RELEASE-${fr_branch}.zip";;
                "linux" ) file+="Linux-x86_64-RELEASE-${fr_branch}.zip";;
            esac
            url+="$file"
            file_download "$url" "$file"
            file_extract "$file"
            tar -xJvf futurerestore*.xz
            mv futurerestore ${futurerestore2}-${fr_branch}
        fi
        chmod +x ${futurerestore2}-${fr_branch}
        [[ $platform == "macos" ]] && /usr/bin/xattr -cr ${futurerestore2}-${fr_branch}
        echo "$fr_latest" > ${futurerestore2}-${fr_branch}_version
    fi
}

restore_futurerestore() {
    local ExtraArr=()
    local futurerestore2="$futurerestore"
    local port=8888
    local opt

    if [[ $1 == "--use-pwndfu" ]]; then
        device_fw_key_check
        pushd ../saved >/dev/null
        rm -rf "wikiproxy"
        cp -R "firmware" "wikiproxy"
        export LIP_PROXY_URL="http://127.0.0.1:$port"
        log "Starting local server for firmware keys"
        "$dir/darkhttpd" . --port $port &
        httpserver_pid=$!
        log "httpserver PID: $httpserver_pid"
        popd >/dev/null
        log "Waiting for local server"
        until [[ $($curl $LIP_PROXY_URL 2>/dev/null) ]]; do
            sleep 1
        done
    fi

    restore_download_bbsep
    # baseband args
    if [[ $restore_baseband == 0 ]]; then
        ExtraArr+=("--no-baseband")
    else
        ExtraArr+=("-b" "$restore_baseband" "-p" "$restore_manifest")
    fi
    # sep args for 64bit
    if [[ -n $restore_sep ]]; then
        ExtraArr+=("-s" "$restore_sep" "-m" "$restore_manifest")
    fi

    if [[ $target_vers_maj == 10 ]] || (( device_proc <= device_proc_32bit )); then
        :
    else
        ExtraArr=("--latest-sep")
        case $device_name in
            iPhone* | *Cellular* | *China* ) ExtraArr+=("--latest-baseband");;
            * ) ExtraArr+=("--no-baseband");;
        esac
    fi

    if (( target_vers_maj < 16 )) && [[ $ipsw_ipx != 1 ]]; then
        ExtraArr+=("--no-rsep")
    fi
    if [[ $device_target_setnonce == 1 ]]; then
        ExtraArr+=("--set-nonce")
    elif [[ $ipsw_ipx == 1 ]]; then
        ExtraArr+=("--rdsk" "rdsk.im4p" "--rkrn" "kcache.im4p")
    fi

    # use futurerestore dev branch for a11 devices only
    if [[ $device_proc == 11 && $device_target_other == 1 ]]; then
        futurerestore_update
        futurerestore2=
        [[ $device_sudoloop == 1 ]] && futurerestore2="$sudo LD_LIBRARY_PATH=$LD_LIBRARY_PATH "
        futurerestore2+="../saved/futurerestore_$platform"
        [[ $platform == "linux" ]] && futurerestore2+="-$platform_arch"
        futurerestore2+="-${fr_branch}"
    fi

    # custom arg(s), either --use-pwndfu or --skip-blob, or both
    for arg in "$@"; do
        [[ -n "$arg" ]] && ExtraArr+=("$arg")
    done
    if [[ $debug_mode == 1 ]]; then
        ExtraArr+=("-d")
    fi
    ExtraArr+=("-t" "$shsh_path" "$ipsw_path.ipsw")
    ipsw_extract

    log "Running futurerestore with command: $futurerestore2 ${ExtraArr[*]}"
    $futurerestore2 "${ExtraArr[@]}"
    opt=$?
    log "Restoring done! Read the message below if any error has occurred:"
    print "* For device activation, go to: Main Menu -> Attempt Activation"
    if [[ $platform == "macos" && $platform_arch == "arm64" ]]; then
        print "* Make sure that you are using a USB dock or hub to connect your device. Do not use USB dongles."
        echo
    fi
    if [[ $opt != 0 ]] && (( device_proc <= device_proc_32bit )); then
        print "* If you are getting the error: \"could not retrieve device serial number\","
        print " -> Try restoring with the jailbreak option enabled"
    fi
    print "* Please read the \"Troubleshooting\" wiki page in GitHub before opening any issue!"
    print "* Your problem may have already been addressed within the wiki page."
    print "* If opening an issue in GitHub, please provide a FULL log/output. Otherwise, your issue may be dismissed."
    kill $httpserver_pid 2>/dev/null
}

restore_latest() {
    local idevicerestore2="$idevicerestore"
    local ExtraArgs="-e"

    # remove erase arg if update
    [[ $1 == "update" ]] && ExtraArgs=
    ExtraArgs+=" -y --cache-path ."

    if [[ $1 == "custom" ]]; then
        ExtraArgs+=" -c"
        ipsw_path="$ipsw_custom"
    else
        device_enter_mode Recovery
    fi
    if [[ $device_proc == 1 && $device_target_vers == "3.1.3" && $mode == "customipsw" ]]; then
        log "Sending iBSS..."
        file_extract_from_archive "$ipsw_custom.ipsw" "Firmware/dfu/iBSS.${device_model}ap.RELEASE.dfu"
        $irecovery $(device_ecid_arg) -f "iBSS.${device_model}ap.RELEASE.dfu"
        device_find_mode Recovery

    elif [[ $device_proc == 1 && $1 == "custom" ]]; then
        if [[ $device_mode == "WTF" && $target_vers_maj != 1 ]]; then
            log "Sending s5l8900xall..."
            if [[ $platform == "macos" ]]; then
                print "* If your device is unable to be detected in DFU mode, try switching to a USB-C to USB-A dongle instead of USB-C dock/hub. (for S5L8900 devices only)"
            fi
            file_extract_from_archive "$ipsw_custom.ipsw" "Firmware/dfu/WTF.s5l8900xall.RELEASE.dfu"
            $irecovery -f "WTF.s5l8900xall.RELEASE.dfu"
            device_find_mode DFU
        fi
    fi
    if [[ $debug_mode == 1 ]]; then
        ExtraArgs+=" -d"
    fi
    ExtraArgs+=" $(device_idevicerestore_pin_arg)"

    log "Running idevicerestore with command: $idevicerestore2 $ExtraArgs \"$ipsw_path.ipsw\""
    $idevicerestore2 $ExtraArgs "$ipsw_path.ipsw"
    local opt=$?
    if [[ $platform == "macos" && $platform_arch == "arm64" && $device_proc != 1 ]]; then
        print "* Make sure that you are using a USB dock or hub to connect your device. Do not use USB dongles."
        echo
    fi
    if [[ $2 == "first" ]]; then
        return $opt
    fi
    if [[ $1 == "custom" ]]; then
        log "Restoring done! Read the message below if any error has occurred:"
        print "* Please read the \"Troubleshooting\" wiki page in GitHub before opening any issue!"
        print "* Your problem may have already been addressed within the wiki page."
        print "* If opening an issue in GitHub, please provide a FULL log/output. Otherwise, your issue may be dismissed."
    fi
    print "* For device activation, go to: Main Menu -> Attempt Activation"
    if [[ $device_type == AppleTV* ]]; then
        echo
        print "* Unplug the USB cable to allow the Apple TV to boot."
        print "* If the device re-enters Recovery mode, unplug the USB cable and power cycle the device."
    fi
}

restore_prepare_pwnrec64() {
    local attempt=1
    local attempts_max=3
    if [[ $device_pwnrec == 1 ]]; then
        warn "Pwned recovery flag detected, skipping pwned recovery mode procedure. Proceed with caution"
        return
    fi

    device_enter_mode pwnDFU
    sleep 1
    while (( attempt <= attempts_max )); do
        log "Entering pwned recovery mode... (Attempt $attempt of $attempts_max)"
        log "Sending iBSS..."
        $irecovery $(device_ecid_arg) -f $iBSS.im4p
        sleep 1
        log "Sending iBEC..."
        $irecovery $(device_ecid_arg) -f $iBEC.im4p
        sleep 3
        device_find_mode Recovery 2
        if [[ $? == 0 ]]; then
            break
        fi
        print "* You may also try to unplug and replug your device"
        ((attempt++))
    done
    if (( device_proc >= 10 )); then
        log "irecovery -c go"
        $irecovery $(device_ecid_arg) -c "go"
        sleep 3
    fi

    if (( attempt > attempts_max )); then
        error "Failed to enter pwned recovery mode. You might have to force restart your device and start over entering pwnDFU mode again"
    fi
}

device_buttons() {
    local selection=("kDFU" "pwnDFU")
    if [[ $device_jailbrokenselected == 1 ]]; then
        device_enter_mode kDFU
        return
    elif [[ $device_mode == "Normal" && $device_type == "iPod4,1" ]] && (( device_vers_maj <= 5 )); then
        device_enter_mode pwnDFU
        return
    elif [[ $device_mode != "Normal" ]] || (( device_vers_maj <= 4 )); then
        device_enter_mode pwnDFU
        return
    fi
    input "pwnDFU/kDFU Mode Option"
    print "* This device needs to be in pwnDFU/kDFU mode before proceeding."
    if [[ $device_proc == 5 ]]; then
        print "* Selecting kDFU is recommended. Your device must be jailbroken and have OpenSSH installed for this option."
        print "* Selecting pwnDFU is only for those that have the option to use checkm8-a5 (needs Pi Pico)."
        warn "Selecting pwnDFU will require usage of checkm8-a5. For more info, go here: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/checkm8-a5"
    elif [[ $device_proc == 6 && $platform != "macos" ]] || [[ $platform_cpu == "AMD"* ]]; then
        print "* Selecting kDFU is recommended. Your device must be jailbroken and have OpenSSH installed for this option."
        print "* Selecting pwnDFU is only for those that do not want to/cannot jailbreak their device."
        [[ $device_proc == 6 && $device_type == iPad* ]] && warn "Selecting pwnDFU will use checkm8 which has lower success rates on Linux for A6X devices."
        if [[ $platform_cpu == "AMD"* ]]; then
            case $device_type in
                iPhone3,* | iPad1,1 | iPod4,1 ) :;;
                * ) warn "Selecting pwnDFU will use checkm8 which has low success rates on AMD desktop systems if you have one.";;
            esac
        fi
    else
        selection=("pwnDFU" "kDFU")
        print "* Selecting pwnDFU is recommended. Both your home and power buttons must be working properly for entering DFU mode."
        print "* Selecting kDFU is for those that prefer the jailbroken method instead (have OpenSSH installed)."
    fi
    input "Select your option:"
    local opt2
    select_option "${selection[@]}"
    opt2="${selection[$?]}"
    if [[ $opt2 == *"DFU" ]]; then
        device_enter_mode $opt2
    fi
}

device_buttons2() {
    local selection=("Jailbroken" "pwnDFU")
    if [[ $device_mode != "Normal" ]]; then
        device_enter_mode pwnDFU
        return
    elif [[ $device_jailbrokenselected == 1 ]]; then
        return
    fi
    input "Jailbroken/pwnDFU Mode Option"
    print "* This device needs to be jailbroken/in pwnDFU mode before proceeding."
    print "* Selecting Jailbroken is recommended. Your device must be jailbroken and have OpenSSH installed for this option."
    print "* Selecting pwnDFU is for those that prefer the ramdisk method instead."
    if [[ $device_proc == 5 ]]; then
        warn "Selecting pwnDFU will require usage of checkm8-a5."
        print "* For more info about checkm8-a5, go here: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/checkm8-a5"
    fi
    input "Select your option:"
    local opt2
    select_option "${selection[@]}"
    opt2="${selection[$?]}"
    case $opt2 in
        "Jailbroken" ) device_jailbrokenselected=1;;
        "pwnDFU"     ) device_enter_mode pwnDFU;;
    esac
}

restore_deviceprepare() {
    if [[ $device_type == "$device_disable_bbupdate" && $device_deadbb != 1 && $mode != "customipsw" ]]; then
        device_dump baseband
    fi
    if [[ $ipsw_actrec == 1 && $mode != "customipsw" ]]; then
        device_dump activation
    fi
    if [[ $mode == "custom-ipsw" ]]; then
        return
    fi
    case $device_proc in
        1 )
            if [[ $ipsw_jailbreak == 1 ]]; then
                device_enter_mode WTF
            fi
        ;;

        4 )
            if [[ -n $device_type_special ]]; then
                shsh_save version $device_latest_vers
                device_buttons
            elif [[ $device_target_tethered == 1 ]]; then
                shsh_save version $device_latest_vers
                device_enter_mode pwnDFU
            elif [[ $device_target_vers == "$device_latest_vers" ]]; then
                if [[ $ipsw_jailbreak == 1 || $ipsw_gasgauge_patch == 1 || $ipsw_nskip_latest == 1 ]]; then
                    shsh_save version $device_latest_vers
                    device_buttons
                fi
            elif [[ $device_target_vers == "4.1" ]]; then
                case $device_type in
                    iPhone2,1 | iPod[23],1 )
                        shsh_save version 4.1
                        if [[ $ipsw_jailbreak == 1 ]]; then
                            device_enter_mode pwnDFU
                        else
                            device_enter_mode DFU
                        fi
                    ;;
                    * ) device_enter_mode pwnDFU;;
                esac
            else
                if [[ $device_target_powder == 1 ]]; then
                    shsh_save version $device_latest_vers
                fi
                if [[ $device_type == "iPhone2,1" && $device_target_other != 1 ]]; then
                    device_enter_mode pwnDFU
                else
                    case $device_target_vers in
                        [34]* ) device_enter_mode pwnDFU;;
                        * ) device_buttons;;
                    esac
                fi
            fi
        ;;

        [56] )
            # 32-bit devices A5/A6
            if [[ $target_vers_maj == 10 && $device_target_tethered == 1 ]]; then
                return # do nothing, use kuroutadori
            elif [[ $device_target_tethered == 1 ]]; then
                shsh_save version $device_latest_vers
                device_enter_mode pwnDFU
                return
            elif [[ $device_target_powder == 1 ]] && ipsw_base_signed; then
                shsh_save version $device_base_vers
            elif [[ $device_target_other != 1 && $device_target_powder != 1 ]]; then
                shsh_save
            fi
            if [[ $device_target_vers == "$device_latest_vers" && $ipsw_jailbreak != 1 && $ipsw_gasgauge_patch != 1 ]]; then
                device_enter_mode Recovery
            else
                device_buttons
            fi
        ;;
    esac
    if [[ $device_type == AppleTV[23]* && $ipsw_jailbreak == 1 ]]; then
        shsh_save
        device_enter_mode pwnDFU
    fi
}

restore_prepare() {
    case $device_proc in
        1 )
            if [[ $ipsw_jailbreak != 1 ]]; then
                if [[ $target_vers_maj == 4 ]]; then
                    restore_latest
                    return
                fi
                device_enter_mode Recovery
                ipsw_custom="$ipsw_path"
            fi
            restore_latest custom
        ;;

        4 )
            if [[ -n $device_type_special ]]; then
                restore_idevicerestore special
            elif [[ $device_target_tethered == 1 || $device_target_other == 1 ]] ||
                 [[ $device_target_vers == "4.1" && $ipsw_jailbreak == 1 && $device_target_powder != 1 ]]; then
                restore_idevicerestore
            elif [[ $device_target_powder == 1 ]]; then
                case $target_vers_maj in
                    [34] )
                        shsh_save version $device_latest_vers
                        ipsw_personalize_apticket
                        device_enter_mode pwnDFU
                        restore_idevicerestore
                        rm -f $ipsw_nor_image
                        ipsw_nor_image=
                    ;;
                    * ) restore_idevicerestore;;
                esac
            elif [[ $device_target_vers == "4.1" ]]; then
                restore_latest
                if [[ $device_type == "iPhone2,1" ]]; then
                    log "Ignore the baseband error and do not disconnect your device yet"
                    device_find_mode Recovery 50
                    log "Attempting to exit recovery mode"
                    $irecovery $(device_ecid_arg) -n
                    log "Done. Your device should reboot now"
                fi
            elif [[ $device_target_vers == "$device_latest_vers" ]]; then
                if [[ $ipsw_jailbreak == 1 || $ipsw_gasgauge_patch == 1 || $ipsw_nskip_latest == 1 ]]; then
                    restore_idevicerestore
                else
                    restore_latest
                fi
            else
                if [[ $device_type == "iPhone2,1" && $device_newbr != 0 ]]; then
                    restore_latest custom first
                    local opt=$?
                    if [[ $opt == 0 ]]; then
                        print "* Proceed to install the alloc8 exploit for the device to boot:"
                        print " -> Go to: Useful Utilities -> Install alloc8 Exploit"
                    else
                        warn "The restore seems to have failed. Will not continue with alloc8 install."
                        print "* Do not attempt alloc8 install manually either. It will not work without a successful restore."
                        return
                    fi
                    log "Do not disconnect your device, not done yet"
                    device_find_mode DFU 50
                    device_alloc8
                else
                    restore_latest custom
                fi
            fi
        ;;

        [56] )
            # 32-bit devices A5/A6
            if [[ $device_target_vers == "$device_latest_vers" && $ipsw_gasgauge_patch != 1 && $ipsw_jailbreak != 1 ]]; then
                restore_latest
            elif [[ $ipsw_jailbreak == 1 || -e "$ipsw_custom.ipsw" ]]; then
                restore_idevicerestore
            elif [[ $target_vers_maj == 10 && $device_target_tethered == 1 ]]; then
                restore_kuroutadori
            else
                restore_futurerestore --use-pwndfu --no-ibss
            fi
        ;;

        7 )
            if [[ $device_target_other != 1 && $device_target_vers == "10.3.3" ]]; then
                shsh_save
            fi
            if [[ $restore_usepwndfu64 == 1 ]]; then
                restore_pwned64
            elif [[ $device_target_other != 1 && $device_target_vers == "10.3.3" ]]; then
                if [[ $device_type == "iPad4,4" || $device_type == "iPad4,5" ]]; then
                    iBSS=$iBSSb
                    iBEC=$iBECb
                fi
                restore_prepare_pwnrec64
                shsh_save apnonce
                restore_futurerestore --skip-ibec
            elif [[ $device_target_vers == "$device_latest_vers" ]]; then
                restore_latest
            else
                restore_notpwned64
            fi
        ;;
    esac
    if [[ $device_type == AppleTV[23]* && $ipsw_jailbreak == 1 ]]; then
        restore_idevicerestore
    elif (( device_proc > device_proc_checkm8 )); then
        restore_latest
    elif (( device_proc > 7 )); then
        if [[ $restore_usepwndfu64 == 1 ]]; then
            restore_pwned64
        elif [[ $device_target_vers == "$device_latest_vers" || $device_target_signed == 1 ]]; then
            restore_latest
        else
            restore_notpwned64
        fi
    fi
}

restore_kuroutadori() {
    local args=("-w" "--load-shsh" "$shsh_path")
    if [[ $device_target_tethered == 1 ]]; then
        args=("-o")
    fi
    args+=("-y" "$ipsw_path.ipsw")
    device_enter_mode DFU
    kuroutadori_litera1n -D
    device_pwnd="$($irecovery $(device_ecid_arg) -q | awk '/^PWND/ {print $2}')"
    if [[ $device_pwnd != "yolo" ]]; then
        device_pwnerror
    fi
    log "Running turdus_merula: $kuroutadori/turdus_merula ${args[*]}"
    $kuroutadori/turdus_merula "${args[@]}"
}

# Function to get iOS version from build number using firmwares.json
get_ios_version_from_build() {
    local build="$1"

    # Ensure firmwares.json exists
    if [[ ! -s ../saved/firmwares.json ]]; then
        log "Downloading firmwares.json for build lookup..."
        file_download https://api.ipsw.me/v2.1/firmwares.json/condensed firmwares.json
        mv firmwares.json ../saved
    fi

    # Use firmwares.json to find version
    local version=$(cat ../saved/firmwares.json | $jq -r --arg build "$build" '
        [.. | objects | select(.buildid == $build) | .version] |
        if length > 0 then .[0] else empty end' 2>/dev/null)

    if [[ -n "$version" && "$version" != "null" ]]; then
        echo "$version"
    else
        echo ""
    fi
}

restore_pwned64() {
    device_enter_mode pwnDFU
    if [[ ! -s ../saved/firmwares.json ]]; then
        file_download https://api.ipsw.me/v2.1/firmwares.json/condensed firmwares.json
        mv firmwares.json ../saved
    fi
    rm -f /tmp/firmwares.json
    cp ../saved/firmwares.json /tmp
    local opt
    if [[ $device_proc == 7 && $device_target_other != 1 && $device_target_vers == "10.3.3" ]]; then
        opt="--skip-ibec"
    elif [[ $restore_useskipblob == 1 ]]; then
        opt="--skip-blob"
    fi
    restore_futurerestore --use-pwndfu $opt
}

restore_notpwned64() {
    log "The generator for your SHSH blob is: $shsh_generator"
    print "* Before continuing, make sure to set the nonce generator of your device!"
    print "* For more details, go to: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/futurerestore"
    print "* Using \"Set Nonce Only\" in the Restore/Downgrade menu is also an option"
    pause
    if [[ $device_mode == "Normal" ]]; then
        device_enter_mode Recovery
    fi
    restore_futurerestore
}

ipsw_prepare() {
    case $device_proc in
        1 )
            if [[ $ipsw_jailbreak == 1 ]]; then
                ipsw_prepare_s5l8900
            elif [[ $device_target_vers == "$device_latest_vers" && ! -s "$ipsw_path.ipsw" ]]; then
                ipsw_path="../$ipsw_latest_path"
                ipsw_download "$ipsw_path"
            fi
        ;;

        4 )
            if [[ $device_type == "iPod4,1" || $device_type == "iPad1,1" ]] && [[ $target_vers_maj == 7 ]]; then
                ipsw_prepare_specialios7
            elif [[ -n $device_type_special ]]; then
                ipsw_prepare_sundanceinh2a
            elif [[ $device_target_tethered == 1 ]]; then
                ipsw_prepare_tethered
            elif [[ $device_target_other == 1 || $ipsw_gasgauge_patch == 1 ]] ||
                 [[ $device_target_vers == "$device_latest_vers" && $ipsw_jailbreak == 1 ]] ||
                 [[ $ipsw_nskip_latest == 1 ]]; then
                case $device_type in
                    iPhone2,1 ) ipsw_prepare_jailbreak;;
                    iPod2,1 ) ipsw_prepare_custom;;
                    * ) ipsw_prepare_32bit;;
                esac
            elif [[ $device_target_powder == 1 ]] && [[ $target_vers_maj == 3 || $target_vers_maj == 4 ]]; then
                case $device_target_vers in
                    4.3* ) ipsw_prepare_ios4powder;;
                    * ) ipsw_prepare_ios4single;;
                esac
            elif [[ $device_target_powder == 1 ]]; then
                ipsw_prepare_powder
            elif [[ $device_target_vers != "$device_latest_vers" ]]; then
                ipsw_prepare_custom
            fi
            if [[ $ipsw_isbeta == 1 || $device_target_vers == "3.2"* ]] ||
               [[ $ipsw_gasgauge_patch == 1 ]]; then
                ipsw_prepare_multipatch
            fi
        ;;

        [56] )
            # 32-bit devices A5/A6
            if [[ $target_vers_maj == 10 && $device_target_tethered == 1 ]]; then
                return # do nothing, use kuroutadori
            elif [[ $device_target_tethered == 1 ]]; then
                ipsw_prepare_tethered
            elif [[ $device_target_powder == 1 ]]; then
                case $device_target_vers in
                    4.3* ) ipsw_prepare_ios4powder;;
                    * ) ipsw_prepare_powder;;
                esac
            elif [[ $device_target_vers != "$device_latest_vers" || $ipsw_gasgauge_patch == 1 || $ipsw_jailbreak == 1 ]]; then
                ipsw_prepare_32bit
            fi
            if [[ $ipsw_fourthree == 1 ]]; then
                ipsw_prepare_fourthree_part2
            elif [[ $ipsw_isbeta == 1 || $ipsw_gasgauge_patch == 1 ]]; then
                ipsw_prepare_multipatch
            fi
        ;;

        [789] | 10 )
            if [[ $device_type == "iPhone10,3" || $device_type == "iPhone10,6" ]] && (( target_vers_maj <= 15 )); then
                # patch restored_external for iPhone X downgrades to 14.3-15.x
                ipsw_ipx=1
                ipsw_prepare_ipx
            else
                ipsw_ipx=
            fi
            restore_usepwndfu64_option
            if [[ $device_target_other != 1 && $device_target_vers == "10.3.3" && $restore_usepwndfu64 != 1 ]]; then
                ipsw_prepare_1033
            fi
        ;;
    esac
    if [[ $device_type == AppleTV[23]* ]] && [[ $device_target_vers == "8.4.4" || $device_target_vers == "6.1.4" ]]; then
        ipsw_prepare_32bit
    fi
    ipsw_marker_add
}

restore_usepwndfu64_option() {
    if [[ $device_target_vers == "$device_latest_vers" ]]; then
        return
    elif [[ $restore_usepwndfu64 == 1 ]]; then
        log "use-pwndfu flag detected, Pwned Restore Option enabled."
        restore_usepwndfu64=1
        return
    elif [[ $restore_useskipblob == 1 ]]; then
        log "skip-blob flag detected, Pwned Restore Option enabled."
        restore_usepwndfu64=1
        return
    elif [[ $device_mode == "DFU" && $device_target_other == 1 ]]; then
        log "Device is in DFU mode, Pwned Restore Option enabled."
        print "* If you want to disable Pwned Restore Option, place the device in Normal/Recovery mode"
        restore_usepwndfu64=1
        return
    elif [[ $device_target_setnonce == 1 ]]; then
        log "Set Nonce Only mode detected, Pwned Restore Option enabled."
        restore_usepwndfu64=1
        return
    fi
    local opt
    input "Pwned Restore Option"
    print "* When this option is enabled, use-pwndfu will be enabled for restoring."
    if [[ $device_target_other == 1 ]]; then
        print "* When disabled, user must set the device generator manually before the restore."
    fi
    if [[ $device_proc == 7 && $device_target_vers == "10.3.3" && $device_target_other != 1 ]] ||
       [[ $device_proc == 7 && $platform == "linux" ]]; then
        if [[ $device_target_vers == "10.3.3" && $device_target_other != 1 ]]; then
            print "* It is recommended to disable this option for A7 10.3.3 restores."
        fi
        print "* This option is disabled by default (N). Select this option if unsure."
        select_yesno "Enable this option?" 0
        if [[ $? != 0 ]]; then
            log "Pwned restore option enabled by user."
            restore_usepwndfu64=1
        else
            log "Pwned restore option disabled."
        fi
    else
        print "* This option is enabled by default (Y). Select this option if unsure."
        select_yesno "Enable this option?" 1
        if [[ $? != 1 ]]; then
            log "Pwned restore option disabled by user."
        else
            log "Pwned restore option enabled."
            restore_usepwndfu64=1
        fi
    fi
}

ipsw_get_ramdisk_identity() {
    local install_type="$1"
    local build_manifest="$2"
    local identity_class identity_variant

    if [[ "$install_type" != "Erase" && "$install_type" != "Upgrade" ]]; then
        warn "Install type must be Erase or Upgrade."
        return 1
    fi

    local identity=0

    while true; do
        identity_class=$($PlistBuddy -c "Print BuildIdentities:${identity}:Info:DeviceClass" "$build_manifest" | tr -d '"') || break
        identity_variant=$($PlistBuddy -c "Print BuildIdentities:${identity}:Info:Variant" "$build_manifest" | tr -d '"') || break

        if [[ "$identity_class" == "${device_model}ap" ]] &&
        [[ "$identity_variant" =~ ^(Customer|Developer)\ ${install_type}\ Install ]]; then
            log "Found matching BuildIdentity: $identity"
            break
        fi

        identity=$((identity + 1))
    done

    if [[ "$identity_class" != "${device_model}ap" ]] ||
       [[ ! "$identity_variant" =~ ^(Customer|Developer)\ ${install_type}\ Install ]]; then
        warn "No matching BuildIdentity found."
        return 1
    fi

    target_identity=$identity
}

ipsw_prepare_ipx() {
    restore_usepwndfu64=1
    log "Extracting BuildManifest.plist from IPSW"
    file_extract_from_archive "$ipsw_path.ipsw" BuildManifest.plist
    ipsw_get_ramdisk_identity Erase BuildManifest.plist
    log "Get paths"
    local kernelcache=$($PlistBuddy -c "Print BuildIdentities:$target_identity:Manifest:KernelCache:Info:Path" BuildManifest.plist | tr -d '"')
    local restoreramdisk=$($PlistBuddy -c "Print BuildIdentities:$target_identity:Manifest:RestoreRamDisk:Info:Path" BuildManifest.plist | tr -d '"')
    log "KernelCache: $kernelcache"
    log "RestoreRamDisk: $restoreramdisk"

    # patch kernelcache amfi (required when using custom ramdisk)
    log "Extracting KernelCache from IPSW"
    file_extract_from_archive "$ipsw_path.ipsw" $kernelcache
    log "Processing KernelCache"
    "$dir/img4" -i $kernelcache -o kcache.raw
    log "Patching KernelCache"
    "$dir/KPlooshFinder" kcache.raw kcache.patched
    "$dir/kerneldiff" kcache.raw kcache.patched kcache.bpatch
    log "Repacking KernelCache"
    "$dir/img4" -i $kernelcache -o kcache.im4p -T rkrn -P kcache.bpatch -J

    log "Extracting RestoreRamDisk from IPSW"
    file_extract_from_archive "$ipsw_path.ipsw" $restoreramdisk

    # patch restored_external for iPhone X downgrades to 14.3-15.x
    log "Processing RestoreRamDisk"
    "$dir/img4" -i $restoreramdisk -o ramdisk.raw
    log "Extracting restored_external"
    "$dir/hfsplus" ramdisk.raw extract usr/local/bin/restored_external restored_external
    log "Patching restored_external"
    mv restored_external restored_external.orig
    "$dir/ipx_restored_patcher" restored_external.orig restored_external
    "$dir/ldid" -e restored_external.orig > ent.xml
    "$dir/ldid" -Sent.xml restored_external
    if [[ ! -s restored_external ]]; then
        error "Failed to patch restored_external (???) Please run the script again."
    fi
    log "Replacing restored_external"
    "$dir/hfsplus" ramdisk.raw rm usr/local/bin/restored_external
    "$dir/hfsplus" ramdisk.raw add restored_external usr/local/bin/restored_external
    "$dir/hfsplus" ramdisk.raw chmod 755 usr/local/bin/restored_external
    log "Repacking RestoreRamDisk"
    "$dir/img4" -i ramdisk.raw -o rdsk.im4p -T rdsk -A
}

menu_remove4() {
    local menu_items
    local selected
    local back

    while [[ -z "$mode" && -z "$back" ]]; do
        menu_items=("Disable Exploit" "Enable Exploit" "Go Back")
        menu_print_info
        print " > Main Menu > Useful Utilities > Disable/Enable Exploit"
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "Disable Exploit" ) rec=0;;
            "Enable Exploit" ) rec=2;;
        esac
        case $selected in
            "Go Back" ) back=1;;
            * ) mode="remove4";;
        esac
    done
}

device_send_rdtar() {
    log "Sending and extracting $1"
    if [[ $2 == "gz" ]]; then
        cp $jelbrek/$1.gz .
        gzip -d $1.gz
        cat $1 | $ssh -p $ssh_port root@127.0.0.1 "tar -xvf - -C /mnt1"
        return
    fi
    cat $jelbrek/$1 | $ssh -p $ssh_port root@127.0.0.1 "tar -xvf - -C /mnt1"
}

device_ramdisk64() {
    local sshtar="../saved/ssh64.tar"
    local sshtar_download="https://raw.githubusercontent.com/LukeZGD/sshtars/eed9dcb6aa7562c185eb8b3b66c6035c0b026d47/ssh.tar.gz"
    local sshtar_hash="61975423c096d5f21fd9f8a48042fffd3828708b"
    local comps=("iBSS" "iBEC" "DeviceTree" "Kernelcache" "RestoreRamdisk")
    local name
    local iv
    local key
    local path
    local url
    local decrypt
    local opt

    local build_id="16A366"
    if (( device_proc >= 9 )) || [[ $device_type == "iPad5,"* ]]; then
        build_id="18C66"
    fi
    if [[ -n $device_rd_build ]]; then
        build_id="$device_rd_build"
    fi
    case $build_id in
        22* ) error "iOS 18 is not supported. Try booting an iOS 17 ramdisk instead?";;
        2[10]* )
            sshtar="../saved/ssh64_upstream.tar"
            sshtar_download="https://raw.githubusercontent.com/verygenericname/sshtars/6c05c8a74095c63e1d130ecbf309d77efa6d17d5/ssh.tar.gz"
            sshtar_hash="b4a47daa18e5a391ff704da8424010a27445d1a6"
        ;;
        1[6789]* | 15[EFG]* ) :;;
        * ) error "SSH ramdisk version not supported. Minimum version is 11.3";;
    esac

    if [[ $device_ramdisk_ios8 == 1 ]]; then
        build_id="12B410"
        if [[ $device_type == "iPhone"* ]]; then
            build_id="12B411"
        elif [[ $device_type == "iPod7,1" ]]; then
            build_id="12H321"
        fi
        sshtar="../saved/iram.tar"
        if [[ ! -e $sshtar ]]; then
            log "Downloading iram.tar from iarchive.app..."
            file_download "https://github.com/LukeZGD/Legacy-iOS-Kit/files/14952123/iram.zip" iram.zip
            file_extract iram.zip
            mv iram.tar $sshtar
        fi
        cp $sshtar ssh.tar
    else
        comps+=("Trustcache")
        if [[ $($sha1sum $sshtar.gz 2>/dev/null | awk '{print $1}') != "$sshtar_hash" ]]; then
            rm -f $sshtar $sshtar.gz
        fi
        if [[ ! -e $sshtar.gz ]]; then
            log "Downloading ssh.tar from SSHRD_Script..."
            file_download "$sshtar_download" ssh.tar.gz
            mv ssh.tar.gz $sshtar.gz
        fi
        cp $sshtar.gz ssh.tar.gz
        gzip -d ssh.tar.gz
    fi

    local ramdisk_path="../saved/$device_type/ramdisk_$build_id"
    device_target_build="$build_id"
    device_fw_key_check
    ipsw_get_url $build_id
    mkdir -p $ramdisk_path
    rm -f $ramdisk_path/*.img4 $ramdisk_path/iBEC.im4p $ramdisk_path/iBSS.im4p

    if [[ -s $ramdisk_path/BuildManifest.plist ]]; then
        cp $ramdisk_path/BuildManifest.plist .
    else
        download_with_pzb "$ipsw_url" BuildManifest.plist
        cp BuildManifest.plist $ramdisk_path/
    fi
    ipsw_get_ramdisk_identity Erase BuildManifest.plist
    local ramdisk_name="$($PlistBuddy -c "Print BuildIdentities:$target_identity:Manifest:RestoreRamDisk:Info:Path" BuildManifest.plist | tr -d '"')"
    log "Ramdisk name: $ramdisk_name"
    device_target_vers="$($PlistBuddy -c "Print ProductVersion" BuildManifest.plist | tr -d '"')"
    target_vers_maj=$(echo "$device_target_vers" | cut -d. -f1)
    target_vers_min=$(echo "$device_target_vers" | cut -d. -f2)

    for getcomp in "${comps[@]}"; do
        name=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "'$getcomp'") | .filename')
        iv=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "'$getcomp'") | .iv')
        key=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "'$getcomp'") | .key')
        if [[ $getcomp == "iB"* ]] && { [[ $device_type == "iPhone8,"* || $device_type == "iPad6,1"* ]]; }; then
            name=$(echo $device_fw_key | $jq -j '.keys[] | select(.image | startswith("'$getcomp'")) | select(.filename | startswith("'$getcomp'.'$device_model'.")) | .filename')
            iv=$(echo $device_fw_key | $jq -j '.keys[] | select(.image | startswith("'$getcomp'")) | select(.filename | startswith("'$getcomp'.'$device_model'.")) | .iv')
            key=$(echo $device_fw_key | $jq -j '.keys[] | select(.image | startswith ("'$getcomp'")) | select(.filename | startswith("'$getcomp'.'$device_model'.")) | .key')
        fi
        case $getcomp in
            "iBSS" | "iBEC" ) path="Firmware/dfu/";;
            "DeviceTree" ) path="Firmware/all_flash/";;
            "Trustcache" ) path="Firmware/";;
            * ) path="";;
        esac
        if [[ $device_ramdisk_ios8 == 1 && $getcomp == "DeviceTree" ]]; then
            path="$all_flash/"
        fi
        if [[ -z $name ]]; then
            local hwmodel
            ipsw_hwmodel_set
            hwmodel="$ipsw_hwmodel"
            case $getcomp in
                "iBSS" | "iBEC"  ) name="$getcomp.$hwmodel.RELEASE.im4p";;
                "DeviceTree"     ) name="$getcomp.${device_model}ap.im4p";;
                "Kernelcache"    ) name="kernelcache.release.$hwmodel";;
                "Trustcache"     ) name="$ramdisk_name.trustcache";;
                "RestoreRamdisk" ) name="$ramdisk_name";;
            esac
            if [[ $device_type == "iPhone8,1" || $device_type == "iPhone8,2" ]] && [[ $getcomp == "Kernelcache" ]]; then
                name="kernelcache.release.${device_model:0:3}"
            fi
        fi

        log "$getcomp"
        if [[ -s $ramdisk_path/$name ]]; then
            cp $ramdisk_path/$name .
        else
            download_with_pzb "$ipsw_url" "${path}$name" "$name"
            cp $name $ramdisk_path/
        fi
        mv $name $getcomp.orig
        local reco="-i $getcomp.orig -o $getcomp.img4 -M ../resources/sshrd/IM4M$device_proc -T "
        case $getcomp in
            "iBSS" | "iBEC" )
                reco+="$(echo $getcomp | tr '[:upper:]' '[:lower:]') -A"
                "$dir/img4" -i $getcomp.orig -o $getcomp.dec -k ${iv}${key}
                mv $getcomp.orig $getcomp.orig0
                if [[ $device_ramdisk_ios8 == 1 ]]; then
                    $bspatch $getcomp.dec $getcomp.orig ../resources/sshrd/ios8/$name.patch
                elif [[ $getcomp == "iBEC" ]]; then
                    local bootargs="rd=md0 debug=0x2014e -v wdt=-1"
                    if (( device_proc <= 8 )); then
                        bootargs+=" nand-enable-reformat=1 -restore"
                    fi
                    "$dir/iBoot64Patcher" $getcomp.dec $getcomp.orig -b "$bootargs"
                else
                    "$dir/iBoot64Patcher" $getcomp.dec $getcomp.orig
                fi
            ;;
            "Kernelcache" )
                reco+="rkrn"
                if [[ $device_ramdisk_ios8 == 1 ]]; then
                    mv $getcomp.orig $getcomp.orig0
                    "$dir/img4" -i $getcomp.orig0 -o $getcomp.orig -k ${iv}${key} -D
                else
                    "$dir/img4" -i $getcomp.orig -o $getcomp.raw
                    "$dir/KPlooshFinder" $getcomp.raw $getcomp.patched
                    "$dir/kerneldiff" $getcomp.raw $getcomp.patched $name.bpatch
                    reco+=" -P $name.bpatch"
                    if (( device_proc >= 10 )) || { [[ $platform == "linux" ]] && (( target_vers_maj >= 14 )); }; then
                        reco+=" -J"
                    fi
                fi
            ;;
            "DeviceTree" )
                reco+="rdtr"
                if [[ $device_ramdisk_ios8 == 1 ]]; then
                    reco+=" -A"
                    mv $getcomp.orig $getcomp.orig0
                    "$dir/img4" -i $getcomp.orig0 -o $getcomp.orig -k ${iv}${key}
                fi
            ;;
            "Trustcache" ) reco+="rtsc";;
            "RestoreRamdisk" )
                reco+="rdsk -A"
                local grow=140000000
                local tool="$dir/hfsplus"
                mv $getcomp.orig $getcomp.orig0
                if [[ $device_ramdisk_ios8 == 1 ]]; then
                    "$dir/img4" -i $getcomp.orig0 -o $getcomp.orig -k ${iv}${key}
                    grow=50000000
                else
                    "$dir/img4" -i $getcomp.orig0 -o $getcomp.orig
                fi
                if (( target_vers_maj > 16 )) || (( target_vers_maj == 16 && target_vers_min >= 1 )); then
                    tool="$dir/apfs-tool"
                fi
                log "Tool: $tool"
                local go=1
                until [[ $go == 0 ]]; do
                    log "Grow value: $grow"
                    cp -v $getcomp.orig temprd
                    $tool temprd grow $grow
                    log "Attempting to untar"
                    $tool temprd untar ssh.tar
                    go=$?
                    if [[ $go != 0 ]]; then
                        log "Failed. Adding 10000000 to grow value"
                        grow=$((grow + 10000000))
                    fi
                done
                log "Success"
                mv -v temprd $getcomp.orig
                $tool $getcomp.orig untar ../resources/sshrd/sbplist.tar
            ;;
        esac
        "$dir/img4" $reco
    done

    mv iBSS.img4 iBSS.im4p
    mv iBEC.img4 iBEC.im4p
    iBSS="iBSS"
    iBEC="iBEC"

    if [[ $device_argmode == "none" ]]; then
        mkdir -p $ramdisk_path/saved
        cp *.img4 iBEC.im4p iBSS.im4p $ramdisk_path/saved/
        log "Done creating SSH ramdisk files: saved/$device_type/ramdisk_$build_id/saved"
        return
    fi
    restore_prepare_pwnrec64

    log "Booting, please wait..."
    $irecovery $(device_ecid_arg) -f RestoreRamdisk.img4
    $irecovery $(device_ecid_arg) -c ramdisk
    $irecovery $(device_ecid_arg) -f DeviceTree.img4
    $irecovery $(device_ecid_arg) -c devicetree
    if [[ $device_ramdisk_ios8 != 1 ]]; then
        $irecovery $(device_ecid_arg) -f Trustcache.img4
        $irecovery $(device_ecid_arg) -c firmware
    fi
    $irecovery $(device_ecid_arg) -f Kernelcache.img4
    $irecovery $(device_ecid_arg) -c bootx
    sleep 6

    if [[ $device_ramdisk_ios8 == 1 ]]; then
        device_iproxy no-logging 44
        print "* Booted SSH ramdisk is based on: https://ios7.iarchive.app/downgrade/making-ramdisk.html"
    else
        device_iproxy no-logging
        print "* Booted SSH ramdisk is based on: https://github.com/verygenericname/SSHRD_Script"
    fi
    device_sshpass alpine

    local found
    log "Waiting for device..."
    print "* You may need to unplug and replug your device."
    while [[ $found != 1 ]]; do
        found=$($ssh -p $ssh_port root@127.0.0.1 "echo 1")
        sleep 2
    done

    case $1 in
        "getversion" ) device_datetime_cmd;;
    esac

    echo
    print "* Mount filesystems with this command (for iOS 11.3 and newer):"
    print "    mount_filesystems"
    print "* Mount root filesystem with this command (for iOS 10.3.x/11.x):"
    print "    mount_apfs /dev/disk0s1s1 /mnt1"
    print "* Mount root filesystem with this command (for iOS 10.2.1 and older):"
    print "    mount_hfs /dev/disk0s1s1 /mnt1"
    warn "Mounting and/or modifying data partition (/mnt2) might not work for 64-bit iOS"
    warn "Mount filesystems at your own risk: there is a chance of bootlooping! Especially on versions older than iOS 11.3."
    print "* For more details, go to: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/SSH-Ramdisk"

    menu_ramdisk $build_id
}

device_jailbreak_atv() {
    local vers
    local build
    local untether
    device_ramdisk_iosvers
    vers=$device_vers
    build=$device_build
    log "$device_type is on iOS $vers-$build"

    if [[ -n $($ssh -p $ssh_port root@127.0.0.1 "ls /mnt1/bin/bash 2>/dev/null") ]]; then
        log "Mounting data partition"
        $ssh -t -p $ssh_port root@127.0.0.1 "mount.sh pv"
        warn "Your device seems to be already jailbroken. Cannot continue jailbreaking."
        if [[ $ipsw_openssh == 1 ]]; then
            log "Will try installing OpenSSH anyway..."
            device_send_rdtar sshdeb.tar
            device_send_rdtar openssh.tar gz
            device_send_rdtar openssl.tar gz
        fi
        log "Rebooting"
        $ssh -p "$ssh_port" root@127.0.0.1 "reboot_bak"
        return
    fi

    case $build in
        12H1006 ) untether="atv-etason.tar";;
        10B809  ) untether="atv-p0sixspwn.tar";;
        '' )
            warn "Something wrong happened. Failed to get iOS version."
            $ssh -p $ssh_port root@127.0.0.1 "reboot_bak"
        ;;
    esac

    # untether var must be set by now
    if [[ -z $untether ]]; then
        warn "iOS $vers is not supported for jailbreaking with SSHRD."
        $ssh -p $ssh_port root@127.0.0.1 "reboot_bak"
        return
    fi
    log "Nice, iOS $vers is compatible."

    log "Mounting data partition"
    $ssh -t -p $ssh_port root@127.0.0.1 "mount.sh pv"

    # do stuff
    case $vers in
        8.* ) device_send_rdtar fstab8.tar;;
        6.* ) device_send_rdtar fstab_rw.tar;;
    esac

    log "Extracting $untether"
    $ssh -p $ssh_port root@127.0.0.1 "tar -xvf /mnt1/$untether -C /mnt1; rm /mnt1/$untether"

    cp $atv/atv-bootstrap.tar $jelbrek/
    device_send_rdtar atv-bootstrap.tar
    rm $jelbrek/atv-bootstrap.tar

    # extras extraction
    if [[ $ipsw_openssh == 1 ]]; then
        device_send_rdtar sshdeb.tar
        device_send_rdtar openssh.tar gz
        device_send_rdtar openssl.tar gz
    fi

    log "Rebooting"
    $ssh -p $ssh_port root@127.0.0.1 "reboot_bak"

    log "Cool, done and jailbroken (hopefully)"
}

device_ramdisk() {
    local comps=("iBSS" "iBEC" "DeviceTree" "Kernelcache")
    local name
    local iv
    local key
    local path
    local url
    local decrypt
    local ramdisk_path
    local version
    local build_id
    local mode="$1"
    local rec=2
    local bundle="../resources/firmware/FirmwareBundles/Down_"

    if [[ $1 == "setnvram" ]]; then
        rec=$2
    fi
    if [[ $1 != "justboot" ]]; then
        comps+=("RestoreRamdisk")
    fi
    case $device_type in
        iPhone1,[12] | iPod1,1 ) device_target_build="7E18"; device_target_vers="3.1.3";;
        iPod2,1 ) device_target_build="8C148"; device_target_vers="4.2.1";;
        iPod3,1 | iPad1,1 ) device_target_build="9B206";;
        iPhone2,1 | iPod4,1 ) device_target_build="10B500";;
        iPhone5,[34] ) device_target_build="11D257";;
        AppleTV[23],* ) device_target_build="10B809";;
        * ) device_target_build="10B329";;
    esac
    if [[ -n $device_rd_build ]]; then
        device_target_build=$device_rd_build
        device_rd_build=
    fi
    local rd_vers="$device_vers"
    [[ $1 == "jailbreak" && -n $device_jailbreak_vers ]] && rd_vers="$device_jailbreak_vers"
    if [[ $1 == "jailbreak" && $rd_vers == "10.3."[34] ]] && (( device_proc <= device_proc_32bit )); then
        # procyon runs chrooted into the system, so the ramdisk kernel has to match its iOS 10 userland
        device_target_build="14G60"
        [[ $rd_vers == "10.3.4" ]] && device_target_build="14G61"
        device_target_vers="$rd_vers"
        log "Device is on iOS $rd_vers, using $rd_vers ($device_target_build) ramdisk"
    elif (( device_vers_maj >= 9 || ${rd_vers%%.*} >= 9 )); then
        log "Device is on iOS 9+, using 9.3.5 (13G36) ramdisk"
        device_target_build="13G36"
    fi
    version=$device_target_vers
    build_id=$device_target_build
    bundle+="${device_type}_${version}_${build_id}.bundle"
    if [[ -z $ipsw_justboot_path ]]; then
        local ipsw_path=$(ls ../${device_type}*${build_id}_Restore.ipsw 2>/dev/null)
        if [[ -s "$ipsw_path" ]]; then
            ipsw_justboot_path="${ipsw_path%%.ipsw*}"
        else
            local build_id2="$(echo "$build_id" | tr '[:upper:]' '[:lower:]')"
            ipsw_path=$(ls ../${device_type_lower}*${build_id2}_restore.ipsw 2>/dev/null)
            [[ -s "$ipsw_path" ]] && ipsw_justboot_path="${ipsw_path%%.ipsw*}"
        fi
        [[ -n $ipsw_justboot_path ]] && log "Found IPSW to use: $ipsw_justboot_path.ipsw"
    fi

    device_fw_key_check
    ipsw_get_url $build_id $device_type $version
    ramdisk_path="../saved/$device_type/ramdisk_$build_id"
    mkdir -p $ramdisk_path
    rm -f $ramdisk_path/*.dec $ramdisk_path/iBEC $ramdisk_path/iBSS $ramdisk_path/Ramdisk.dmg

    for getcomp in "${comps[@]}"; do
        name=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "'$getcomp'") | .filename')
        iv=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "'$getcomp'") | .iv')
        key=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "'$getcomp'") | .key')
        case $getcomp in
            "iBSS" | "iBEC" ) path="Firmware/dfu/";;
            "DeviceTree" )
                path="Firmware/all_flash/"
                case $build_id in
                    14[EFG]* ) :;;
                    * ) path="$all_flash/";;
                esac
            ;;
            * ) path="";;
        esac
        if [[ -z $name ]]; then
            local hwmodel="$device_model"
            case $build_id in
                14[EFG]* )
                    case $device_type in
                        iPhone5,[12] ) hwmodel="iphone5";;
                        iPhone5,[34] ) hwmodel="iphone5b";;
                        iPad3,[456]  ) hwmodel="ipad3b";;
                    esac
                ;;
                [789]* | 10* | 11* ) hwmodel+="ap";;
            esac
            case $getcomp in
                "iBSS" | "iBEC" ) name="$getcomp.$hwmodel.RELEASE.dfu";;
                "DeviceTree"    ) name="$getcomp.${device_model}ap.img3";;
                "Kernelcache"   ) name="kernelcache.release.$hwmodel";;
            esac
        fi
        [[ $name == *".dmg" ]] && name="${name%%.dmg*}.dmg"

        log "$getcomp"
        if [[ -n $ipsw_justboot_path ]]; then
            file_extract_from_archive "$ipsw_justboot_path.ipsw" "${path}$name"
        elif [[ -s $ramdisk_path/$name ]]; then
            cp $ramdisk_path/$name .
        else
            download_with_pzb "$ipsw_url" "${path}$name" "$name"
        fi
        if [[ ! -s $name ]]; then
            error "Failed to get $name. Please run the script again."
        fi
        if [[ ! -s $ramdisk_path/$name ]]; then
            cp $name $ramdisk_path/
        fi
        mv $name $getcomp.orig
        if [[ $getcomp == "Kernelcache" || $getcomp == "iBSS" ]] && [[ $device_proc == 1 || $device_type == "iPod2,1" ]]; then
            decrypt="$(img3_decrypt_args $getcomp.orig $iv $key)"
            [[ $getcomp == "Kernelcache" ]] && decrypt+=" -x"
            "$dir/reimagine" $getcomp.orig $getcomp.dec $decrypt -r
        elif [[ $build_id == "14"* ]]; then
            cp $getcomp.orig $getcomp.dec
        else
            "$dir/reimagine" $getcomp.orig $getcomp.dec $(img3_decrypt_args $getcomp.orig $iv $key)
        fi
    done

    if [[ $1 != "justboot" ]]; then
        log "Patch RestoreRamdisk"
        "$dir/reimagine" RestoreRamdisk.dec Ramdisk.raw -r
        # ios 10 ramdisks are already ~32 MB, leave room for ssh.tar and the jailbreak files
        local rd_size=$(( $(wc -c < Ramdisk.raw) + 12000000 ))
        (( rd_size < 32000000 )) && rd_size=32000000
        hfs_grow Ramdisk.raw $rd_size
        "$dir/hfsplus" Ramdisk.raw untar ../resources/sshrd/sbplist.tar
    fi

    if [[ $device_proc == 1 || $device_type == "iPod2,1" ]]; then
        cp ../resources/sshrd/ssh_old.tar.gz .
        gzip -d ssh_old.tar.gz
        "$dir/hfsplus" Ramdisk.raw untar ssh_old.tar
        "$dir/reimagine" Ramdisk.raw Ramdisk.dmg -t RestoreRamdisk.dec
        log "Patch iBSS"
        $bspatch iBSS.dec iBSS.patched $bundle/iBSS.${device_model}ap.RELEASE.patch
        "$dir/reimagine" iBSS.patched iBSS -t iBSS.orig
        log "Patch Kernelcache"
        mv Kernelcache.dec Kernelcache0.dec
        $bspatch Kernelcache0.dec Kernelcache.patched $bundle/kernelcache.release.patch
        img3_kernel_repack Kernelcache.patched Kernelcache.dec Kernelcache.orig
        rm DeviceTree.dec
        mv DeviceTree.orig DeviceTree.dec
    else
        if [[ $1 != "justboot" ]]; then
            cp ../resources/sshrd/ssh.tar.gz .
            gzip -d ssh.tar.gz
            "$dir/hfsplus" Ramdisk.raw untar ssh.tar
            if [[ $1 == "jailbreak" && $device_vers_maj == 8 ]]; then
                "$dir/hfsplus" Ramdisk.raw untar $jelbrek/daibutsu/bin.tar
            fi
            "$dir/hfsplus" Ramdisk.raw mv sbin/reboot sbin/reboot_bak
            "$dir/hfsplus" Ramdisk.raw mv sbin/halt sbin/halt_bak
            case $build_id in
                 1[234]* )
                    echo '#!/bin/bash' > restored_external
                    echo "/sbin/sshd; exec /usr/local/bin/restored_external_o" >> restored_external
                    "$dir/hfsplus" Ramdisk.raw mv usr/local/bin/restored_external usr/local/bin/restored_external_o
                    "$dir/hfsplus" Ramdisk.raw add restored_external usr/local/bin/restored_external
                    "$dir/hfsplus" Ramdisk.raw chmod 755 usr/local/bin/restored_external
                    "$dir/hfsplus" Ramdisk.raw chown 0:0 usr/local/bin/restored_external
                ;;
            esac
            "$dir/reimagine" Ramdisk.raw Ramdisk.dmg -t RestoreRamdisk.dec
        fi
        if [[ $1 != "justboot" ]]; then
            local kflags=(-a)
            [[ $build_id == "14"* ]] && kflags+=(-j)
            log "Patch Kernelcache (${kflags[*]})"
            rm -f kernel.dec kernel.patched
            "$dir/reimagine" Kernelcache.orig kernel.dec $(img3_decrypt_args Kernelcache.orig $(ipsw_powder_fw_key Kernelcache iv) $(ipsw_powder_fw_key Kernelcache key)) -x -r
            "$dir/Kernel64Patcher" kernel.dec kernel.patched "${kflags[@]}"
            if [[ -s kernel.patched ]]; then
                img3_kernel_repack kernel.patched Kernelcache.dec Kernelcache.orig
            else
                warn "Failed to patch the ramdisk kernelcache (${kflags[*]}), using it unpatched."
            fi
            rm -f kernel.dec kernel.patched
        fi
        log "Patch iBSS"
        "$dir/reimagine" iBSS.dec iBSS.raw -r
        if [[ $build_id == "7"* || $build_id == "8"* ]] && [[ $device_type != "iPad"* ]]; then
            "$dir/kairos" iBSS.raw iBSS.patched --rsa --debug -b "$device_bootargs"
        else
            "$dir/kairos" iBSS.raw iBSS.patched --rsa
            log "Patch iBEC"
            "$dir/reimagine" iBEC.dec iBEC.raw -r
            if [[ $1 == "justboot" ]]; then
                "$dir/kairos" iBEC.raw iBEC.patched --rsa -b "$device_bootargs"
            else
                "$dir/kairos" iBEC.raw iBEC.patched --rsa --debug -b "rd=md0 serial=3 amfi=0xff amfi_get_out_of_my_way=1 cs_enforcement_disable=1 pio-error=0"
            fi
            "$dir/reimagine" iBEC.patched iBEC -t iBEC.dec
        fi
        "$dir/reimagine" iBSS.patched iBSS -t iBSS.dec
    fi

    if [[ $device_argmode == "none" ]]; then
        mkdir -p $ramdisk_path/saved
        cp *.dec iBEC iBSS Ramdisk.dmg $ramdisk_path/saved/
        log "Done creating SSH ramdisk files: saved/$device_type/ramdisk_$build_id/saved"
        return
    fi

    if [[ $1 == "jailbreak" || $1 == "justboot" || $device_type == "iPod2,1" ]]; then
        device_enter_mode pwnDFU
    elif [[ $device_proc == 1 ]]; then
        device_enter_mode DFU
    else
        device_buttons
    fi

    if [[ $device_type == "iPad1,1" && $build_id != "9"* ]]; then
        patch_ibss
        log "Sending iBSS..."
        $irecovery $(device_ecid_arg) -f pwnediBSS.dfu
        sleep 1
        log "Sending iBEC..."
        $irecovery $(device_ecid_arg) -f iBEC
    elif (( device_proc < 5 )) && [[ $device_pwnrec != 1 ]]; then
        log "Sending iBSS..."
        $irecovery $(device_ecid_arg) -f iBSS
    fi
    sleep 1
    if [[ $build_id != "7"* && $build_id != "8"* ]]; then
        log "Sending iBEC..."
        $irecovery $(device_ecid_arg) -f iBEC
        if [[ $device_pwnrec == 1 ]]; then
            $irecovery $(device_ecid_arg) -c "go"
            sleep 3
        fi
    fi
    device_find_mode Recovery
    if [[ $1 != "justboot" ]]; then
        log "Sending ramdisk..."
        $irecovery $(device_ecid_arg) -f Ramdisk.dmg
        log "Running ramdisk"
        $irecovery $(device_ecid_arg) -c "getenv ramdisk-delay" # required for s5l8900
        $irecovery $(device_ecid_arg) -c ramdisk
    fi
    log "Sending DeviceTree..."
    $irecovery $(device_ecid_arg) -f DeviceTree.dec
    log "Running devicetree"
    $irecovery $(device_ecid_arg) -c devicetree
    log "Sending KernelCache..."
    $irecovery $(device_ecid_arg) -f Kernelcache.dec
    $irecovery $(device_ecid_arg) -c bootx

    if [[ $1 == "justboot" ]]; then
        log "Device should now boot."
        return
    fi
    log "Booting, please wait..."
    sleep 6

    if [[ -n $1 ]]; then
        device_iproxy
    else
        device_iproxy no-logging
    fi
    device_sshpass alpine

    local found
    log "Waiting for device..."
    print "* You may need to unplug and replug your device."
    while [[ $found != 1 ]]; do
        found=$($ssh -p $ssh_port root@127.0.0.1 "echo 1")
        sleep 2
    done

    if [[ $mode == "jailbreak" && $device_type == AppleTV[23]* ]]; then
        device_jailbreak_atv
        return
    fi

    case $mode in
        "activation" | "baseband" )
            return
        ;;

        "TwistedMind2" )
            log "Sending TwistedMind2"
            $scp -P $ssh_port TwistedMind2 root@127.0.0.1:/
            log "Waiting for disks..."
            $ssh -p $ssh_port root@127.0.0.1 'while [[ ! $(ls /dev/rdisk* 2>/dev/null) ]]; do :; done'
            log "Sending dd command for TwistedMind2"
            $ssh -p $ssh_port root@127.0.0.1 "dd if=/TwistedMind2 of=/dev/rdisk0 bs=8192; reboot_bak"
            return
        ;;

        "getversion" )
            device_ramdisk_iosvers
            log "Done. Proceeding to SSH Ramdisk Menu. You may reboot from there or do other stuff if needed."
            pause
        ;;

        "jailbreak" )
            local vers
            local build
            local untether
            local installer
            device_ramdisk_iosvers
            vers=$device_vers
            build=$device_build
            log "$device_type is on iOS $vers-$build"

            if [[ -n $($ssh -p $ssh_port root@127.0.0.1 "ls /mnt1/bin/bash 2>/dev/null") ]]; then
                case $vers in
                    4.[10]* | 3.[21]* )
                        log "Applying launchd_use_gmalloc fix"
                        $ssh -p $ssh_port root@127.0.0.1 "mkdir -p /mnt1/private/var/db; echo '' > /mnt1/private/var/db/.launchd_use_gmalloc"
                    ;;
                esac
                log "Mounting data partition"
                $ssh -t -p $ssh_port root@127.0.0.1 "mount.sh pv"
                warn "Your device seems to be already jailbroken. Cannot continue jailbreaking."
                if [[ $ipsw_openssh == 1 ]]; then
                    log "Will try installing OpenSSH anyway..."
                    device_send_rdtar sshdeb.tar
                    device_send_rdtar openssh.tar gz
                    device_send_rdtar openssl.tar gz
                fi
                log "Rebooting"
                $ssh -p "$ssh_port" root@127.0.0.1 "reboot_bak"
                return
            fi

            case $vers in
                9.3.[56] ) untether="iocaste.tar"; installer=1;;
                10.3.[34] ) untether="procyon.tar"; installer=1;;
                9.*  ) untether="everuntether.tar";;
                8.*  ) untether="daibutsu/untether.tar";;
                7.*  ) untether="aquila_7.tar";;
                6.1.[6543] ) untether="p0sixspwn.tar";;
                6.*        ) untether="evasi0n6-untether.tar";;
                5.*  ) untether="g1lbertJB/${device_type}_${build}.tar";; # temporary measure for ios 5
                4.3* ) untether="aquila_4.tar";;
                4.2.[8761] | 4.[10]* | 3.2* | 3.1.3 )
                    untether="greenpois0n/${device_type}_${build}.tar"
                ;;
                4.2.9 | 4.2.10 ) untether="aquila_4_cdma.tar";;
                3.* ) [[ $device_type == "iPhone2,1" ]] && untether=1;;
                '' )
                    warn "Something wrong happened. Failed to get iOS version."
                    print "* Please reboot the device into normal operating mode, then perform a clean \"slide to power off\", then try again."
                    $ssh -p $ssh_port root@127.0.0.1 "reboot_bak"
                    return
                ;;
            esac

            # use everuntether+jsc_untether instead of everuntether+dsc haxx for a5(x) 8.0-8.2
            if [[ $device_proc == 5 ]]; then
                case $vers in
                    8.[012]* )
                        ipsw_everuntether=1
                        untether="everuntether.tar"
                    ;;
                esac
            fi

            # untether var must be set by now
            if [[ -z $untether ]]; then
                warn "iOS $vers is not supported for jailbreaking with SSHRD."
                $ssh -p $ssh_port root@127.0.0.1 "reboot_bak"
                return
            fi
            # powdersn0w installs boot their own kernel, which the untethers are not made for
            if [[ $installer == 1 && -n $($ssh -p $ssh_port root@127.0.0.1 "ls /dev/disk0s1s3 2>/dev/null") ]]; then
                warn "This device has a powdersn0w exploit partition. The $vers untether cannot be used with powdersn0w."
                print "* Restore with powdersn0w again with the jailbreak option enabled instead."
                $ssh -p $ssh_port root@127.0.0.1 "reboot_bak"
                return
            fi
            log "Nice, iOS $vers is compatible."

            # install the untether before anything else, so a failed install leaves the system as it was
            if [[ $installer == 1 ]]; then
                # the ramdisk root is read-only: stage both on the system partition
                $ssh -p $ssh_port root@127.0.0.1 "mount -uw /mnt1"
                log "Sending $untether and the untether installer"
                $scp -P $ssh_port $jelbrek/$untether ../resources/firmware/src/untether root@127.0.0.1:/mnt1/
                log "Extracting $untether"
                $ssh -p $ssh_port root@127.0.0.1 "tar -xvf /mnt1/$untether -C /mnt1 && rm /mnt1/$untether"
                if [[ $? != 0 ]]; then
                    warn "Extracting $untether failed. Nothing else was changed on the device."
                    $ssh -p $ssh_port root@127.0.0.1 "reboot_bak"
                    return
                fi
                log "Installing untether, this will take a few minutes..."
                $ssh -p $ssh_port root@127.0.0.1 "chmod 755 /mnt1/untether; /mnt1/untether"
                local untether_ret=$?
                $ssh -p $ssh_port root@127.0.0.1 "rm -f /mnt1/untether"
                if [[ $untether_ret != 0 ]]; then
                    warn "Installing the untether failed. The log is saved on the device at /var/root/untether.log"
                    print "* Nothing else was installed. Rebooting, the device will boot without the jailbreak."
                    $ssh -p $ssh_port root@127.0.0.1 "reboot_bak"
                    return
                fi
                log "Untether installed, continuing with the jailbreak"
            fi

            local otherfreeze
            if [[ $device_type == "iPhone2,1" && $vers == "4.3"* ]]; then
                otherfreeze=1
            fi

            if [[ $otherfreeze == 1 && ! -s ../saved/freeze5.tar.gz ]]; then
                file_download https://github.com/LukeZGD/Legacy-iOS-Kit-Keys/releases/download/a/freeze5.tar.gz freeze5.tar.gz 15c92613d4f7e6bbabd9bd3521db8e4baf032265
                mv freeze5.tar.gz ../saved/
            fi

            # skip untether stuff for 3gs 3.x, kernel is patched for those
            if [[ $device_type == "iPhone2,1" && $vers == "3."* ]]; then
                :
            elif [[ $untether != 1 && $installer != 1 ]]; then
                log "Sending $untether"
                $scp -P $ssh_port $jelbrek/$untether root@127.0.0.1:/mnt1
                case $vers in
                    4.2.[8761] | 4.[10]* | 3.* ) untether="${device_type}_${build}.tar";; # remove folder name after sending tar
                esac

                # temporary measure for ios 5
                if [[ $vers == "5."* ]]; then
                    untether="${device_type}_${build}.tar"
                fi

                # 3.1.3-4.1 untether must be extracted before data partition mount
                case $vers in
                    4.[10]* | 3.2* | 3.1.3 )
                        log "Extracting $untether"
                        $ssh -p $ssh_port root@127.0.0.1 "tar -xvf /mnt1/$untether -C /mnt1; rm /mnt1/$untether"
                    ;;
                esac
            fi

            log "Mounting data partition"
            case $vers in
                9.* | 10.* ) $ssh -t -p $ssh_port root@127.0.0.1 "/sbin/fsck_hfs -f /dev/disk0s1s2";;
            esac
            $ssh -t -p $ssh_port root@127.0.0.1 "mount.sh pv"

            # do stuff
            [[ $vers == "10."* ]] && device_allow_daemons
            case $vers in
                10.* | [98].* ) device_send_rdtar fstab8.tar;;
                7.*    ) device_send_rdtar fstab7.tar;;
                6.*    ) device_send_rdtar fstab_rw.tar;;
                4.2.[8761] )
                    log "launchd to punchd"
                    $ssh -p $ssh_port root@127.0.0.1 "[[ ! -e /mnt1/sbin/punchd ]] && mv /mnt1/sbin/launchd /mnt1/sbin/punchd"
                ;;
            esac
            case $vers in
                [43].* )
                    log "fstab"
                    local fstab="fstab_new" # disk0s2s1 data
                    if [[ $device_proc == 1 || $device_type == "iPod2,1" ]]; then
                        fstab="fstab_old" # disk0s2 data
                    fi
                    $scp -P $ssh_port $jelbrek/$fstab root@127.0.0.1:/mnt1/private/etc/fstab
                ;;
            esac

            # untether extraction
            case $vers in
                8.* ) # extract now if everuntether, later if daibutsu+dsc haxx
                    if [[ $ipsw_everuntether == 1 ]]; then
                        log "Extracting $untether"
                        $ssh -p $ssh_port root@127.0.0.1 "tar -xvf /mnt1/$untether -C /mnt1; rm /mnt1/$untether"
                    fi
                ;;
                4.[10]* | 3.* ) :;; # already extracted
                * )
                    if [[ $untether != 1 && $installer != 1 ]]; then
                        log "Extracting $untether"
                        $ssh -p $ssh_port root@127.0.0.1 "tar -xvf /mnt1/$untether -C /mnt1; rm /mnt1/$untether"
                    fi
                ;;
            esac

            # bootstrap extraction
            if [[ $otherfreeze == 1 ]]; then
                # 4.3.x 3gs'es have little free space in rootfs. workaround: extract an older strap that takes less space
                cp ../saved/freeze5.tar.gz $jelbrek/
                device_send_rdtar freeze5.tar gz
                rm $jelbrek/freeze5.tar.gz
            else
                device_send_rdtar bootstrap.tar gz
                if [[ $ipsw_install_cydia == 1 ]]; then
                    device_send_rdtar cydia.tar
                fi
                if [[ $ipsw_install_melder == 1 ]]; then
                    device_send_rdtar melder.tar
                fi
                if [[ $ipsw_stashing != 1 ]]; then
                    device_send_rdtar nostash.tar
                fi
            fi

            # extras extraction
            if [[ $ipsw_openssh == 1 ]]; then
                device_send_rdtar sshdeb.tar
                device_send_rdtar openssh.tar gz
                device_send_rdtar openssl.tar gz
            fi
            case $vers in
                [543]* ) device_send_rdtar cydiasubstrate5.tar;;
                [6789]* | 10* ) device_send_rdtar mobilesubstrate.tar;;
            esac
            case $vers in
                10.* | 9.* ) device_send_rdtar launchctl.tar;;
            esac
            if [[ $vers == 3.* && $ipsw_install_cydia == 1 ]]; then
                device_send_rdtar cydiahttpatch.tar
            fi
            case $vers in
                [43].* ) :;;
                * ) device_send_rdtar LukeZGD.tar;;
            esac
            ipsw_debs_send "/mnt1/private/var/root/Media/Cydia/AutoInstall"

            # remove patcyh except for ios 8.3+ where it's required
            if [[ $otherfreeze != 1 ]]; then
                local remove_patcyh=1
                case $vers in
                    10.* | 9.* | 8.[43]* ) remove_patcyh=0;;
                    * )
                        log "Removing patcyh"
                        $ssh -p $ssh_port root@127.0.0.1 "cd /mnt1; rm Library/MobileSubstrate/DynamicLibraries/patcyh* private/var/lib/dpkg/info/com.saurik.patcyh* usr/lib/libpatcyh.dylib"
                    ;;
                esac
                status_prepare "$jelbrek/bootstrap.tar.gz" status.tar "$remove_patcyh" "$ipsw_install_cydia" "$ipsw_install_melder"
                cat status.tar | $ssh -p $ssh_port root@127.0.0.1 "tar -xvf - -C /mnt1"
            fi

            [[ $installer == 1 ]] && device_dpkg_register $untether

            # hacktivate setup
            if [[ $ipsw_hacktivate == 1 ]]; then
                hacktivate_prepare
                device_hacktivate rd
            fi

            # final setup for ios 8.x daibutsu, and/or reboot
            if [[ $vers == "8."* && $ipsw_everuntether != 1 ]] || [[ $vers == "7."* ]]; then
                log "Sending daibutsu/move.sh"
                $scp -P $ssh_port $jelbrek/daibutsu/move.sh root@127.0.0.1:/mnt1
                log "Moving files"
                $ssh -p $ssh_port root@127.0.0.1 "bash /mnt1/move.sh $vers; rm /mnt1/move.sh"

                if [[ $vers == "7."* ]]; then
                    log "Rebooting"
                    $ssh -p $ssh_port root@127.0.0.1 "reboot_bak"
                else
                    untether="untether.tar"
                    log "Extracting $untether"
                    $ssh -p $ssh_port root@127.0.0.1 "tar -xvf /mnt1/$untether -C /mnt1; rm /mnt1/$untether"
                    log "Running haxx_overwrite --${device_type}_${build}"
                    $ssh -p $ssh_port root@127.0.0.1 "/usr/bin/haxx_overwrite --${device_type}_${build}"
                fi

            else
                log "Rebooting"
                $ssh -p $ssh_port root@127.0.0.1 "reboot_bak"
            fi

            log "Cool, done and jailbroken (hopefully)"
            return
        ;;

        "clearnvram" )
            log "Sending commands for clearing NVRAM..."
            $ssh -p $ssh_port root@127.0.0.1 "echo 'NVRAM variables:'; nvram -p; nvram -c; echo 'NVRAM variables after clear (should be empty):'; nvram -p; reboot_bak"
            log "Done. Your device should reboot now"
            return
        ;;

        "setnvram" )
            device_ramdisk_setnvram
            $ssh -p $ssh_port root@127.0.0.1 "reboot_bak"
            log "Done. Your device should reboot now"
            return
        ;;

        * ) log "Device should now boot to SSH ramdisk mode.";;
    esac

    echo
    print "* Mount filesystems with this command:"
    print "    mount.sh"
    print "* For more details, go to: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/SSH-Ramdisk"

    menu_ramdisk
}

device_ramdisk_setnvram() {
    local boot_ramdisk="nvram boot-ramdisk=/a/b/c/d/e/f/g/h/i/j/k/l/m/n/o/p/q/r/s/t/u/v/w/x/y/z/0/1/2/3/4/5/6/7/8/9/A/B/C/disk.dmg"
    log "Sending commands for setting NVRAM variables..."
    $ssh -p $ssh_port root@127.0.0.1 "nvram -c; nvram boot-partition=$rec"
    if [[ $rec == 2 ]]; then
        $ssh -p $ssh_port root@127.0.0.1 "nvram debug-uarts=3"
        case $device_type in
            iPad1,1 | iPhone3,1 | iPod3,1 )
                if [[ $device_type != "iPhone3,1" ]]; then
                    device_ramdisk_iosvers
                    if [[ $device_vers_maj == 3 ]]; then
                        device_ramdisk_ios3exploit
                    fi
                fi
            ;;
            iPad2,[123] | iPhone4,1 )
                local selection=("iOS 7.1.x" "iOS 6.1.3 (DRA v6)" "iOS 5.x")
                input "Select base version:"
                select_option "${selection[@]}"
                local base="${selection[$?]}"
                if [[ $base == "iOS 7"* ]] ||
                   [[ $base == "iOS 6"* && $device_type != "iPhone4,1" ]]; then
                    $ssh -p $ssh_port root@127.0.0.1 "$boot_ramdisk"
                fi
            ;;
            * ) $ssh -p $ssh_port root@127.0.0.1 "$boot_ramdisk";;
        esac
    elif [[ $device_type == "iPad1,1" ]]; then
        device_ramdisk_iosvers
        if [[ $device_vers_maj == 3 && -n $($ssh -p $ssh_port root@127.0.0.1 "ls /mnt1/bin/bash 2>/dev/null") ]]; then
            untether="${device_type}_${device_build}.tar"
            log "Sending $untether"
            $scp -P $ssh_port $jelbrek/greenpois0n/$untether root@127.0.0.1:/mnt1
            log "Extracting $untether"
            $ssh -p $ssh_port root@127.0.0.1 "tar -xvf /mnt1/$untether -C /mnt1; rm /mnt1/$untether"
        fi
    fi
    $ssh -p $ssh_port root@127.0.0.1 "echo 'NVRAM variables:'; nvram -p"
    log "Done"
}

device_ramdisk_ios3exploit() {
    log "iOS 3.x detected, running exploit commands"
    if [[ -n $($ssh -p $ssh_port root@127.0.0.1 "ls /mnt1/bin/bash 2>/dev/null") ]]; then
        log "fstab"
        $scp -P $ssh_port $jelbrek/fstab_new root@127.0.0.1:/mnt1/private/etc/fstab
        untether="${device_type}_${device_build}.tar"
        log "Sending $untether"
        $scp -P $ssh_port $jelbrek/greenpois0n/$untether root@127.0.0.1:/mnt1
        log "Extracting $untether"
        $ssh -p $ssh_port root@127.0.0.1 "tar -xvf /mnt1/$untether -C /mnt1; rm /mnt1/$untether"
    fi
    log "Fixing autoboot"
    $ssh -p $ssh_port root@127.0.0.1 "nvram auto-boot=1"
}

device_datetime_cmd() {
    log "Running command to Update DateTime"
    $ssh -p $ssh_port root@127.0.0.1 "date -s @$(date +%s)"
    if [[ $1 != "nopause" ]]; then
        log "Done"
        pause
    fi
}

device_ramdisk_iosvers() {
    device_vers=
    device_build=
    device_datetime_cmd nopause
    if (( device_proc <= device_proc_32bit )) || [[ $device_type == AppleTV[23]* ]]; then
        log "Mounting root filesystem"
        $ssh -t -p $ssh_port root@127.0.0.1 "mount.sh root"
        sleep 1
    fi
    log "Getting iOS version"
    $scp -P $ssh_port root@127.0.0.1:/mnt1/System/Library/CoreServices/SystemVersion.plist .
    device_vers="$($PlistBuddy -c "Print ProductVersion" SystemVersion.plist | tr -d '"')"
    device_vers_maj=$(echo "$device_vers" | cut -d. -f1)
    device_vers_min=$(echo "$device_vers" | cut -d. -f2)
    device_build="$($PlistBuddy -c "Print ProductBuildVersion" SystemVersion.plist | tr -d '"')"
    if [[ -n $device_vers ]]; then
        log "Retrieved the current iOS version"
        print "* iOS Version: $device_vers ($device_build)"
    else
        warn "Something wrong happened. Failed to get iOS version."
    fi
}

menu_ramdisk() {
    local loop
    local menu_items=("Connect to SSH")
    local reboot="reboot_bak"
    if (( device_proc > device_proc_32bit )) && [[ $device_type != AppleTV[23]* ]]; then
        reboot="/sbin/reboot"
    else
        menu_items+=("Dump Baseband/Activation")
    fi
    if [[ $1 == "18C66" ]]; then
        menu_items+=("Install TrollStore")
    elif [[ $device_proc == 7 && $device_ramdisk_ios8 == 1 ]]; then
        log "Ramdisk should now boot and fix iOS 7 not booting."
    fi
    if [[ $device_ramdisk_ios8 != 1 ]]; then
        menu_items+=("Dump Blobs")
        if (( device_proc <= 8 )); then
            menu_items+=("Erase All (iOS 8 and lower)")
        fi
        if (( device_proc >= 5 )); then
            menu_items+=("Erase All (iOS 9+)")
        fi
        if [[ $device_can_powder == 1 || $device_can_drav6 == 1 ]]; then
            menu_items+=("Disable/Enable Exploit")
        fi
        if (( device_proc > device_proc_32bit && device_proc < 10 )); then
            menu_items+=("Install Bootstrap (iOS 7/8/9)")
        fi
        if [[ $device_proc == 7 ]]; then
            menu_items+=("Install Untether (iOS 7)")
        fi
        menu_items+=("Install OpenSSH (iOS 10 and lower)" "Clear NVRAM" "Get iOS Version" "Update DateTime")
    fi
    menu_items+=("Reboot Device" "Exit")

    print "* For accessing data, note the following:"
    print "* Host: sftp://127.0.0.1 | User: root | Password: alpine | Port: $ssh_port"
    echo
    print "* Other Useful SSH Ramdisk commands:"
    print "* Clear NVRAM with this command:"
    print "    nvram -c"
    print "* Erase All Content and Settings with this command (iOS 9+ only):"
    print "    nvram oblit-inprogress=5"
    print "* To reboot, use this command:"
    print "    $reboot"
    echo

    while [[ $loop != 1 ]]; do
        mode=
        print "* SSH Ramdisk Menu"
        while [[ -z $mode ]]; do
            input "Select an option:"
            select_option "${menu_items[@]}"
            selected="${menu_items[$?]}"
            case $selected in
                "Connect to SSH" ) mode="ssh";;
                "Reboot Device" ) mode="reboot";;
                "Dump Blobs" ) mode="dump-blobs";;
                "Get iOS Version" ) mode="iosvers";;
                "Dump Baseband/Activation" ) mode="dump-bbactrec";;
                "Install TrollStore" ) mode="trollstore";;
                "Erase All (iOS 8 and lower)" ) mode="erase78";;
                "Erase All (iOS 9+)" ) mode="erase9";;
                "Clear NVRAM" ) mode="clearnvram";;
                "Disable/Enable Exploit" ) menu_remove4;;
                "Update DateTime" ) mode="datetime";;
                "Install Bootstrap (iOS 7/8/9)" ) mode="bootstrap";;
                "Install Untether (iOS 7)" ) mode="untether7";;
                "Install OpenSSH (iOS 10 and lower)" ) mode="openssh";;
                "Exit" ) mode="exit";;
            esac
        done

        case $mode in
            "ssh" )
                log "Use the \"exit\" command to go back to SSH Ramdisk Menu"
                if [[ $device_ramdisk_ios8 == 1 ]]; then
                    $ssh -p $ssh_port root@127.0.0.1 &
                    ssh_pid=$!
                    sleep 1
                    kill $ssh_pid
                fi
                $ssh -p $ssh_port root@127.0.0.1
            ;;
            "reboot" ) $ssh -p $ssh_port root@127.0.0.1 "$reboot"; loop=1;;
            "exit" ) loop=1;;
            "dump-blobs" )
                local shsh="../saved/shsh/$device_ecid-$device_type-$(date +%Y-%m-%d-%H%M).shsh2"
                if (( device_proc <= device_proc_32bit )); then
                    warn "This is the wrong place to dump onboard blobs for 32-bit devices."
                    print "* Reboot your device, run the script again and go to Save SHSH Blobs -> Onboard Blobs"
                    print "* For more details, go to: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Saving-onboard-SHSH-blobs-of-current-iOS-version"
                    pause
                    continue
                fi
                log "Attempting to dump blobs"
                $ssh -p $ssh_port root@127.0.0.1 "cat /dev/rdisk1" | dd of=dump.raw bs=256 count=$((0x4000))
                if [[ ! -s dump.raw ]]; then
                    warn "Dumping rdisk1 failed, cannot continue."
                    continue
                fi
                "$dir/img4tool" --convert -s $shsh dump.raw
                if [[ -s $shsh ]]; then
                    log "Onboard blobs should be dumped to $shsh"
                    continue
                fi
                warn "Failed to convert raw dump to SHSH."
                local raw="../saved/shsh/rawdump_${device_ecid}-${device_type}_$(date +%Y-%m-%d-%H%M).raw"
                mv dump.raw $raw
                log "Raw dump saved at: $raw"
                warn "This raw dump is not usable for restoring, you need to convert it first."
                print "* If unable to be converted, this dump is likely not usable for restoring."
            ;;
            "iosvers" )
                if (( device_proc > device_proc_32bit )); then
                    print "* Unfortunately the mount command needs to be done manually for 64-bit devices."
                    print "* The mount command also changes depending on the iOS version (which is what we're trying to get here in the first place)"
                    print "* You need to mount filesystems using the appropriate command before continuing (scroll up to see the commands)"
                    warn "Make sure that you know what you are doing when using this option on 64-bit devices."
                    select_yesno
                    if [[ $? != 1 ]]; then
                        continue
                    fi
                fi
                device_ramdisk_iosvers
            ;;
            "dump-bbactrec" ) device_dumprd;;
            "trollstore" )
                print "* Make sure that your device is on iOS 14 or 15 before continuing, and have the Tips app installed."
                print "* If your device is on iOS 13 or below, TrollStore will NOT work."
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                log "Checking for latest TrollStore"
                download_from_url "https://api.github.com/repos/opa334/TrollStore/releases/latest" latest
                local latest="$(cat latest | $jq -r ".tag_name")"
                local current="$(cat ../saved/TrollStore_version 2>/dev/null || echo "none")"
                log "Latest version: $latest, current version: $current"
                if [[ $current != "$latest" && $latest != "null" ]]; then
                    rm -f ../saved/TrollStore.tar ../saved/PersistenceHelper_Embedded
                fi
                if [[ -s ../saved/TrollStore.tar && -s ../saved/PersistenceHelper_Embedded ]]; then
                    cp ../saved/TrollStore.tar ../saved/PersistenceHelper_Embedded .
                else
                    rm -f ../saved/TrollStore.tar ../saved/PersistenceHelper_Embedded
                    log "Downloading files for latest TrollStore"
                    file_download https://github.com/opa334/TrollStore/releases/download/$latest/PersistenceHelper_Embedded PersistenceHelper_Embedded
                    file_download https://github.com/opa334/TrollStore/releases/download/$latest/TrollStore.tar TrollStore.tar
                    cp PersistenceHelper_Embedded ../saved/
                    cp TrollStore.tar ../saved/
                    echo "$latest" > ../saved/TrollStore_version
                fi
                tar -xf TrollStore.tar
                log "Installing TrollStore to Tips"
                $ssh -p $ssh_port root@127.0.0.1 "mount_filesystems"
                local tips="$($ssh -p $ssh_port root@127.0.0.1 "find /mnt2/containers/Bundle/Application/ -name \"Tips.app\"")"
                $scp -P $ssh_port PersistenceHelper_Embedded TrollStore.app/trollstorehelper ../resources/sshrd/trollstore.sh root@127.0.0.1:$tips
                rm -r PersistenceHelper_Embedded TrollStore*
                $ssh -p $ssh_port root@127.0.0.1 "bash $tips/trollstore.sh; rm $tips/trollstore.sh"
                log "Done!"
            ;;
            "erase78" )
                log "Please read the message below:"
                warn "This will do a \"Erase All Content and Settings\" procedure for iOS 7 and 8 devices."
                warn "Do NOT do this if your device is jailbroken untethered!!!"
                print "* This procedure will do step 6 of this tutorial: https://reddit.com/r/LegacyJailbreak/comments/13of20g/tutorial_new_restoringerasingwipingrescuing_a/"
                print "* Note that it may also be better to do this process manually instead by following the commands in the tutorial."
                print "* For iOS 8 devices, also remove this file if you will be doing it manually: /mnt2/mobile/Library/SpringBoard/LockoutStateJournal.plist"
                if (( device_proc > device_proc_32bit )); then
                    print "* If your device is on iOS 7, make sure to boot an iOS 8 ramdisk afterwards to fix booting."
                fi
                print "* When the device boots back up, trigger a restore by entering wrong passwords 10 times."
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                $ssh -p $ssh_port root@127.0.0.1 "/sbin/mount_hfs /dev/disk0s1s1 /mnt1; /sbin/mount_hfs /dev/disk0s1s2 /mnt2; cp /com.apple.springboard.plist /mnt1/"
                $ssh -p $ssh_port root@127.0.0.1 "cd /mnt2/mobile/Library/Preferences; mv com.apple.springboard.plist com.apple.springboard.plist.bak; ln -s /com.apple.springboard.plist ./com.apple.springboard.plist"
                $ssh -p $ssh_port root@127.0.0.1 "rm /mnt2/mobile/Library/SpringBoard/LockoutStateJournal.plist"
                $ssh -p $ssh_port root@127.0.0.1 "sync; cd /; /sbin/umount /mnt2; /sbin/umount /mnt1; sync; /sbin/reboot"
                log "Done. Your device should reboot now"
                print "* Proceed to trigger a restore by entering wrong passwords 10 times."
                loop=1
            ;;
            "clearnvram" )
                log "Sending command for clearing NVRAM..."
                $ssh -p $ssh_port root@127.0.0.1 "/usr/sbin/nvram -c"
                log "Done"
            ;;
            "erase9" )
                warn "This will do a \"Erase All Content and Settings\" procedure for iOS 9+ devices."
                warn "Do NOT do this if your device is jailbroken untethered!!! (mostly iOS 9.3.4/9.1 and lower)"
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                log "Sending command for erasing all content and settings..."
                $ssh -p $ssh_port root@127.0.0.1 "/usr/sbin/nvram oblit-inprogress=5"
                log "Done. Reboot to apply changes, or clear NVRAM now to cancel erase"
            ;;
            "remove4" ) device_ramdisk_setnvram;;
            "datetime" ) device_datetime_cmd;;
            "bootstrap" )
                log "Please read the message below:"
                warn "This will install the jailbreak bootstrap with Cydia/Melder installed to your device."
                warn "Do NOT continue if your device is not a 64-bit device on iOS 7/8/9! Also do this at your own risk."
                warn "You might also need your device to be freshly restored/erased and never booted for this to work."
                print "* This procedure will do the commands in this post: https://www.reddit.com/r/LegacyJailbreak/comments/1jwo0gr/tutorial_manually_install_bootstrap_to_64bit/"
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                $ssh -p $ssh_port root@127.0.0.1 "/sbin/mount_hfs /dev/disk0s1s1 /mnt1; /sbin/mount_hfs /dev/disk0s1s2 /mnt2"
                device_ramdisk_iosvers
                case $device_vers in
                    [789].* ) :;;
                    * )
                        log "iOS version does not seem to be in the supported range. Cannot continue."
                        continue
                    ;;
                esac
                cp $jelbrek/bootstrap.tar.gz .
                gzip -d bootstrap.tar.gz
                cat bootstrap.tar | $ssh -p $ssh_port root@127.0.0.1 "cd /mnt1; tar -xvf - -C ."
                if [[ $ipsw_install_cydia == 1 ]]; then
                    cat $jelbrek/cydia.tar | $ssh -p $ssh_port root@127.0.0.1 "cd /mnt1; tar -xvf - -C ."
                fi
                if [[ $ipsw_install_melder == 1 ]]; then
                    cat $jelbrek/melder.tar | $ssh -p $ssh_port root@127.0.0.1 "cd /mnt1; tar -xvf - -C ."
                fi
                $ssh -p $ssh_port root@127.0.0.1 "cd /mnt1; mv private/var/lib private"
                if [[ $device_vers_maj == 9 ]]; then
                    cat $jelbrek/launchctl.tar | $ssh -p $ssh_port root@127.0.0.1 "tar -xvf - -C /mnt1"
                fi
                # ipsw_debs_send "/mnt2/root/Media/Cydia/AutoInstall" # would like this here but cant for now because of 64-bit data partition issues
                if [[ $ipsw_openssh == 1 ]]; then
                    cp $jelbrek/openssh.tar.gz $jelbrek/openssl.tar.gz .
                    gzip -d openssh.tar.gz
                    gzip -d openssl.tar.gz
                    cat openssh.tar | $ssh -p $ssh_port root@127.0.0.1 "tar -xf - -C /mnt1"
                    cat openssl.tar | $ssh -p $ssh_port root@127.0.0.1 "tar -xf - -C /mnt1"
                fi
                local remove_patcyh=0
                case $device_vers in
                    9.3.[45] ) :;;
                    9.[23]*  ) $scp -P $ssh_port $jelbrek/io.pangu93.loader.plist root@127.0.0.1:/mnt1/Library/LaunchDaemons;;
                    7.* | 8.[012]* ) # remove patcyh
                        remove_patcyh=1
                        $ssh -p $ssh_port root@127.0.0.1 "cd /mnt1; rm Library/MobileSubstrate/DynamicLibraries/patcyh* private/lib/dpkg/info/com.saurik.patcyh* usr/lib/libpatcyh.dylib"
                    ;;
                esac
                status_prepare "$jelbrek/bootstrap.tar.gz" status.tar "$remove_patcyh" "$ipsw_install_cydia" "$ipsw_install_melder" 1
                cat status.tar | $ssh -p $ssh_port root@127.0.0.1 "tar -xvf - -C /mnt1"
                $ssh -p $ssh_port root@127.0.0.1 "cd /mnt1; mv private/var/mobile/Library/Preferences/com.apple.springboard.plist private; rm -r private/var/*; touch .cydia_no_stash"
                $ssh -p $ssh_port root@127.0.0.1 "cd /mnt2; ln -s /private/lib; cd mobile/Library/Preferences; rm -f com.apple.springboard.plist; ln -s /private/com.apple.springboard.plist; /usr/sbin/chown 501:501 com.apple.springboard.plist"
                log "Installing bootstrap done."
                if [[ $device_proc == 7 ]]; then
                    print "* If your device is on iOS 7, proceed to Install Untether next."
                fi
            ;;
            "untether7" )
                log "Please read the message below:"
                warn "This will install the iOS 7 untether for your device and iOS version. Make sure that bootstrap is already installed."
                warn "Do NOT continue if your device is not on iOS 7! Also do this at your own risk."
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                $ssh -p $ssh_port root@127.0.0.1 "/sbin/mount_hfs /dev/disk0s1s1 /mnt1"
                device_ramdisk_iosvers
                if [[ $device_vers != "7."* ]]; then
                    log "iOS version does not seem to be in the supported range. Cannot continue."
                    continue
                fi
                local untether
                case $device_vers in
                    "7.1"* ) untether="panguaxe.tar";;
                    "7.0"  ) untether="evasi0n7-untether-70.tar";;
                    "7.0"* ) untether="evasi0n7-untether.tar";;
                esac
                cat $jelbrek/$untether | $ssh -p $ssh_port root@127.0.0.1 "tar -xf - -C /mnt1"
                input "Stashing to free up space on system partition"
                print "* When enabled, Cydia will move some components to the data partition on its first run."
                print "* This frees up more space for installing tweaks."
                print "* However, this option can be unstable and lead to bootloop issues."
                print "* This option is disabled by default (N). Disable this option if unsure."
                select_yesno "Enable this option?" 0
                if [[ $? != 0 ]]; then
                    log "Stashing option enabled by user."
                    $ssh -p $ssh_port root@127.0.0.1 "cd /mnt1; rm .cydia_no_stash"
                else
                    log "Stashing disabled."
                fi
                echo
            ;;
            "openssh" )
                log "Please read the message below:"
                warn "This will install files for OpenSSH to your device. Make sure that your device is jailbroken, and filesystems are already mounted."
                warn "Do NOT continue if your device is not jailbroken. Also do this at your own risk."
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                if (( device_proc <= device_proc_32bit )); then
                    device_ramdisk_iosvers
                    $ssh -t -p $ssh_port root@127.0.0.1 "mount.sh pv"
                fi
                cp $jelbrek/openssh.tar.gz $jelbrek/openssl.tar.gz .
                gzip -d openssh.tar.gz
                gzip -d openssl.tar.gz
                cat openssh.tar | $ssh -p $ssh_port root@127.0.0.1 "tar -xf - -C /mnt1"
                cat openssl.tar | $ssh -p $ssh_port root@127.0.0.1 "tar -xf - -C /mnt1"
                if (( device_proc <= device_proc_32bit )); then
                    cat $jelbrek/sshdeb.tar | $ssh -p $ssh_port root@127.0.0.1 "tar -xf - -C /mnt1"
                fi
                log "Done."
            ;;
        esac
    done
}

shsh_save_onboard64() {
    if (( device_proc <= device_proc_checkm8 )) && [[ $device_latest_vers != "16"* && $device_checkm8ipad != 1 ]]; then
        print "* There are other ways for dumping onboard blobs for 64-bit devices as listed below:"
        print "* It is recommended to use SSH Ramdisk option to dump onboard blobs: Useful Utilities -> SSH Ramdisk"
        select_yesno
        if [[ $? != 1 ]]; then
            return 1
        fi
    elif (( device_vers_maj >= 16 )); then
        print "* Make sure to have the following installed for Cryptex:"
        print "    libkrw0 1.1.2, libkrw0-tfp0 1.1.2, libx8a4-1, x8A4"
        print "* You may install these from this repo: https://lukezgd.github.io/x8a4"
        print "* You may also install debs from here: https://github.com/Cryptiiiic/x8A4/releases"
        select_yesno
        if [[ $? != 1 ]]; then
            return 1
        fi
    fi
    echo
    if [[ $device_mode != "Normal" ]]; then
        warn "Device must be in normal mode and jailbroken, cannot continue."
        if (( device_proc <= device_proc_checkm8 )) && [[ $device_latest_vers != "16"* && $device_checkm8ipad != 1 ]]; then
            print "* Try dumping blobs via the SSH Ramdisk: Useful Utilities -> SSH Ramdisk"
        fi
        return
    fi
    log "Proceeding to dump onboard blobs on normal mode"
    device_iproxy
    device_ssh_message
    device_sshpass
    device_find_ssh
    local shsh="../saved/shsh/$device_ecid-$device_type-$device_vers-$device_build.shsh2"
    local shsh2
    local disk
    if [[ $ssh_user == "mobile" ]]; then
        disk="echo '$SSHPASS' | sudo -S "
    fi
    if (( device_vers_maj >= 16 )); then
        shsh2="$shsh"
        shsh="temp.shsh2"
        disk+="cat /dev/disk2"
    else
        disk+="cat /dev/disk1"
    fi
    $ssh -p $ssh_port ${ssh_user}@127.0.0.1 "$disk" | dd of=dump.raw bs=256 count=$((0x4000))
    "$dir/img4tool" --convert -s $shsh dump.raw
    if [[ -s $shsh && -n $shsh2 ]]; then
        log "Grabbing Cryptex APTicket"
        $ssh -p $ssh_port ${ssh_user}@127.0.0.1 "cat /private/preboot/cryptex1/current/apticket*" > apticket.im4m
        log "Getting Cryptex seed using x8A4"
        local seed="$($ssh -p $ssh_port ${ssh_user}@127.0.0.1 "echo '$SSHPASS' | sudo -S x8A4 -x | grep 0x | cut -c 19- | cut -c -34")"
        echo
        if [[ -z $seed ]]; then
            error "Failed to get Cryptex seed. Make sure x8A4 and dependencies are installed."
        fi
        cat $shsh | sed '$d' | sed '$d' > temp2.shsh2
        echo -e "<key>cryptexTicket</key><dict>\n<key>Cryptex1,Ticket</key><data>" >> temp2.shsh2
        cat apticket.im4m | base64 >> temp2.shsh2
        echo -e "</data></dict>\n<key>cryptexSeed</key>\n<string>$seed</string>\n</dict></plist>" >> temp2.shsh2
        shsh="$shsh2"
        mv temp2.shsh2 $shsh
    elif [[ ! -s $shsh ]]; then
        warn "Failed to convert raw dump to SHSH."
        if [[ -s dump.raw ]]; then
            local raw="../saved/shsh/rawdump_${device_ecid}-${device_type}-${device_vers}-${device_build}_$(date +%Y-%m-%d-%H%M).raw"
            mv dump.raw $raw
            log "Raw dump saved at: $raw"
            warn "This raw dump is not usable for restoring, you need to convert it first."
            print "* If unable to be converted, this dump is likely not usable for restoring."
        fi
        if [[ $device_latest_vers == "16"* || $device_checkm8ipad == 1 ]]; then
            error "Saving onboard SHSH blobs failed. Make sure to have OpenSSH installed."
        else
            error "Saving onboard SHSH blobs failed. Make sure to have OpenSSH installed." \
                  "* It is recommended to dump onboard SHSH blobs on SSH Ramdisk instead."
        fi
    fi
    log "Successfully saved $device_vers blobs: $shsh"
    kill $iproxy_pid
}

shsh_get_buildmanifest() {
    if [[ -z $device_target_build ]]; then
        error "No value for device_target_build is not set. Cannot continue."
    fi
    local buildmanifest="../saved/$device_type/$device_target_build.plist"

    log "Getting BuildManifest for raw dump conversion/validation"
    ipsw_latest_set
    if [[ -s $buildmanifest ]]; then
        cp -v $buildmanifest BuildManifest.plist
    elif [[ "$(ls ../${ipsw_prefix}*${device_target_build}_Restore.ipsw 2>/dev/null)" ]]; then
        file_extract_from_archive "$(ls ../${ipsw_prefix}*${device_target_build}_Restore.ipsw)" BuildManifest.plist
    fi

    if [[ ! -s BuildManifest.plist ]]; then
        ipsw_get_url $device_target_build
        download_with_pzb "$ipsw_url" BuildManifest.plist
        cp -v BuildManifest.plist $buildmanifest
    fi

    if [[ ! -s BuildManifest.plist ]]; then
        return 1
    fi

    if [[ -z $device_target_vers ]]; then
        device_target_vers="$($PlistBuddy -c "Print ProductVersion" BuildManifest.plist | tr -d '"')"
    fi
}

shsh_save_onboard() {
    if (( device_proc > device_proc_32bit )); then
        shsh_save_onboard64
        [[ $? == 0 ]] && pause
        return
    fi

    device_buttons
    if [[ $device_proc == 4 && $device_pwnrec != 1 ]]; then
        patch_ibss
        log "Sending iBSS..."
        $irecovery $(device_ecid_arg) -f pwnediBSS.dfu
    fi
    sleep 1
    patch_ibec
    log "Sending iBEC..."
    $irecovery $(device_ecid_arg) -f pwnediBEC.dfu
    if [[ $device_pwnrec == 1 ]]; then
        $irecovery $(device_ecid_arg) -c "go"
        sleep 3
    fi
    device_find_mode Recovery
    log "Dumping raw dump now"
    (echo -e "/upload ../resources/Lynx32b2_RELEASE.bin\ngo blob\n/exit") | $irecovery $(device_ecid_arg) -s
    $irecovery $(device_ecid_arg) -g dump.raw
    log "Rebooting device"
    $irecovery $(device_ecid_arg) -n
    local raw
    local err
    shsh_convert_onboard $1
    err=$?
    if [[ $1 == "dump" ]]; then
        raw="../saved/shsh/rawdump_${device_ecid}-${device_type}_$(date +%Y-%m-%d-%H%M)_${shsh_onboard_iboot}.raw"
    else
        raw="../saved/shsh/rawdump_${device_ecid}-${device_type}-${device_target_vers}-${device_target_build}_$(date +%Y-%m-%d-%H%M)_${shsh_onboard_iboot}.raw"
    fi
    if [[ $1 == "dump" ]] || [[ $err != 0 && -s dump.raw ]]; then
        mv dump.raw $raw
        log "Raw dump saved at: $raw"
        warn "This raw dump is not usable for restoring, you need to convert it first."
        print "* If unable to be converted, this dump is likely not usable for restoring."
        print "* For the IPSW to download and use, see the raw dump iBoot version above"
        print "* Then go here to find the matching iOS version: https://theapplewiki.com/wiki/IBoot_(Bootloader)"
    fi
}

shsh_convert_onboard() {
    local err
    local shsh="../saved/shsh/${device_ecid}-${device_type}_$(date +%Y-%m-%d-%H%M).shsh"
    if (( device_proc <= device_proc_32bit )); then
        shsh="../saved/shsh/${device_ecid}-${device_type}-${device_target_build}.shsh"
        # fix unknown magic errors for powdersn0w/DRA downgraded devices
        local blob=$(xxd -p dump.raw | tr -d '\n')
        local search=
        local desc=

        for magic in 626f6269 62676f6c 34676f6c 62636572 34636572; do
            case $magic in
                626f6269 ) desc="ibob";;
                62676f6c ) desc="logb";;
                34676f6c ) desc="log4";;
                62636572 ) desc="recb";;
                34636572 ) desc="rec4";;
            esac

            if [[ $blob == *"$magic"* ]]; then
                log "Detected \"$desc\". Fixing... (This happens on DRA/powdersn0w downgraded devices)"
                blob=${blob/"$magic"/"626c6c69"}
            fi
        done

        printf '%s' "$blob" | xxd -r -p > dump.raw

        shsh_onboard_iboot="$(cat dump.raw | strings | grep iBoot | head -1)"
        log "Raw dump iBoot version: $shsh_onboard_iboot"
        if [[ $1 == "dump" ]]; then
            return
        else
            shsh_get_buildmanifest
            shsh="../saved/shsh/${device_ecid}-${device_type}-${device_target_vers}-${device_target_build}.shsh"
            err=$?
            if [[ $err != 0 ]]; then
                warn "Failed to get BuildManifest for blob conversion/validation. Cannot continue."
                return $err
            fi
        fi
        log "Converting raw dump to SHSH blob"
        "$dir/ticket" dump.raw dump.shsh BuildManifest.plist
        if [[ $device_target_build == "14"* ]]; then
            warn "Skipping validate for iOS 10 blobs"
        else
            log "Attempting to validate SHSH blob"
            "$dir/validate" dump.shsh BuildManifest.plist
            if [[ $? != 0 ]]; then
                warn "Saved SHSH blobs might be invalid. Did you select the correct IPSW?"
                print "* If you selected the correct build version and the error is not APTicket, iBoot, KernelCache, or LLB, the blob is most likely usable."
            fi
        fi
    else
        "$dir/img4tool" --convert -s dump.shsh dump.raw
    fi
    if [[ ! -s dump.shsh ]]; then
        warn "Converting onboard SHSH blobs failed."
        return 1
    fi
    mv dump.shsh $shsh
    log "Successfully saved $device_target_vers blobs: $shsh"
}

shsh_save_cydia() {
    download_from_url "https://api.ipsw.me/v4/device/${device_type}?type=ipsw" tmp.json
    local json=$(cat tmp.json)
    local len=$(echo "$json" | $jq -r ".firmwares | length")
    local builds=()
    local i=0
    while (( i < len )); do
        builds+=($(echo "$json" | $jq -r ".firmwares[$i].buildid"))
        ((i++))
    done
    for build in ${builds[@]}; do
        case $build in
            10B329 | 10B350 ) :;;
            1[0234]* ) continue;; # skip ios 6.0-6.1.2 and 8.0+
        esac
        printf "\n%s " "$build"
        $tsschecker -d $device_type -e $device_ecid --server-url "http://cydia.saurik.com/TSS/controller?action=2/" -s -g 0x1111111111111111 --buildid $build -b >/dev/null
        if [[ $(ls *$build* 2>/dev/null) ]]; then
            printf "saved"
            mv $(ls *$build*) ../saved/shsh/$device_ecid-$device_type-$build.shsh
        else
            printf "failed"
        fi
    done
    echo
}

menu_print_info() {
    if [[ $debug_mode != 1 ]]; then
        clear
    fi
    print " *** Legacy iOS Kit ***"
    print " - Script by LukeZGD -"
    echo
    if [[ -n $commits_current ]]; then
        print "* Version: $version_current-$commits_current ($git_hash $branch_current)"
    elif [[ -n $version_current ]]; then
        print "* Version: $version_current ($git_hash $branch_current)"
    fi
    if [[ $no_internet_check == 1 ]]; then
        warn "No internet check flag detected, check is disabled and no support will be provided."
    fi
    if [[ $no_version_check == 1 ]]; then
        warn "No version check flag detected, check is disabled and no support will be provided."
    elif [[ -z $git_hash_latest || $git_hash_latest == "null" ]]; then
        warn "Failed to check for updates. GitHub may be down or blocked by your network."
    elif [[ $git_hash_latest != "$git_hash" ]]; then
        local latest="$version_latest"
        [[ -n $commits_latest ]] && latest=$commits_latest
        warn "Current version differs from remote: $latest ($git_hash_latest)"
    fi
    if [[ $EUID == 0 && $run_as_root == 1 ]]; then
        warn "Script is running as root. This is not supported, proceed with caution."
    fi

    print "* Platform: $platform ($platform_ver - $platform_arch) $live_session_str"
    if [[ $platform == "macos" && $platform_arch == "arm64" ]]; then
        if (( mac_majver == 12 && mac_minver < 6 )) || (( mac_majver < 12 )); then
            warn "Updating to macOS 12.6 or newer is recommended for Apple Silicon Macs."
        fi
    fi
    echo
    if [[ $device_argmode == "entry" ]]; then
        warn "Some device information manually specified by user."
    fi
    print "* Device: $device_name (${device_type} - ${device_model}ap) in $device_mode mode"
    device_manufacturing
    if [[ $device_unactivated == 1 && $device_activationissue == 1 ]] && (( device_proc <= 4 )); then
        print "* Device is not activated. For hacktivation, go to: Useful Utilities -> Hacktivate Device"
    elif [[ $device_unactivated == 1 ]]; then
        print "* Device is not activated, select Attempt Activation to activate."
    fi
    if [[ $ipsw_cli_actrec == 1 && $ipsw_actrec != 1 ]]; then
        warn "ipsw-actrec flag detected, activation dumping/stitching disabled. Proceed with caution"
    fi
    if [[ $device_type == "$device_disable_bbupdate" && $device_use_bb != 0 ]] && (( device_proc <= device_proc_32bit )); then
        if [[ $device_deadbb == 1 ]]; then
            warn "dead-bb flag detected, baseband flashing disabled. Your device will not activate after restore"
        else
            warn "disable-bbupdate flag detected, baseband stitching enabled. Proceed with caution"
            print "* Current device baseband will be dumped and stitched to custom IPSW"
            warn "Note that stitching baseband does not always work! There is a chance of non-working baseband after the restore"
        fi
    # elif [[ $device_deadbb == 1 ]] && (( device_proc <= device_proc_checkm8 )); then
    #     warn "dead-bb flag detected, baseband flashing disabled. Your device will not activate after restore"
    elif [[ -n $device_disable_bbupdate ]]; then
        warn "disable-bbupdate flag detected, but this flag is not supported for this device"
    fi
    if [[ -n $device_disable_bbupdate ]]; then
        print "* For more details, go to: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Baseband-Update"
    fi
    if [[ $ipsw_jailbreak == 1 && -z $mode ]] && (( device_proc <= device_proc_32bit )); then
        warn "Jailbreak flag detected. Jailbreak option enabled."
    fi
    if [[ $ipsw_skip_verify == 1 ]] && (( device_proc > device_proc_32bit )); then
        warn "IPSW verification is disabled by the skip-verify flag."
    fi
    if [[ $device_proc != 1 ]] && (( device_proc <= device_proc_32bit )); then
        case $device_proc in
            [56] )
                if [[ $device_imei == "9900"* ]]; then
                    warn "Your device's IMEI starts with 9900. These devices are affected by an activation issue."
                elif [[ $device_9900candidate == 1 && $device_mode == "Normal" && -n $device_imei ]]; then
                    print "* Your device's IMEI does not start with 9900. Your device should be safe from the activation issue."
                elif [[ $device_9900candidate == 1 && $device_mode != "Normal" ]]; then
                    warn "Your device is possibly affected by an activation issue. Please check your device's IMEI."
                    print "* If it starts with 9900, dump activation by selecting Activation Records in Misc Utilities"
                fi
            ;;
        esac
        if [[ $device_activationissue == 1 ]]; then
            warn "Your device is an $device_type. These devices are affected by an activation issue."
            [[ -z $device_auto_actrec ]] && print "* If you haven't already, dump activation by selecting Activation Records in Misc Utilities"
        fi
        if [[ $ipsw_actrec == 1 ]]; then
            if [[ $device_auto_actrec == 1 ]]; then
                print "* Activated A${device_proc}(X) device detected. Activation Records stitching enabled."
            elif [[ $device_auto_actrec == 2 ]]; then
                print "* Existing activation records detected. Activation Records stitching enabled."
            elif [[ $device_auto_actrec == 3 ]]; then
                print "* Activated $device_type detected. Activation Records stitching enabled."
            elif [[ $ipsw_cli_actrec == 1 ]]; then
                warn "ipsw-actrec flag detected. Activation Records stitching enabled."
            else
                print "* Activation Records stitching enabled."
            fi
        fi
        if [[ $ipsw_gasgauge_patch == 1 ]]; then
            warn "gasgauge-patch/multipatch flag detected. multipatch enabled."
        fi
    elif (( device_proc > device_proc_32bit && device_proc <= device_proc_checkm8 )); then
        if [[ $restore_useskipblob == 1 ]]; then
            warn "skip-blob flag detected. futurerestore will have --skip-blob enabled."
        fi
        if [[ $restore_usepwndfu64 == 1 ]]; then
            warn "use-pwndfu flag detected. futurerestore will have --use-pwndfu enabled."
        fi
    fi
    if [[ $device_pwnrec == 1 ]]; then
        warn "Pwned recovery flag detected. Assuming device is in pwned recovery mode."
    elif [[ $device_pwndfu == 1 ]]; then
        warn "Pwned DFU flag detected. Assuming device is in pwned DFU mode."
    fi
    if [[ -n $device_build ]]; then
        print "* iOS Version: $device_vers ($device_build)"
    elif [[ -n $device_vers ]]; then
        print "* iOS Version: $device_vers"
    elif [[ $device_mode == "Normal" && $device_proc == 1 ]]; then
        warn "Unable to detect iOS version. Is your device on 1.x?"
        print "* For iOS 1.x support, use Antares and PXLInstaller:"
        print "  - https://ios.cfw.guide/installing-antares"
        print "  - https://ios.cfw.guide/installing-antares/using-pxlinstaller.html"
    fi
    if [[ $device_proc != 1 && $device_mode == "DFU" ]] && (( device_proc <= device_proc_32bit )); then
        print "* To get iOS version, go to: Misc Utilities -> Get iOS Version"
    fi
    if [[ -n $device_ecid ]] && [[ $device_proc != 1 || $device_type == "iPhone1,2" ]]; then
        print "* ECID: $device_ecid"
    fi
    if [[ -n $device_pwnd ]]; then
        print "* Pwned: $device_pwnd"
    fi
    echo
}

menu_main() {
    local menu_items
    local selected
    local back
    while [[ -z "$mode" ]]; do
        menu_items=()
        menu_print_info
        print " > Main Menu"
        input "Select an option:"
        if [[ $device_mode != "none" ]]; then
            if [[ $device_name != "iPod nano"* ]]; then
                menu_items+=("Restore/Downgrade")
                if (( device_proc <= device_proc_32bit )) || [[ $device_type == AppleTV[23]* ]]; then
                    menu_items+=("Jailbreak Device")
                fi
            fi
            if [[ $device_proc == 1 || $device_type == "iPod2,1" ]]; then
                :
            elif (( device_proc <= device_proc_32bit )) || [[ $device_usbliter8 == 1 || $device_type == AppleTV[23]* ]]; then
                case $device_mode in
                    "Recovery" | "DFU" ) menu_items+=("Just Boot");;
                esac
            fi
            if [[ $device_unactivated == 1 ]]; then
                menu_items+=("Attempt Activation")
            elif [[ $device_mode == "Recovery" ]]; then
                menu_items+=("Exit Recovery Mode")
            elif [[ $device_mode == "WTF" && $debug_mode == 1 ]]; then
                menu_items+=("Enter pwnDFU Mode")
            elif [[ $device_mode == "Normal" ]] && (( device_proc >= 8 )); then
                if (( device_vers_maj == 15 && device_vers_min >= 2 )) || # ios 15.2+
                   (( device_vers_maj == 16 && device_vers_min <= 6 )) || # ios 16.0-16.6.1
                   [[ $device_vers == "17.0" || $device_build == "20H18" ]]; then # ios 17.0 and 16.7 20h18
                    menu_items+=("Install TrollStore")
                fi
            fi
        fi
        if [[ $device_proc != 1 && $device_type != "iPod2,1" && $device_type != AppleTV* && $device_name != "iPod nano"* ]]; then
            menu_items+=("Save SHSH Blobs")
        fi
        if [[ $device_mode == "Normal" && $device_type != AppleTV[23]* ]]; then
            if (( device_vers_maj >= 6 )) && [[ $device_name != "iPod nano"* ]]; then
                menu_items+=("Sideload IPA")
            fi
            menu_items+=("App Management")
        fi
        if [[ $device_mode == "Normal" || $device_mode == "none" ]]; then
            menu_items+=("Data Management")
        fi
        if [[ $device_mode != "none" ]]; then
            menu_items+=("Useful Utilities")
        fi
        menu_items+=("Misc Utilities")
        if [[ $device_mode == "Normal" ]] && (( device_vers_maj >= 7 )); then
            menu_items+=("Pair Device")
        fi
        menu_items+=("Exit")
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "Restore/Downgrade" ) menu_restore;;
            "Jailbreak Device" ) device_jailbreak_confirm;;
            "Save SHSH Blobs" ) menu_shsh;;
            "Sideload IPA" ) menu_ipa "$selected";;
            "App Management" ) menu_appmanage;;
            "Data Management" ) menu_datamanage;;
            "Misc Utilities" ) menu_miscutilities;;
            "Useful Utilities" ) menu_usefulutilities;;
            "Attempt Activation" ) device_activate;;
            "Exit Recovery Mode" ) mode="exitrecovery";;
            "Just Boot" )
                if [[ $device_usbliter8 == 1 ]]; then
                    source "../resources/modules/a12a13.sh"
                    menu_justboot_a12a13
                else
                    menu_justboot
                fi
            ;;
            "Pair Device" ) device_pair;;
            "Install TrollStore" )
                print "* This option will install TrollStore to your device using TrollRestore."
                print "* This method of installing TrollStore is compatible with iOS 15.2-15.8.x, 16.0-16.6.1, 16.7 RC, and 17.0."
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                mode="device_trollrestore"
            ;;
            "Exit" ) mode="exit";;
        esac
    done
}

menu_appmanage() {
    local menu_items
    local selected
    local back

    menu_print_info
    print "* For more info about App Management options, go here: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/App-Management"
    while [[ -z "$mode" && -z "$back" ]]; do
        menu_items=()
        if [[ $device_unactivated == 1 ]]; then
            warn "Device is not activated. Most App Management options are not available."
        fi
        if (( device_vers_maj >= 5 )); then
            if [[ $device_vers_maj == 10 ]]; then
                [[ $device_unactivated != 1 ]] && menu_items+=("Install IPA (ideviceinstaller)")
                menu_items+=("Install IPA (appinst)")
            else
                menu_items+=("Install IPA (appinst)")
                [[ $device_unactivated != 1 ]] && menu_items+=("Install IPA (ideviceinstaller)")
            fi
        else
            [[ $device_unactivated != 1 ]] && menu_items+=("Install IPA (ideviceinstaller)")
        fi
        if (( device_vers_maj >= 4 )); then
            menu_items+=("Dump App as IPA" "Dump All Apps as IPA")
        fi
        [[ $device_unactivated != 1 ]] && menu_items+=("List User Apps" "List System Apps" "List All Apps")
        menu_items+=("Go Back")
        print " > Main Menu > App Management"
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "Install IPA"*          ) menu_ipa "$selected";;
            "Dump App as IPA"       ) device_dumpapp;;
            "Dump All Apps as IPA"  ) device_dumpapp all;;
            "List User Apps"        ) device_pair; $ideviceinstaller $(device_udid_arg) list --user;;
            "List System Apps"      ) device_pair; $ideviceinstaller $(device_udid_arg) list --system;;
            "List All Apps"         ) device_pair; $ideviceinstaller $(device_udid_arg) list --all;;
            "Go Back" ) back=1;;
        esac
    done
}

device_ssh_mount() {
    local selected="$1"
    local path="/var/mobile/Media"
    local ip="127.0.0.1"
    local port="-p $ssh_port"

    case $selected in
        *"Raw"*   ) path="/";;
        *"Cydia"* ) path="/var/root/Media/Cydia/AutoInstall";;
    esac
    device_iproxy no-logging
    device_ssh_message
    device_sshpass

    if [[ $device_mode == "none" ]]; then
        log "Trying with Wi-Fi SSH..."
        print "* Make sure that your iOS device and PC/Mac are on the same network."
        if [[ $device_type == AppleTV* ]]; then
            print "* To get your Apple TV's IP Address, go to: Settings -> General -> About"
        else
            print "* To get your iOS device's IP Address, go to: Settings -> Wi-Fi/WLAN -> tap the 'i' or '>' next to your network name"
        fi
        ip=
        port="-p 22"
        until [[ -n $ip ]]; do
            read -p "$(input 'Enter the IP Address of your device: ')" ip
        done
    fi
    device_find_ssh $ip

    if [[ $selected == *"Cydia"* ]]; then
        $ssh $port ${ssh_user}@$ip "mkdir -p $path"
        print "* Place the .deb files you want to install to the mount folder, then reboot the device afterwards."
    fi
    mkdir -p ../mount
    if [[ $platform == "linux" ]]; then
        $sshfs -o ssh_command="$(cd .. && pwd)/bin/linux/$platform_arch/sshpass -p$SSHPASS $(pwd)/ssh -F $(pwd)/ssh_config $port" -d ${ssh_user}@$ip:$path ../mount &>../saved/sshfs.log &
        sshfs_pid=$!
    else
        $dir/sshpass -p$SSHPASS $sshfs -d -F $(pwd)/ssh_config $port ${ssh_user}@$ip:$path ../mount &>../saved/sshfs.log &
        sshfs_pid=$!
    fi

    log "Device's \"$path\" should now be mounted on mount folder."
    print "* If the mount folder is empty, make sure to have run \"Connect to SSH\" at least once."
    print "* Press Enter/Return to unmount the device."
    pause
    umount ../mount 2>/dev/null
    kill $iproxy_pid $sshfs_pid
}

menu_datamanage() {
    local menu_items=("Connect to SSH")
    local selected
    local back

    menu_print_info
    print "* For more info about Data Management options, go here: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Data-Management"
    if [[ -z $sshfs ]]; then
        warn "sshfs not installed. Mount Device options are not available. Install sshfs from your package manager to fix this"
        [[ $platform == "macos" ]] && print "* On macOS, install fuse-t-sshfs. See the wiki page linked above for more details"
    else
        menu_items+=("Mount Device" "Mount Device (Raw File System)")
        if (( device_vers_maj <= 10 )); then
            menu_items+=("Cydia App Install")
        fi
    fi
    if [[ $device_mode == "none" ]]; then
        :
    elif (( device_vers_maj < 4 )); then
        warn "Device is on lower than iOS 4. Backup and Restore options are not available."
    else
        menu_items+=("Backup" "Restore" "Encryption")
    fi
    if (( device_vers_maj >= 9 )); then
        menu_items+=("Erase All Content and Settings")
    fi
    menu_items+=("Go Back")
    while [[ -z "$mode" && -z "$back" ]]; do
        echo
        print " > Main Menu > Data Management"
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "Go Back" ) back=1;;
            "Backup"  )
                print "* A backup of your device will be created. Please see the notes above."
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                mode="device_backup_create"
            ;;
            "Restore" ) menu_backup_restore;;
            "Erase All Content and Settings" ) mode="device_erase";;
            "Mount Device"* | "Cydia App Install" ) device_ssh_mount "$selected";;
            "Connect to SSH" ) device_ssh;;
            "Encryption" ) menu_backup_encryption;;
        esac
    done
}

menu_backup_restore() {
    local menu_items
    local selected
    local back

    while [[ -z "$mode" && -z "$back" ]]; do
        menu_print_info
        local backupdir="../saved/backups"
        local backups=()

        if [[ -d $backupdir ]]; then
            for b in "$backupdir"/*/*; do
                [[ -d $b ]] || continue
                backups+=("${b#"$backupdir"/}")
            done
        fi

        if [[ ${#backups[@]} == 0 ]]; then
            print "* No backups (saved/backups)"
        else
            print "* Backups list (saved/backups):"
            for b in "${backups[@]}"; do
                menu_items+=("$b")
            done
        fi

        menu_items+=("Go Back")
        echo
        print " > Main Menu > Data Management > Restore"
        input "Select option to restore:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "Go Back" ) back=1;;
            * )
                device_backup="$selected"
                print "* The selected backup $device_backup will be restored to the device."
                select_yesno
                if [[ $? != 1 ]]; then
                    device_backup=
                    continue
                fi
                mode="device_backup_restore"
            ;;
        esac
    done
}

menu_backup_encryption() {
    local menu_items
    local selected
    local back

    while [[ -z "$mode" && -z "$back" ]]; do
        menu_print_info
        menu_items=("Encryption On" "Encryption Off" "Change Password" "Go Back")
        echo
        print " > Main Menu > Data Management > Encryption"
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "Encryption On"   ) "$dir/idevicebackup2" $(device_udid_arg) -i encryption on; pause;;
            "Encryption Off"  ) "$dir/idevicebackup2" $(device_udid_arg) -i encryption off; pause;;
            "Change Password" ) "$dir/idevicebackup2" $(device_udid_arg) -i changepw; pause;;
            "Go Back" ) back=1;;
        esac
    done
}

menu_ipa() {
    local menu_items
    local selected
    local back

    ipa_path=
    while [[ -z "$mode" && -z "$back" ]]; do
        menu_items=()
        if [[ $device_mode == "Normal" ]]; then
            menu_items=("Select IPA")
            menu_print_info
            if [[ $1 == "Install IPA (appinst)" ]]; then
                print "* Make sure that appinst and OpenSSH are installed on your device."
            elif [[ $1 == "Install IPA (ideviceinstaller)" ]]; then
                print "* Make sure that AppSync is installed on your device, if the IPA you are installing is cracked."
            else
                print "* Sideload IPA is for iOS 6 and newer. Sideloading will require an Apple ID."
                print "* Your Apple ID and password will only be sent to Apple servers."
                print "* Make sure that your iOS device is connected to the Internet."
                if [[ $platform == "linux" ]] && (( device_vers_maj >= 9 )); then
                    print "* There are 2 options for sideloading, \"using Plumesign\" is recommended."
                fi
                print "* If you have AppSync installed, or are installing an app with a valid"
                print "  signature, go to App Management -> Install IPA (ideviceinstaller) or (appinst) instead."
                if [[ $device_unactivated == 1 ]]; then
                    echo
                    warn "Device is not activated. Sideload IPA option is not available."
                    pause
                    break
                fi
            fi
            echo
            if [[ -n $ipa_path ]]; then
                print "* Selected IPA: $ipa_path"
                if [[ $1 == "Sideload"* ]]; then
                    menu_items+=("Install IPA using Plumesign")
                else
                    menu_items+=("Install IPA")
                fi
            elif [[ $1 == "Install"* ]]; then
                print "* Select IPA file(s) to install (multiple selection)"
            else
                print "* Select IPA file to install"
            fi
        fi
        if [[ $1 == "Sideload"* ]]; then
            menu_items+=("Manage Plumesign Accounts")
        fi
        menu_items+=("Go Back")
        echo
        print " > Main Menu > $1"
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "Select IPA" ) menu_ipa_browse;;
            "Install IPA" )
                if [[ $1 == "Install IPA (ideviceinstaller)" ]]; then
                    device_ideviceinstaller
                else
                    device_appinst
                fi
                pause
            ;;
            "Install IPA using Plumesign" )
                local config_file="$HOME/.config/PlumeImpactor/accounts.json"
                local selected_account="$($jq -r '.selected_account' "$config_file")"
                if [[ -z $selected_account || $selected_account == "null" ]]; then
                    warn "No selected account. Cannot continue. Please add and select the account to use in \"Manage Plumesign Accounts.\""
                    pause
                    continue
                fi
                log "Using the selected account: $selected_account"

                device_pair
                device_udid=$($ideviceinfo $(device_udid_arg) -s -k UniqueDeviceID)
                [[ -z $device_udid ]] && device_udid=$($ideviceinfo $(device_udid_arg) -k UniqueDeviceID)
                if [[ -z $device_udid ]]; then
                    warn "Unable to get device UDID. Cannot continue."
                    pause
                    continue
                fi

                log "Checking registered devices..."
                device_plumesign check
                local registered=$?
                if [[ $registered == 1 ]]; then
                    log "Current device is registered"
                else
                    log "Registering device..."
                    device_plumesign account register-device --udid $device_udid --name $device_type
                    if [[ $? != 0 ]]; then
                        warn "Unable to register device. Please try again later or use a different account."
                        print "* You may also try to remove and re-add your account in \"Manage Plumesign Accounts.\""
                        pause
                        continue
                    fi
                fi

                log "Signing using Plumesign..."
                device_plumesign sign -p "$ipa_path" --apple-id --udid $device_udid -o temp.ipa

                device_pair
                log "Installing IPA using ideviceinstaller..."
                $ideviceinstaller $(device_udid_arg) install temp.ipa
                rm -f temp.ipa
                print "* If you see an error regarding verification, make sure that your iOS device is connected to the Internet."
                pause
            ;;
            "Manage Plumesign Accounts" ) menu_plumesign_accounts;;
            "Go Back" ) back=1;;
        esac
    done
}

menu_plumesign_accounts() {
    local config_file="$HOME/.config/PlumeImpactor/accounts.json"
    local accounts
    local selected_account
    local menu_items
    local selected
    local back

    while [[ -z "$mode" && -z "$back" ]]; do
        accounts=($($jq -r '.accounts | keys[]' "$config_file"))
        selected_account="$($jq -r '.selected_account' "$config_file")"
        [[ -z $selected_account ]] && selected_account="null"
        menu_items=("Select Account" "Add Account" "Remove Account" "Go Back")
        menu_print_info
        print "* Selected Account: $selected_account"
        echo
        case $1 in
            misc ) print " > Misc Utilities > Manage Plumesign Accounts";;
            *    ) print " > Main Menu > Sideload IPA > Manage Plumesign Accounts";;
        esac
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "Select Account" )
                menu_items=()
                for a in "${accounts[@]}"; do
                    menu_items+=("$a")
                done
                menu_items+=("Go Back")
                input "Select account to use:"
                select_option "${menu_items[@]}"
                selected="${menu_items[$?]}"
                case $selected in
                    "Go Back" ) continue;;
                    * ) device_plumesign account switch "$selected";;
                esac
            ;;
            "Add Account" )
                local apple_id=
                local apple_pass=
                log "Enter Apple ID details to continue."
                print "* Your Apple ID and password will only be sent to Apple servers."
                read -p "$(input 'Apple ID: ')" apple_id
                [[ -z $apple_id ]] && continue
                print "* Your password input will not be visible, but it is still being entered."
                read -s -p "$(input 'Password: ')" apple_pass
                [[ -z $apple_pass ]] && continue
                echo
                log "Adding account using Plumesign..."
                device_plumesign account login -u "$apple_id" -p "$apple_pass"
                pause
            ;;
            "Remove Account" )
                menu_items=()
                for a in "${accounts[@]}"; do
                    menu_items+=("$a")
                done
                menu_items+=("Go Back")
                print "* Select account to remove:"
                select_option "${menu_items[@]}"
                selected="${menu_items[$?]}"
                case $selected in
                    "Go Back" ) continue;;
                    * )
                        device_plumesign account switch "$selected"
                        device_plumesign account logout
                        pause
                    ;;
                esac
            ;;
            "Go Back" ) back=1;;
        esac
    done
}

menu_zenity_check() {
    if [[ $platform == "linux" && ! $(command -v zenity) ]]; then
        warn "zenity not found in PATH. Install zenity to have a working file picker."
    fi
}

menu_ipa_browse() {
    local newpath
    input "Select your IPA file(s) in the file selection window."
    menu_zenity_check
    newpath="$($zenity --file-selection --multiple --file-filter='IPA | *.ipa' --title="Select IPA file(s)")"
    [[ -z "$newpath" ]] && read -p "$(input "Enter path to IPA file (or press Enter/Return or Ctrl+C to cancel): ")" newpath
    ipa_path="$newpath"
}

menu_shsh() {
    local menu_items
    local selected
    local back

    device_target_vers=
    device_target_build=
    while [[ -z "$mode" && -z "$back" ]]; do
        menu_items=("Latest iOS ($device_latest_vers)" "Latest iOS ($device_latest_vers) (Baseband Check)")
        # if [[ $device_latest_vers == 27* ]]; then
        #     menu_items+=("iOS 27.2")
        # elif [[ $device_latest_vers == 18* ]]; then
        #     menu_items+=("iOS 18.7.11")
        # fi
        case $device_type in
            iPad4,[12345] | iPhone6,[12] )
                menu_items+=("iOS 10.3.3");;
            iPad[23]* | iPhone4,1 | iPhone5,[12] | iPod5,1 )
                menu_items+=("iOS 8.4.1");;
        esac
        case $device_type in
            iPad2,[123] | iPhone4,1 )
                menu_items+=("iOS 6.1.3");;
            iPhone1,2 | iPhone2,1 | iPod[23],1 )
                menu_items+=("iOS 4.1");;
        esac
        if (( device_proc <= device_proc_32bit )); then
            menu_items+=("Cydia Blobs")
        fi
        if [[ $device_mode != "none" ]]; then
            menu_items+=("Onboard Blobs")
            if (( device_proc <= device_proc_32bit )); then
                menu_items+=("Onboard Blobs (Raw Dump)")
            fi
        fi
        menu_items+=("Convert Raw Dump" "Go Back")
        menu_print_info
        print " > Main Menu > Save SHSH Blobs"
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "Latest iOS"* )
                device_target_vers="$device_latest_vers"
                device_target_build="$device_latset_build"
            ;;
            "iOS 27.2" )
                device_target_vers="27.2"
                device_target_build="24B119"
            ;;
            "iOS 18.7.11" )
                device_target_vers="18.7.11"
                device_target_build="22H384"
            ;;
            "iOS 10.3.3" )
                device_target_vers="10.3.3"
                device_target_build="14G60"
            ;;
            "iOS 8.4.1" )
                device_target_vers="8.4.1"
                device_target_build="12H321"
            ;;
            "iOS 6.1.3" )
                device_target_vers="6.1.3"
                device_target_build="10B329"
            ;;
            "iOS 4.1" )
                device_target_vers="4.1"
                device_target_build="8B117"
            ;;
        esac
        target_vers_maj=$(echo "$device_target_vers" | cut -d. -f1)
        target_vers_min=$(echo "$device_target_vers" | cut -d. -f2)
        case $selected in
            *"Baseband Check"* ) device_pair; shsh_save bbcheck; pause;;
            *"iOS"* ) shsh_save; pause;;
            "Onboard Blobs" ) menu_shsh_onboard;;
            "Onboard Blobs (Raw Dump)" )
                print "* This option will save onboard blobs of your device, but only as a raw dump. You will need to convert them to be usable."
                print "* This option is useful for determining the iBoot version of your device first, to get the correct IPSW for conversion."
                print "* Use the Convert Raw Dump option for converting raw dumps to usable SHSH blobs."
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                shsh_save_onboard dump
                pause
            ;;

            "Cydia Blobs" )
                print "* This option will check if this device has saved blobs in Cydia servers, and proceed to save them if there are any."
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                shsh_save_cydia
                pause
            ;;
            "Convert Raw Dump" ) menu_shsh_convert;;
            "Go Back" ) back=1;;
        esac
    done
}

menu_shsh_onboard() {
    local menu_items
    local selected
    local back

    ipsw_path=
    if (( device_proc > device_proc_32bit )); then
        shsh_save_onboard
        return
    fi
    print "* Enter the build version of your device's current iOS version to dump blobs."
    print "* For powdersn0w/DRA-restored devices, enter the base iOS version used instead."
    device_enter_build
    if [[ -n $device_rd_build ]]; then
        log "Entered build version: $device_rd_build"
        device_target_build="$device_rd_build"
    elif [[ -n $device_build ]]; then
        log "No build version entered, using detected build: $device_build"
        device_target_build="$device_build"
    else
        warn "No build version entered, cannot continue."
        return
    fi

    mode="shsh_save_onboard"
}

menu_shsh_convert() {
    local menu_items
    local selected
    local back
    local build_id

    ipsw_path=
    shsh_path=
    while [[ -z "$mode" && -z "$back" ]]; do
        menu_items=("Select Raw Dump")
        menu_print_info
        if [[ -n $shsh_path ]]; then
            print "* Selected dump: $shsh_path"
            if (( device_proc <= device_proc_32bit )); then
                shsh_onboard_iboot="$(cat "$shsh_path" | strings | grep iBoot | head -1)"
                print "* Raw dump iBoot version: $shsh_onboard_iboot"
                print "* Go here to find the matching iOS version: https://theapplewiki.com/wiki/IBoot_(Bootloader)"
                menu_items+=("Enter Build Version")
            else
                menu_items+=("(*) Convert Raw Dump")
            fi
        else
            print "* Select raw dump file to continue"
        fi
        if [[ -n $build_id ]]; then
            print "* Build version entered: $build_id"
            menu_items+=("(*) Convert Raw Dump")
        elif (( device_proc <= device_proc_32bit )); then
            echo
            print "* Enter build version to continue"
        fi
        menu_items+=("Go Back")
        echo
        print " > Main Menu > Save SHSH Blobs > Convert Raw Dump"
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "Enter Build Version" )
                print "* Enter the build version of the raw dump's iOS version to dump blobs."
                print "* For powdersn0w/DRA-restored devices, enter the base iOS version used instead."
                device_enter_build
                build_id="$device_rd_build"
            ;;
            "Select Raw Dump" ) menu_shshdump_browse;;
            "(*) Convert Raw Dump" )
                rm -f dump.raw
                cp -v "$shsh_path" dump.raw
                device_target_build="$build_id"
                shsh_convert_onboard
                pause
            ;;
            "Go Back" ) back=1;;
        esac
    done
}

menu_restore() {
    local menu_items
    local selected
    local back

    while [[ -z "$mode" && -z "$back" ]]; do
        menu_items=()
        case $device_type in
            iPhone3,* | iPad1,1 | iPod3,1 )
                menu_items+=("powdersn0w (any iOS)");;
        esac
        if [[ $device_can_drav6 == 1 ]]; then
            menu_items+=("DRA v6 (any iOS)")
        fi
        case $device_type in
            iPad4,[12345] | iPhone6,[12] )
                menu_items+=("iOS 10.3.3");;
            iPad2,[1234567] | iPad3,[123456] | iPhone4,1 | iPhone5,[12] | iPod5,1 )
                menu_items+=("iOS 8.4.1");;
        esac
        case $device_type in
            iPad2,[123] | iPhone4,1 )
                menu_items+=("iOS 6.1.3");;
            iPhone2,1 )
                menu_items+=("5.1.1" "4.3.5" "4.1" "3.1.3" "More Options");;
            iPod3,1 )
                menu_items+=("4.1");;
            iPhone1,2 | iPod2,1 )
                menu_items+=("4.1" "3.1.3")
                if [[ $device_type == "iPod2,1" ]] && [[ $device_newbr == 0 || $device_mode == "none" ]]; then
                    menu_items+=("More Options")
                fi
            ;;
        esac
        menu_items+=("Latest iOS ($device_latest_vers)")
        if [[ $device_proc == 1 ]]; then
            menu_items+=("More Options")
        fi
        case $device_type in
            AppleTV2,1 ) menu_items+=("6.1.4");;
            iPod4,1 ) menu_items+=("7.1.2");;
            iPod3,1 ) menu_items+=("6.0" "6.1.3" "6.1.6");;
            iPad1,1 ) menu_items+=("6.1.3" "7.1.2");;
        esac
        if (( device_proc > device_proc_32bit )); then
            menu_items+=("Signed iOS (IPSW must be signed)")
        fi
        if [[ $device_can_powder == 1 && $device_proc != 4 ]]; then
            menu_items+=("Other (powdersn0w $base_vers blobs)")
        fi
        case $device_type in
            iPad2,[123] | iPhone4,1 ) menu_items+=("Other (powdersn0w 5.x blobs)");;
        esac
        if [[ $device_proc != 1 && $device_type != "iPod2,1" && $device_checkm8ipad != 1 ]] &&
           (( device_proc <= device_proc_checkm8 )); then
            menu_items+=("Other (Use SHSH Blobs)")
        fi
        if (( device_proc <= device_proc_32bit )) || [[ $device_usbliter8 == 1 ]]; then
            menu_items+=("Other (Tethered)")
        fi
        if [[ $1 != "ipsw" ]] && (( device_proc < 5 )); then
            menu_items+=("Other (Custom IPSW)")
        fi
        if (( device_proc <= device_proc_32bit )) || [[ $device_type == AppleTV[23]* ]]; then
            menu_items+=("DFU IPSW")
        elif (( device_proc <= device_proc_checkm8 )); then
            menu_items+=("Set Nonce Only")
        fi
        menu_items+=("IPSW Downloader" "Go Back")
        menu_print_info
        if [[ $1 == "ipsw" ]]; then
            print " > Main Menu > Misc Utilities > Create Custom IPSW"
        else
            print " > Main Menu > Restore/Downgrade"
            if [[ $device_proc == 1 ]]; then
                local lower="1.x"
                [[ $device_type == "iPhone1,2" ]] && lower="2.x"
                print "* Select \"Other (Custom IPSW)\" to restore to other iOS versions ($lower to 3.0.x)"
                echo
            elif [[ $device_type == "iPod2,1" && $device_newbr == 0 ]]; then
                print "* Select \"Other (Custom IPSW)\" to restore to other iOS versions (2.1.1 to 3.0)"
                echo
            elif [[ $device_type == "iPhone2,1" && $device_newbr != 0 ]]; then
                print "* Some new bootrom devices might be incompatible with older iOS versions"
                echo
            fi
        fi
        case $device_type in
            iPad2,4      ) print "* iPad2,4 does not support 6.1.3 downgrades, you need blobs for 6.1.3 or 7.1.x"; echo;;
            iPhone5,[34] ) print "* iPhone 5C does not support 8.4.1 downgrades, you need blobs for 8.4.1 or 7.x"; echo;;
        esac
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "" ) :;;
            "Go Back" ) back=1;;
            "Other (Tethered)" )
                if [[ $device_usbliter8 == 1 ]]; then
                    source "../resources/modules/a12a13.sh"
                    menu_ipsw_a12a13_tethered "$selected" "$1"
                else
                    menu_ipsw "$selected" "$1"
                fi
            ;;
            "Other (Custom IPSW)" ) restore_customipsw_confirm;;
            "DFU IPSW" ) device_dfuipsw_confirm $1;;
            "More Options" ) menu_restore_more "$1";;
            "IPSW Downloader" ) menu_ipsw_downloader "$1";;
            7.* )
                case $device_type in
                    iPod4,1 | iPad1,1 ) menu_ipsw_special "$selected" "$1";;
                    * ) menu_ipsw "$selected" "$1";;
                esac
            ;;
            6.* )
                case $device_type in
                    iPod3,1 | iPad1,1 ) menu_ipsw_special "$selected" "$1";;
                    * ) menu_ipsw "$selected" "$1";;
                esac
            ;;
            * ) menu_ipsw "$selected" "$1";;
        esac
    done
}

menu_ipsw_downloader() {
    local menu_items
    local selected
    local back
    local build

    while [[ -z "$back" ]]; do
        menu_items=("Enter Build Version")
        if [[ -n $build ]]; then
            menu_items+=("(*) Start Download")
        fi
        menu_items+=("Go Back")
        menu_print_info
        case $1 in
            misc ) print " > Main Menu > Misc Utilities > IPSW Downloader";;
            ipsw ) print " > Main Menu > Misc Utilities > Create Custom IPSW > IPSW Downloader";;
            *    ) print " > Main Menu > Restore/Downgrade > IPSW Downloader";;
        esac
        print "* To know more about build version, go here: https://theapplewiki.com/wiki/Firmware"
        if [[ -n $build ]]; then
            print "* Build Version entered: $build"
        else
            print "* Enter build version to continue"
        fi
        echo
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "Enter Build Version" )
                print "* Enter the build version of the IPSW you want to download."
                device_enter_build
                build="$device_rd_build"
            ;;
            "(*) Start Download" )
                device_target_build="$build"
                ipsw_download
                log "IPSW downloading is done"
                pause
            ;;
            "Go Back" ) device_rd_build=; back=1;;
        esac
    done
}

menu_restore_more() {
    local menu_items
    local selected
    local back

    while [[ -z "$mode" && -z "$back" ]]; do
        menu_items=()
        case $device_type in
            iPhone2,1 )
                menu_items+=("6.1.3" "6.1.2" "6.1" "6.0.1" "6.0" "5.1" "5.0.1" "5.0")
                menu_items+=("4.3.4" "4.3.3" "4.3.2" "4.3.1" "4.3" "4.2.1")
                menu_items+=("4.0.2" "4.0.1" "4.0" "3.1.2" "3.1" "3.0.1" "3.0")
            ;;
            iPod2,1 ) menu_items+=("4.0.2" "4.0" "3.1.2" "3.1.1");;
        esac
        if [[ $device_proc == 1 ]]; then
            [[ $device_type == "iPhone1,2" ]] && menu_items+=("4.0.2" "4.0.1" "4.0")
            menu_items+=("3.1.2")
            [[ $device_type == "iPod1,1" ]] && menu_items+=("3.1.1") || menu_items+=("3.1")
            # [[ $device_type == iPhone* ]] && menu_items+=("3.0.1")
            # menu_items+=("3.0")
            # menu_items+=("2.2.1" "2.2" "2.1" "2.0.2" "2.0.1" "2.0")
        fi
        menu_items+=("Go Back")
        menu_print_info
        if [[ $1 == "ipsw" ]]; then
            print " > Main Menu > Misc Utilities > Create Custom IPSW"
        else
            print " > Main Menu > Restore/Downgrade"
        fi
        if [[ $device_type == "iPhone2,1" ]]; then
            warn "3.1.x versions listed here might not restore properly"
            if [[ $device_newbr != 0 && $device_mode != "none" ]]; then
                print "* 3.0.x versions are not restorable on new bootrom devices"
                menu_items=("${menu_items[@]::${#menu_items[@]}-3}")
                menu_items+=("Go Back")
            fi
            echo
        fi
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "" ) :;;
            "Go Back" ) back=1;;
            * ) menu_ipsw "$selected" "$1";;
        esac
    done
}

ipsw_latest_set() {
    local newpath
    case $device_type in
        iPad3,[456]    ) ipsw_prefix="iPad_32bit";;
        iPad4,[123456] ) ipsw_prefix="iPad_64bit";;
        iPad6,[34]     ) ipsw_prefix="iPadPro_9.7";;
        iPad6,[78]     ) ipsw_prefix="iPadPro_12.9";;
        iPad7,[12]     ) ipsw_prefix="iPad_Pro_HFR";;
        iPad7,1[12]    ) ipsw_prefix="iPad_10.2";;
        iPad8,[67]     ) ipsw_prefix="iPad_10.2_2020";;
        iPad8,*        ) ipsw_prefix="iPad_A12X_A12Z";;
        iPad11,[1234]  ) ipsw_prefix="iPad_Spring_2019";;
        iPad12,[12]    ) ipsw_prefix="iPad_10.2_2021";;
        iPhone5,[1234] ) ipsw_prefix="iPhone_4.0_32bit";;
        iPhone10,[36]  ) ipsw_prefix="iPhone10,3,iPhone10,6";;
        iPhone11,[246] ) ipsw_prefix="iPhone11,2,iPhone11,4,iPhone11,6";;
        iPhone12,[35]  ) ipsw_prefix="iPhone12,3,iPhone12,5";;
        iPod[79],1     ) ipsw_prefix="iPodtouch";;
        iPad4,[789] | iPad5,*    ) ipsw_prefix="iPad_64bit_TouchID";;
        iPad6,1[12] | iPad7,[56] ) ipsw_prefix="iPad_64bit_TouchID_ASTC";;
        iPhone6,[12] | iPhone8,4 ) ipsw_prefix="iPhone_4.0_64bit";;
        iPhone7,1 | iPhone8,2    ) ipsw_prefix="iPhone_5.5";;
        iPhone7,2 | iPhone8,1    ) ipsw_prefix="iPhone_4.7";;
        iPhone9,[13] | iPhone10,[14] ) ipsw_prefix="iPhone_4.7_P3";;
        iPhone9,[24] | iPhone10,[25] ) ipsw_prefix="iPhone_5.5_P3";;
        * ) ipsw_prefix="${device_type}";;
    esac
    newpath="$ipsw_prefix"
    newpath+="_${device_latest_vers}_${device_latest_build}"
    ipsw_dfuipsw="../${newpath}_DFUIPSW"
    newpath+="_Restore"
    ipsw_latest_path="$newpath"
}

ipsw_hwmodel_set() {
    local hwmodel
    case $device_type in
        iPhone5,[12] ) hwmodel="iphone5";;
        iPhone5,[34] ) hwmodel="iphone5b";;
        iPad3,[456] ) hwmodel="ipad3b";;
        iPhone6,*   ) hwmodel="iphone6";;
        iPhone7,*   ) hwmodel="iphone7";;
        iPhone8,4   ) hwmodel="iphone8b";;
        iPhone8,*   ) hwmodel="iphone8";;
        iPhone9,*   ) hwmodel="iphone9";;
        iPhone10,[36] ) hwmodel="iphone10b";;
        iPhone10,*  ) hwmodel="iphone10";;
        iPhone11,8  ) hwmodel="iphone11b";;
        iPhone11,*  ) hwmodel="iphone11";;
        iPhone12,1  ) hwmodel="iphone12b";;
        iPhone12,8  ) hwmodel="iphone12c";;
        iPhone12,*  ) hwmodel="iphone12";;
        iPad4,[123] ) hwmodel="ipad4";;
        iPad4,[456] ) hwmodel="ipad4b";;
        iPad4,[789] ) hwmodel="ipad4bm";;
        iPad5,[12]  ) hwmodel="ipad5";;
        iPad5,[34]  ) hwmodel="ipad5b";;
        iPad6,[34]  ) hwmodel="ipad6b";;
        iPad6,[78]  ) hwmodel="ipad6d";;
        iPad6,1[12] ) hwmodel="ipad6f";;
        iPad7,[56]  ) hwmodel="ipad7b";;
        iPad7,1[12] ) hwmodel="ipad7c";;
        iPad7,*     ) hwmodel="ipad7";;
        iPad11,[67] ) hwmodel="ipad11b";;
        iPad11,*    ) hwmodel="ipad11";;
        iPad12,*    ) hwmodel="ipad12p";;
        *           ) hwmodel="$device_model";;
    esac
    ipsw_hwmodel="$hwmodel"
}

menu_ipsw() {
    local menu_items
    local selected
    local back
    local newpath
    local nav
    local start="(*) "
    local can_start
    local base_vers="$base_vers"

    if [[ $2 == "ipsw" ]]; then
        nav=" > Main Menu > Misc Utilities > Create Custom IPSW > $1"
        start+="Create IPSW"
    elif [[ $2 == "fourthree" ]]; then
        nav=" > Main Menu > FourThree Utility > Step 1: Restore"
        start+="Start Restore"
    elif [[ $1 == "Set Nonce Only" ]]; then
        nav=" > Main Menu > Restore/Downgrade > $1"
        start+="Set Nonce"
        device_target_setnonce=1
    else
        nav=" > Main Menu > Restore/Downgrade > $1"
        start+="Start Restore"
    fi

    while [[ -z "$mode" && -z "$back" ]]; do
        case $1 in
            "iOS 10.3.3" )
                device_target_vers="10.3.3"
                device_target_build="14G60"
            ;;
            "iOS 8.4.1" )
                device_target_vers="8.4.1"
                device_target_build="12H321"
            ;;
            "iOS 6.1.3" )
                device_target_vers="6.1.3"
                device_target_build="10B329"
            ;;
            "iOS 4.1" )
                device_target_vers="4.1"
                device_target_build="8B117"
            ;;
            "Latest iOS"* )
                device_target_vers="$device_latest_vers"
                device_target_build="$device_latest_build"
            ;;
            [65432]* )
                device_target_vers="$1"
                if [[ $device_type == "iPhone2,1" && $1 != "4.1" ]]; then
                    ipsw_cancustomlogo=1
                fi
                if [[ $device_type == "iPod2,1" && $device_newbr == 0 ]] &&
                   [[ $1 == "4.0"* || $1 == "3.1"* ]]; then
                    ipsw_cancustomlogo=1
                    ipsw_24o=1
                fi
                if [[ $device_type == "iPod2,1" && $device_mode == "none" && $1 != "3.1.3" ]] &&
                   [[ $1 == "4.0"* || $1 == "3.1"* ]]; then
                    ipsw_cancustomlogo=1
                    ipsw_24o=1
                fi
            ;;
        esac
        target_vers_maj=$(echo "$device_target_vers" | cut -d. -f1)
        target_vers_min=$(echo "$device_target_vers" | cut -d. -f2)
        if [[ $device_imei == "9900"* || $device_activationissue == 1 ]] && (( target_vers_maj <= 7 )) &&
           [[ $device_auto_actrec != 2 ]]; then
            ipsw_canhacktivate=1
        fi
        if [[ $device_proc == 1 ]]; then
            ipsw_cancustomlogo=1
        fi
        case $1 in
            "6.1.4" ) device_target_build="10B809";; # appletv
            "6.1.3" ) device_target_build="10B329";;
            "6.1.2" ) device_target_build="10B146";;
            "6.1"   ) device_target_build="10B141";;
            "6.0.1" ) device_target_build="10A523";;
            "6.0"   ) device_target_build="10A403";;
            "5.1.1" ) device_target_build="9B206";;
            "5.1"   ) device_target_build="9B176";;
            "5.0.1" ) device_target_build="9A405";;
            "5.0"   ) device_target_build="9A334";;
            "4.3.5" ) device_target_build="8L1";;
            "4.3.4" ) device_target_build="8K2";;
            "4.3.3" ) device_target_build="8J2";;
            "4.3.2" ) device_target_build="8H7";;
            "4.3.1" ) device_target_build="8G4";;
            "4.3"   ) device_target_build="8F190";;
            "4.2.1" )
                device_target_build="8C148"
                if [[ $device_type == "iPhone2,1" ]]; then
                    device_target_build+="a"
                fi
            ;;
            "4.1"   ) device_target_build="8B117";;
            "4.0.2" ) device_target_build="8A400";;
            "4.0.1" ) device_target_build="8A306";;
            "4.0"   ) device_target_build="8A293";;
            "3.1.3" ) device_target_build="7E18";;
            "3.1.2" ) device_target_build="7D11";;
            "3.1.1" ) device_target_build="7C145";;
            "3.1"   ) device_target_build="7C144";;
            "3.0.1" ) device_target_build="7A400";;
            "3.0"   ) device_target_build="7A341";;
            "2.2.1" ) device_target_build="5H11";;
            "2.2"   ) device_target_build="5G77";;
            "2.1.1" ) device_target_build="5F137";;
            "2.1"   ) device_target_build="5F136";;
            "2.0.2" ) device_target_build="5C1";;
            "2.0.1" ) device_target_build="5B108";;
            "2.0"   ) device_target_build="5A347";;
        esac
        if [[ $device_type == "iPod2,1" ]]; then
            case $1 in
                "2.2.1" ) device_target_build="5H11a";;
                "2.2"   ) device_target_build="5G77a";;
                "2.1.1" ) device_target_build="5F138";;
            esac
        fi
        ipsw_latest_set
        if [[ $device_target_vers == "$device_latest_vers" ]]; then
            newpath="$ipsw_latest_path"
        else
            case $device_type in
                iPad4,[12345] ) newpath="iPad_64bit";;
                iPhone6,[12]  ) newpath="iPhone_4.0_64bit";;
                * ) newpath="${device_type}";;
            esac
            newpath+="_${device_target_vers}_${device_target_build}"
            ipsw_custom_set $newpath
            newpath+="_Restore"
        fi
        if [[ $1 == "Other (Use SHSH Blobs)" || $1 == "Set Nonce Only" ]]; then
            device_target_other=1
        elif [[ $1 == *"powdersn0w"* ]]; then
            device_target_powder=1
            if [[ $device_proc == 4 ]]; then
                device_base_vers="$device_latest_vers"
                device_base_build="$device_latest_build"
            elif [[ $1 == *"5.x"* ]]; then
                base_vers="5.x"
                base_vers_temp="5.x"
                check_vers_temp="5"
            fi
        elif [[ $1 == *"DRA v6"* ]]; then
            device_target_powder=1
            device_target_drav6=1
            case $device_type in
                iPhone2,1 | iPod4,1 )
                    device_base_vers="$device_latest_vers"
                    device_base_build="$device_latest_build"
                ;;
                iPad2,[123] | iPhone4,1 )
                    device_base_vers="6.1.3"
                    device_base_build="10B329"
                ;;
            esac
            base_vers="$device_base_vers"
        elif [[ $1 == *"Tethered"* ]]; then
            device_target_tethered=1
        elif [[ -n $device_target_vers && -e "../$newpath.ipsw" ]]; then
            ipsw_verify "../$newpath" "$device_target_build" #nopause
            if [[ $? == 0 ]]; then
                ipsw_path="../$newpath"
            fi
        fi

        menu_items=("Select Target IPSW")
        menu_print_info
        print "* Only select unmodified IPSW for the selection. Do not select custom IPSWs"
        echo
        if [[ $1 == *"powdersn0w"* || $1 == *"DRA v6"* ]]; then
            menu_items+=("Select Base IPSW")
            if [[ -n $device_base_vers && -z $ipsw_base_path ]]; then
                menu_items+=("Download Base IPSW")
            fi
            if [[ -n $ipsw_path ]]; then
                print "* Selected Target IPSW: $ipsw_path.ipsw"
                print "* Target Version: $device_target_vers-$device_target_build"
                ipsw_print_warnings powder
                ipsw_cancustomlogo2=
                case $device_target_vers in
                    [456]* ) ipsw_cancustomlogo2=1;;
                esac
            else
                print "* Select Target IPSW to continue"
                local lo=6.0
                local hi=9.3.5
                case $device_type in
                    iPhone3,1 ) lo=4.0; hi=7.1.2;;
                    iPhone3,2 ) lo=6.0; hi=7.1.2;;
                    iPhone3,3 ) lo=4.2.6; hi=7.1.2;;
                    iPhone4,1 ) lo=5.0;;
                    iPad2,[123] ) lo=4.3;;
                    iPad2,4 | iPad3,[123] ) lo=5.1;;
                    iPhone5,[34] ) lo=7.0;;
                    iPad1,1 ) lo=3.2; hi=5.1;;
                    iPod3,1 ) lo=3.1.1; hi=5.1;;
                    iPod4,1 ) lo=4.1; hi=6.1.5;;
                esac
                [[ $device_proc == 6 ]] && hi="$device_latest_vers"
                print "* Supported iOS versions: $lo to $hi"
            fi
            echo
            local text2="(iOS $base_vers)"
            if [[ -n $ipsw_base_path ]]; then
                print "* Selected Base IPSW $text2: $ipsw_base_path.ipsw"
                print "* Base Version: $device_base_vers-$device_base_build"
                if [[ $ipsw_base_validate == 0 ]]; then
                    print "* Selected Base IPSW is validated"
                else
                    warn "Selected Base IPSW failed validation, proceed with caution"
                fi
                if [[ $device_proc != 4 ]] && ! ipsw_base_signed; then
                    menu_items+=("Select Base SHSH")
                fi
                echo
            else
                print "* Select Base IPSW $text2 to continue"
                echo
            fi
            if [[ -n $base_vers_temp ]]; then
                warn "This option is experimental and may have deep sleep issues on some target versions."
                echo
            elif [[ $device_target_drav6 == 1 ]] && [[ $device_type == "iPad2,2" || $device_type == "iPad2,3" ]]; then
                warn "This option is experimental and may have very low success rates booting."
                echo
            fi
            if [[ $device_proc == 4 ]] || ipsw_base_signed; then
                shsh_path=1
            else
                if [[ -n $shsh_path ]]; then
                    print "* Selected Base SHSH $text2: $shsh_path"
                    if [[ $shsh_validate == 0 ]]; then
                        print "* Selected SHSH file is validated"
                    else
                        warn "Selected SHSH file failed validation, proceed with caution"
                        if (( device_proc < 5 )); then
                            warn "Validation might be a false negative for A4 and older devices."
                        fi
                        echo
                    fi
                elif [[ $2 != "ipsw" ]]; then
                    print "* Select Base SHSH $text2 to continue"
                    echo
                fi
            fi
            if [[ -n $device_bootargs ]]; then
                print "* Custom Bootargs: $device_bootargs"
            else
                print "* You may enter custom bootargs (optional, experimental option)"
                print "* Default Bootargs: $device_bootargs_default"
            fi
            echo
            menu_items+=("Custom Bootargs")
            if [[ -n $ipsw_path && -n $ipsw_base_path ]] && [[ -n $shsh_path || $2 == "ipsw" ]]; then
                can_start=1
            fi

        elif [[ $2 == "fourthree" ]]; then
            menu_items+=("Download Target IPSW" "Select Base IPSW")
            if [[ -n $ipsw_path ]]; then
                print "* Selected Target IPSW (iOS 6.1.3): $ipsw_path.ipsw"
                ipsw_print_warnings
            else
                print "* Select Target IPSW (iOS 6.1.3) to continue"
            fi
            echo
            if [[ -n $ipsw_base_path ]]; then
                print "* Selected Base IPSW (iOS 4.3.x): $ipsw_base_path.ipsw"
                print "* Base Version: $device_base_vers-$device_base_build"
                if [[ $ipsw_base_validate == 0 ]]; then
                    print "* Selected Base IPSW is validated"
                else
                    warn "Selected Base IPSW failed validation, proceed with caution"
                fi
                echo
            else
                print "* Select Base IPSW (iOS 4.3.x) to continue"
                echo
            fi
            if [[ -n $ipsw_path && -n $ipsw_base_path ]]; then
                can_start=1
            fi

        elif [[ $1 == *"Tethered"* ]]; then
            if [[ -n $ipsw_path ]]; then
                print "* Selected Target IPSW: $ipsw_path.ipsw"
                print "* Target Version: $device_target_vers-$device_target_build"
                ipsw_print_warnings
            else
                print "* Select Target IPSW to continue"
            fi
            echo
            warn "This is a tethered downgrade. Not recommended unless you know what you are doing."
            print "* For more info, go to: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Restore-Downgrade and read the \"Other (Tethered)\" section"
            if [[ -n $ipsw_path ]]; then
                can_start=1
            fi
            echo

        elif [[ $1 == "Signed iOS"* ]]; then
            if [[ -n $ipsw_path ]]; then
                print "* Selected Target IPSW: $ipsw_path.ipsw"
                print "* Target Version: $device_target_vers-$device_target_build"
                ipsw_print_warnings
                can_start=1
                device_target_signed=1
            else
                print "* Select Target IPSW to continue"
            fi
            echo

        elif [[ $1 == "Other"* || $1 == "Set Nonce Only" ]]; then
            # menu for other (shsh) restores
            if [[ -n $ipsw_path ]]; then
                print "* Selected Target IPSW: $ipsw_path.ipsw"
                print "* Target Version: $device_target_vers-$device_target_build"
                ipsw_print_warnings
                menu_items+=("Select Target SHSH")
            else
                print "* Select Target IPSW to continue"
            fi
            if (( device_proc >= 9 )) && [[ $device_type != "iPhone10"* ]]; then
                print "* It is recommended to use turdus merula instead: https://sep.lol/"
            fi
            echo
            if [[ -n $shsh_path ]]; then
                print "* Selected Target SHSH: $shsh_path"
                if (( device_proc > 6 )); then
                    shsh_generator=$(cat "$shsh_path" | grep "<string>0x" | cut -c10-27)
                    print "* Generator: $shsh_generator"
                fi
                if [[ $shsh_validate == 0 ]]; then
                    print "* Selected SHSH file is validated"
                elif [[ $device_proc == 6 && $target_vers_maj == 10 ]]; then
                    warn "Validation does not work for 32-bit iOS 10 blobs."
                else
                    warn "Selected SHSH file failed validation, proceed with caution"
                    if (( device_proc > device_proc_32bit )); then
                        print "* If this is an OTA/onboard/factory blob, it may be fine to use for restoring"
                    elif (( device_proc < 5 )); then
                        warn "Validation might be a false negative for A4 and older devices."
                    fi
                fi
                if (( device_proc > device_proc_32bit )); then
                    print "* Note: For OTA/onboard/factory blobs, try enabling the skip-blob flag"
                    print "* The skip-blob flag can also help if the restore fails with validated blobs"
                fi
                echo

            elif [[ $2 != "ipsw" ]]; then
                print "* Select Target SHSH to continue"
                echo
            fi
            if [[ -n $ipsw_path ]] && [[ -n $shsh_path || $2 == "ipsw" ]]; then
                can_start=1
            fi

        else
            # menu for ota/latest versions
            menu_items+=("Download Target IPSW")
            if [[ -n $ipsw_path ]]; then
                print "* Selected Target IPSW: $ipsw_path.ipsw"
                ipsw_print_warnings
                can_start=1
            else
                print "* Select $1 IPSW to continue"
            fi
            if [[ $ipsw_canhacktivate == 1 ]] && [[ $device_type == "iPhone2,1" || $device_proc == 1 ]]; then
                print "* Hacktivation is supported for this restore"
            fi
            echo
        fi

        if [[ $ipsw_cancustomlogo == 1 || $ipsw_cancustomlogo2 == 1 ]]; then
            print "* You can select your own custom logo and recovery image. This is optional and an experimental option"
            if [[ $ipsw_cancustomlogo2 == 1 ]]; then
                print "* Note: The images must be in PNG format, and up to your device resolution"
            else
                print "* Note: The images must be in PNG format, and up to 320x480 resolution"
            fi
            print "* Note 2: The custom images might not work, current support is spotty"
            if [[ -n $ipsw_customlogo ]]; then
                print "* Custom Apple logo: $ipsw_customlogo"
            else
                print "* No custom Apple logo selected"
            fi
            if [[ -n $ipsw_customrecovery ]]; then
                print "* Custom recovery logo: $ipsw_customrecovery"
            else
                print "* No custom recovery logo selected"
            fi
            menu_items+=("Select Apple Logo" "Select Recovery Logo")
            echo
        fi
        menu_items+=("Configure IPSW Options")
        if [[ $can_start == 1 ]]; then
            if [[ $device_target_vers == "$device_latest_vers" || $device_target_signed == 1 ]] &&
               [[ $device_mode != "none" && -z $2 ]]; then
                menu_items+=("(*) Start Update")
            fi
            menu_items+=("$start")
        fi
        menu_items+=("Go Back")

        if [[ $device_use_bb != 0 && $device_type != "$device_disable_bbupdate" ]] &&
           [[ $device_proc == 5 || $device_proc == 6 ]]; then
            print "* This restore will use $device_use_vers baseband"
            echo
        elif [[ $device_use_bb2 == 1 ]]; then
            if [[ $device_target_vers == "$device_latest_vers" ]]; then
                print "* This restore will use $device_use_vers baseband if the jailbreak option is disabled"
                echo
            elif [[ $device_proc == 1 || $device_target_vers == "4.1" ]] && [[ $device_type != "iPhone3,"* ]]; then
                print "* This restore will have baseband update disabled if the jailbreak option is enabled"
                echo
            else
                print "* This restore will have baseband update disabled"
                echo
            fi
        elif [[ $device_use_bb2 == 2 ]]; then
            if [[ $device_target_vers == "$device_latest_vers" ]]; then
                print "* This restore will use $device_use_vers baseband"
                echo
            else
                print "* This restore will have baseband update disabled"
                echo
            fi
        fi

        print "$nav"
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "(*) Create IPSW" ) mode="custom-ipsw";;
            "$start" ) mode="downgrade";;
            "(*) Start Update" )
                print "* The \"Start Update\" will perform an update to your device without clearing device data."
                print "* One usage of this is to carry over activation to the latest iOS version."
                warn "This option should NOT be used if your device is jailbroken."
                if (( device_proc <= device_proc_32bit )); then
                    warn "This option is not recommended to be used unless you know what you are doing."
                fi
                echo
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                mode="restore-update"
            ;;
            "Select Target IPSW" ) menu_ipsw_browse "$1";;
            "Select Base IPSW" ) menu_ipsw_browse "base";;
            "Select Target SHSH" ) menu_shsh_browse "$1";;
            "Select Base SHSH" ) menu_shsh_browse "base";;
            "Download Target IPSW" ) ipsw_download "../$newpath";;
            "Download Base IPSW" ) ipsw_download "../${device_type}_${device_base_vers}_${device_base_build}_Restore" base;;
            "Select Apple Logo" ) menu_logo_browse "boot";;
            "Select Recovery Logo" ) menu_logo_browse "recovery";;
            "Custom Bootargs" ) read -p "$(input 'Enter custom bootargs: ')" device_bootargs;;
            "Configure IPSW Options" )
                ipsw_preference_set
                ipsw_configured_options=1
            ;;
            "Go Back" )
                back=1

                ipsw_preference_reset
                ipsw_24o=
                ipsw_cancustomlogo=
                ipsw_cancustomlogo2=
                ipsw_customlogo=
                ipsw_customrecovery=
                ipsw_path=
                ipsw_base_path=
                shsh_path=
                device_target_vers=
                device_target_build=
                device_base_vers=
                device_base_build=
                device_target_other=
                device_target_powder=
                device_target_tethered=
                device_bootargs=
                device_target_drav6=
                device_target_signed=
                base_vers_temp=
                check_vers_temp=
            ;;
        esac
    done
}

menu_ipsw_special() {
    local menu_items
    local selected
    local back
    local newpath
    local nav
    local start="(*) "
    local base_text
    local target_text

    if [[ $2 == "ipsw" ]]; then
        nav=" > Main Menu > Misc Utilities > Create Custom IPSW > $1"
        start+="Create IPSW"
    else
        nav=" > Main Menu > Restore/Downgrade > $1"
        start+="Start Restore"
    fi

    while [[ -z "$mode" && -z "$back" ]]; do
        device_target_vers="$1"
        case $device_type in
            iPad1,1 ) device_type_special="iPad2,1"; device_model_special="k93";;
            iPod3,1 ) device_type_special="iPhone2,1"; device_model_special="n88";;
            iPod4,1 ) device_type_special="iPhone3,3"; device_model_special="n92";;
        esac
        case $1 in
            7.1.2 ) device_target_build="11D257";;
            6.1.6 ) device_target_build="10B500";;
            6.1.3 ) device_target_build="10B329";;
            6.0   ) device_target_build="10A403";;
        esac
        all_flash_special="Firmware/all_flash/all_flash.${device_model_special}ap.production"
        device_base_vers="$device_latest_vers"
        device_base_build="$device_latest_build"
        target_vers_maj=$(echo "$device_target_vers" | cut -d. -f1)
        target_vers_min=$(echo "$device_target_vers" | cut -d. -f2)
        base_text="$device_type-$device_base_vers"
        target_text="$device_type_special-$device_target_vers"
        ipsw_latest_set

        menu_print_info
        print "* Only select unmodified IPSW for the selection. Do not select custom IPSWs"
        echo

        if [[ -n $ipsw_path ]]; then
            print "* Selected Target IPSW ($target_text): $ipsw_path.ipsw"
            ipsw_print_warnings
        else
            print "* Select Target IPSW ($target_text) to continue"
        fi
        echo
        if [[ -n $ipsw_base_path ]]; then
            print "* Selected Base IPSW ($base_text): $ipsw_base_path.ipsw"
            if [[ $ipsw_base_validate == 0 ]]; then
                print "* Selected Base IPSW is validated"
            else
                warn "Selected Base IPSW failed validation, proceed with caution"
            fi
        else
            print "* Select Base IPSW ($base_text) to continue"
        fi
        echo
        case $1 in
            7.* )
                case $device_type in
                    iPad1,1 ) print "* iOS 7 on iPad 1 is based on ipad-1-ios-7 by amy-and-nicole and pwnerblu: https://github.com/amy-and-nicole/ipad-1-ios-7";;
                    iPod4,1 ) print "* iOS 7 on touch 4 device features are fixed thanks to contributions by pwnerblu and Peterdobby";;
                esac
            ;;
            6.* ) print "* iOS 6 on touch 3/iPad 1 uses SundanceInH2A by NyanSatan: https://github.com/NyanSatan/SundanceInH2A";;
        esac
        menu_items=("Select Target IPSW" "Select Base IPSW" "Download Target IPSW" "Download Base IPSW" "Configure IPSW Options")
        if [[ -n $ipsw_path && -n $ipsw_base_path ]]; then
            menu_items+=("$start")
        fi
        menu_items+=("Go Back")

        print "$nav"
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "(*) Create IPSW" ) mode="custom-ipsw";;
            "$start" )
                ipsw_actrec=
                mode="downgrade"
            ;;
            "Select Target IPSW" ) menu_ipsw_browse "special";;
            "Select Base IPSW" ) menu_ipsw_browse "base";;
            "Download Target IPSW" ) ipsw_download "../${device_type_special}_${device_target_vers}_${device_target_build}_Restore" special;;
            "Download Base IPSW" ) ipsw_download "../$ipsw_latest_path" latest;;
            "Configure IPSW Options" )
                ipsw_preference_set
                ipsw_configured_options=1
            ;;
            "Go Back" )
                back=1

                ipsw_preference_reset
                ipsw_path=
                ipsw_base_path=
                device_type_special=
                device_model_special=
                device_target_tethered=
            ;;
        esac
    done
}
ipsw_print_warnings() {
    if [[ $ipsw_validate == 0 ]]; then
        print "* Selected Target IPSW is validated"
    elif [[ $ipsw_isbeta == 1 ]]; then
        warn "Selected Target IPSW is a beta version, proceed with caution"
    else
        warn "Selected Target IPSW failed validation, proceed with caution"
    fi
    if [[ $device_target_vers == "9.3"* && $ipsw_actrec == 1 ]]; then
        warn "Activation records stitching does not work for iOS 9.3+ versions, use iOS 9.2.1 or lower instead when possible."
    fi
    if [[ $1 == "powder" ]]; then
        case $device_target_build in
            8[ABC]* ) warn "iOS 4.2.1 and lower are hit or miss. It may not restore/boot properly";;
            8*  ) [[ $device_type == "iPhone3,"* || $device_proc == 5 ]] && warn "Not all devices support iOS 4 versions. It may not restore/boot properly";;
            7[CDE]* ) warn "Not all devices support iOS 3 versions. It may not restore/boot properly";;
        esac
        return
    fi
    case $device_type in
        iPhone3,1 | iPod4,1 )
            if [[ $device_target_vers == "4.2.1" ]]; then
                warn "iOS 4.2.1 for $device_type might fail to boot after the restore/jailbreak."
                print "* It is recommended to select another version instead."
            elif [[ $device_target_build == "8B118" ]]; then
                warn "iOS 4.1 (8B118) for iPod4,1 might fail to boot after the restore/jailbreak."
                print "* It is recommended to select 8B117 or another version instead."
            fi
        ;;
        iPhone2,1 )
            if [[ $device_target_vers == "3.0"* && $device_newbr != 0 ]]; then
                warn "3.0.x versions are for old bootrom devices only. It will fail to restore/boot if your device is not compatible."
                print "* It is recommended to select 3.1 or newer instead."
            fi
        ;;
    esac
}

ipsw_version_set() {
    local newpath="$1"
    local vers
    local build

    log "Getting version from IPSW"
    file_extract_from_archive "$newpath.ipsw" Restore.plist
    chmod 644 Restore.plist
    vers="$($PlistBuddy -c "Print ProductVersion" Restore.plist | tr -d '"')"
    build="$($PlistBuddy -c "Print ProductBuildVersion" Restore.plist | tr -d '"')"

    if [[ $2 == "base" ]]; then
        device_base_vers="$vers"
        device_base_build="$build"
    else
        device_target_vers="$vers"
        device_target_build="$build"
        target_vers_maj=$(echo "$device_target_vers" | cut -d. -f1)
        target_vers_min=$(echo "$device_target_vers" | cut -d. -f2)
    fi
}

ipsw_custom_set() {
    if [[ $ipsw_fourthree == 1 ]]; then
        ipsw_custom="../${device_type}_${device_target_vers}_${device_target_build}_FourThree"
        return
    fi

    ipsw_custom="../${device_type}"
    ipsw_custom+="_${device_target_vers}_${device_target_build}_Custom"
    if [[ -n $1 ]]; then
        ipsw_custom="../$1_Custom"
    fi

    if [[ $ipsw_actrec == 1 ]]; then
        ipsw_custom+="A"
    fi
    if [[ $device_deadbb == 1 ]]; then
        ipsw_custom+="D"
    elif [[ $device_type == "$device_disable_bbupdate" ]]; then
        ipsw_custom+="B"
    fi
    if [[ $ipsw_gasgauge_patch == 1 ]]; then
        ipsw_custom+="G"
    fi
    if [[ $ipsw_hacktivate == 1 ]]; then
        ipsw_custom+="H"
    fi
    if [[ $ipsw_jailbreak == 1 ]]; then
        ipsw_custom+="J"
    fi
    if [[ -n $ipsw_customlogo || -n $ipsw_customrecovery ]]; then
        ipsw_custom+="L"
    fi
    if [[ $ipsw_24o == 1 ]]; then
        ipsw_custom+="O"
    fi
    if [[ $device_target_powder == 1 ]]; then
        ipsw_custom+="P"
        if [[ $device_base_vers == "7.0"* ]]; then
            ipsw_custom+="0"
        elif [[ $device_target_drav6 == 1 ]]; then
            ipsw_custom+="6"
        fi
    fi
    if [[ $device_target_tethered == 1 ]]; then
        ipsw_custom+="T"
    fi
    if [[ $ipsw_verbose == 1 ]]; then
        ipsw_custom+="V"
    fi
    if [[ $ipsw_actrec == 1 ]] ||
       [[ $device_type == "$device_disable_bbupdate" && $device_deadbb != 1 ]]; then
        ipsw_custom+="-$device_ecid"
    fi
}

menu_logo_browse() {
    local newpath
    input "Select your $1 image file in the file selection window."
    menu_zenity_check
    newpath="$($zenity --file-selection --file-filter='PNG | *.png' --title="Select $1 image file")"
    [[ ! -s "$newpath" ]] && read -p "$(input "Enter path to $1 image file (or press Enter/Return or Ctrl+C to cancel): ")" newpath
    [[ ! -s "$newpath" ]] && return
    log "Selected $1 image file: $newpath"
    case $1 in
        "boot" ) ipsw_customlogo="$newpath";;
        "recovery" ) ipsw_customrecovery="$newpath";;
    esac
}

ipsw_print_1415warn() {
    warn "Please read: You will need to follow a guide regarding activation files before and after the restore."
    print "* You will encounter issues activating if you do not follow this."
    print "* Link to guide: https://gist.github.com/pixdoet/2b58cce317a3bc7158dfe10c53e3dd32"
    warn "You will also have several issues after the restore itself. Broken features include:"
    print "* SMS/iMessage, VPN, Face ID, Touch ID resets, sideloading (use TrollStore instead), and potentially other features"
}

ipsw_print_16warn() {
    warn "Please read: You will have some issues after the restore itself. Broken features include:"
    print "* SMS/iMessage, Face ID, and potentially other features."
    print "* There is a fix for Messages available. Go to FutureRestore Support Discord server for more details."
}

menu_ipsw_browse() {
    local versionc
    local newpath
    local text="Target"
    local picker
    local scan
    local check_vers="$check_vers"
    local base_vers="$base_vers"
    if [[ $ipsw_fourthree == 1 ]]; then
        check_vers="4.3"
        base_vers="4.3.x"
    elif [[ $device_target_drav6 == 1 ]]; then
        check_vers="$device_base_vers"
        base_vers="$device_base_vers"
    elif [[ -n $base_vers_temp ]]; then
        check_vers="$check_vers_temp"
        base_vers="$base_vers_temp"
    fi

    ipsw_latest_set
    local menu_items=($(ls ../*$device_type_lower*restore.ipsw $HOME/Downloads/*$device_type_lower*restore.ipsw 2>/dev/null))
    menu_items+=($(ls ../*$device_type*Restore.ipsw $HOME/Downloads/*$device_type*Restore.ipsw 2>/dev/null))
    [[ $ipsw_prefix != "$device_type" ]] && menu_items+=($(ls ../${ipsw_prefix}_1*Restore.ipsw $HOME/Downloads/${ipsw_prefix}_1*Restore.ipsw 2>/dev/null))
    if [[ $1 == "base" ]]; then
        text="Base"
        scan="${device_type_lower}_${check_vers}*restore.ipsw"
        menu_items=($(ls ../$scan $HOME/Downloads/$scan 2>/dev/null))
        scan="${device_type}_${check_vers}*Restore.ipsw"
        menu_items+=($(ls ../$scan $HOME/Downloads/$scan 2>/dev/null))
    elif [[ $1 == "special" ]]; then
        scan="${device_type_special}_${device_target_vers}_${device_target_build}_Restore.ipsw"
        menu_items=($(ls ../$scan $HOME/Downloads/$scan 2>/dev/null))
    fi
    case $1 in
        "iOS 10.3.3"  ) versionc="10.3.3";;
        "iOS 8.4.1"   ) versionc="8.4.1";;
        "iOS 6.1.3"   ) versionc="6.1.3";;
        "iOS 4.1"     ) versionc="4.1";;
        "Latest iOS"* ) versionc="$device_latest_vers";;
        [6543].* ) versionc="$1";;
        "custom" ) text="Custom";;
    esac
    if [[ $1 == "custom" ]]; then
        menu_items=()
    elif [[ $versionc == "$device_latest_vers" ]]; then
        menu_items+=($(ls ../${ipsw_prefix}_${device_latest_vers}_${device_latest_build}_Restore.ipsw 2>/dev/null))
    elif [[ -n $versionc ]]; then
        menu_items=($(ls ../${device_type}_${versionc}*Restore.ipsw 2>/dev/null))
    fi
    menu_items+=("Open File Picker" "Enter Path" "Go Back")

    if [[ "${menu_items[0]}" == *".ipsw" ]]; then
        print "* Select $text IPSW Menu"
        while true; do
            input "Select an option:"
            select_option "${menu_items[@]}"
            selected="${menu_items[$?]}"
            case $selected in
                "Open File Picker" ) picker=1; break;;
                "Enter Path" ) break;;
                *.ipsw ) newpath="$selected"; break;;
                "Go Back" ) return;;
            esac
        done
    else
        picker=1
    fi

    if [[ $picker == 1 ]]; then
        input "Select your $text IPSW file in the file selection window."
        menu_zenity_check
        if [[ $1 == "custom" ]]; then
            newpath="$($zenity --file-selection --file-filter='IPSW | *.ipsw' --title="Select $text IPSW file")"
        else
            newpath="$($zenity --file-selection --file-filter='IPSW | *Restore.ipsw' --title="Select $text IPSW file")"
        fi
    fi
    if [[ ! -s "$newpath" ]]; then
        print "* Enter the full path to the IPSW file to be used."
        print "* You may also drag and drop the IPSW file to the Terminal window."
        read -p "$(input "Path to $text IPSW file (or press Enter/Return or Ctrl+C to cancel): ")" newpath
    fi
    [[ ! -s "$newpath" ]] && return
    newpath="${newpath%?????}"
    log "Selected IPSW file: $newpath.ipsw"
    ipsw_version_set "$newpath" "$1"

    if [[ $device_target_vers == "$device_latest_vers" ]] &&
       [[ $device_target_other == 1 || $device_target_tethered == 1 ]]; then
        log "For restoring to latest iOS, select the \"Latest iOS\" option instead of \"Other\""
        pause
        return
    elif [[ $device_proc == 6 && $target_vers_maj == 10 && $device_target_tethered != 1 &&
            $device_target_other != 1 && $device_target_powder != 1 && $1 != "justboot" ]]; then
        log "Selected IPSW ($device_target_vers) is not supported as target version."
        print "* iOS 10 versions that are not 10.3.4 are not supported for 32-bit devices."
        print "* The only exception is for restoring with 32-bit iOS 10 blobs."
        pause
        return
    fi
    if [[ $1 == "special" ]]; then
        if [[ $(cat Restore.plist | grep -c $device_type_special) == 0 ]]; then
            log "Selected IPSW is not for device $device_type_special."
            pause
            return
        fi
    elif [[ $(cat Restore.plist | grep -c $device_type) == 0 ]]; then
        log "Selected IPSW is not for your device $device_type."
        pause
        return
    elif [[ $device_proc == 8 && $device_latest_vers == "12"* ]] || [[ $device_type == "iPad4,6" ]]; then
        # SEP/BB check for iPhone 6/6+, iPad mini 2 China, iPod touch 6
        case $device_target_build in
            1[1234]* | 15[ABCD]* )
                log "Selected IPSW ($device_target_vers) is not supported as target version."
                print "* Latest SEP/BB is not compatible."
                pause
                return
            ;;
        esac
    elif [[ $device_proc == 7 ]]; then
        # SEP/BB check for iPhone 5S, iPad Air 1/mini 2
        case $device_target_build in
            1[123]* | 14A* | 15[ABCD]* )
                log "Selected IPSW ($device_target_vers) is not supported as target version."
                print "* Latest SEP/BB is not compatible."
                pause
                return
            ;;
        esac
    elif [[ $device_latest_vers == "15"* ]]; then
        # SEP/BB check for iPhone 6S/6S+/SE 2016/7/7+, iPad Air 2/mini 4, iPod touch 7
        case $device_target_build in
            1[234567]* )
                log "Selected IPSW ($device_target_vers) is not supported as target version."
                print "* Latest SEP/BB is not compatible."
                if (( device_proc >= 9 )); then
                    print "* Use turdus merula instead: https://sep.lol/"
                fi
                pause
                return
            ;;
        esac
    elif [[ $device_latest_vers == "16"* ]]; then
        case $device_target_build in
            18[CDEFGH]* | 19* )
                ipsw_print_1415warn
                pause
            ;;
            20[GH]* ) # 16.6-16.7.x only in 16.x
                ipsw_print_16warn
                pause
            ;;
            * )
                log "Selected IPSW ($device_target_vers) is not supported as target version."
                print "* Latest SEP/BB is not compatible."
                pause
                return
            ;;
        esac
    fi

    case $1 in
        "base" )
            if [[ $device_base_vers != "$check_vers"* ]]; then
                log "Selected IPSW is not for iOS $base_vers."
                if [[ $device_proc == 4 ]]; then
                    print "* You need to select iOS $base_vers IPSW for the base to use powdersn0w."
                elif [[ $ipsw_fourthree == 1 ]]; then
                    print "* You need to select iOS $base_vers IPSW for the base to use FourThree."
                else
                    print "* You need iOS $base_vers IPSW and SHSH blobs for your device to use powdersn0w."
                fi
                pause
                return
            fi
            ipsw_verify "$newpath" "$device_base_build" base
            if [[ $? != 0 ]]; then
                return
            fi
            ipsw_base_path="$newpath"
            return
        ;;
        *"powdersn0w"* )
            if [[ $device_target_build == "14"* && $device_proc != 6 ]]; then
                log "Selected IPSW ($device_target_vers) is not supported as target version."
                pause
                return
            fi
        ;;
    esac
    if [[ -n $versionc && $device_target_vers != "$versionc" ]]; then
        log "Selected IPSW ($device_target_vers) does not match target version ($versionc)."
        pause
        return
    fi
    if [[ $1 == "special" ]]; then
        ipsw_verify "$newpath" "$device_target_build" special
        [[ $? != 0 ]] && return
    elif [[ $1 != "custom" ]]; then
        ipsw_verify "$newpath" "$device_target_build"
        [[ -n $versionc && $? != 0 ]] && return
    fi
    ipsw_path="$newpath"
}

menu_shsh_browse() {
    local newpath
    local text="Target"
    local val="$ipsw_path.ipsw"
    local picker

    local menu_items=($(ls ../*${device_ecid}*${device_type}*${device_target_vers}*shsh* ../saved/shsh/*${device_ecid}*${device_type}*${device_target_vers}*shsh* 2>/dev/null))
    if [[ $1 == "base" ]]; then
        text="Base"
        menu_items=($(ls ../*${device_ecid}*${device_type}*${device_base_vers}*shsh* ../saved/shsh/*${device_ecid}*${device_type}*${device_base_vers}*shsh* 2>/dev/null))
    fi
    menu_items+=("Open File Picker" "Enter Path" "Go Back")

    if [[ "${menu_items[0]}" == *"shsh"* ]]; then
        print "* Select $text SHSH Menu"
        while true; do
            input "Select an option:"
            select_option "${menu_items[@]}"
            selected="${menu_items[$?]}"
            case $selected in
                "Open File Picker" ) picker=1; break;;
                "Enter Path" ) break;;
                *shsh* ) newpath="$selected"; break;;
                "Go Back" ) return;;
            esac
        done
    else
        picker=1
    fi

    if [[ $picker == 1 ]]; then
        input "Select your $text SHSH file in the file selection window."
        menu_zenity_check
        newpath="$($zenity --file-selection --file-filter='SHSH | *.bshsh2 *.shsh *.shsh2' --title="Select $text SHSH file")"
    fi

    if [[ -n "$newpath" && ! -s "$newpath" ]]; then
        warn "The selected SHSH blob file seems to be empty/invalid. It cannot be used for restoring."
        pause
        return
    fi
    if [[ ! -s "$newpath" ]]; then
        print "* Enter the full path to the SHSH file to be used."
        print "* You may also drag and drop the SHSH file to the Terminal window."
        read -p "$(input "Path to $text SHSH file (or press Enter/Return or Ctrl+C to cancel): ")" newpath
    fi
    [[ ! -s "$newpath" ]] && return
    log "Selected SHSH file: $newpath"
    log "Validating..."
    if (( device_proc > device_proc_32bit )); then
        file_extract_from_archive "$val" BuildManifest.plist
        shsh_validate=$("$dir/img4tool" -s "$newpath" --verify BuildManifest.plist | tee /dev/tty | grep -c "APTicket is BAD!")
    elif [[ $device_proc == 6 && $target_vers_maj == 10 && $1 != "base" ]]; then
        shsh_validate=1
        shsh_path="$newpath"
        return
    else
        if [[ $1 == "base" ]]; then
            val="$ipsw_base_path.ipsw"
        fi
        if [[ -s "$val" && $mode != "customipsw" ]]; then
            "$dir/validate" "$newpath" "$val" -z
            shsh_validate=$?
        else
            log "No stock IPSW to validate against, skipping validation"
            shsh_validate=0
        fi
    fi
    if [[ $shsh_validate != 0 ]]; then
        warn "Validation failed. Did you select the correct build/SHSH?"
        print "* If you selected the correct build version and the error is not APTicket, iBoot, KernelCache, or LLB, the blob is most likely usable."
        pause
    fi
    shsh_path="$newpath"
}

menu_shshdump_browse() {
    local newpath
    input "Select your raw dump file in the file selection window."
    menu_zenity_check
    newpath="$($zenity --file-selection --file-filter='Raw Dump | *.dump *.raw' --title="Select Raw Dump")"
    [[ ! -s "$newpath" ]] && read -p "$(input "Enter path to raw dump file (or press Enter/Return or Ctrl+C to cancel): ")" newpath
    [[ ! -s "$newpath" ]] && return
    log "Selected raw dump file: $newpath"
    shsh_path="$newpath"
}

menu_flags() {
    local menu_items
    local selected
    local back

    while [[ -z "$mode" && -z "$back" ]]; do
        menu_items=()
        case $device_type in
            iPhone[45]* | iPad2,[67] | iPad3,[56] ) menu_items+=("Enable disable-bbupdate flag");;
        esac
        if (( device_proc > device_proc_32bit )); then
            menu_items+=("Enable skip-blob flag")
        else
            menu_items+=("Enable jailbreak flag" "Enable multipatch flag")
        fi
        if (( device_proc > device_proc_32bit )); then
            menu_items+=("Enable skip-verify flag")
        fi
        menu_items+=("Enable no-finder flag" "Go Back")
        menu_print_info
        print " > Main Menu > Misc Utilities > Enable Flags"
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "Enable disable-bbupdate flag" )
                warn "This will enable the --disable-bbupdate flag."
                print "* This will disable baseband update for custom IPSWs."
                print "* This will enable usage of dumped baseband and stitch to IPSW."
                print "* This supports the following: iPhone 4S, 5, 5C, iPad 4, mini 1"
                print "* Do not enable this if you do not know what you are doing."
                local opt
                select_yesno "Do you want to enable the disable-bbupdate flag?" 0
                if [[ $? != 0 ]]; then
                    device_disable_bbupdate="$device_type"
                    back=1
                fi
            ;;
            "Enable jailbreak flag" )
                warn "This will enable the --ipsw-jailbreak=1 flag."
                print "* This will enable the jailbreak option for the custom IPSW."
                print "* This is mostly useful for 4.1 and lower, where jailbreak option is disabled in some cases."
                print "* The recommended method is to jailbreak after the restore instead."
                print "* Do not enable this if you do not know what you are doing."
                local opt
                select_yesno "Do you want to enable the jailbreak flag?" 0
                if [[ $? != 0 ]]; then
                    ipsw_jailbreak=1
                    back=1
                fi
            ;;
            "Enable multipatch flag" )
                warn "This will enable the --multipatch flag."
                print "* This will enable \"multipatch\" for the custom IPSW."
                print "* This is especially useful for iPhone 4S devices that have issues restoring due to third party battery."
                print "* This issue is called \"gas gauge\" error, also known as error 29 in iTunes."
                print "* By enabling this, firmware components for 6.1.3 or lower will be used for restoring to get past the error."
                print "* This also attempts to get past \"invalid ticket\" error and other restore errors."
                local opt
                select_yesno "Do you want to enable the multipatch flag?" 0
                if [[ $? != 0 ]]; then
                    ipsw_gasgauge_patch=1
                    ipsw_cli_gasgauge=1
                    back=1
                fi
            ;;
            "Enable skip-verify flag" )
                warn "This will enable the --skip-verify flag."
                print "* This will skip verification checks for selecting IPSWs."
                print "* Do not enable this if you do not know what you are doing."
                local opt
                select_yesno "Do you want to enable the skip-verify flag?" 0
                if [[ $? != 0 ]]; then
                    ipsw_skip_verify=1
                    back=1
                fi
            ;;
            "Enable skip-blob flag" )
                warn "This will enable the --skip-blob flag."
                print "* This will enable the skip blob flag of futurerestore."
                print "* This can be used to skip blob verification for OTA/onboard/factory SHSH blobs."
                print "* Do not enable this if you do not know what you are doing."
                local opt
                select_yesno "Do you want to enable the skip-blob flag?" 0
                if [[ $? != 0 ]]; then
                    restore_useskipblob=1
                    back=1
                fi
            ;;
            "Enable no-finder flag" )
                warn "This will enable the --no-finder flag."
                print "* This will disable Finder device detection and keep it disabled after the script exits."
                print "* To re-enable it, run the script without this flag enabled then exit."
                local opt
                select_yesno "Do you want to enable the no-finder flag?" 0
                if [[ $? != 0 ]]; then
                    no_finder=1
                    back=1
                fi
            ;;
            "Go Back" ) back=1;;
        esac
    done
}

menu_miscutilities() {
    local menu_items
    local selected
    local back

    menu_print_info
    while [[ -z "$mode" && -z "$back" ]]; do
        menu_items=()
        if [[ $device_mode != "none" ]]; then
            if [[ $device_mode == "Normal" ]]; then
                case $device_type in
                    iPad2,[123] ) menu_items+=("FourThree Utility");;
                esac
                if [[ -n $device_serial ]]; then
                    menu_items+=("Export Device Info")
                    if (( device_vers_maj < 5 )); then
                        warn "Device is on lower than iOS 5. Battery info is not available"
                    else
                        menu_items+=("Export Battery Info")
                    fi
                    if (( device_vers_maj < 4 )) || (( device_vers_maj == 4 && device_vers_min < 2 )); then
                        warn "Device is on lower than iOS 4.2.x. Shutdown/Restart device options are not available"
                    else
                        menu_items+=("Shutdown Device" "Restart Device" )
                    fi
                    menu_items+=("Enter Recovery Mode" "Attempt Activation")
                    if [[ $device_unactivated != 1 && $device_activationissue != 1 && $device_imei != "9900"* ]]; then
                        menu_items+=("Deactivate Device")
                    fi
                else
                    warn "Some options are currently unavailable. Pair your device to access them."
                    menu_items+=("Pair Device")
                fi
                menu_items+=("Activation Records")
            fi
            if [[ $device_proc != 1 ]] && (( device_proc <= device_proc_32bit )); then
                if [[ $device_mode != "Normal" ]]; then
                    menu_items+=("Get iOS Version" "Activation Records")
                fi
                case $device_type in
                    iPhone[45]* | iPad2,[67] | iPad3,[56] ) menu_items+=("Dump Baseband");;
                esac
            fi
        fi
        if (( device_proc <= device_proc_checkm8 )) && [[ $device_argmode == "none" && $device_name == "iPod nano"* ]]; then
            menu_items+=("SSH Ramdisk")
        fi
        if [[ $device_proc != 1 ]] && (( device_proc <= device_proc_checkm8 )); then
            menu_items+=("Enable Flags")
        fi
        if [[ $device_type == AppleTV[23]* ]]; then
            menu_items+=("SSH Ramdisk" "Create Custom IPSW")
        fi
        if (( device_proc <= device_proc_32bit )) || [[ $device_usbliter8 == 1 ]]; then
            menu_items+=("Create Custom IPSW")
        fi
        menu_items+=("IPSW Downloader" "Manage Plumesign Accounts")
        if [[ $branch_current == "main" ]]; then
            menu_items+=("Switch to test branch")
        else
            menu_items+=("Switch to main branch")
        fi
        menu_items+=("(Re-)Install Dependencies" "Go Back")
        print " > Main Menu > Misc Utilities"
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "Export Device Info" )
                device_pair
                mkdir -p ../saved/info
                log "Running ideviceinfo"
                local info="../saved/info/device-$device_ecid-$device_type-$(date +%Y-%m-%d-%H%M).txt"
                $ideviceinfo $(device_udid_arg) > $info
                if [[ $? != 0 ]]; then
                    $ideviceinfo $(device_udid_arg) -s > $info
                fi
                log "Device Info exported to: $info"
            ;;
            "Export Battery Info" )
                device_pair
                mkdir -p ../saved/info
                log "Running idevicediagnostics"
                local info="../saved/info/battery-$device_ecid-$device_type-$(date +%Y-%m-%d-%H%M).txt"
                $idevicediagnostics $(device_udid_arg) ioregentry AppleSmartBattery > $info
                if [[ $? != 0 ]]; then
                    $idevicediagnostics $(device_udid_arg) ioregentry AppleARMPMUCharger > $info
                fi
                log "Battery Info exported to: $info"
            ;;
            "Shutdown Device" ) mode="shutdown";;
            "Restart Device" ) mode="restart";;
            "Enter Recovery Mode" ) mode="enterrecovery";;
            "Attempt Activation" ) device_activate;;
            "Dump Baseband" ) mode="baseband";;
            "Activation Records" ) mode="actrec";;
            "Enable Flags" ) menu_flags;;
            "(Re-)Install Dependencies" ) install_depends;;
            "Create Custom IPSW" ) menu_restore ipsw;;
            "Get iOS Version" ) mode="getversion";;
            "SSH Ramdisk" ) mode="device_enter_ramdisk";;
            "FourThree Utility" )
                source "../resources/modules/fourthree.sh"
                menu_fourthree
            ;;
            "Pair Device" ) device_pair;;
            "Switch to"* )
                local branch_switch="main"
                if [[ $branch_current == "main" ]]; then
                    branch_switch="test"
                    warn "This will switch the current branch to the test branch."
                    print "* The test branch may contain changes that are not yet available in the main branch."
                    print "* Changes in this branch are intended for public testing and may contain unfinished features or bugs."
                fi
                select_yesno "Do you want to switch to the $branch_switch branch?" 0
                if [[ $? != 0 ]]; then
                    pushd .. >/dev/null
                    if [[ ! -d .git ]]; then
                        error ".git directory not found."
                    fi
                    git fetch origin
                    git checkout "$branch_switch"
                    git pull origin "$branch_switch" --rebase
                    popd >/dev/null
                    log "Branch switch complete. Please run the script again."
                    exit
                fi
            ;;
            "Deactivate Device" ) device_deactivate;;
            "IPSW Downloader" ) menu_ipsw_downloader misc;;
            "Manage Plumesign Accounts" ) menu_plumesign_accounts misc;;
            "Go Back" ) back=1;;
        esac
    done
}

menu_usefulutilities() {
    local menu_items
    local selected
    local back

    while [[ -z "$mode" && -z "$back" ]]; do
        menu_items=()
        if [[ $device_mode == "Normal" && $device_type == AppleTV[23]* ]]; then
            menu_items+=("Enter kDFU Mode")
        fi
        if [[ $device_proc != 1 ]] && (( device_proc <= device_proc_32bit )); then
            if [[ $device_mode == "Normal" && $device_type != "iPod2,1" ]] && (( device_vers_maj >= 4 )); then
                menu_items+=("Enter kDFU Mode")
            fi
            case $device_proc in
                [56] ) menu_items+=("Send Pwned iBSS");;
                *    ) menu_items+=("Enter pwnDFU Mode");;
            esac
            menu_items+=("Clear NVRAM")
            if [[ $device_can_powder == 1 || $device_can_drav6 == 1 ]]; then
                menu_items+=("Disable/Enable Exploit")
            elif [[ $device_type == "iPhone2,1" && $device_newbr != 0 && $device_mode != "Normal" ]]; then
                menu_items+=("Install alloc8 Exploit")
            fi
            if [[ $device_type != "iPod2,1" && $device_mode == "Normal" ]]; then
                menu_items+=("Just Boot")
            fi
            if [[ $device_mode == "Normal" ]] && (( device_vers_maj <= 7 )); then
                local canhacktivate=
                case $device_type in
                    iPhone1,* ) canhacktivate=1;;
                    iPad1,1 | iPhone[23],* | iPod4,1 )
                        case $device_vers in
                            [34567].* ) canhacktivate=1;;
                        esac
                    ;;
                esac
                if [[ $device_imei == "9900"* || $device_activationissue == 1 ]]; then
                    canhacktivate=1
                fi
                if [[ $canhacktivate == 1 ]]; then
                    menu_items+=("Hacktivate Device" "Revert Hacktivation")
                fi
            fi
        fi
        if (( device_proc > device_proc_32bit )) && (( device_proc <= 10 )); then
            menu_items+=("Enter pwnDFU Mode")
        fi
        if (( device_proc <= device_proc_checkm8 )) || [[ $device_type == AppleTV[23]* ]]; then
            menu_items+=("SSH Ramdisk" "Update DateTime")
        fi
        if [[ $device_mode == "Normal" ]]; then
            menu_items+=("Run uicache" "Console")
        fi
        if [[ $device_name != "iPod nano"* ]]; then
            menu_items+=("DFU Mode Helper")
        fi
        menu_items+=("Go Back")
        menu_print_info
        # other utilities menu
        print " > Main Menu > Useful Utilities"
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "Hacktivate Device" )
                print "* Hacktivate Device: Use this option to hacktivate devices that have already been restored and jailbroken using Legacy iOS Kit."
                print "* If this is not what you intend to do, or your device does not meet these requirements, go to \"Restore/Downgrade\" or \"Jailbreak Device\" instead."
                print "* When restoring, make sure to enable both the \"Jailbreak Option\" and \"Hacktivate Option\"."
                echo
                print "* Hacktivate Device: This will patch lockdownd/skip activation on your device."
                print "* Hacktivation is for iOS versions 7.1.2 and lower."
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                mode="device_hacktivate"
            ;;
            "Revert Hacktivation" )
                print "* This will revert the hacktivation applied to the device."
                print "* If your device was not hacktivated using Legacy iOS Kit's \"Hacktivate Device\" option, the IPSW for your current iOS version will be downloaded to restore the original files."
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                mode="device_reverthacktivate"
            ;;
            "Enter kDFU Mode" ) mode="kdfu";;
            "Disable/Enable Exploit" ) menu_remove4;;
            "SSH Ramdisk" ) mode="device_enter_ramdisk";;
            "Clear NVRAM" ) mode="ramdisknvram";;
            "Send Pwned iBSS" | "Enter pwnDFU Mode" ) mode="pwned-ibss";;
            "Install alloc8 Exploit" )
                warn "This will install alloc8 exploit to the device. Only do this if your device is successfully restored already."
                print "* If your device is not successfully restored/downgraded yet, this will not work."
                print "* Also, this is not supposed to be used on iOS 6.1.6 or 4.1."
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                mode="device_alloc8"
            ;;
            "Just Boot" ) menu_justboot;;
            "Update DateTime" ) device_update_datetime;;
            "DFU Mode Helper" ) mode="device_dfuhelper";;
            "Run uicache" )
                print "* This will run the uicache command via SSH to help fix missing jailbreak app icons."
                print "* In order for this to work, OpenSSH must be installed on your device."
                print "* If your device is restored/jailbroken with Legacy iOS Kit, OpenSSH is already installed."
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                mode="device_uicache"
            ;;
            "Console" )
                print "* This will run idevicesyslog and show live system log of the device."
                print "* To stop and exit, just press Ctrl+C or close the terminal window."
                select_yesno
                if [[ $? != 1 ]]; then
                    continue
                fi
                device_pair
                "$dir/idevicesyslog" $(device_udid_arg) -q
            ;;
            "Go Back" ) back=1;;
        esac
    done
}

device_update_datetime() {
    device_buttons2
    if [[ $device_mode == "Normal" ]]; then
        log "Proceeding on Normal mode."
        device_iproxy
        device_ssh_message
        device_sshpass
        device_datetime_cmd
        kill $iproxy_pid
    else
        mode="getversion"
    fi
}

device_pair() {
    [[ $device_argmode == "none" ]] && return
    if [[ $device_vers_maj == 7 && $platform == "linux" && $device_type != AppleTV[23]* ]]; then
        warn "Pressing \"Trust\" for devices on iOS 7 can have connection issues on Linux (disconnect-reconnect)."
        print "* You may select \"Don't Trust\" on the prompt as a workaround, but that can limit some functionality."
    fi
    log "Attempting idevicepair"
    "$dir/idevicepair" $(device_udid_arg) pair
    local opt=$?
    if [[ $opt != 0 ]]; then
        log "Unlock and press \"Trust\" on the device before pressing Enter/Return."
        print "* If you denied the trust dialog, unplug and replug the device."
        pause
        log "Attempting idevicepair"
        "$dir/idevicepair" $(device_udid_arg) pair
        opt=$?
    fi
    if [[ $opt == 0 ]]; then
        device_get_paired_info
    else
        warn "Unable to pair with device."
    fi
}

device_ssh() {
    local ip="127.0.0.1"
    local port="-p $ssh_port"
    local port2=" | Port: $ssh_port"
    print "* Note: This is for connecting via SSH to devices that are already jailbroken and have OpenSSH installed."
    print "* If this is not what you want, you might be looking for the \"SSH Ramdisk\" option instead."
    echo
    device_iproxy no-logging
    device_ssh_message
    device_sshpass
    if [[ $device_mode == "none" ]]; then
        log "Trying with Wi-Fi SSH..."
        print "* Make sure that your iOS device and PC/Mac are on the same network."
        if [[ $device_type == AppleTV* ]]; then
            print "* To get your Apple TV's IP Address, go to: Settings -> General -> About"
        else
            print "* To get your iOS device's IP Address, go to: Settings -> Wi-Fi/WLAN -> tap the 'i' or '>' next to your network name"
        fi
        ip=
        port=
        port2=
        until [[ -n $ip ]]; do
            read -p "$(input 'Enter the IP Address of your device: ')" ip
        done
    fi
    log "Connecting to device SSH..."
    print "* For SSH/SCP access, use the following:"
    print "* Host: sftp://$ip | Username: $ssh_user | Password: <your password> (default is alpine)$port2"
    if [[ $ssh_user == "root" ]]; then
        print "* You may also use mobile as the username for SSH/SCP access."
    fi
    $ssh $port ${ssh_user}@$ip
    kill $iproxy_pid
}

device_jailbreak_confirm() {
    local device_vers="$device_vers"
    local device_vers_maj="$device_vers_maj"
    local device_vers_min="$device_vers_min"

    if [[ $device_type == AppleTV[23]* ]]; then
        warn "Jailbreaking is only supported on Apple TV firmware versions 12H1006 and 10B809. If your device is running any other version, do not continue. Perform a Restore/Downgrade instead."
        echo
        print "* By selecting Jailbreak Device, your device will be jailbroken using Ramdisk Method."
        print "* Before continuing, make sure that your device does not have a jailbreak yet."
        print "* No data will be lost, but please back up your data just in case."
        select_yesno
        if [[ $? != 1 ]]; then
            return
        fi
        mode="device_jailbreak"
        return
    fi

    if [[ $device_vers == *"iBoot"* || $device_vers == "Unknown"* ]]; then
        device_vers=
        while [[ -z $device_vers ]]; do
            read -p "$(input 'Enter current iOS version (eg. 6.1.3): ')" device_vers
            device_vers_maj=$(echo "$device_vers" | cut -d. -f1)
            device_vers_min=$(echo "$device_vers" | cut -d. -f2)
        done
    elif [[ $device_mode == "Normal" && $device_unactivated != 1 ]]; then
        case $device_vers in
            5.* | 6.0* | 6.1 | 6.1.[12] )
                print "* Your device on iOS $device_vers will be jailbroken using g1lbertJB."
                print "* No data will be lost, but please back up your data just in case."
                print "* Ignore the \"Error Code 1\" and \"Error Code 102\" errors, this is normal and part of the jailbreaking process."
                if [[ $device_proc == 4 ]]; then
                    print "* Note: If the process fails somewhere, you can just enter DFU mode and attempt jailbreaking again from there."
                fi
                select_yesno
                if [[ $? != 1 ]]; then
                    return
                fi
                mode="device_jailbreak_gilbert"
                return
            ;;
        esac
    fi

    log "Checking if your device and version is supported..."
    log "Please read the message below:"
    if [[ $device_proc == 1 ]]; then
        warn "If you jailbreak with this option (ramdisk method), you will not be able to Bootlace or other similar tools."
        print "* If you want to use the mentioned tools, go to \"Restore/Downgrade\" instead, and enable the jailbreak option."
    elif [[ $device_proc == 5 ]]; then
        print "* Note: It would be better to jailbreak using sideload or custom IPSW methods for A5 devices."
        print "* Especially since this method may require the usage of checkm8-a5."
    elif [[ $device_proc == 6 && $platform == "linux" ]]; then
        print "* Note: It would be better to jailbreak using sideload or custom IPSW methods for A6 devices on Linux."
    fi
    if [[ $device_proc == 1 && $device_vers == "4.2.1" ]] ||
       [[ $device_type == "iPod3,1" && $device_vers_maj == 6 ]] ||
       [[ $device_type == "iPod4,1" && $device_vers_maj == 7 ]]; then
        warn "Jailbreaking using the ramdisk method is not supported for the $device_type on iOS $device_vers."
        print "* You will need to go to \"Restore/Downgrade\" instead."
        pause
        return
    fi
    if [[ $device_vers_maj == 7 ]]; then
        warn "Jailbreaking using the ramdisk method is disabled for iOS 7.x."
        print "* It is recommended to use Aquila instead, or dump blobs and restore with the jailbreak option enabled."
        warn "You will encounter issues when jailbreaking 7.x with ramdisk method, particularly baseband issues."
        [[ $ipsw_jailbreak != 1 ]] && warn "You can bypass this by enabling the jailbreak flag, but only do this if you know what you are doing."
        echo
    fi
    if [[ $device_proc == 5 || $device_proc == 6 ]]; then
        case $device_vers in
            6.1.[3456] )
                print "* For this version, Aquila on Windows/Mac can also be used instead of this option."
                print "* https://ios.cfw.guide/installing-aquila/"
                print "* Sideloading aquila-app is also an option, especially if on Linux."
                print "* https://github.com/LukeZGD/aquila-app"
            ;;
        esac
        if [[ $platform == "linux" ]]; then
            case $device_vers in
                [689].* | 10.* ) print "* Note: If you need to sideload, you can use Legacy iOS Kit's \"Sideload IPA\" option.";;
            esac
        fi
    fi
    print "* For more details, go to: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Jailbreaking"
    case $device_vers in
        7.0* )
            print "* For this version, use Aquila on Windows/Mac to jailbreak your device."
            print "* https://ios.cfw.guide/installing-aquila/"
            print "* Sideloading EverPwnage is also an option, especially if on Linux."
            print "* https://github.com/LukeZGD/EverPwnage"
            pause
            [[ $ipsw_jailbreak != 1 ]] && return
        ;;
        7.1* )
            print "* For this version, use Lyncis to jailbreak your device."
            print "* https://ios.cfw.guide/using-lyncis/"
            pause
            [[ $ipsw_jailbreak != 1 ]] && return
        ;;
        9.3.[56] )
            print "* For this version, the iocaste untether will be installed."
        ;;
        [89].* )
            print "* For this version, you can use Carbon to jailbreak your device."
            print "* https://ios.cfw.guide/using-carbon/"
            print "* You may still continue if you really want to do the ramdisk method instead."
        ;;
        10.3.[34] )
            print "* For this version, the procyon untether will be installed."
        ;;
        10.* )
            print "* For this version, use socket to jailbreak your device."
            print "* https://github.com/staturnzz/socket"
            pause
            return
        ;;
        [7654]* | 3.2* | 3.1.3 )
            if [[ $device_type == "iPhone2,1" && $device_vers == "3.1.3" ]]; then
                warn "To jailbreak iOS 3.x for the 3GS, make sure your device is restored with Legacy iOS Kit's \"Restore/Downgrade\" first."
                print "* If you have not done this, do not continue."
            fi
        ;;
        3.[10]* )
            if [[ $device_type == "iPhone2,1" ]]; then
                warn "To jailbreak iOS 3.x for the 3GS, make sure your device is restored with Legacy iOS Kit's \"Restore/Downgrade\" first."
                print "* If you have not done this, do not continue."
            else
                warn "This version ($device_vers) is not supported for jailbreaking with ramdisk method."
                print "* Supported versions are: 3.1.3 to 9.3.6, 10.3.3 and 10.3.4"
                pause
                return
            fi
        ;;
        * )
            warn "This version ($device_vers) is not supported for jailbreaking with ramdisk method."
            print "* Supported versions are: 3.1.3 to 9.3.6, 10.3.3 and 10.3.4"
            pause
            return
        ;;
    esac
    echo
    print "* By selecting Jailbreak Device, your device will be jailbroken using Ramdisk Method."
    print "* Before continuing, make sure that your device does not have a jailbreak yet."
    print "* No data will be lost, but please back up your data just in case."
    select_yesno
    if [[ $? != 1 ]]; then
        return
    fi

    ipsw_preference_reset
    ipsw_jailbreak=1

    if [[ $ipsw_cli_hacktivate != 1 ]] &&
       [[ $device_imei == "9900"* || $device_activationissue == 1 || $ipsw_canhacktivate == 1 ]] &&
       (( device_vers_maj <= 7 )) && [[ $device_unactivated == 1 ]]; then
        ipsw_can_toggle_hacktivate=1
    fi
    if [[ $ipsw_cli_stashing != 1 ]]; then
        ipsw_can_toggle_stashing=1
    fi
    if [[ $ipsw_cli_cydia != 1 ]]; then
        ipsw_can_toggle_cydia=1
        [[ -z $ipsw_install_cydia ]] && ipsw_install_cydia=1
    fi
    if [[ $ipsw_cli_melder != 1 ]]; then
        ipsw_can_toggle_melder=1
        [[ -z $ipsw_install_melder ]] && ipsw_install_melder=1
    fi
    if [[ $ipsw_cli_openssh != 1 ]]; then
        ipsw_can_toggle_openssh=1
        [[ -z $ipsw_openssh ]] && ipsw_openssh=1
    fi
    if [[ $ipsw_cli_debs != 1 ]]; then
        ipsw_can_toggle_debs=1
        [[ -z $ipsw_install_debs ]] && ipsw_install_debs=0
    fi

    if [[ $ipsw_can_toggle_hacktivate == 1 || $ipsw_can_toggle_stashing == 1 ||
          $ipsw_can_toggle_cydia == 1 || $ipsw_can_toggle_melder == 1 ||
          $ipsw_can_toggle_openssh == 1 || $ipsw_can_toggle_debs == 1 ]]; then
        ipsw_preference_menu
    fi
    ipsw_preference_apply

    device_jailbreak_vers="$device_vers"
    mode="device_jailbreak"
}

device_jailbreak() {
    device_ramdisk jailbreak
}

device_jailbreak_gilbert() {
    local latest="v1.1.4"
    local gilbertjb="g1lbertJB-$platform-$(uname -m)"
    [[ $platform == "macos" ]] && gilbertjb="g1lbertJB-macos"
    local current="$(cat ../saved/$gilbertjb/version 2>/dev/null)"

    if [[ $current != "$latest" ]]; then
        rm -rf ../saved/$gilbertjb
    fi

    if [[ ! -s ../saved/$gilbertjb ]]; then
        file_download https://github.com/g1lbertJB/g1lbertJB/releases/download/$latest/$gilbertjb-$latest.zip $gilbertjb.zip
        file_extract $gilbertjb.zip
        if [[ ! -s gilbertjb ]]; then
            error "g1lbertJB failed to download. Please run the script again"
        fi
        mkdir -p ../saved/$gilbertjb
        mv gilbertjb ../saved/$gilbertjb
        mv payload ../saved/$gilbertjb
        [[ $platform == "macos" ]] && mv lib ../saved/$gilbertjb
        echo "$latest" > ../saved/$gilbertjb/version
    fi

    pushd ../saved/$gilbertjb >/dev/null
    log "Running g1lbertJB..."
    ./gilbertjb
    rm -rf private var
    popd >/dev/null
}

device_ssh_message() {
    log "Please read the message below:"
    print "* Follow these instructions to connect to the device."
    if [[ $device_vers_maj == 10 ]] && (( device_proc <= device_proc_32bit )); then
        print "1. Jailbreak with socket: https://github.com/staturnzz/socket"
        print "  - And install \"Dropbear\" from my repo: https://lukezgd.github.io/repo"
    elif [[ $device_vers_maj == 10 ]]; then
        print "1. Install \"Dropbear\" from my repo: https://lukezgd.github.io/repo"
    else
        print "1. Install \"OpenSSH\" in Cydia/Melder/Zebra."
    fi
    print "2. You will be prompted to enter the root/mobile password of your iOS device."
    print "  - The default password is: alpine"
    print "  - Your password input may not be visible, but it is still being entered."
    print "* You can also just press Enter/Return to enter the default password."
}

device_dump() {
    local arg="$1"
    local dump="../saved/$device_type/$arg-$device_ecid.tar"
    local dmps
    local dmp2
    local new
    case $arg in
        "baseband" ) dmps="/usr/local/standalone";;
        "activation" )
            dmp2="private/var/root/Library/Lockdown"
            case $device_vers in
                [34567]* ) dmps="/$dmp2";;
                8* | 9.[012]* ) dmps="/private/var/mobile/Library/mad";;
                * )
                    dmps="/private/var/containers/Data/System/*/Library/activation_records"
                    dmp2+="/activation_records"
                    new=1
                ;;
            esac
        ;;
    esac

    log "Dumping files for $arg: $dmps"
    if [[ -s $dump ]]; then
        log "Found existing dumped $arg: $dump"
        if [[ $arg == "activation" && $(tar -tf $dump | grep -c "_record.plist") == 0 ]]; then
            log "Activation record not found in existing activation dump. Deleting"
            rm $dump
        elif [[ $arg == "baseband" && $(tar -tf $dump | grep -c "bbticket.der") == 0 ]]; then
            log "bbticket not found in existing baseband dump. Deleting"
            rm $dump
        else
            return
        fi
    fi
    if [[ $device_mode == "Normal" ]] && (( device_proc <= device_proc_32bit )); then
        device_buttons2
    elif [[ $device_mode == "none" ]]; then
        error "No existing $arg dump found while in no device mode. Cannot continue."
    elif [[ $device_mode != "Normal" ]]; then
        log "Recovery/DFU mode device detected, entering pwnDFU mode to continue for SSH ramdisk."
        if [[ $platform == "linux" || $device_proc == 5 ]]; then
            print "* Note: If you can jailbreak and enter kDFU mode, exit now and proceed to do that instead."
        fi
        device_enter_mode pwnDFU
    fi
    if [[ $device_mode == "Normal" ]]; then
        device_iproxy
        if [[ -z $SSHPASS ]]; then
            device_ssh_message
            device_sshpass
        fi
        if [[ $arg == "activation" ]]; then
            log "Creating $arg.tar"
            $ssh -p $ssh_port ${ssh_user}@127.0.0.1 "mkdir -p /tmp/$dmp2; find $dmps; cp -R $dmps/* /tmp/$dmp2"
            #$ssh -p $ssh_port ${ssh_user}@127.0.0.1 "cd /tmp/$dmp2/activation_records; mv *_record.plist activation_record.plist"
            if [[ $new == 1 ]]; then
                $ssh -p $ssh_port ${ssh_user}@127.0.0.1 "cp /private/var/containers/Data/System/*/Library/internal/data_ark.plist /tmp/private/var/root/Library/Lockdown"
            fi
            device_dumpactivation
            log "Copying $arg.tar"
            $scp -P $ssh_port ${ssh_user}@127.0.0.1:/tmp/$arg.tar .
            mv $arg.tar $arg-$device_ecid.tar
            if [[ $(tar -tf activation-$device_ecid.tar | grep -c "_record.plist") != 0 ]]; then
                cp activation-$device_ecid.tar $dump
            else
                warn "Activation record not found in tar. Will not save activation dump."
            fi
        else
            device_dumpbb
            if [[ $(tar -tf baseband-$device_ecid.tar | grep -c "bbticket.der") != 0 ]]; then
                cp baseband-$device_ecid.tar $dump
            else
                warn "bbticket not found in tar. Will not save baseband dump."
            fi
        fi
        kill $iproxy_pid
    else
        device_enter_ramdisk $arg
        device_dumprd
        $ssh -p $ssh_port root@127.0.0.1 "nvram auto-boot=1; reboot_bak"
        log "Done, device should reboot now"
        if [[ $mode != "baseband" && $mode != "actrec" ]]; then
            log "Put your device back in kDFU/pwnDFU mode to proceed, then run the script again."
            exit
        fi
    fi
    if [[ ! -e $dump ]]; then
        error "Failed to dump $arg from device. Make sure to have OpenSSH installed." \
              "* If your device is not activated, you can also use --ipsw-actrec=0 flag to skip this or disable Activation Stitching in Configure IPSW Options."
    fi
    log "Dumping $arg done: $dump"
}

device_dumpactivation() {
    local tmp="/tmp"
    local var="/var"
    if [[ $1 == "sshrd" ]]; then
        tmp="/mnt2/tmp"
        var="/mnt2"
    fi

    local actrec_files=(
        "mobile/Media/iTunes_Control/iTunes/IC-Info.sidv"
        "mobile/Library/FairPlay/iTunes_Control/iTunes/IC-Info.sisv"
        "wireless/Library/Preferences/com.apple.commcenter.plist"
    )

    $ssh -p "$ssh_port" "${ssh_user}@127.0.0.1" "
    mkdir -p $tmp/private/var
    cd $tmp/private/var
    mkdir -p \
        mobile/Media/iTunes_Control/iTunes \
        mobile/Library/FairPlay/iTunes_Control/iTunes \
        mobile/Library/Preferences \
        wireless/Library/Preferences

    cd $tmp
    for f in ${actrec_files[*]}; do
        cp \"$var/\$f\" \"private/var/\$f\"
    done

    chown -R 501:501 private/var/mobile
    chown -R 25:25 private/var/wireless

    tar -cvf \"activation.tar\" private
    "
}

device_dumpbb() {
    local bb2="Mav5"
    local root="/"
    local root2="/"
    local tmp="/tmp"
    case $device_type in
        iPhone4,1 ) bb2="Trek";;
        iPhone5,[34] ) bb2="Mav7Mav8";;
    esac
    if [[ $1 == "rd" ]]; then
        root="/mnt1/"
        root2=
        tmp="/mnt2/tmp"
    fi
    log "Creating baseband.tar"
    case $device_vers in
        5* ) $scp -P $ssh_port root@127.0.0.1:${root}usr/standalone/firmware/$bb2-personalized.zip .;;
        6* ) $scp -P $ssh_port root@127.0.0.1:${root}usr/local/standalone/firmware/Baseband/$bb2/$bb2-personalized.zip .;;
    esac
    case $device_vers in
        [56]* )
            mkdir -p usr/local/standalone/firmware/Baseband/$bb2
            file_extract $bb2-personalized.zip usr/local/standalone/firmware/Baseband/$bb2
            cp $bb2-personalized.zip usr/local/standalone/firmware/Baseband/$bb2
        ;;
        * )
            $ssh -p $ssh_port root@127.0.0.1 "cd $root; tar -cvf $tmp/baseband.tar ${root2}usr/local/standalone/firmware"
            $scp -P $ssh_port root@127.0.0.1:$tmp/baseband.tar .
            if [[ ! -s baseband.tar ]]; then
                error "Dumping baseband tar failed. Please run the script again" \
                      "* If your device is on iOS 9 or newer, make sure to set the version of the SSH ramdisk correctly."
            fi
            tar -xvf baseband.tar -C .
            rm baseband.tar
            pushd usr/local/standalone/firmware/Baseband/$bb2 >/dev/null
            zip -r0 $bb2-personalized.zip *
            file_extract $bb2-personalized.zip
            popd >/dev/null
        ;;
    esac
    if [[ $device_type == "iPhone4,1" ]]; then
        mkdir -p usr/standalone/firmware
        cp usr/local/standalone/firmware/Baseband/$bb2/$bb2-personalized.zip usr/standalone/firmware
    fi
    tar_root baseband-$device_ecid.tar usr
}

device_dumprd() {
    local dump="../saved/$device_type"
    local dmps
    local dmp2
    local vers
    local tmp="/mnt2/tmp"

    device_ramdisk_iosvers
    vers=$device_vers
    if [[ -z $vers ]]; then
        warn "Something wrong happened. Failed to get iOS version."
        print "* Please reboot the device into normal operating mode, then perform a clean \"slide to power off\", then try again."
        $ssh -p $ssh_port root@127.0.0.1 "reboot_bak"
        return
    fi
    log "Mounting filesystems"
    case $vers in
        9.* | 10.* ) $ssh -t -p $ssh_port root@127.0.0.1 "/sbin/fsck_hfs -f /dev/disk0s1s2";;
    esac
    $ssh -t -p $ssh_port root@127.0.0.1 "mount.sh"
    sleep 1

    case $device_type in
        iPhone[45]* | iPad2,[67] | iPad3,[56] )
            log "Dumping both baseband and activation tars"
            print "* Reminder to backup dump tars if needed"
            device_dumpbb rd
            if [[ $(tar -tf baseband-$device_ecid.tar | grep -c "bbticket.der") != 0 ]]; then
                cp baseband-$device_ecid.tar $dump
            else
                warn "bbticket not found in tar. Will not save baseband dump."
            fi
        ;;
    esac

    dmp2="root/Library/Lockdown"
    local new
    case $vers in
        [34567]* ) dmps="$dmp2";;
        8* | 9.[012]* ) dmps="mobile/Library/mad";;
        * )
            dmps="containers/Data/System/*/Library/activation_records"
            dmp2+="/activation_records"
            new=1
        ;;
    esac
    log "Creating activation.tar"
    $ssh -p $ssh_port root@127.0.0.1 "mkdir -p $tmp/private/var/$dmp2; cp -R /mnt2/$dmps/* $tmp/private/var/$dmp2"
    #$ssh -p $ssh_port root@127.0.0.1 "cd $tmp/$dmp2/activation_records; mv *_record.plist activation_record.plist"
    if [[ $new == 1 ]]; then
        $ssh -p $ssh_port ${ssh_user}@127.0.0.1 "cp /mnt2/containers/Data/System/*/Library/internal/data_ark.plist $tmp/private/var/root/Library/Lockdown"
    fi
    device_dumpactivation sshrd
    log "Copying activation.tar"
    print "* Reminder to backup dump tars if needed"
    $scp -P $ssh_port root@127.0.0.1:$tmp/activation.tar .
    if [[ ! -s activation.tar ]]; then
        error "Dumping activation record tar failed. Please run the script again" \
              "* If your device is on iOS 9 or newer, make sure to set the version of the SSH ramdisk correctly."
    fi
    mv activation.tar activation-$device_ecid.tar
    if [[ $(tar -tf activation-$device_ecid.tar | grep -c "_record.plist") != 0 ]]; then
        cp activation-$device_ecid.tar $dump
    else
        warn "Activation record not found in tar. Will not save activation dump."
    fi
    $ssh -p $ssh_port root@127.0.0.1 "rm -f $tmp/*.tar"
}

device_activate() {
    log "Attempting to activate device with ideviceactivation"
    if [[ $device_imei == "9900"* || $device_activationissue == 1 || $ipsw_canhacktivate == 1 ]]; then
        print "* For iPhone 4 and older devices, make sure to have a valid SIM card."
        if (( device_vers_maj <= 7 )); then
            print "* For hacktivation, go to \"Restore/Downgrade\" or \"Useful Utilities -> Hacktivate Device\" instead."
        fi
    fi
    $ideviceactivation $(device_udid_arg) activate
    if [[ $device_name == "iPod"* ]] && (( device_vers_maj <= 3 )); then
        $ideviceactivation $(device_udid_arg) itunes
    fi
    print "* If it returns an error, just try again."
    device_unactivated=$($ideviceactivation $(device_udid_arg) state | grep -c "Unactivated")
    pause
}


device_deactivate() {
    warn "This option will deactivate your device."
    print "* Only use this option if your device has no activation issues."
    print "* Useful for fixing push notification issues after restoring with activation records stitched to the IPSW."
    select_yesno
    if [[ $? != 1 ]]; then
        return
    fi
    log "Attempting to deactivate device with ideviceactivation"
    $ideviceactivation $(device_udid_arg) deactivate
    device_unactivated=$($ideviceactivation $(device_udid_arg) state | grep -c "Unactivated")
    if [[ -n $ipsw_actrec || -n $device_auto_actrec ]]; then
        ipsw_actrec=
        device_auto_actrec=
        log "Activation Records stitching has also been disabled. Proceed with caution"
    fi
    pause
}

device_find_ssh() {
    local ip="127.0.0.1"
    local port="-p $ssh_port"
    if [[ -n $1 && $device_mode == "none" ]]; then
        ip="$1"
        port=
    fi
    log "Checking for device..."
    local found=$($ssh $port ${ssh_user}@$ip "echo 1")
    if [[ $found != 1 && $mode == *"hacktivate" ]]; then
        error "Unable to connect to device via SSH. Incorrect password? If your device is not jailbroken, jailbreak it first using Legacy iOS Kit." \
              "* Alternatively, restore using Legacy iOS Kit with the jailbreak option enabled."
    elif [[ $found != 1 ]]; then
        error "Unable to connect to device via SSH. Incorrect password? Make sure your device is jailbroken and OpenSSH is installed."
    fi
}

hacktivate_prepare() {
    local type="$device_type"
    local vers="$device_vers"
    if (( device_proc >= 4 )) && [[ $device_type != "iPhone2,1" && $vers != "3.2"* ]]; then
        type="iPhone2,1"
    fi
    if [[ -n $device_target_vers ]]; then
        vers="$device_target_vers"
    fi

    hacktivate_patch=$(echo ../resources/firmware/FirmwareBundles/Down_"${type}_${vers}_"*.bundle/lockdownd.patch)
    if [[ $device_type == "iPhone3,3" && $vers == "4.2"* ]]; then
        hacktivate_patch="../resources/patch/lockdownd.n92.8E200.patch"
    elif [[ $device_type == "iPhone2,1" && $vers == "3.0"* ]]; then
        hacktivate_patch="../resources/patch/lockdownd.n88.7A341.patch"
    fi

    if [[ $vers == "7."* || $ipsw_isbeta == 1 ]]; then
       hacktivate_dap=1
       log "Hacktivate: data_ark.plist FactoryActivated"
       return
    elif [[ ! -s "$hacktivate_patch" && $mode != "device_hacktivate" ]]; then
        error "Hacktivate: There seems to be no lockdownd patch for this device/version combination. Cannot continue."
    elif [[ ! -s "$hacktivate_patch" ]]; then # use hacktivated
        log "Hacktivate: Use hacktivated patcher"
        return
    fi

    log "Hacktivate: $hacktivate_patch"
}

device_hacktivate() {
    local rd=
    local root=
    local bspqmishim="/tmp/bspqmishim.deb"

    if [[ $1 == "rd" ]]; then
        rd=1
        root="/mnt1"
        bspqmishim="/mnt1/private/var/root/Media/Cydia/AutoInstall/bspqmishim.deb"
    else
        hacktivate_prepare
        device_iproxy
        device_ssh_message
        device_sshpass
        device_find_ssh
    fi

    local lockdownd="$root/usr/libexec/lockdownd"
    local lockdownd_orig="$root/usr/libexec/lockdownd.orig"
    local data_ark="$root/private/var/root/Library/Lockdown/data_ark.plist"

    if [[ $hacktivate_dap == 1 ]]; then
        echo '<plist><dict><key>com.apple.mobile.lockdown_cache-ActivationState</key><string>FactoryActivated</string></dict></plist>' > data_ark.plist
        log "Copying data_ark.plist to device"
        $scp -P $ssh_port data_ark.plist root@127.0.0.1:"$data_ark"

        if [[ $device_type == "iPhone3,3" && $device_vers_maj == 4 ]]; then
            log "Transferring BSPQMIShim"
            $scp -P $ssh_port $jelbrek/bspqmishim.deb root@127.0.0.1:"$bspqmishim"

            if [[ $rd != 1 ]]; then
                log "Installing BSPQMIShim"
                $ssh -t -p $ssh_port root@127.0.0.1 "dpkg -i /tmp/bspqmishim.deb"
            fi
        fi

        if [[ $rd != 1 ]]; then
            $ssh -p $ssh_port root@127.0.0.1 "reboot"
            log "Done. Your device should reboot now"
        fi
        return
    fi

    log "Checking lockdownd"
    local lock="$($ssh -p $ssh_port root@127.0.0.1 "ls \"$lockdownd_orig\" 2>/dev/null")"
    if [[ -n $lock ]]; then
        if [[ $rd == 1 ]]; then
            warn "Device is already hacktivated."
        else
            warn "Device is already hacktivated. Cannot continue."
            print "* If you want to revert, you may want to select \"Revert Hacktivation\" instead."
        fi
        return
    fi

    log "Getting lockdownd"
    $scp -P $ssh_port root@127.0.0.1:"$lockdownd" .

    if [[ ! -s lockdownd ]]; then
        if [[ $rd == 1 ]]; then
            warn "Getting lockdownd failed."
        else
            error "Getting lockdownd failed. Cannot continue."
        fi
        return
    fi

    log "Patching lockdownd"
    if [[ -s "$hacktivate_patch" ]]; then
        $bspatch lockdownd lockdownd.patched "$hacktivate_patch"
    else
        "$dir/hacktivated" lockdownd lockdownd.patched
    fi

    if [[ ! -s lockdownd.patched ]]; then
        if [[ $rd == 1 ]]; then
            warn "Patching lockdownd failed."
        else
            error "Patching lockdownd failed. Cannot continue."
        fi
        return
    fi

    log "Renaming original lockdownd"
    $ssh -p $ssh_port root@127.0.0.1 "[[ ! -e \"$lockdownd_orig\" ]] && mv \"$lockdownd\" \"$lockdownd_orig\""

    log "Copying patched lockdownd to device"
    $scp -P $ssh_port lockdownd.patched root@127.0.0.1:"$lockdownd"
    $ssh -p $ssh_port root@127.0.0.1 "chmod +x \"$lockdownd\""

    if [[ $rd == 1 ]]; then
        log "Hacktivate done"
    else
        $ssh -p $ssh_port root@127.0.0.1 "reboot"
        log "Done. Your device should reboot now"
    fi
}

device_reverthacktivate() {
    device_iproxy
    device_ssh_message
    device_sshpass
    device_find_ssh
    if (( device_vers_maj <= 6 )); then
        log "Getting lockdownd.orig"
        $scp -P $ssh_port root@127.0.0.1:/usr/libexec/lockdownd.orig .
        if [[ -s lockdownd.orig ]]; then
            mv lockdownd.orig lockdownd
        else
            warn "Getting lockdownd.orig failed. Will need to grab lockdownd from IPSW for $device_type-$device_vers."
            ipsw_path="../${device_type}_${device_vers}_${device_build}_Restore"
            if [[ ! -s "$ipsw_path.ipsw" ]]; then
                ipsw_download "$ipsw_path" $device_vers $device_build
            fi
            device_target_build="$device_build"
            device_fw_key_check
            local name=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "RootFS") | .filename')
            local key=$(echo $device_fw_key | $jq -j '.keys[] | select(.image == "RootFS") | .key')
            file_extract_from_archive "$ipsw_path.ipsw" $name
            "$dir/dmg" extract $name rootfs.dec -k $key
            "$dir/hfsplus" rootfs.dec extract usr/libexec/lockdownd lockdownd
            rm $name rootfs.dec
        fi
        if [[ ! -s lockdownd ]]; then
            error "Getting lockdownd failed. Cannot continue."
        fi
        log "Copying lockdownd to device"
        $scp -P $ssh_port lockdownd root@127.0.0.1:/usr/libexec/lockdownd
    fi
    $ssh -p $ssh_port root@127.0.0.1 "chmod +x /usr/libexec/lockdownd; rm -f /usr/libexec/lockdownd.orig /var/root/Library/Lockdown/data_ark.plist; reboot"
    log "Done. Your device should reboot now"
}

restore_customipsw_confirm() {
    print "* You are about to restore with a custom IPSW."
    print "* This option is for IPSWs like whited00r or GeekGrade, and for IPSWs made with Legacy iOS Kit."
    if [[ $device_newbr == 1 ]]; then
        warn "Your device is a new bootrom model and some custom IPSWs might not be compatible."
        [[ $device_type == "iPhone2,1" ]] && print "* For iPhone 3GS, after restoring you will need to go to Useful Utilities -> Install alloc8 Exploit"
    else
        warn "IPSWs made with Legacy iOS Kit that contain activation records or baseband only work on the device they were made for."
    fi
    if [[ $platform == "macos" ]] && [[ $device_type == "iPod2,1" || $device_proc == 1 ]]; then
        echo
        warn "Restoring to 2.x and lower might not work on newer versions of macOS."
        print "* First, try restoring without usbmuxd. Only try using usbmuxd if that does not work."
        print "* For more info, see: https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/usbmuxd-usage-on-macOS"
    fi
    if [[ $device_type == "iPhone1,"* ]]; then
        echo
        print "* Note that you might need to restore twice, due to NOR flash."
        print "* For iPhone 2G/3G, the second restore may fail due to baseband."
        print "* You can exit recovery mode after by going to: Main Menu -> Exit Recovery Mode"
    fi
    select_yesno
    if [[ $? != 1 ]]; then
        return
    fi
    mode="customipsw"
}

restore_customipsw() {
    menu_ipsw_browse "custom"
    if [[ -z $ipsw_path ]]; then
        error "No IPSW selected, cannot continue."
    fi
    if ipsw_marker_load "$ipsw_path"; then
        ipsw_custom="$ipsw_path"
        shsh_path=
        if [[ $device_target_other == 1 ]]; then
            menu_shsh_browse
            [[ -s $shsh_path ]] || error "No Target SHSH selected, cannot continue."
        elif [[ $device_target_powder == 1 && $device_proc != 4 ]] && ! ipsw_base_signed; then
            menu_shsh_browse base
            [[ -s $shsh_path ]] || error "No Base SHSH selected, cannot continue."
        fi
        restore_deviceprepare
        restore_prepare
        return
    fi
    if [[ $device_proc == 1 ]]; then
        if [[ $device_target_vers == "3.1.3" ]]; then
            device_enter_mode DFU
        else
            device_enter_mode WTF
        fi
    else
        device_enter_mode pwnDFU
    fi
    ipsw_custom="$ipsw_path"
    restore_latest custom
}

device_dfuipsw_confirm() {
    local msg1="restore"
    local msg2="This"
    if [[ $1 == "ipsw" ]]; then
        msg1="create"
        msg2+=" IPSW"
    fi
    print "* You are about to $msg1 a DFU IPSW."
    print "* $msg2 will force the device to enter DFU mode, which is useful for devices with broken buttons."
    if [[ $1 != "ipsw" ]]; then
        print "* All device data will be wiped! Only proceed if you have backed up your data."
        print "* Expect the restore to fail and the device to be stuck in DFU mode."
    fi
    select_yesno
    if [[ $? != 1 ]]; then
        return
    fi
    mode="device_dfuipsw$1"
}

device_dfuipswipsw() {
    device_dfuipsw ipsw
}

device_dfuipsw() {
    # the only change done to the "dfu ipsw" is just applelogo copied and renamed to llb
    # replacing llb with an invalid img3/im4p to make the restore fail, the device will then fallback to true dfu mode
    # https://theapplewiki.com/wiki/DFU_Mode#Enter_True_Hardware_DFU_Mode_Automatically
    # this function theoretically works on 64-bit devices, but restoring the dfu ipsw requires entering dfu for pwned restore
    # which defeats the point of doing a dfu ipsw in the first place, so dfu ipsw is available for 32-bit devices only
    local ExtraArgs="-ey"
    if [[ $device_proc == 1 ]]; then
        ExtraArgs+="c"
        device_latest_vers="3.1.3"
        device_latest_build="7E18"
    elif [[ $device_type == "AppleTV2,1" ]]; then
        device_latest_vers="6.1.4"
        device_latest_build="10B809"
    fi
    device_target_vers="$device_latest_vers"
    device_target_build="$device_latest_build"
    ipsw_latest_set
    ipsw_path="../$ipsw_latest_path"
    if [[ -s "$ipsw_path.ipsw" && ! -e "$ipsw_dfuipsw.ipsw" ]]; then
        ipsw_verify "$ipsw_path" "$device_target_build"
    elif [[ ! -s "$ipsw_path.ipsw" ]]; then
        ipsw_download "$ipsw_path"
    fi
    if [[ -s "$ipsw_dfuipsw.ipsw" ]]; then
        log "Found existing DFU IPSW. Skipping IPSW creation."
    else
        cp -v $ipsw_path.ipsw temp.ipsw
        local llb="$device_model"
        case $device_latest_vers in
            [34567].* ) llb+="ap";;
        esac
        local all="Firmware/all_flash"
        local applelogo
        if (( device_proc >= 6 )) && [[ $device_type != AppleTV[23]* ]]; then
            ipsw_hwmodel_set
            case $device_type in
                iPhone9,[13] ) llb="d10";;
                iPhone9,[24] ) llb="d11";;
                iPhone[78]* | iPad6,1* ) llb="$device_model";;
                * ) llb="$ipsw_hwmodel"
            esac
            case $device_type in
                iPhone5,[1234] ) applelogo="applelogo@2x~iphone.s5l8950x.img3";;
                iPad3,[456] ) applelogo="applelogo@2x~ipad.s5l8955x.img3";;
                iPhone* ) applelogo="applelogo@2x~iphone.im4p";;
                iPad* ) applelogo="applelogo@2x~ipad.im4p";;
            esac
        else
            all="$all_flash"
            local bm="BuildManifest.plist"
            [[ $device_proc == 1 ]] && bm="BuildManifesto.plist"
            log "Extracting BuildManifest from IPSW..."
            file_extract_from_archive temp.ipsw $bm
            applelogo="$($PlistBuddy -c "Print BuildIdentities:0:Manifest:AppleLogo:Info:Path" $bm | tr -d '"')"
            applelogo="$(basename "$applelogo")"
        fi
        llb="LLB.$llb.RELEASE"
        if (( device_proc > device_proc_32bit )) && [[ $device_type != AppleTV[23]* ]]; then
            llb+=".im4p"
        else
            llb+=".img3"
        fi
        mkdir -p $all
        file_extract_from_archive temp.ipsw $all/$applelogo
        mv -v $applelogo $all/$llb
        zip -r0 temp.ipsw $all/*
        mv -v temp.ipsw $ipsw_dfuipsw.ipsw
    fi
    if [[ $1 == "ipsw" ]]; then
        return
    fi
    ipsw_path="$ipsw_dfuipsw"
    device_enter_mode Recovery
    ipsw_extract
    ExtraArgs+=" $(device_idevicerestore_pin_arg)"
    log "Running idevicerestore with command: $idevicerestore $ExtraArgs \"$ipsw_path.ipsw\""
    $idevicerestore $ExtraArgs "$ipsw_path.ipsw"
    log "Device should now be stuck in DFU mode"
    print "* You may now restore the device. Run the script again and select Restore/Downgrade"
}

validate_build() {
    local raw_build="$1"
    [[ -z "$raw_build" ]] && return 1

    # Extract last character and force it to lowercase
    local last_char=$(printf '%s' "${raw_build: -1}" | tr '[:upper:]' '[:lower:]')
    # Convert entire string to uppercase
    local formatted_build=$(printf '%s' "$raw_build" | tr '[:lower:]' '[:upper:]')

    # If last char was a letter, append it
    if [[ "$last_char" =~ ^[a-z]$ ]]; then
        formatted_build="${formatted_build%?}${last_char}"
    fi

    # Match pattern: digits + uppercase letters + digits + optional lowercase letter
    if [[ "$formatted_build" =~ ^[0-9]+[A-Z]+[0-9]+[a-z]?$ ]]; then
        echo "$formatted_build"
        return 0
    fi

    return 1
}

device_enter_build() {
    while true; do
        device_rd_build=
        read -p "$(input 'Enter build version (eg. 10B329): ')" device_rd_build

        if [[ -z $device_rd_build ]]; then
            return
        fi

        if formatted_result=$(validate_build "$device_rd_build"); then
            device_rd_build="$formatted_result"
            break
        fi

        log "Build version input is not valid. Please try again"
    done
}

menu_justboot() {
    local menu_items
    local selected
    local back
    local build_id
    local recent="../saved/$device_type/justboot_${device_ecid}"

    # Store original device info to prevent it from being overwritten
    local original_device_type="$device_type"
    local original_device_ecid="$device_ecid"
    local original_device_name="$device_name"

    while [[ -z "$mode" && -z "$back" ]]; do
        menu_items=()

        # Add Connected Device option first if it exists in boot history
        if [[ -s "$recent" ]]; then
            # Use stored device name to avoid overwriting global variables
            menu_items+=("Connected Device [$original_device_name]")
        fi

        # Add other options
        menu_items+=("Enter Build Version" "Select IPSW")

        # Check for boot history files for current device type
        local history_count=$(find "../saved/$device_type" -name "justboot_*" -type f 2>/dev/null | wc -l)

        # Also check for any boot history files regardless of device type
        local total_history_count=$(find "../saved" -name "justboot_*" -type f 2>/dev/null | wc -l)

        if [[ $history_count -gt 0 ]]; then
            menu_items+=("Boot History")
        elif [[ $total_history_count -gt 0 ]]; then
            menu_items+=("Boot History (All Devices)")
        fi
        menu_items+=("Custom Bootargs")
        if [[ $device_type == "iPod4,1" ]]; then
            menu_items+=("(*) iOS 7.1.2")
        fi
        if [[ -n $build_id ]]; then
            menu_items+=("(*) Just Boot")
        fi
        menu_items+=("Go Back")
        menu_print_info
        print " > Main Menu > Just Boot"
        print "* You are about to do a tethered boot."
        print "* To know more about build version, go here: https://theapplewiki.com/wiki/Firmware"
        echo
        if [[ -n $ipsw_justboot_path ]]; then
            print "* Selected IPSW: $ipsw_justboot_path.ipsw"
            print "* IPSW Version: $device_target_vers-$device_target_build"
        elif [[ -n $build_id ]]; then
            print "* Build version entered: $build_id"
        else
            print "* Enter build version or select IPSW to continue"
        fi
        echo
        if [[ -n $device_bootargs ]]; then
            print "* Custom Bootargs: $device_bootargs"
        else
            print "* You may enter custom bootargs (optional, experimental option)"
            print "* Default Bootargs: pio-error=0 -v"
        fi
        echo
        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"
        case $selected in
            "Enter Build Version" )
                print "* Enter the build version of your device's current iOS version to boot."
                device_enter_build
                case $device_rd_build in
                    *[bcdefgkmpquv] )
                        log "iOS beta detected. Entering build version is not supported. Select the IPSW instead."
                        pause
                        continue
                    ;;
                esac
                ipsw_justboot_path=
                build_id="$device_rd_build"
            ;;
            "Select IPSW" )
                menu_ipsw_browse "justboot"
                ipsw_justboot_path="$ipsw_path"
                build_id="$device_target_build"
                device_rd_build="$build_id"
            ;;
            "Connected Device ["* )
                build_id="$(cat $recent)"
                device_rd_build="$build_id"
                log "Selected connected device build version: $build_id"
            ;;
            "Boot History" | "Boot History (All Devices)" )
                build_id=
                menu_justboot_history
                if [[ -n $build_id ]]; then
                    device_rd_build="$build_id"
                fi
                # Restore original device info after history menu
                device_type="$original_device_type"
                device_ecid="$original_device_ecid"
                device_name="$original_device_name"
            ;;
            "(*) Just Boot" )
                echo "$build_id" > $recent
                mode="device_justboot"
                if [[ $device_type == "iPod4,1" && $build_id == "11"* ]]; then
                    mode="device_justboot_specialios7"
                fi
            ;;
            "(*) iOS 7.1.2" )
                echo "11D257" > $recent
                mode="device_justboot_specialios7"
            ;;
            "Custom Bootargs" ) read -p "$(input 'Enter custom bootargs: ')" device_bootargs;;
            "Go Back" ) back=1;;
        esac
    done
}

menu_justboot_history() {
    local menu_items=()
    local selected
    local back
    local history_files
    local saved_dir="../saved"

    history_files=($(find "$saved_dir" -name "justboot_*" -type f 2>/dev/null -exec ls -t {} +))

    if [[ ${#history_files[@]} -eq 0 ]]; then
        warn "No boot history found"
        pause
        return
    fi

    # Add all devices in chronological order (newest first)
    for file in "${history_files[@]}"; do
        local device_type_from_file=$(basename "$(dirname "$file")")
        local ecid=$(basename "$file" | sed 's/justboot_//')

        local build_version=$(cat "$file" 2>/dev/null | tr -d '\n')

        # Get device name
        local device_name=""
        local temp_device_type="$device_type_from_file"
        device_type="$temp_device_type"
        device_get_name
        device_name="$device_name"

        # Get iOS version - prioritize firmwares.json as it's more reliable
        local ios_version=""

        # First try firmwares.json (most reliable)
        local firmwares_file=""
        for path in "$saved_dir/firmwares.json" "saved/firmwares.json" "../saved/firmwares.json"; do
            if [[ -s "$path" ]]; then
                firmwares_file="$path"
                break
            fi
        done

        # Download firmwares.json if not found
        if [[ -z "$firmwares_file" ]]; then
            log "Downloading firmwares.json for iOS version lookup..."
            file_download https://api.ipsw.me/v2.1/firmwares.json/condensed firmwares.json
            mv firmwares.json "$saved_dir"
            firmwares_file="$saved_dir/firmwares.json"
        fi

        if [[ -n "$firmwares_file" ]]; then
            ios_version=$(cat "$firmwares_file" | $jq -r --arg build "$build_version" '
                [.. | objects | select(.buildid == $build) | .version] |
                if length > 0 then .[0] else empty end' 2>/dev/null)
        fi

        # Fallback to ver file if firmwares.json didn't work
        if [[ -z "$ios_version" ]]; then
            local ver_file="$saved_dir/$device_type_from_file/ver_$build_version"
            if [[ -s "$ver_file" ]]; then
                ios_version=$(cat "$ver_file" 2>/dev/null | tr -d '\n')
                if [[ "$ios_version" == *".dmg" ]]; then
                    local beta_version=$(echo "$ios_version" | sed 's/ios_\([0-9]*\)_beta.*/\1/')
                    if [[ "$beta_version" != "$ios_version" && -n "$beta_version" ]]; then
                        ios_version="${beta_version}.0 Beta"
                    else
                        ios_version="Beta"
                    fi
                elif [[ "$ios_version" == "?" ]]; then
                    ios_version=""
                fi
            fi
        fi

        if [[ -z "$ios_version" ]]; then
            ios_version="Build $build_version"
        fi

        if [[ -n "$build_version" ]]; then
            # Format device name
            local display_name="$device_name"
            if [[ ${#display_name} -gt 18 ]]; then
                display_name="${display_name:0:15}..."
            fi

            # Format iOS version
            local display_ios="$ios_version"
            if [[ ${#display_ios} -gt 12 ]]; then
                display_ios="${display_ios:0:9}..."
            fi

            local menu_item="$(printf "%-20s | %-15s | %s" "$display_name" "$display_ios" "$build_version")"
            menu_items+=("$menu_item")
        fi
    done

    menu_items+=("Go Back")

    while [[ -z "$vers" && -z "$back" ]]; do
        menu_print_info
        print " > Main Menu > Just Boot > Boot History"
        print "* Select a build version from your boot history:"
        echo

        input "Select an option:"
        select_option "${menu_items[@]}"
        selected="${menu_items[$?]}"

        case $selected in
            "Go Back" )
                back=1
            ;;
            * )
                vers=$(echo "$selected" | awk -F'|' '{print $3}' | tr -d ' ')
                if [[ -n "$vers" ]]; then
                    log "Selected build version: $vers"
                else
                    warn "Could not extract build version from selection"
                fi
            ;;
        esac
    done
}

device_justboot() {
    if [[ $device_usbliter8 == 1 ]]; then
        source "../resources/modules/a12a13.sh"
        device_justboot_a12a13
        return

    elif (( device_proc > device_proc_32bit )) && [[ $device_type != AppleTV[23]* ]]; then
        error "Just Boot is not supported for this device"
    fi
    formatted_result=$(validate_build "$device_rd_build")
    if [[ $? != 0 ]]; then
        error "Build version input is not valid. Please try again"
    fi
    if [[ -z $device_bootargs ]]; then
        device_bootargs="pio-error=0 -v"
    fi
    if [[ $device_type == "iPhone3,3" && $device_rd_build == "8E"* && $device_bootargs != *"$device_bootargs_csbypass"* ]]; then
        device_bootargs+=" $device_bootargs_csbypass" # for the patched CommCenter
    fi
    if [[ $main_argmode == "device_justboot" ]]; then
        cat "$device_rd_build" > "../saved/$device_type/justboot_${device_ecid}"
    fi
    device_ramdisk justboot
}

device_justboot_specialios7() {
    local patches="../resources/patch/touch4-ios7"
    local saves="../saved/touch4-ios7"
    if [[ -d "../saved/$device_type/touch4-ios7" ]]; then
        mv "../saved/$device_type/touch4-ios7" $saves
    fi
    if [[ ! -s $saves/$device_ecid ]]; then
        error "Cannot find device file for $device_ecid in saved. Need to restore/create an IPSW for iOS 7.1.2 first."
    fi

    source $saves/$device_ecid
    [[ -z $device_target_build ]] && device_target_build="11D257"
    log "device_target_build=$device_target_build"

    source "../resources/modules/touch4-ios7-repairs.sh"
    touch4_ios7_resources
    touch4_ios7_kernel "$saves/$device_target_build/kernelcache" "$saves/$device_target_build/kernelcache"

    device_enter_mode pwnDFU
    device_rd_build=
    patch_ibss
    log "Sending iBSS..."
    $irecovery $(device_ecid_arg) -f pwnediBSS.dfu
    sleep 1
    log "Sending iBEC..."
    $irecovery $(device_ecid_arg) -f $saves/pwnediBEC.dfu
    device_find_mode Recovery
    log "devicetree"
    $irecovery $(device_ecid_arg) -f $patches/DeviceTree.n81ap.img3
    $irecovery $(device_ecid_arg) -c devicetree
    log "kernelcache"
    $irecovery $(device_ecid_arg) -f $saves/$device_target_build/kernelcache
    $irecovery $(device_ecid_arg) -c bootx
    log "Device should now boot."
}

device_enter_ramdisk() {
    if (( device_proc > device_proc_checkm8 )) && [[ $device_type != AppleTV[23]* ]]; then
        error "SSH Ramdisk is not supported for this device"
    elif [[ $device_latest_vers == "16"* || $device_checkm8ipad == 1 ]]; then
        if [[ -n $device_build ]]; then
            device_rd_build="$device_build"
        else
            warn "Make sure to enter the correct ramdisk build for your device. If unsure, use your current iOS version."
            print "* If your device is on iOS 11.2.6 or older, leave the build blank to use the default ramdisk."
            warn "Booting an incompatible ramdisk on iOS 16 or newer will cause a bootloop. Proceed with caution."
            select_yesno "Select Y to continue, N to exit" 0
            if [[ $? != 1 ]]; then
                return
            fi
            print "* Pressing Enter/Return without entering a build will default to the iOS 14.3 ramdisk. Do not use this default on iOS 16 or newer; enter your current iOS version instead."
            device_enter_build # this is the user input part
        fi
        # 64-bit ramdisks need iOS 11.3 or newer, so devices on older versions use the default instead
        case $device_rd_build in
            [0-9][A-Z]* | 1[0-4][A-Z]* | 15[A-D]* )
                log "Build $device_rd_build is older than iOS 11.3, using the default ramdisk instead"
                device_rd_build=
            ;;
            ?* ) log "Using build $device_rd_build for the ramdisk";;
        esac
    elif (( device_proc > 7 )); then
        :
    elif [[ $device_proc == 7 ]]; then
        input "Version Select Option"
        print "* iOS 12 SSH Ramdisk is selected by default and is recommended."
        print "* Use the iOS 8 ramdisk only to fix iOS 7 devices that fail to boot after using the iOS 12 ramdisk."
        print "* If unsure, press Enter/Return to use the default version."
        select_yesno "Select Y for iOS 12, N for iOS 8" 1
        if [[ $? != 1 ]]; then
            device_ramdisk_ios8=1
        fi
    elif (( device_proc >= 5 )); then
        if [[ $device_mode == "Normal" ]]; then
            :
        elif [[ $device_type == "iPad2,"* && $device_rd_build == "8"* ]]; then
            device_rd_build=
        elif [[ -z $device_rd_build ]]; then
            print "* For mounting /var (/mnt2) on iOS 9-10, iOS 9.3.5 (13G36) is recommended."
            print "* Do not use iOS 9+ ramdisks on iOS 8 or lower, or vice versa."
            print "* If unsure, leave this blank and press Enter/Return to use the default version."
            device_enter_build
        fi
    else # a4 and older do not support setting sshrd version
        device_rd_build=
    fi

    if [[ $device_multiple == 1 ]]; then
        warn "Unplug all other iOS devices before continuing."
        print "* Devices in SSH ramdisk mode cannot be pinned by UDID, so only the target device should remain connected."
        pause
        device_udid= # clear the udid value
    fi

    if [[ $1 == "menu" ]]; then
        [[ $debug_mode != 1 ]] && clear
        device_iproxy no-logging
        device_sshpass alpine
        menu_ramdisk
        return
    fi

    if (( device_proc > device_proc_32bit )) && [[ $device_type != AppleTV[23]* ]]; then
        device_ramdisk64 $1
    else
        device_ramdisk $1
    fi
}

device_enter_ramdisk_menu() {
    device_enter_ramdisk menu
}

device_ideviceinstaller() {
    device_pair
    log "Installing selected IPA(s) to device using ideviceinstaller..."
    IFS='|' read -r -a ipa_files <<< "$ipa_path"
    for i in "${ipa_files[@]}"; do
        log "Installing: $i"
        $ideviceinstaller $(device_udid_arg) install "$i"
    done
}

device_appinst() {
    device_iproxy no-logging
    device_ssh_message
    device_sshpass
    log "Checking for appinst..."
    $ssh -p $ssh_port root@127.0.0.1 "appinst >/dev/null"
    if [[ $? != 6 ]]; then
        warn "appinst not detected. Please install appinst and OpenSSH first before using this option."
        kill $iproxy_pid
        return
    fi
    log "Installing selected IPA(s) to device using appinst..."
    IFS='|' read -r -a ipa_files <<< "$ipa_path"
    for i in "${ipa_files[@]}"; do
        local app="$(basename "$i")"
        log "Transferring: $app"
        $scp -P $ssh_port "$i" root@127.0.0.1:/tmp
        log "Installing: $app"
        $ssh -t -p $ssh_port root@127.0.0.1 "appinst '/tmp/$app'; rm '/tmp/$app'"
    done
    kill $iproxy_pid
}

device_plumesign() {
    local plumesign="plumesign-linux-$(uname -m)"
    [[ $platform == "macos" ]] && plumesign="plumesign-macos-universal"
    local owner="claration" # claration

    if [[ $plumesign_check_once != 1 ]]; then
        log "Checking for latest plumesign"
        download_from_url "https://api.github.com/repos/$owner/impactor/releases/latest" latest
        local latest="$(cat latest | $jq -r ".tag_name")"
        local current="$(cat ../saved/${plumesign}_version 2>/dev/null || echo "none")"
        log "Latest version: $latest, current version: $current"
        if [[ $current != "$latest" && $latest != "null" ]]; then
            rm -f ../saved/$plumesign
        fi
        if [[ ! -e ../saved/$plumesign ]]; then
            file_download https://github.com/$owner/impactor/releases/download/$latest/$plumesign $plumesign
            mv $plumesign ../saved
        fi
        echo "$latest" > ../saved/${plumesign}_version
        plumesign_check_once=1
    fi

    if [[ $1 == "check" ]]; then
        log "Running plumesign account devices"
        RUST_LOG=warn,plumesign=info ../saved/$plumesign account devices &>output
        if cat output |
            sed -n '/^\[.*INFO  plumesign::commands::account\] \[$/,/^    ]$/p' |
            sed '1s/^.*\] //' |
            awk -v device_type="$device_type" -v device_udid="$device_udid" '
                /Device \{/ { name = ""; device_number = "" }
                /name:/ {
                    name = $0
                    sub(/^.*name: "/, "", name)
                    sub(/".*/, "", name)
                }
                /device_number:/ {
                    device_number = $0
                    sub(/^.*device_number: "/, "", device_number)
                    sub(/".*/, "", device_number)
                }
                /}/ {
                    if (name == device_type && device_number == device_udid)
                        found = 1
                }
                END { exit !found }
            '
        then
            return 1
        fi
        return
    fi

    log "Running plumesign $1 $2"
    chmod +x ../saved/$plumesign
    RUST_LOG=warn,plumesign=info ../saved/$plumesign "$@"
    return $?
}

device_dumpapp() {
    device_iproxy
    device_ssh_message
    echo
    warn "The dump apps feature is not actively maintained/supported and may have issues."
    print "* If you encounter any issue, try going here instead: https://www.reddit.com/r/LegacyJailbreak/wiki/guides/crackingapps"
    device_sshpass

    local dumper_binary="ipainstaller"
    local selected2
    local selected3="ipainstaller" # Default for everyone else
    if (( device_vers_maj >= 5 && device_vers_maj <= 11 )) || (( device_vers_maj == 12 && device_vers_min < 1 )); then
        available_dumpers=("ipainstaller" "Clutch" "Go Back")
        echo
        print "* You should choose ipainstaller over Clutch for dumping most apps."
        print "* However, Clutch may dump some apps better, albeit with lower success rates."
        input "Choose one of the listed app dumper to use."
        select_option "${available_dumpers[@]}"
        selected3="${available_dumpers[$?]}"
        case $selected3 in
            "Clutch" )
                case $device_vers_maj in
                    5    ) dumper_binary="clutch13";;  # iOS 5
                    [67] ) dumper_binary="clutch204";; # iOS 6 - 7
                    *    ) dumper_binary="clutch";;    # iOS 8 - 12.0.x
                esac
            ;;
            "Go Back" ) kill $iproxy_pid; return;;
            * ) :;;
        esac
    fi
    if [[ $dumper_binary == "ipainstaller" ]] && (( device_vers_maj <= 10 )); then
        dumper_binary="ipainstaller_legacy"
    fi
    local dumper="../resources/appdump/$dumper_binary"

    log "Sending $selected3 to device"
    if [[ $device_vers_maj == 10 ]]; then
        cat $dumper | $ssh -p $ssh_port root@127.0.0.1 "cat > /tmp/$dumper_binary" &>scp.log &
        $ssh -p $ssh_port root@127.0.0.1 "chmod +x /tmp/$dumper_binary"
        sleep 3
        cat scp.log
        check="$(cat scp.log | grep -c "Connection reset")"
    else
        $scp -P $ssh_port $dumper root@127.0.0.1:/tmp
        local check=$?
    fi

    device_pair
    local available_apps_base="$($ideviceinstaller $(device_udid_arg) list --user)"
    local available_apps_json="["
    while IFS= read -r line; do
        [[ $line == CFBundleIdentifier* ]] && continue
        IFS=', ' read -r CFBundleIdentifier CFBundleShortVersionString CFBundleDisplayName <<< "$line"
        CFBundleShortVersionString="${CFBundleShortVersionString//\"/}"
        CFBundleDisplayName="${CFBundleDisplayName//\"/}"
        available_apps_json+="{\"CFBundleIdentifier\":\"$CFBundleIdentifier\","
        available_apps_json+="\"CFBundleShortVersionString\":\"$CFBundleShortVersionString\","
        available_apps_json+="\"CFBundleDisplayName\":\"$CFBundleDisplayName\"},"
    done <<< "$available_apps_base"
    available_apps_json="${available_apps_json%,}]"

    local available_apps=($(echo "$available_apps_json" | $jq -r 'to_entries[] | .value.CFBundleIdentifier' | tr '\n' ' '))
    local all_apps=("${available_apps[@]}")
    available_apps+=("Go Back")
    local app_index=0

    if [[ $check == 0 ]]; then
        mkdir -p ../saved/applications

        while true; do
            if [[ $1 == "all" ]]; then
                selected2="${all_apps[$app_index]}"
                if [[ -z $selected2 ]]; then
                    break
                fi
            else
                echo
                print "* Select an app listed below to dump as IPA."
                select_option "${available_apps[@]}"
                app_index=$?
                selected2="${available_apps[$app_index]}"
                case $selected2 in
                    "Go Back" ) break;;
                esac
            fi

            log "Dumping $selected2 with $selected3"
            print "* This process may take up to 5 minutes depending on the hardware and app size."
            print "* If the dumping gets stuck, you can press Ctrl+C to cancel, then retry."
            case $selected3 in
                "ipainstaller" )
                    $ssh -p $ssh_port root@127.0.0.1 "rm -f /tmp/$selected2.ipa" # Ensure target output path is empty
                    $ssh -p $ssh_port root@127.0.0.1 "/tmp/$dumper_binary -b $selected2 -o /tmp/$selected2.ipa"
                    check=$?
                ;;

                "Clutch" )
                    local ipa
                    if [[ $device_vers_maj == 5 ]]; then
                        $ssh -p $ssh_port root@127.0.0.1 "/tmp/$dumper_binary $(echo "$available_apps_json" | $jq --argjson i $app_index -r 'to_entries[$i] | .value.CFBundleDisplayName')" &>ssh.log
                        ipa="$(cat ssh.log | grep "/var/root/Documents/Cracked/"| tr -d "\t")"
                    else
                        $ssh -p $ssh_port root@127.0.0.1 "/tmp/$dumper_binary -d $selected2" &>ssh.log
                        ipa="$(cat ssh.log | grep "/private/var/mobile/Documents/Dumped/" | cut -d ' ' -f2)"
                    fi
                    $ssh -p $ssh_port root@127.0.0.1 "mv \"$ipa\" /tmp/$selected2.ipa"
                    check=$?
                    cat ssh.log
                ;;
            esac

            if [[ $check == 0 ]]; then
                local ipa_name="$(echo "$available_apps_json" | $jq --argjson i $app_index -r 'to_entries[$i].value | if (.CFBundleDisplayName == "") then .CFBundleIdentifier else .CFBundleDisplayName end + " " + .CFBundleShortVersionString').ipa"
                # Remove characters invalid in filenames
                ipa_name="$(printf '%s' "$ipa_name" | tr '/\\:*?"<>|' '_')"
                $scp -P $ssh_port root@127.0.0.1:/tmp/$selected2.ipa "../saved/applications"
                $ssh -p $ssh_port root@127.0.0.1 "rm /tmp/$selected2.ipa"
                mv "../saved/applications/$selected2.ipa" "../saved/applications/$ipa_name"
                log "Dumped successfully: saved/applications/$ipa_name"
            else
                warn "Failed to dump $selected2"
                pause
            fi

            if [[ $1 == "all" ]]; then
                ((app_index++))
            fi
        done
    else
        warn "Failed to connect to device via USB SSH."
        if [[ $device_vers_maj == 10 ]]; then
            print "* Try to re-install both OpenSSH and Dropbear, reboot, re-jailbreak, and try again."
        elif (( device_vers_maj <= 8 )); then
            print "* Try to re-install OpenSSH, reboot, and try again."
        else
            print "* Try to re-install OpenSSH, reboot, re-jailbreak, and try again."
        fi
        error "Failed to connect to device via SSH, cannot continue."
    fi
    kill $iproxy_pid
}

device_uicache() {
    if [[ $1 != "install" ]]; then
        device_iproxy
        print "* The default root password is: alpine"
        device_sshpass
    fi
    log "Running uicache"
    $ssh -p $ssh_port mobile@127.0.0.1 "uicache"
}

device_backup_create() {
    device_backup="../saved/backups/${device_ecid}_${device_type}/$(date +%Y-%m-%d-%H%M)"
    device_pair
    mkdir -p $device_backup
    pushd "$(dirname $device_backup)"
    dir="../../$dir"
    export LD_LIBRARY_PATH="$dir/lib"
    "$dir/idevicebackup2" $(device_udid_arg) backup --full "$(basename $device_backup)"
    popd
}

device_backup_restore() {
    device_backup="../saved/backups/$device_backup"
    device_pair
    pushd "$(dirname $device_backup)"
    dir="../../$dir"
    export LD_LIBRARY_PATH="$dir/lib"
    "$dir/idevicebackup2" $(device_udid_arg) -i restore --system --settings -s "$(ls "$(basename $device_backup)")" "$(basename $device_backup)"
    popd
}

device_erase() {
    print "* You have selected the option to Erase All Content and Settings."
    print "* As the option says, it will erase all data on the device and reset it to factory settings."
    print "* By the end of the operation, the device will be back on the setup screen."
    print "* If you want to proceed, please type the following: Yes, do as I say"
    read -p "$(input 'Do you want to proceed? ')" opt
    if [[ $opt != "Yes, do as I say" ]]; then
        error "Not proceeding."
    fi
    log "Proceeding."
    "$dir/idevicebackup2" $(device_udid_arg) erase
}

device_trollrestore() {
    local trollrestore="../saved/TrollRestore"
    local venv_name="${trollrestore}-newpy_venv"
    local venv

    python3_init
    if (( python_minver <= 13 )); then
        venv_name="${trollrestore}-oldpy_venv"
    fi
    venv="../saved/$venv_name"

    device_pair
    if [[ ! -d $trollrestore ]]; then
        log "Downloading TrollRestore"
        file_download https://github.com/JJTech0130/TrollRestore/releases/download/1.0/TrollRestore_Linux.zip TrollRestore_Linux.zip 0673de2ebb9d17351231d6d6a615bb0933e43b0a
        mkdir -p $trollrestore
        file_extract TrollRestore_Linux.zip $trollrestore
    fi

    # remove old venv
    if [[ -d "../saved/TrollRestore_venv" ]]; then
        rm -r "../saved/TrollRestore_venv"
    fi

    if [[ ! -d $venv || ! -s $venv/bin/python3 ]]; then
        log "Creating venv for TrollRestore"
        python3 -m venv $venv
    fi
    if [[ ! -d $venv || ! -s $venv/bin/python3 ]]; then
        error "Creation of venv seems to have failed. Please run the script again" \
              "* If you do not have Python 3 installed, install it since TrollRestore requires it."
    fi

    log "Installing dependencies using pip..."
    local reqs_txt="requirements.txt"
    if (( python_minver <= 13 )); then
        reqs_txt="../resources/trollrestore-oldpy_requirements.txt"
    else
        sed '1s/.*/pymobiledevice3<=6.2.0/' "$trollrestore/requirements.txt" > requirements.txt
        echo -e "\nconstruct-typing<=0.7.0" >> requirements.txt
    fi
    $venv/bin/pip install --upgrade pip
    $venv/bin/pip install -r "$reqs_txt"
    if (( python_minver <= 13 )); then
        $venv/bin/pip install --no-deps qh3\<1.0.0
        $venv/bin/pip install --no-deps pymobiledevice3\<=4.2.0
    fi

    log "Running TrollRestore..."
    print "* When it prompts to enter app name, type Tips and press Enter/Return"
    "$(cd .. && pwd)/saved/$venv_name/bin/python3" $trollrestore/trollstore.py
}

ipsw_validate_toggle() {
    local option="$1"
    local value="$2"

    case $value in
        0|1 ) return 0;;
        * )
            error "Invalid value for $option: '$value'. Expected 0 or 1."
            return 1
        ;;
    esac
}

main() {
    if [[ $debug_mode != 1 ]]; then
        clear
    fi
    print " *** Legacy iOS Kit ***"
    print " - Script by LukeZGD -"
    echo
    version_get

    if [[ $EUID == 0 && $run_as_root != 1 ]]; then
        error "Running the script as root is not allowed."
    fi

    if [[ ! -d "../resources" ]]; then
        error "The resources folder cannot be found. Replace resources folder and try again." \
              "* If resources folder is present try removing spaces from path/folder name"
    fi

    set_tool_paths

    if [[ $no_internet_check != 1 ]]; then
        log "Checking Internet connection..."
        local try=("google.com" "www.apple.com" "208.67.222.222")
        local check
        local timeout="-w3"
        [[ $platform == "macos" ]] && timeout="-t3"
        rm -f ../saved/ping_res.txt
        for i in "${try[@]}"; do
            log "Trying to ping: $i"
            ping -c1 $timeout "$i" >> ../saved/ping_res.txt 2>&1
            check=${PIPESTATUS[0]}
            if [[ $check == 0 ]]; then
                break
            fi
        done
        if [[ $check != 0 ]]; then
            local error_msg=
            if [[ -n $debian_ver ]]; then
                error_msg="* On Debian, try running this to fix the ping command: sudo /usr/sbin/setcap 'cap_net_admin,cap_net_raw+ep' \$(command -v ping)"
            fi
            error "Please check your Internet connection before proceeding." "$error_msg"
        fi
    fi

    local checks=(curl git xxd)
    local check_fail
    for check in "${checks[@]}"; do
        if [[ $debug_mode == 1 ]]; then
            log "Checking for $check in PATH"
        fi
        if [[ ! $(command -v $check) ]]; then
            warn "$check not found in PATH"
            check_fail=1
        fi
    done
    if [[ -z $unzip2 || -z $zip2 ]]; then
        warn "unzip/zip not found in PATH"
        check_fail=1
    fi

    if [[ -s ../resources/firstrun ]]; then
        mv ../resources/firstrun ../saved/
    fi
    if [[ ! -s ../saved/firstrun || $(cat ../saved/firstrun) != "$platform_ver" || $check_fail == 1 ]]; then
        install_depends
    fi

    version_check

    device_get_info
    mkdir -p ../saved/baseband ../saved/$device_type ../saved/shsh

    mode=
    if [[ -n $main_argmode ]]; then
        mode="$main_argmode"
    else
        menu_main
    fi

    case $mode in
        "custom-ipsw" )
            [[ $ipsw_configured_options != 1 ]] && ipsw_preference_set
            restore_deviceprepare
            ipsw_prepare
            log "Done creating custom IPSW"
        ;;
        "downgrade" )
            [[ $ipsw_configured_options != 1 ]] && ipsw_preference_set
            restore_deviceprepare
            ipsw_prepare
            restore_prepare
        ;;
        "baseband" )
            device_dump baseband
            log "Baseband dumping is done"
            print "* To stitch baseband to IPSW, run Legacy iOS Kit with --disable-bbupdate flag:"
            print "    > ./restore.sh --disable-bbupdate"
        ;;
        "actrec" )
            device_dump activation
            log "Activation records dumping is done"
            print "* The output tar file contains the plist file(s) dumped. Activation record plist is all you need for activation"
            if (( device_proc <= device_proc_32bit )); then
                print "* Note: Using the activation records only works on iOS 9.2.1 or lower. It will not work on iOS 9.3+"
                print "* To stitch activation to IPSW, run Legacy iOS Kit with --ipsw-actrec=1 flag:"
                print "    > ./restore.sh --ipsw-actrec=1"
            fi
        ;;
        "restore-update" ) restore_latest update;;
        "kdfu"         ) device_enter_mode kDFU;;
        "ramdisknvram" ) device_ramdisk clearnvram;;
        "pwned-ibss"   ) device_enter_mode pwnDFU;;
        "enterrecovery") device_enter_mode Recovery;;
        "exitrecovery" )
            log "Attempting to exit Recovery mode."
            $irecovery $(device_ecid_arg) -n
            if [[ $device_proc != 1 && $device_type != "iPod2,1" ]] && (( device_proc <= device_proc_32bit )); then
                print "* Note: For tethered downgrades, you need to boot your device using the Just Boot option. Exiting recovery mode will not work."
            fi
            if [[ $device_can_powder == 1 || $device_can_drav6 == 1 ]]; then
                print "* Note 2: If your device is stuck in recovery mode, it may have been restored with powdersn0w before."
                print "    - If so, try to clear the device's NVRAM: go to Useful Utilities -> Clear NVRAM"
            fi
            if [[ $device_type == AppleTV* ]]; then
                print "* Unplug the USB cable to allow the Apple TV to boot."
                print "* If the device re-enters Recovery mode, unplug the USB cable and power cycle the device."
            fi
        ;;
        "customipsw"   ) restore_customipsw;;
        "getversion"   ) device_enter_ramdisk getversion;;
        "shutdown"     ) device_pair; $idevicediagnostics $(device_udid_arg) shutdown;;
        "restart"      )
            device_pair
            $idevicediagnostics $(device_udid_arg) restart
            if [[ $device_type == AppleTV* ]]; then
                print "* Unplug the USB cable to allow the Apple TV to boot."
                print "* If the device re-enters Recovery mode, unplug the USB cable and power cycle the device."
            fi
        ;;
        "remove4"      ) device_ramdisk setnvram $rec;;
        "device"* | "shsh"* ) $mode;;
        * ) :;;
    esac
}

for i in "$@"; do
    case $i in
        # general options
        "--debug"           ) set -x; debug_mode=1; menu_old=1;;
        "--disable-usbmuxd" ) device_disable_usbmuxd=1;;
        "--enable-sudoloop" ) device_disable_sudoloop=;;
        "--help"            ) display_help; exit;;
        "--no-color"        ) no_color=1;;
        "--no-finder"       ) no_finder=1;;
        "--old-menu"        ) menu_old=1;;
        "--skip-verify"     ) ipsw_skip_verify=1;;

        # options for 32-bit devices
        "--build-id="*      ) device_rd_build="${i#*=}";;
        "--bootargs="*      ) device_bootargs="${i#*=}";;
        "--dead-bb"         ) device_deadbb=1; device_disable_bbupdate=1;;
        "--disable-bbupdate") device_disable_bbupdate=1;;
        "--gasgauge-patch" | "--multipatch") ipsw_gasgauge_patch=1; ipsw_cli_gasgauge=1;;
        "--pwned-dfu"       ) device_pwndfu=1;;
        "--pwned-recovery"  ) device_pwnrec=1;;
        "--ra1n-timeout="*  ) device_ra1n_timeout="${i#*=}";;

        # toggle options (0 or 1)
        --ipsw-actrec=* )
            value="${i#*=}"
            ipsw_validate_toggle "--ipsw-actrec" "$value" || exit 1
            [[ $value == 1 ]] && ipsw_actrec=1 || ipsw_actrec=
            ipsw_cli_actrec=1
        ;;
        --ipsw-cydia=* )
            value="${i#*=}"
            ipsw_validate_toggle "--ipsw-cydia" "$value" || exit 1
            [[ $value == 1 ]] && ipsw_install_cydia=1 || ipsw_install_cydia=
            ipsw_cli_cydia=1
        ;;
        --ipsw-debs=* )
            value="${i#*=}"
            ipsw_validate_toggle "--ipsw-debs" "$value" || exit 1
            [[ $value == 1 ]] && ipsw_install_debs=1 || ipsw_install_debs=
            ipsw_cli_debs=1
        ;;
        --ipsw-stashing=* )
            value="${i#*=}"
            ipsw_validate_toggle "--ipsw-stashing" "$value" || exit 1
            [[ $value == 1 ]] && ipsw_stashing=1 || ipsw_stashing=
            ipsw_cli_stashing=1
        ;;
        --ipsw-hacktivate=* )
            value="${i#*=}"
            ipsw_validate_toggle "--ipsw-hacktivate" "$value" || exit 1
            [[ $value == 1 ]] && ipsw_hacktivate=1 || ipsw_hacktivate=
            ipsw_cli_hacktivate=1
        ;;
        --ipsw-verbose=* )
            value="${i#*=}"
            ipsw_validate_toggle "--ipsw-verbose" "$value" || exit 1
            [[ $value == 1 ]] && ipsw_verbose=1 || ipsw_verbose=
            ipsw_cli_verbose=1
        ;;
        --ipsw-jailbreak=* )
            value="${i#*=}"
            ipsw_validate_toggle "--ipsw-jailbreak" "$value" || exit 1
            [[ $value == 1 ]] && ipsw_jailbreak=1 || ipsw_jailbreak=
            ipsw_cli_jailbreak=1
        ;;
        --ipsw-memory=* )
            value="${i#*=}"
            ipsw_validate_toggle "--ipsw-memory" "$value" || exit 1
            [[ $value == 1 ]] && ipsw_memory=1 || ipsw_memory=
            ipsw_cli_memory=1
        ;;
        --ipsw-melder=* )
            value="${i#*=}"
            ipsw_validate_toggle "--ipsw-melder" "$value" || exit 1
            [[ $value == 1 ]] && ipsw_install_melder=1 || ipsw_install_melder=
            ipsw_cli_melder=1
        ;;
        --ipsw-openssh=* )
            value="${i#*=}"
            ipsw_validate_toggle "--ipsw-openssh" "$value" || exit 1
            [[ $value == 1 ]] && ipsw_openssh=1 || ipsw_openssh=
            ipsw_cli_openssh=1
        ;;
        --ipsw-debs-path=* )
            ipsw_debs_path="${i#*=}"
            ipsw_cli_debs_path=1
        ;;

        # options for 64-bit devices
        "--skip-blob"       ) restore_useskipblob=1;;
        "--use-pwndfu"      ) restore_usepwndfu64=1;;

        # device_argmode setters
        "--entry-device"    ) device_argmode="entry";;
        "--no-device"       ) device_argmode="none";;

        # entry parameters
        "--device="*        ) [[ -z $device_argmode ]] && device_argmode="entry"; device_type="${i#*=}";;
        "--ecid="*          ) device_ecid="${i#*=}";;
        "--model="*         ) [[ -z $device_argmode ]] && device_argmode="entry"; device_model="${i#*=}";;
        "--udid="*          ) device_udid="${i#*=}";;

        # main_argmode setters
        "--dfuhelper"       ) main_argmode="device_dfuhelper";;
        "--exit-recovery"   ) main_argmode="exitrecovery";;
        "--just-boot"       ) main_argmode="device_justboot";;
        "--kdfu"            ) main_argmode="kdfu";;
        "--pwn"             ) main_argmode="pwned-ibss";;
        "--sshrd"           ) main_argmode="device_enter_ramdisk";;
        "--sshrd-menu"      ) device_argmode="entry"; main_argmode="device_enter_ramdisk_menu";;

        # please dont use these, unless you know what youre doing
        "--no-internet-check") no_internet_check=1;;
        "--no-version-check" ) no_version_check=1;;
        "--run-as-root"      ) run_as_root=1;;
    esac
done

if [[ $no_color != 1 ]]; then
    TERM=xterm-256color # fix colors for msys2 terminal
    color_R=$(tput setaf 9)
    color_G=$(tput setaf 10)
    color_B=$(tput setaf 12)
    color_Y=$(tput setaf 208)
    color_N=$(tput sgr0)
fi

if [[ $main_argmode == "device_justboot" && -z $device_rd_build ]]; then
    print "* Just Boot usage: --just-boot --build-id=<id>"
    print "* Optional: --device=<type> --bootargs=\"<bootargs>\""
    print "* Example usage: ./restore.sh --just-boot --build-id=12H321"
    error "Just Boot (--just-boot) requires specifying build ID (--build-id=<id>)"
elif [[ $main_argmode == "device_justboot" && $device_type == "iPod4,1" && $device_rd_build == "11D257" ]]; then
    main_argmode="device_justboot_specialios7"
fi

trap "clean" EXIT
trap "exit 1" INT TERM

othertmp=$(ls "$(dirname "$0")" | grep -c tmp)
if [[ $othertmp != 0 ]]; then
    noclean=1
    log "Detected existing tmp folder(s)."
    print "* There might be other Legacy iOS Kit instance(s) running, or residual tmp folder(s) not deleted."
    print "* Running multiple instances is not fully supported and can cause unexpected behavior."
    print "* It is recommended to only use a single instance and/or delete all existing \"tmp\" folders in your Legacy iOS Kit folder before continuing."
    select_yesno "Select Y to remove all tmp folders, N to run as is" 1
    if [[ $? == 1 ]]; then
        noclean=
        rm -r "$(dirname "$0")/tmp"*
        clean
    fi
else
    clean
fi
othertmp=$(ls "$(dirname "$0")" | grep -c tmp)

mkdir -p "$(dirname "$0")/tmp$$"
pushd "$(dirname "$0")/tmp$$" >/dev/null
mkdir -p ../saved

main

popd >/dev/null
