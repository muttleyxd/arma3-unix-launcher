#!/usr/bin/env bash
set -euxo pipefail

SELF_PATH=`dirname "$(readlink -f $0)"`
cd "$SELF_PATH"

A3UL_DIR="${1:-/arma3-unix-launcher}"
BUILD_DIR="${2:-/tmp/build}"
OUTPUT_DIR="${3:-/build}"

pushd $A3UL_DIR
  COMMIT_COUNT=`git rev-list HEAD --count`
popd

PKG_DIR="$BUILD_DIR/appimage"

mkdir -p $BUILD_DIR
pushd $BUILD_DIR
  mkdir cmake_build

  pushd cmake_build
    cmake $A3UL_DIR -DBUILD_DAYZ_LAUNCHER=ON -DCMAKE_BUILD_TYPE=MinSizeRel -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_CXX_FLAGS="-static-libstdc++" -DRUN_TESTS=ON -DSPDLOG_BUILD_SHARED=OFF -DCMAKE_PREFIX_PATH=/qt/6.10.2/gcc_64 -DCOMMIT_COUNT=$COMMIT_COUNT
    make -j$(nproc)
    ctest --output-on-failure
    make install DESTDIR=$PKG_DIR
  popd

  QMAKE=/qt/6.10.2/gcc_64/bin/qmake LD_LIBRARY_PATH=/qt/6.10.2/gcc_64/lib:$PKG_DIR/usr/lib:$PKG_DIR/usr/share/dayz-linux-launcher/lib linuxdeploy --appdir appimage/ --plugin qt --output appimage
  cp -n *.AppImage $OUTPUT_DIR || true # -n flag doesn't seem to work on Docker Ubuntu 16.04 at 24th of May, 2020
popd
