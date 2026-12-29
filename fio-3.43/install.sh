#!/usr/bin/env bash
# usage: install.sh [-h] [-s] [-d DIR]
#
# compile and install fio-3.43 to <DIR>/fio-3.43
#
# options:
#   -d, --dir DIR  install to target directory (default: $HOME/.local/opt for
#                  user mode, /opt for system mode)
#   -h, --help     show this help message and exit
#   -s, --system   install system-wide (requires root)
set -e

script_path=$(readlink -f "${BASH_SOURCE[0]}")
script_dir=$(dirname "$script_path")

version=fio-3.43
tar=$version.tar.gz
downloads=$script_dir/downloads

die() {
	echo "error: $*" >&2
	exit 1
}

# 解析入参
system=0
opt_dir=''
while [ $# -gt 0 ]; do
	case $1 in
	-s | --system)
		system=1
		shift
		;;
	-d | --dir)
		opt_dir=${2:-}
		[ -n "$opt_dir" ] || die "option $1 requires an argument"
		shift 2
		;;
	--dir=*)
		opt_dir=${1#--dir=}
		[ -n "$opt_dir" ] || die "option --dir requires an argument"
		shift
		;;
	-h | --help)
		sed -n '2,10p' "$script_path" | cut -c3-
		exit 0
		;;
	*) die "unrecognized arguments: $1" ;;
	esac
done

if [ "$system" = 1 ]; then
	[ "$(id -u)" -eq 0 ] || die "root privileges are required for system-wide installation"
fi

# 校验构建依赖
command -v gcc >/dev/null || die "command gcc not found in PATH"
command -v make >/dev/null || die "command make not found in PATH"

# 校验文件哈希并在失败时尝试下载
verify_downloads() {
	[ -f "$downloads/$tar" ] || return 1
	(cd "$downloads" && sha256sum -c --quiet "$script_dir/checksums/$tar.sha256") >/dev/null 2>&1
}

if ! verify_downloads; then
	if [ -x "$script_dir/download.sh" ]; then
		"$script_dir/download.sh"
	fi
fi
verify_downloads || die "$tar is missing or fails checksum verification"

# 创建 opt 目录
if [ -z "$opt_dir" ]; then
	opt_dir="$HOME/.local/opt"
	if [ "$system" = 1 ]; then
		opt_dir=/opt
	fi
fi

mkdir -p "$opt_dir" 2>/dev/null || die "failed to create directory '$opt_dir'"
opt_dir=$(readlink -f "$opt_dir")
ver_dir=$opt_dir/$version

# 创建临时构建目录
temp_dir=$(mktemp -d)
trap 'rm -rf "$temp_dir"' EXIT

# 解压
tar -xf "$downloads/$tar" -C "$temp_dir" --strip-components=1

# 构建并安装
cd "$temp_dir"
./configure --prefix="$ver_dir"
make -j"$(nproc)"
make install

# 使能
install -m 755 "$script_dir/enable.sh" "$ver_dir/enable.sh"
sed -i "s/^system=.*/system=$system/" "$ver_dir/enable.sh"
"$ver_dir/enable.sh" on

echo "installed $version to '$ver_dir'"
