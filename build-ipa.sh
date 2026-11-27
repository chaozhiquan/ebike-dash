#!/bin/bash
# 在 macOS 构建机上运行：编译 arm64 本体并组装未签名 IPA
set -e
cd "$(dirname "$0")"

SDK=$(xcrun --sdk iphoneos --show-sdk-path)
swift build -c release --sdk "$SDK" --triple arm64-apple-ios16.0
BIN_DIR=$(swift build -c release --sdk "$SDK" --triple arm64-apple-ios16.0 --show-bin-path)
echo "bin dir: $BIN_DIR"

rm -rf EBikeDash.app Payload EBikeDash.ipa
mkdir -p EBikeDash.app
cp "$BIN_DIR/EBikeDash" EBikeDash.app/
cp Info.plist EBikeDash.app/
# 编译启动屏（缺了它系统会按老款小屏尺寸缩放，出现上下黑边）
if [ -f LaunchScreen.storyboard ]; then
  xcrun ibtool --errors --warnings --notices --compile EBikeDash.app/LaunchScreen.storyboardc LaunchScreen.storyboard
fi
printf 'APPL????' > EBikeDash.app/PkgInfo

mkdir -p Payload
cp -R EBikeDash.app Payload/
zip -qry EBikeDash.ipa Payload
ls -la EBikeDash.ipa
echo BUILD_OK
