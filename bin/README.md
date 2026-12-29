## Binary Sources

The deps scripts included are intended for reference and maintenance purposes only. **End users should not run these scripts.**

This README documents the sources used to build the binaries distributed with Legacy iOS Kit. It also serves as a reference for the binary source matrix in this README, indicating which projects each binary is built from and any platform-specific differences.

### Shared Sources

These binaries use the same source on Linux and macOS.

| Binary              | Source |
|---------------------|--------|
| apfs-tool               | https://github.com/NSSpiral/libdmg-apfs |
| aria2c               | https://github.com/agalwood/Motrix/tree/master/extra |
| asr64_patcher       | https://github.com/justtestingafewthings/asr64_patcher |
| darkhttpd            | https://github.com/LukeZGD/darkhttpd |
| dmg                  | https://github.com/justtestingafewthings/libdmg-hfsplus |
| dtpatcher | https://gist.github.com/pwnerblu/a2018a502c5cc3ada96f58122ef8aae4/ |
| futurerestore        | https://github.com/LukeZGD/futurerestore (main) |
| gaster               | https://github.com/LukeZGD/gaster |
| hacktivated          | https://github.com/justtestingafewthings/hacktivated |
| hfsplus              | https://github.com/justtestingafewthings/libdmg-hfsplus |
| iBoot64Patcher      | https://github.com/LukeZGD/iBoot64Patcher |
| ibootim              | https://github.com/LukeZGD/ibootim |
| ibootpatch2         | https://github.com/LukeZGD/ibootpatch2 |
| iBootPatch        | https://gist.github.com/pwnerblu/c759c0060b5167a411b3b3adfcd07572 |
| idevice_id          | https://github.com/LukeZGD/idevicerestore |
| ideviceactivation    | https://github.com/LukeZGD/idevicerestore |
| idevicebackup2       | https://github.com/LukeZGD/idevicerestore |
| idevicediagnostics   | https://github.com/LukeZGD/idevicerestore |
| ideviceenterrecovery | https://github.com/LukeZGD/idevicerestore |
| ideviceinfo          | https://github.com/LukeZGD/idevicerestore |
| ideviceinstaller     | https://github.com/LukeZGD/idevicerestore |
| idevicepair          | https://github.com/LukeZGD/idevicerestore |
| idevicerestore       | https://github.com/LukeZGD/idevicerestore |
| idevicesyslog        | https://github.com/LukeZGD/idevicerestore |
| img3maker            | https://github.com/LukeZGD/ios-kexec-utils |
| img4                 | https://github.com/LukeZGD/img4lib |
| img4tool             | https://github.com/LukeZGD/img4tool |
| inetcat              | https://github.com/LukeZGD/idevicerestore |
| iproxy               | https://github.com/LukeZGD/idevicerestore |
| ipsw                 | https://github.com/LukeZGD/daibutsuCFW |
| ipx_restored_patcher | https://gist.github.com/LukeZGD/244d7dc3f07ec98a4505e4084c5dbf6b |
| irecovery            | https://github.com/LukeZGD/idevicerestore |
| irecoverycheck          | https://github.com/LukeZGD/primepwn/tree/irecoverycheck |
| jq                   | https://jqlang.org |
| kairos               | https://github.com/justtestingafewthings/kairos |
| Kernel64Patcher     | https://github.com/justtestingafewthings/Kernel64Patcher |
| Kernel64Patcher2     | https://github.com/LukeZGD/Kernel64Patcher |
| kerneldiff           | https://gist.github.com/LukeZGD/8c719b613ca28d6883552437bdd500de |
| KPlooshFinder        | https://github.com/LukeZGD/KPlooshFinder |
| ldid                | https://github.com/ProcursusTeam/ldid/releases/tag/v2.1.5-procursus7 |
| libimg4_patcher     | https://github.com/LukeZGD/libimg4_patcher |
| plistutil            | https://github.com/LukeZGD/idevicerestore |
| powdersn0w           | https://github.com/LukeZGD/powdersn0w_pub |
| primepwn             | https://github.com/LukeZGD/primepwn |
| pwnagetool             | https://github.com/justtestingafewthings/pwnagetool |
| pzb                  | https://github.com/LukeZGD/partialzipbrowser |
| reimagine            | https://github.com/justtestingafewthings/reimagine |
| restoredpatcher     | https://gist.github.com/LukeZGD/d7c529aa5ef6e665cfbba5053ea7dc5b |
| sepfix | https://github.com/pwnerblu/surrealra1n/blob/development/sep-bridge/ascm-bridge-a12-a13.c |
| sshpass              | https://github.com/LukeZGD/sshpass |
| ticket               | https://github.com/LukeZGD/powdersn0w_pub |
| trustcache          | https://github.com/LukeZGD/trustcache |
| tsschecker           | https://github.com/1Conan/tsschecker/releases/tag/440 |
| validate             | https://github.com/LukeZGD/powdersn0w_pub |

### Linux

| Binary            | Source |
| ----------------- | ------- |
| bspatch           | https://github.com/LukeZGD/bsdiff |
| PlistBuddy           | https://github.com/LukeZGD/xcbuild |
| PlistSet           | https://github.com/LukeZGD/PlistSet |
| scp               | https://codeberg.org/binary-manu/static-cross-openssh |
| ssh               | https://codeberg.org/binary-manu/static-cross-openssh |
| usbmuxd           | https://github.com/g1lbertJB/g1lbertJB |

### macOS

| Binary            | Source | Notes |
| ----------------- | ------- | ----- |
| ipwnder           | https://github.com/LukeZGD/ipwnder_lite/tree/macos | macOS branch |
| usbmuxd           | https://gist.github.com/LukeZGD/04af2e7b44152ef62054a62e1121e1b9 |
| zenity            | https://github.com/ncruces/zenity | x86_64: v0.4.1 for El Capitan; other binary is universal |
