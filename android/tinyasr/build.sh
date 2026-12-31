#!/usr/bin/env bash
# Builds libtinyvoice.so (arm64) from TinyASR (Apache 2.0) into the offlineVoice jniLibs. Run it after a change here;
# the result is committed, so the app's build needs no Rust.
# Needs: git, Rust with the aarch64-linux-android target, and ANDROID_NDK_HOME.
set -euo pipefail
cd "$(dirname "$0")"
commit=c2e03f26442ab2e4b9e14c3919a85eede2f86d84
src=target/tinyasr
if [ "$(git -C $src rev-parse HEAD 2>/dev/null)" != "$commit" ]; then
  mkdir -p $src
  git -C $src init -q
  # Without its models, which are over 1 GB.
  git -C $src config core.sparseCheckout true
  printf '/Cargo.toml\n/LICENSE\n/src/\n' > $src/.git/info/sparse-checkout
  git -C $src fetch -q --depth 1 --filter=blob:none https://github.com/dkaraush/tinyasr.git $commit
  git -C $src checkout -q $commit
fi
# Its live mode decodes everything once more at the end, even when nothing was said since.
git -C $src checkout -q -- .
git -C $src apply ../../tinyasr.patch
cargo build --release --target aarch64-linux-android
bin=$(echo "$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*/bin)
out=../app/src/offlineVoice/jniLibs/arm64-v8a
mkdir -p $out
"$bin/clang" --target=aarch64-linux-android24 -O2 -shared -fPIC -Wall -Werror -Wno-unused-parameter \
  jni.c target/aarch64-linux-android/release/libtiny_voice.a -o $out/libtinyvoice.so \
  -Wl,--gc-sections,--exclude-libs,ALL,-s,-z,max-page-size=16384,-soname,libtinyvoice.so -ldl -lm -llog
ls -l $out
