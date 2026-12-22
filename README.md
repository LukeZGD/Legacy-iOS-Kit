# Legacy iOS Kit

- (formerly iOS-OTA-Downgrader)
- **An all-in-one tool to [restore/downgrade](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Restore-Downgrade), [save SHSH blobs](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Saving-SHSH-blobs), [jailbreak](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Jailbreaking) legacy iOS devices, and more**
- Supported on **Linux and macOS**
- **Read the ["How to Use" wiki page](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/How-to-Use) for instructions**
- **Read the ["Troubleshooting" wiki page](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Troubleshooting) for tips, frequent questions, and troubleshooting**

## Features
- Legacy iOS Kit supports all 32-bit iOS devices, and some 64-bit devices (A7-A13)
    - Newer devices only have partial support with limited functionality (e.g. sideloading and other utilities only)
- Restore to signed OTA versions (iOS 8.4.1 and/or 6.1.3) on A5/A6 devices
- Restore to iOS 10.3.3 (signed OTA version) on supported A7 devices
- Restore supported devices to unsigned versions with SHSH blobs
- Restore to unsigned iOS versions with iOS 7 blobs (powdersn0w)
- Restore supported 32-bit devices to unsigned iOS versions "without" blobs
    - Includes downgrading iPhone 2G, 3G, 3GS, iPhone 4 GSM and CDMA, iPod touch 1, 2, 3, iPad 1
    - "without" is in quotes because powdersn0w uses iOS 5/7 blobs for touch 3 and A4 devices, but it is signed for everyone to use
    - Other devices however are true blobless
- Tethered downgrades/restores to supported iOS versions for some 32-bit and A12/A13 devices
- Jailbreak all 32-bit iOS devices on nearly any iOS version
    - Available on release iOS versions 3.0 to 9.3.4
- [Restore and jailbreak Apple TV 2 and 3 devices](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Apple-TV-2-and-3)
- [Hacktivation](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Hacktivation) for iPhone 2G, 3G, 3GS, 4 GSM (activate without valid SIM card)
- Boot SSH Ramdisk for supported 32-bit and 64-bit devices
- Save Onboard SHSH blobs for supported 32-bit and 64-bit devices
- Sideload IPA files for supported devices on Linux and macOS
- Save SHSH blobs from Cydia servers for 32-bit devices
- Enter pwned iBSS/kDFU mode for supported 32-bit devices
- Save onboard SHSH blobs for jailbroken 64-bit devices
    - This also saves onboard Cryptex APTicket and seed for iOS 16+ (x8A4)
- Multiple methods of installing [TrollStore](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/TrollStore) are supported
- Clear NVRAM for 32-bit devices
- Device activation using ideviceactivation (especially useful for older iOS versions)
- The latest baseband will be flashed for certain A5/A6 devices (for iPhone 4S, 5, 5C, iPad 4, mini 1)
    - For more info on baseband, go to [Baseband Update](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Baseband-Update) wiki page
- Dumping and stitching baseband to IPSW (requires `--disable-bbupdate`)
- Dumping and stitching activation records to IPSW (requires `--activation-records`)
- [App Management](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/App-Management) - Install IPA (AppSync), dump apps as IPA, list installed apps
- [Data Management](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Data-Management) - Backup and restore, mount device, erase all content and settings
- [Misc Utilities](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Misc-Utilities) - Pair device, export data and battery info, shutdown/restart device, and more

## Supported devices
- [Identify your device here](https://ipsw.me/device-finder)
- **iPhone 5C and iPad mini 3 devices are NOT supported by OTA downgrades**
    - These devices still support restoring to other iOS versions with SHSH blobs, see below
- See the table below for OTA downgrading support:

<table>
    <thead>
        <tr>
            <th>Target Version</th>
            <th>Supported Devices</th>
        </tr>
    </thead>
    <tbody>
        <tr>
            <td rowspan=4>iOS 10.3.3</td>
            <td><b>A7 devices:</b></td>
        </tr>
        <tr><td>iPhone 5S</td></tr>
        <tr><td>iPad Air 1</td></tr>
        <tr><td>iPad mini 2 (except iPad4,6)</td></tr>
        <tr>
            <td rowspan=6>iOS 8.4.1</td>
            <td><b>32-bit devices:</b></td>
        </tr>
        <tr><td>iPhone 4S</td></tr>
        <tr><td>iPhone 5</td></tr>
        <tr><td>iPad 2, iPad 3, iPad 4</td></tr>
        <tr><td>iPad mini 1</td></tr>
        <tr><td>iPod touch 5</td></tr>
        <tr>
            <td rowspan=2>iOS 6.1.3</td>
            <td>iPhone 4S</td>
        </tr>
        <tr><td>iPad 2 (except iPad2,4)</td></tr>
    </tbody>
</table>

- Restoring with SHSH blobs, jailbreaking, and using SSH ramdisks are supported on the following devices:
    - iPhone 2G, 3G, iPod touch 1
    - iPhone 3GS, 4, 4S, 5, 5C
    - iPad 1, 2, 3, 4, mini 1
    - iPod touch 2, 3, 4, 5
    - Apple TV 2, 3 (jailbreaking and SSH ramdisk only)
- Restoring with SHSH blobs and using SSH Ramdisks are also supported on some 64-bit devices:
    - iPhone 5S, 6, 6S, SE 2016, 7, 8, X (including Plus variants)
    - iPad 5, 6, 7
    - iPad Air 1, 2
    - iPad mini 2, 3, 4
    - iPod touch 6, 7
    - Versions that can be restored to depend on SEP/BB compatibility
    - Although SEP/BB compatibility does not matter anymore for A9(X)/A10(X) devices thanks to [turdus merula](https://sep.lol)
- Restoring with iOS 14.3-15.x and 16.6+ SHSH blobs using futurerestore is also supported on these devices (SSH ramdisks not supported):
    - iPhone 8, X
    - iPad 5
    - iPad Pro 9.7/12.9 1st gen
- Restoring with **powdersn0w** is supported on the following devices and target version range:
    - See the ["powdersn0w" wiki page](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/powdersn0w)
- Restoring with **DRA v6** is supported on the following devices and target version range:
    - See the ["DRA v6" wiki page](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/DRA-v6)
- Restoring **tethered** to any version is supported on the following devices:
    - iPhone 4 (3,2 and 3,3), 4S, 5, 5C
    - iPad 2, 3, 4, mini 1
    - iPod touch 3, 4, 5
- Restoring **tethered** to select iOS versions is also supported on the following 64-bit devices:
    - iPhone XS, XR, 11, SE 2020 (including Pro/Max variants)
    - iPad mini 5
    - iPad Air 3
    - iPad 8, 9
    - See the ["A12/A13 Tethered" wiki page](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/A12-A13-Tethered)
- Restoring to other unsigned versions without blobs is supported on the following devices and target version range:
    - iPhone 2G, 3G, 3GS, iPod touch 1, touch 2 - All versions are supported
    - For jailbreaking support, see below
- [Restoring the iPod touch 3rd gen and iPad 1 to iOS 6 (and also iOS 7 for iPad 1) untethered](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/touch3-ios6)
- [Restoring the iPod touch 4th gen to iOS 7 untethered](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/touch4-ios7)
- Jailbreaking for 32-bit devices and versions support:
    - iPhone 2G and touch 1 - 3.1 to 3.1.3
    - iPhone 3G and touch 2 - 3.1 to 4.2.1
    - iPhone 3GS - All release versions from 3.0 to 6.1.6 are supported
    - Other devices - All release versions from 3.1.3 to 9.3.4 are supported
    - For more details, go to the ["Jailbreaking" wiki page](https://github.com/LukeZGD/Legacy-iOS-Kit/wiki/Jailbreaking)

## Supported OS versions/distros

#### Supported architectures: x86_64, arm64

- **macOS** 10.11 and newer
    - macOS 12.6 and newer recommended
- [**Ubuntu**](https://ubuntu.com/) 22.04 and newer, and Ubuntu-based distros like [Linux Mint](https://www.linuxmint.com/)
- [**Fedora**](https://fedoraproject.org/) 36 and newer, [Atomic Desktop](https://fedoraproject.org/atomic-desktops/) (Silverblue, Kinoite, [Bazzite](https://bazzite.gg/), etc.) also supported
- [**Debian**](https://www.debian.org/) 12 Bookworm and newer, Sid, and Debian-based distros
- [**Arch Linux**](https://www.archlinux.org/) and Arch-based distros like [CachyOS](https://cachyos.org) and [SteamOS](https://store.steampowered.com/steamos/)
- Less tested distros: [**openSUSE Tumbleweed**](https://get.opensuse.org/tumbleweed/), [**Gentoo**](https://www.gentoo.org/), [**Void Linux**](https://voidlinux.org/)

## Tools and other stuff used
- curl
- [bspatch](https://github.com/LukeZGD/bsdiff)
- [powdersn0w_pub](https://github.com/dora2-iOS/powdersn0w_pub) - dora2ios; [LukeZGD fork](https://github.com/LukeZGD/powdersn0w_pub)
    - [Most of the exploit ramdisks used are from kok3shidoll's repo](https://github.com/kok3shidoll/untitled)
    - [iPhone 5C 7.0.x exploit ramdisk is from m1zole](https://github.com/m1zole/untitled_pub)
    - [Other iPhone 5/5C ramdisks are from Ralph0045's iloader repo](https://github.com/Ralph0045/iloader)
    - [iPad 1 exploit ramdisk is from Ralph0045](https://github.com/Ralph0045/iBoot-5-Stuff)
    - [The following exploit ramdisks are from Pingzi610](https://github.com/Pingzi610/iloader)
        - iPhone3,2 7.1.2
        - iPad mini 1 7.0.x and 7.1.x
        - iPad 2 7.0.x and 7.1.x
        - iPad 2 Rev A 7.0.x
        - iPad 3 7.1.x
        - iPad 4 7.0.x and 7.1.x
        - iPod touch 5 7.0.x
    - [iPad 2 and iPhone 4S 5.x ramdisks are from tuanemss](https://github.com/tuanemss/iBoot-Exploit-Stuff/releases/tag/5.1.1)
    - [iPad 2 cellular DRA v6 ramdisk is from tuanemss](https://github.com/tuanemss/De-Rebus-Antiquis-v666/tree/main/payloadGenerator/targets/iPad2%2C2/10B329)
- [De-Rebus-Antiquis-v6](https://github.com/synackuk/De-Rebus-Antiquis-v6) - [synackuk](https://github.com/synackuk) and [Pingzi610](https://github.com/Pingzi610/De-Rebus-Antiquis-v6)
- [ipwndfu](https://github.com/LukeZGD/ipwndfu) - axi0mX; LukeZGD fork
- [iPwnder32](https://github.com/dora2ios/iPwnder32) - dora2ios
- [ipwnder_lite](https://github.com/LukeZGD/ipwnder_lite/tree/old) - dora2ios; LukeZGD fork
- [iPwnder32](https://github.com/LukeZGD/iPwnder32) libusb - dora2ios; LukeZGD fork (only used for AppleTV3,2)
- [gaster](https://github.com/LukeZGD/gaster) - 0x7ff; LukeZGD fork
- [primepwn](https://github.com/LukeZGD/primepwn)
- [a6meowing](https://github.com/kok3shidoll/a6meowing) - dora/kok3shidoll; [LukeZGD fork](https://github.com/LukeZGD/a6meowing) with changes from [retr0id](https://github.com/DavidBuchanan314/a6meowing) for Linux support
- [daibutsuCFW](https://github.com/LukeZGD/daibutsuCFW) - dora2ios; LukeZGD fork
- [libimobiledevice](https://github.com/LukeZGD/libimobiledevice) - libimobiledevice
- [libirecovery](https://github.com/LukeZGD/libirecovery) - libimobiledevice; LukeZGD fork with changes from [testingthings](https://github.com/justtestingafewthings/libirecovery)
- [libideviceactivation](https://github.com/libimobiledevice/libideviceactivation) - libimobiledevice
- [ideviceinstaller](https://github.com/libimobiledevice/ideviceinstaller) - libimobiledevice
- [static-cross-openssh](https://codeberg.org/binary-manu/static-cross-openssh) - scp and ssh binaries (used on Linux only)
- [Motrix](https://github.com/agalwood/Motrix) - aria2c binaries
- [Plumesign](https://github.com/claration/Impactor) - claration (used for sideloading)
- [tsschecker](https://github.com/1Conan/tsschecker) - tihmstar; 1Conan fork (v413)
- [darkhttpd](https://github.com/LukeZGD/darkhttpd)
- [x8A4](https://github.com/Cryptiiiic/x8A4) - Cryptiiiic (for getting Cryptex seed)
- [futurerestore](https://github.com/LukeZGD/futurerestore) - LukeZGD fork (multiple branches, based on [futurerestore nightly](https://github.com/futurerestore/futurerestore/))
- [kairos](https://github.com/justtestingafewthings/kairos) - testingthings; iBoot patcher
- [reimagine](https://github.com/justtestingafewthings/reimagine) - testingthings; IMG3 tool used in place of xpwntool
- [Kernel64Patcher](https://github.com/justtestingafewthings/Kernel64Patcher) - Ralph0045; testingthings fork
- [idevicerestore](https://github.com/LukeZGD/idevicerestore) - libimobiledevice; LukeZGD fork with changes from [testingthings](https://github.com/justtestingafewthings/idevicerestore)
- [kloader from Odysseus](https://www.youtube.com/watch?v=fh0tB6fp0Sc)
- [kloader from axi0mX](https://github.com/axi0mX/ios-kexec-utils/blob/master/kloader) (used on iOS 4/5 only)
- [kloader for iOS 5](https://www.pmbonneau.com/cydia/com.pmbonneau.kloader5_1.2_iphoneos-arm.deb) (used on A5X iOS 5 only)
- [jq](https://github.com/jqlang/jq)
- [partialZipBrowser](https://github.com/tihmstar/partialZipBrowser)
- [zenity](https://github.com/GNOME/zenity); [macOS build](https://github.com/ncruces/zenity)
- A7 10.3.3 patches from [MatthewPierson](https://github.com/MatthewPierson/iPhone-5s-OTA-Downgrade-Patches)
- [datautils0](https://github.com/comex/datautils0) - comex (used for iPad 2 4.3.x kernel diffs)
- [sshpass](https://github.com/LukeZGD/sshpass)
- Bootstrap tar from [SpiritNET](https://invoxiplaygames.uk/projects/spiritnet/)
- [Aquila](https://github.com/staturnzz/aquila)
- [aquila_cdma](https://github.com/tuanemss/aquila_cdma)
- [BSPQMIShim](https://github.com/tuanemss/BSPQMIShim)
- [EverPwnage](https://github.com/LukeZGD/EverPwnage) (based on [daibutsu](https://github.com/kok3shidoll/daibutsu) - dora/kok3shidoll, Clarity)
- [Pangu](https://www.theapplewiki.com/wiki/Pangu)
- [p0sixspwn](https://www.theapplewiki.com/wiki/p0sixspwn)
- [evasi0n7](https://www.theapplewiki.com/wiki/Evasi0n7)
- [evasi0n](https://www.theapplewiki.com/wiki/Evasi0n)
- [g1lbertJB](https://github.com/g1lbertJB/g1lbertJB)
- [UntetherHomeDepot](https://www.theapplewiki.com/wiki/UntetherHomeDepot)
- [greenpois0n](https://github.com/OpenJailbreak/greenpois0n/tree/0f1eac8e748abb200fc36969e616aaad009f7ebf)
- Some patches from [PwnageTool](https://www.theapplewiki.com/wiki/PwnageTool), [sn0wbreeze](https://www.theapplewiki.com/wiki/sn0wbreeze), [redsn0w](https://www.theapplewiki.com/wiki/redsn0w), xpwn
- Many patches for the 3GS are made using patchers by Merculous (including [Bundle-Creation](https://github.com/Merculous/Bundle-Creation))
- SSH Ramdisk tars from Ralph0045's [SSH-Ramdisk-Maker-and-Loader](https://github.com/Ralph0045/SSH-Ramdisk-Maker-and-Loader) and msftguy's [ssh-rd](https://github.com/msftguy/ssh-rd)
- 64-bit SSH Ramdisk stuff is based on Nathan's [SSHRD_Script](https://github.com/verygenericname/SSHRD_Script) (iOS 12+), and exploit3dguy's iram tar from [iarchive.app](https://web.archive.org/web/20240324134204/https://ios7.iarchive.app/downgrade/making-ramdisk.html) (iOS 8)
    - [img4lib](https://github.com/xerub/img4lib) - xerub
    - [img4tool](https://github.com/tihmstar/img4tool) - tihmstar
- Tools used for dumping IPA - forks by rcky844
    - [ipainstaller](https://github.com/rcky844/ipainstaller)
    - [Clutch](https://github.com/rcky844/Clutch)
- For iPhone X restore patches:
    - Method by Mineek and Nathan
    - Mineek's [restored_external patcher](https://gist.github.com/mineek/16c2607c928477dcd273e680e40a1c90) for iPhone X downgrades to 14.3-15.x
    - [KPlooshFinder](https://github.com/plooshi/KPlooshFinder/tree/amfi-only)
    - [kerneldiff](https://gist.github.com/LukeZGD/8c719b613ca28d6883552437bdd500de)
- iPad 1 and iPod touch 3 unofficial upgrades:
    - [SundanceInH2A](https://github.com/NyanSatan/SundanceInH2A) - NyanSatan
    - [ipad-1-ios-7](https://github.com/amy-and-nicole/ipad-1-ios-7) - amy-and-nicole and pwnerblu, also uses stuff from SundanceInH2A
- iPod touch 4 unofficial upgrades: fixes contributions by [pwnerblu](https://github.com/pwnerblu) and [Peterdobby](https://github.com/Peterdobby/)
- [kurouta dori](https://sep.lol/legacy/index.html) (turdus merula A6(X)) - dora/kok3shidoll (used for A6X pwning on Linux, and iOS 10 tethered restores)
- [surrealra1n](https://github.com/pwnerblu/surrealra1n) - pwnerblu and contributors (A12-A13 tethered downgrade support and related functionality are heavily based on this project)
- [libdmg-apfs](https://github.com/LukeZGD/libdmg-apfs) - [NSSpiral](https://github.com/NSSpiral/libdmg-apfs) (LukeZGD fork for fixes and build)
- [Lynx32](https://github.com/tuanemss/Lynx32) (for dumping blobs 32-bit) - tuanemss
- [Melder](http://repo.k0.tel/depictions/com.koutsie.melder.html) - koutsie; installed alongside Cydia as an alternative/replacement package manager
- [blackb0x](https://github.com/NSSpiral/blackb0x) - NSSpiral
