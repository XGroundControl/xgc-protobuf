#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/../.." && pwd)"

metadata="${repo_root}/.xgc2/product.yml"
if [[ -f "${repo_root}/.xgc2/release.yml" ]]; then
  [[ ! -e "$metadata" ]] || { echo "ambiguous descriptor" >&2; exit 1; }
  metadata="${repo_root}/.xgc2/release.yml"
fi
package_base_version="$(awk '/^version:/ {print $2;exit}' "$metadata")"
[[ "$package_base_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+-[0-9]+$ ]]
package_distribution="${PACKAGE_DISTRIBUTION:-}"

if [[ -z "${package_distribution}" && -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  package_distribution="${VERSION_CODENAME:-${UBUNTU_CODENAME:-}}"
fi

case "${package_distribution}" in
  focal|jammy|noble) ;;
  *)
    echo "unsupported PACKAGE_DISTRIBUTION: ${package_distribution:-<empty>}" >&2
    exit 1
    ;;
esac

version="${package_base_version}~${package_distribution}"
grep -Fxq "    $package_distribution: $version" "$metadata"
if [[ "${PACKAGE_VERSION:-$version}" != "$version" || "${PACKAGE_BASE_VERSION:-$package_base_version}" != "$package_base_version" ]]; then
  echo "package version disagrees with the reviewed descriptor" >&2
  exit 1
fi
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-$(git -C "$repo_root" show -s --format=%ct HEAD)}"
[[ "$SOURCE_DATE_EPOCH" =~ ^[0-9]+$ ]]

package_name="xgc-protobuf-dev"
architecture="all"
base="${XGC2_PROTOBUF_WORK_DIR:-${repo_root}/.ci}"
mkdir -p "$base"
work_dir="$(mktemp -d "$base/package.XXXXXXXX")"
trap 'rm -rf -- "$work_dir"' EXIT
generated_dir="${work_dir}/schema-generated"
package_root="${work_dir}/pkg/${package_name}"
output_dir="${XGC2_PROTOBUF_DEB_OUTPUT_DIR:-${repo_root}/debs}"
schema_root="${package_root}/usr/share/xgc-protobuf"

[[ ! -L "$output_dir" ]] || { echo "refusing symlinked output directory" >&2; exit 1; }
if compgen -G "$output_dir/*.deb" >/dev/null; then
  echo "refusing to replace or mix existing Debian output" >&2
  exit 1
fi
mkdir -p \
  "${generated_dir}/descriptors" \
  "${generated_dir}/registry/cpp" \
  "${generated_dir}/registry/go" \
  "${generated_dir}/registry/python" \
  "${package_root}/DEBIAN" \
  "${schema_root}/descriptors" \
  "${schema_root}/registry" \
  "${package_root}/usr/share/cmake/xgc_protobuf" \
  "${package_root}/usr/share/pkgconfig" \
  "${package_root}/usr/share/doc/${package_name}" \
  "${output_dir}"

"${script_dir}/install_source.sh" "${generated_dir}" "${package_root}"
cp -a "${repo_root}/README.md" "${package_root}/usr/share/doc/${package_name}/"
cp -a "${repo_root}/docs/." "${package_root}/usr/share/doc/${package_name}/"

for req in "${repo_root}/LICENSE" "${repo_root}/NOTICE"; do
  if [[ ! -f "${req}" || ! -s "${req}" || -L "${req}" ]]; then
    echo "missing, empty, or symlinked license/notice file: ${req}" >&2
    exit 1
  fi
  if LC_ALL=C grep -q $'\r' "${req}"; then
    echo "carriage return found in ${req}" >&2
    exit 1
  fi
  if grep -Eiq '(^|[^A-Za-z0-9_])(PENDING|TODO|FIXME)([^A-Za-z0-9_]|$)|MISSING LICENSE|DO NOT PUBLISH|VERIFY BEFORE' "${req}"; then
    echo "forbidden placeholder token found in ${req}" >&2
    exit 1
  fi
done
if ! grep -Fxq 'SPDX-License-Identifier: LicenseRef-XGC-NonCommercial-1.0' "${repo_root}/LICENSE"; then
  echo "LICENSE must contain SPDX-License-Identifier: LicenseRef-XGC-NonCommercial-1.0" >&2
  exit 1
fi
{
  printf 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\n'
  printf 'Upstream-Name: xgc-protobuf\n'
  printf 'Upstream-Contact: XGC Team <apt@xgroundcontrol.com>\n'
  printf 'Source: https://github.com/XGroundControl/xgc-protobuf\n\n'
  printf 'Files: *\n'
  printf 'Copyright: 2026 XGC Team\n'
  printf 'License: LicenseRef-XGC-NonCommercial-1.0\n'
  tr -d '\r' < "${repo_root}/NOTICE" | awk '{ if ($0 == "") print " ."; else print " " $0 }'
  printf ' .\n'
  tr -d '\r' < "${repo_root}/LICENSE" | awk '{ if ($0 == "") print " ."; else print " " $0 }'
} > "${package_root}/usr/share/doc/${package_name}/copyright"
chmod 0644 "${package_root}/usr/share/doc/${package_name}/copyright"

cat > "${package_root}/DEBIAN/control" <<EOF
Package: ${package_name}
Version: ${version}
Section: libdevel
Priority: optional
Architecture: ${architecture}
Maintainer: XGroundControl Maintainers <apt@xgroundcontrol.com>
Depends: protobuf-compiler
Description: XGC language-neutral protobuf schema development files
 Versioned XGC proto sources, descriptor set, message registry, and
 CMake/pkg-config discovery metadata. This package deliberately
 does not install generated language runtime bindings.
EOF

find "${package_root}" -type d -exec chmod 0755 {} +
find "${package_root}" -type f -exec chmod 0644 {} +
chmod 0755 "${package_root}/DEBIAN"

test -f "${schema_root}/proto/xgc/v1/message.proto"
test -f "${schema_root}/proto/xgc/adapter/v1/adapter.proto"
test -f "${schema_root}/proto/xgc/robot/v1/message.proto"
test -f "${schema_root}/descriptors/xgc-protocols.pb"
test -f "${schema_root}/registry/messages.yaml"
test -f "${schema_root}/registry/registry.json"
test ! -e "${schema_root}/profiles"
test -f "${package_root}/usr/share/cmake/xgc_protobuf/xgc_protobufConfig.cmake"
test -f "${package_root}/usr/share/pkgconfig/xgc-protobuf.pc"
test ! -e "${schema_root}/generated"
test ! -e "${schema_root}/.xgc2"

deb_path="${output_dir}/${package_name}_${version}_${architecture}.deb"
find "$package_root" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
dpkg-deb --root-owner-group --build "$package_root" "$work_dir/package.deb" >/dev/null
dpkg-deb -I "$work_dir/package.deb"

dpkg-deb -c "$work_dir/package.deb" > "$work_dir/files"
if grep -qi 'xgc2' "$work_dir/files"; then
  echo "legacy xgc2 path leaked into ${deb_path}" >&2
  exit 1
fi
if grep -Eq '/generated/(cpp|go|python)/|\.(pb\.(h|cc)|grpc\.pb\.(h|cc)|py)$' "$work_dir/files"; then
  echo "generated language bindings leaked into ${deb_path}" >&2
  exit 1
fi

cp --no-clobber "$work_dir/package.deb" "$deb_path"
cmp -s "$work_dir/package.deb" "$deb_path" || { echo "output changed during packaging" >&2; exit 1; }
echo "Debian artifact written to ${deb_path}"
