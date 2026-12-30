#!/usr/bin/env bash
# Builds fsr4-vk (github.com/Astyyyyy/fsr4-vk, GPL-3.0-only), the community Vulkan port of FSR 4, as a Windows
# library for Intel graphics. After tools/fsr4-vk/build.sh of Lichii, which builds it for Linux, with the same pins:
# AMD's FSR 4.1.1 library of FidelityFX SDK 2.3.0, which the SDK's license.md lists under MIT, and the fsr4-vk commit.
#
# Usage: fsr4-windows.sh <work dir> <output dir>
# The output dir receives fsr4-vk.dll and licenses/fsr4-vk/. For Ubuntu 24.04.

set -euo pipefail

FSR4VK_REPO=https://github.com/Astyyyyy/fsr4-vk.git
FSR4VK_COMMIT=b0125ea9798633750f83ebabbc00279bcb49d8dd
SDK_URL=https://raw.githubusercontent.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/60f4ea81909200d8542eca14dccb2628b763a9a3
DLL_ENTRY=Kits/FidelityFX/signedbin/amd_fidelityfx_upscaler_dx12.dll
DLL_SHA256=d0dcccc74a43c44ba435b7a369b456e0970d8a4464e4bd683119b374f2c9fb46
LICENSE_ENTRY=Kits/FidelityFX/docs/license.md
LICENSE_SHA256=6757f2fec461238da6f84f83536ec195e8c036b1773a06f6f34301b9ed8c0963

mkdir -p "$1" "$2"
work=$(cd "$1" && pwd)
out=$(cd "$2" && pwd)

sudo apt-get update -q
sudo apt-get install -y -q --no-install-recommends \
    binutils-mingw-w64-x86-64 g++-mingw-w64-x86-64-posix python3-zstandard llvm ninja-build
# std::thread and std::mutex need the compiler with the POSIX thread model.
tool=x86_64-w64-mingw32
sudo update-alternatives --set $tool-g++ /usr/bin/$tool-g++-posix || true
sudo update-alternatives --set $tool-gcc /usr/bin/$tool-gcc-posix || true
$tool-g++ -v 2>&1 | grep 'Thread model: posix'
command -v llvm-objdump $tool-windres $tool-dlltool $tool-objdump

fetch() {
    curl -fsSL --retry 5 --retry-delay 5 --retry-all-errors -o "$3" "$SDK_URL/$1"
    echo "$2  $3" | sha256sum --check
}
fetch "$DLL_ENTRY" "$DLL_SHA256" "$work/amd_fidelityfx_upscaler_dx12.dll"
fetch "$LICENSE_ENTRY" "$LICENSE_SHA256" "$work/amd-fidelityfx-sdk-license.md"

src="$work/fsr4-vk"
rm -rf "$src"
git init -q "$src"
git -C "$src" fetch -q --depth 1 "$FSR4VK_REPO" "$FSR4VK_COMMIT"
git -C "$src" -c advice.detachedHead=false checkout -q FETCH_HEAD
test "$(git -C "$src" rev-parse HEAD)" = "$FSR4VK_COMMIT"
git -C "$src" submodule update -q --init --recursive --depth 1

python3 "$src/tools/setup.py" --dll "$work/amd_fidelityfx_upscaler_dx12.dll"
FSR4_BUILD_JOBS=$(nproc) bash "$src/tools/build/windows.sh"

library="$src/build/windows/amd_fidelityfx_upscaler_vk.dll"
headers=$($tool-objdump -p "$library")
for symbol in ffxCreateContext ffxDestroyContext ffxQuery ffxDispatch; do
    grep -qw "$symbol" <<< "$headers" || { echo "$library lacks $symbol" >&2; exit 1; }
done
echo "Libraries it needs:"
grep 'DLL Name' <<< "$headers"
# Everything but the system and the Vulkan loader must be inside.
if grep 'DLL Name' <<< "$headers" | grep -Eqi 'libstdc|libgcc|winpthread'; then
    echo "$library needs a compiler library" >&2
    exit 1
fi

install -m 644 "$library" "$out/fsr4-vk.dll"
rm -rf "$out/licenses"
mkdir -p "$out/licenses/fsr4-vk"
cp "$src/LICENSE" "$src/THIRD_PARTY_NOTICES.md" "$out/licenses/fsr4-vk/"
cp -r "$src/LICENSES" "$out/licenses/fsr4-vk/"
cp "$work/amd-fidelityfx-sdk-license.md" "$out/licenses/fsr4-vk/AMD-FidelityFX-SDK-license.md"
cat > "$out/licenses/fsr4-vk/SOURCE.txt" << EOF
fsr4-vk.dll is fsr4-vk, built without changes from
$FSR4VK_REPO at commit $FSR4VK_COMMIT.
EOF
ls -l "$out"
sha256sum "$out/fsr4-vk.dll"
