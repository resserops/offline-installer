#!/usr/bin/env bash
# usage: download.sh [-h] [-p]
#
# download fio-3.43 dependencies
#
# options:
#   -h, --help    show this help message and exit
#   -p, --pack    create an offline package in the current directory
set -e

script_path=$(readlink -f "${BASH_SOURCE[0]}")
script_dir=$(dirname "$script_path")

version=fio-3.43
tar=$version.tar.gz
downloads=$script_dir/downloads
package=$version-installer.tar.gz

sources=(
	"https://github.com/resserops/offline-installer-downloads/raw/refs/heads/main/$version/$tar"
	"https://brick.kernel.dk/snaps/$tar"
)

die() {
	echo "error: $*" >&2
	exit 1
}

# 解析入参
pack=0
while [ $# -gt 0 ]; do
	case $1 in
	-p | --pack)
		pack=1
		shift
		;;
	-h | --help)
		sed -n '2,8p' "$script_path" | cut -c3-
		exit 0
		;;
	*) die "unrecognized arguments: $1" ;;
	esac
done

# 创建 downloads 目录
mkdir -p "$downloads"

# 检查已存在的文件
verify_downloads() {
	[ -f "$downloads/$tar" ] || return 1
	(cd "$downloads" && sha256sum -c --quiet "$script_dir/checksums/$tar.sha256") >/dev/null 2>&1
}

if verify_downloads; then
	echo "skipping download: $tar already exists and checksum verified"
else
	# 创建临时下载目录
	temp_dir=$(mktemp -d)
	trap 'rm -rf "$temp_dir"' EXIT

	for source in "${sources[@]}"; do
		echo "downloading $tar from $source ..."
		rm -f "$temp_dir/$tar"

		# curl 下载
		if ! curl -fSL --retry 5 --retry-all-errors --speed-time 60 --speed-limit 1024 --max-time 900 -o "$temp_dir/$tar" "$source"; then
			echo "warning: download failed from $source" >&2
			continue
		fi

		# 哈希校验
		if ! (cd "$temp_dir" && sha256sum -c --quiet "$script_dir/checksums/$tar.sha256"); then
			echo "warning: checksum verification failed for $tar" >&2
			continue
		fi

		# 下载成功
		mv "$temp_dir/$tar" "$downloads/$tar"
		echo "downloaded $tar to '$downloads'"
		break
	done

	verify_downloads || die "failed to download $tar from all sources"
fi

# 打包离线安装文件
if [ "$pack" = 1 ]; then
	tar -czf "$PWD/$package" -C "$script_dir" \
		--transform="s,^,${version}-installer/," \
		install.sh \
		enable.sh \
		"checksums/$tar.sha256" \
		"downloads/$tar"
	echo "packed $version to '$PWD/$package'"
fi
