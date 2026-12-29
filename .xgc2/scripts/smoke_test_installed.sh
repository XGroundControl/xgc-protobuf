#!/usr/bin/env bash

set -euo pipefail

package_name="xgc-protobuf-dev"
schema_root="/usr/share/xgc-protobuf"

dpkg -s "${package_name}" >/dev/null
test -f "${schema_root}/proto/xgc/v1/message.proto"
test -f "${schema_root}/proto/xgc/adapter/v1/adapter.proto"
test -f "${schema_root}/proto/xgc/robot/v1/message.proto"
test -f "${schema_root}/descriptors/xgc-protocols.pb"
test -f "${schema_root}/registry/messages.yaml"
test -f "${schema_root}/registry/registry.json"
test ! -e "${schema_root}/profiles"
test -f /usr/share/cmake/xgc_protobuf/xgc_protobufConfig.cmake
test -f /usr/share/pkgconfig/xgc-protobuf.pc

# Retired legacy SDK paths/exports must not exist.
test ! -e /usr/share/xgc2-protobuf
test ! -e /usr/share/cmake/xgc2_protobuf
test ! -e /usr/share/pkgconfig/xgc2-protobuf.pc

if find "${schema_root}" -type f \( \
    -name '*.pb.h' -o \
    -name '*.pb.cc' -o \
    -name '*_pb2.py' -o \
    -name '*.go' \
  \) -print -quit | grep -q .; then
  echo "installed package contains generated language bindings" >&2
  exit 1
fi

python3 - <<'PY'
import json
from pathlib import Path

registry = json.loads(Path("/usr/share/xgc-protobuf/registry/registry.json").read_text())
if not registry.get("messages"):
    raise SystemExit("installed registry has no messages")
PY

protoc \
  -I "${schema_root}/proto" \
  --descriptor_set_out=/tmp/xgc-protobuf-smoke.pb \
  xgc/v1/message.proto \
  xgc/adapter/v1/adapter.proto \
  xgc/robot/v1/message.proto
test -s /tmp/xgc-protobuf-smoke.pb

probe_dir="${XGC2_PROTOBUF_SMOKE_DIR:-$(mktemp -d -t xgc-protobuf-smoke-XXXXXX)}"
mkdir -p "${probe_dir}"
cat > "${probe_dir}/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.10)
project(xgc_protobuf_probe LANGUAGES NONE)

find_package(xgc_protobuf REQUIRED CONFIG)
if(NOT TARGET xgc_protobuf::schemas)
  message(FATAL_ERROR "xgc_protobuf::schemas target is missing")
endif()
if(NOT EXISTS "${XGC_PROTOBUF_PROTO_ROOT}/xgc/v1/message.proto")
  message(FATAL_ERROR "XGC_PROTOBUF_PROTO_ROOT is invalid")
endif()
if(NOT EXISTS "${XGC_PROTOBUF_DESCRIPTOR_SET}")
  message(FATAL_ERROR "XGC_PROTOBUF_DESCRIPTOR_SET is invalid")
endif()
if(NOT EXISTS "${XGC_PROTOBUF_REGISTRY_JSON}")
  message(FATAL_ERROR "XGC_PROTOBUF_REGISTRY_JSON is invalid")
endif()
if(NOT EXISTS "${XGC_PROTOBUF_REGISTRY_YAML}")
  message(FATAL_ERROR "XGC_PROTOBUF_REGISTRY_YAML is invalid")
endif()

find_package(xgc2_protobuf QUIET CONFIG)
if(xgc2_protobuf_FOUND OR TARGET xgc2_protobuf::schemas)
  message(FATAL_ERROR "retired xgc2_protobuf package or xgc2_protobuf::schemas target must not exist")
endif()
CMAKE
cmake -S "${probe_dir}" -B "${probe_dir}/build"

test "$(pkg-config --variable=proto_root xgc-protobuf)" = "${schema_root}/proto"
test "$(pkg-config --variable=descriptor_set xgc-protobuf)" = \
  "${schema_root}/descriptors/xgc-protocols.pb"
test "$(pkg-config --variable=registry_json xgc-protobuf)" = \
  "${schema_root}/registry/registry.json"
if pkg-config --exists xgc2-protobuf; then
  echo "retired pkg-config module xgc2-protobuf must not exist" >&2
  exit 1
fi

echo "xgc-protobuf-dev installed smoke test passed."
