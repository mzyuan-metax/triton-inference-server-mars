#!/usr/bin/env bash
# Setup offline build environment for triton-inference-server on a Mars HTHPCC host.
#
# Prerequisites (offline bundle, see mars/BUNDLE.md):
#   $TRITON_BUNDLE/sources/  cmake-3.31.10-linux-x86_64.tar.gz, boost_1_89_0.tar.gz,
#                            openssl-3.0.18.tar.gz
#   $TRITON_BUNDLE/mirror/   rapidjson/ (headers), wheelhouse is under $TRITON_BUNDLE/wheelhouse
# System prerequisites: gcc/g++ >= 11 (C++20), make, python3 (>=3.8), git, unzip-free
# (python zipfile is used for wheel extraction).
#
# Installs into:
#   $TRITON_WORK/tools/cmake-3.31.10-linux-x86_64/   cmake binary
#   $TRITON_WORK/tools/boost_1_89_0/                 boost headers
#   $TRITON_WORK/tools/pylibs/                       python wheel-build deps (PYTHONPATH)
#   $TRITON_WORK/tools/pybin/                        python3/stubgen shims (PATH)
#   $TRITON_WORK/install/openssl/                    openssl static libs
#   $TRITON_WORK/install/rapidjson/                  rapidjson headers + minimal
#                                                    RapidJSONConfig.cmake package
# Idempotent; safe to re-run.
set -euo pipefail

W=${TRITON_WORK:-$HOME/tritonserver-mars}
BUNDLE=${TRITON_BUNDLE:-$W/bundle}

mkdir -p "$W/tools" "$W/install" "$W/tools/pylibs" "$W/tools/pybin"

# ---- cmake ----
if [ ! -x "$W/tools/cmake-3.31.10-linux-x86_64/bin/cmake" ]; then
  tar xzf "$BUNDLE/sources/cmake-3.31.10-linux-x86_64.tar.gz" -C "$W/tools/"
fi

# ---- boost headers (header-only libs used: core/span, interprocess, algorithm) ----
if [ ! -f "$W/tools/boost_1_89_0/boost/version.hpp" ]; then
  tar xzf "$BUNDLE/sources/boost_1_89_0.tar.gz" -C "$W/tools/" boost_1_89_0/boost
fi

# ---- openssl (static, no-shared: core links OpenSSL Crypto for SHA-256) ----
if [ ! -f "$W/install/openssl/lib64/libcrypto.a" ] && [ ! -f "$W/install/openssl/lib/libcrypto.a" ]; then
  tar xzf "$BUNDLE/sources/openssl-3.0.18.tar.gz" -C "$W/tools/"
  cd "$W/tools/openssl-openssl-3.0.18"
  ./Configure linux-x86_64 no-shared no-tests --prefix="$W/install/openssl"
  make -j"$(nproc)"
  make install_sw
fi

# ---- libnuma (headers + link libs; core links -lnuma. Offline hosts have the
#      runtime libnuma.so.1 but no dev files. Extract from the bundled deb;
#      complete the dangling libnuma.so symlink chain from the system runtime.) ----
if [ ! -f "$W/install/numa/usr/include/numa.h" ]; then
  mkdir -p "$W/install/numa"
  dpkg-deb -x "$BUNDLE"/debs/libnuma-dev_*_amd64.deb "$W/install/numa/"
  NL="$W/install/numa/usr/lib/x86_64-linux-gnu"
  if [ ! -e "$NL/libnuma.so" ] || ! readlink -e "$NL/libnuma.so" > /dev/null 2>&1; then
    cp /usr/lib/x86_64-linux-gnu/libnuma.so.1.0.0 "$NL/"
    ln -sf libnuma.so.1.0.0 "$NL/libnuma.so.1"
    ln -sf libnuma.so.1 "$NL/libnuma.so"
  fi
fi

# ---- zlib dev headers (server data_compressor; runtime libz present, headers
#      absent on offline hosts — see AGENTS.md §5.15) ----
if [ ! -f "$W/install/zlib/usr/include/zlib.h" ]; then
  mkdir -p "$W/install/zlib"
  dpkg-deb -x "$BUNDLE"/debs/zlib1g-dev_*_amd64.deb "$W/install/zlib/"
  ZL="$W/install/zlib/usr/lib/x86_64-linux-gnu"
  if [ -e "$ZL/libz.so" ] && ! readlink -e "$ZL/libz.so" > /dev/null 2>&1; then
    cp /usr/lib/x86_64-linux-gnu/libz.so.1.2.11 "$ZL/"
    ln -sf libz.so.1.2.11 "$ZL/libz.so.1"
    ln -sf libz.so.1 "$ZL/libz.so"
  fi
fi

# ---- libb64 (server common.cc base64; build from source, soname libb64.so.0d
#      matching the runtime NEEDED entry — see AGENTS.md §5.16) ----
if [ ! -f "$W/install/b64/lib/libb64.so.0d" ]; then
  tar xzf "$BUNDLE/sources/libb64.tar.gz" -C "$W/tools/"
  cd "$W/tools/libb64-master/src"
  gcc -O2 -fPIC -I../include -c cdecode.c cencode.c
  gcc -shared -Wl,-soname,libb64.so.0d cdecode.o cencode.o -o libb64.so.0d
  mkdir -p "$W/install/b64/include" "$W/install/b64/lib"
  cp -r "$W/tools/libb64-master/include/b64" "$W/install/b64/include/"
  cp libb64.so.0d "$W/install/b64/lib/"
  ln -sf libb64.so.0d "$W/install/b64/lib/libb64.so"
fi

# ---- rapidjson (headers + minimal config package; upstream uses system
#      rapidjson-dev in containers — see AGENTS.md §5.4) ----
if [ ! -f "$W/install/rapidjson/include/rapidjson/document.h" ]; then
  mkdir -p "$W/install/rapidjson/include" "$W/install/rapidjson/lib/cmake/RapidJSON"
  cp -r "$BUNDLE/mirror/rapidjson/include/rapidjson" "$W/install/rapidjson/include/"
  cat > "$W/install/rapidjson/lib/cmake/RapidJSON/RapidJSONConfig.cmake" <<'CFG'
# Minimal offline config package for header-only rapidjson.
if(NOT DEFINED RAPIDJSON_INCLUDE_DIRS)
  get_filename_component(_rj_root "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
  set(RAPIDJSON_INCLUDE_DIRS "${_rj_root}/include")
endif()
if(NOT TARGET RapidJSON::rapidjson)
  add_library(RapidJSON::rapidjson INTERFACE IMPORTED)
  set_target_properties(RapidJSON::rapidjson PROPERTIES
    INTERFACE_INCLUDE_DIRECTORIES "${RAPIDJSON_INCLUDE_DIRS}")
endif()
set(RapidJSON_FOUND TRUE)
CFG
fi

# ---- python wheel-build deps (offline: no pip isolation possible) ----
if [ ! -f "$W/tools/pylibs/hatchling/__init__.py" ]; then
  for whl in "$BUNDLE"/wheelhouse/*.whl; do
    case "$(basename "$whl")" in
      onnx-*|protobuf-*) continue ;;  # model-inspection extras, not build deps
    esac
    python3 -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" "$whl" "$W/tools/pylibs"
  done
fi

# ---- shims: `python3 -m build` needs --no-isolation offline; mypyc-built
#      mypy cannot run `python3 -m mypy.stubgen` (entry-function call instead) ----
cat > "$W/tools/pybin/python3" <<'SH'
#!/bin/bash
# Forward to system python3; inject --no-isolation for `-m build`
# (offline hosts cannot create isolated build environments).
if [ "$1" = "-m" ] && [ "$2" = "build" ]; then
  shift 2
  exec /usr/bin/python3 -m build --no-isolation "$@"
fi
exec /usr/bin/python3 "$@"
SH
cat > "$W/tools/pybin/stubgen" <<'SH'
#!/bin/bash
# mypyc-compiled mypy: console-script style entry point.
exec /usr/bin/python3 -c "import sys; from mypy.stubgen import main; raise SystemExit(main())" "$@"
SH
chmod +x "$W/tools/pybin/python3" "$W/tools/pybin/stubgen"

echo "setup-offline-env: OK"
echo "  cmake:    $W/tools/cmake-3.31.10-linux-x86_64/bin/cmake"
echo "  boost:    $W/tools/boost_1_89_0 (headers)"
echo "  openssl:  $W/install/openssl"
echo "  rapidjson: $W/install/rapidjson"
echo "  pylibs:   $W/tools/pylibs  (export PYTHONPATH=$W/tools/pylibs)"
echo "  pybin:    $W/tools/pybin   (prepend to PATH)"