#!/usr/bin/env bash
export MACOSX_DEPLOYMENT_TARGET=10.11

mkdir -p output

curl -L -o aria2c.arm64 https://github.com/agalwood/Motrix/raw/refs/heads/master/extra/darwin/arm64/engine/aria2c
curl -L -o aria2c.x86_64 https://github.com/agalwood/Motrix/raw/refs/heads/master/extra/darwin/x64/engine/aria2c
lipo -create -output output/aria2c aria2c.x86_64 aria2c.arm64

curl -LO https://gist.github.com/mineek/16c2607c928477dcd273e680e40a1c90/raw/13ab7a939551a46ae29ebaeb6cd4d706174ebfa6/main.c
cc -O main.c -o output/ipx_restored_patcher -arch x86_64 -arch arm64

git clone --filter=blob:none https://github.com/dora2ios/iPwnder32
cd iPwnder32
./BUILD --intel
cp iPwnder32 ../output/ipwnder32
cd ..

curl -L -o jq.arm64 https://github.com/jqlang/jq/releases/download/jq-1.8.2/jq-macos-arm64
curl -L -o jq.x86_64 https://github.com/jqlang/jq/releases/download/jq-1.6/jq-osx-amd64
lipo -create -output output/jq jq.x86_64 jq.arm64

curl -LO https://gist.github.com/LukeZGD/8c719b613ca28d6883552437bdd500de/raw/e8f8ffa505265af2fac6a555670cacd24680ca8e/kerneldiff.c
cc -O kerneldiff.c -o output/kerneldiff -arch x86_64 -arch arm64

for tool in kairos reimagine Kernel64Patcher asr64_patcher; do
    curl -LO https://github.com/justtestingafewthings/$tool/releases/download/latest/${tool}_macos.zip
    unzip ${tool}_macos.zip
    mv bin/$tool output/
    rm -rf bin ${tool}_macos.zip
done

curl -LO https://github.com/ncruces/zenity/releases/download/v0.10.14/zenity_macos.zip
unzip zenity_macos.zip
mv zenity output/

curl -LO https://github.com/LukeZGD/daibutsuCFW/releases/download/latest/xpwn_macos.zip
unzip xpwn_macos.zip
mv bin/ipsw macos/
rm -rf bin *.zip

curl -LO https://github.com/justtestingafewthings/libdmg-hfsplus/releases/download/latest/libdmg-hfsplus_macos.zip
unzip libdmg-hfsplus_macos.zip
mv bin/hfsplus bin/dmg macos/
rm -rf bin *.zip

curl -LO https://github.com/NSSpiral/libdmg-apfs/releases/download/latest/libdmg-apfs_macos.zip
unzip libdmg-apfs_macos.zip
mv bin/apfs-tool macos/
rm -rf bin *.zip

curl -LO https://github.com/LukeZGD/powdersn0w_pub/releases/download/latest/powdersn0w_macos.zip
unzip powdersn0w_macos.zip
mv bin/powdersn0w bin/ticket bin/validate macos/
rm -rf bin *.zip

curl -LO https://github.com/1Conan/tsschecker/releases/download/440/tsschecker-macOS-Build_440-RELEASE.tar.xz
tar -xvf tsschecker-macOS-Build_440-RELEASE.tar.xz
mv tsschecker macos/
rm *.xz
