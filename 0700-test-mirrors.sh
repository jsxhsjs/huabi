#!/usr/bin/env bash
#
# 0700-test-mirrors.sh — 测速大陆 Debian 镜像，构建前选最快的
#
# 用法：
#   bash 0700-test-mirrors.sh        # 测 mirrors.txt 全部镜像（默认 8 并发）
#   bash 0700-test-mirrors.sh 16     # 指定并发数
# 环境变量：SUITE（默认 bookworm） ARCH（默认 amd64）
# 产出：终端排序表 + output/fastest-mirror.txt（最快镜像 URL）
#
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
LIST="${HERE}/mirrors.txt"
SUITE="${SUITE:-bookworm}"
ARCH="${ARCH:-amd64}"
PARALLEL="${1:-8}"

[ -f "$LIST" ] || { echo "缺少镜像列表: $LIST"; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
: > "$TMP/ok"; : > "$TMP/bad"

# 并发测速：下载 dists/$SUITE/main/binary-$ARCH/Packages.gz（几 MB，够测速）
while read -r m || [ -n "$m" ]; do
  m="${m%$'\r'}"
  [ -z "$m" ] && continue
  case "$m" in \#*) continue ;; esac
  (
    out="$(curl -sS -o /dev/null --max-time 15 \
      -w '%{http_code} %{size_download} %{time_total}' \
      "${m}dists/${SUITE}/main/binary-${ARCH}/Packages.gz" 2>/dev/null)" \
      || out="000 0 0"
    code="${out%% *}"
    rest="${out#* }"
    size="${rest%% *}"
    t="${rest##* }"
    if [ "$code" = "200" ] && [ -n "$t" ] && [ "$t" != "0" ]; then
      mbps="$(awk -v s="$size" -v t="$t" 'BEGIN{printf "%.1f", s/1048576/t}')"
      echo "$mbps MB/s  $m" >> "$TMP/ok"
    else
      echo "FAIL($code)  $m" >> "$TMP/bad"
    fi
  ) &
  # 限流：并发数达到上限就等一个完成
  while [ "$(jobs -rp | wc -l)" -ge "$PARALLEL" ]; do wait -n 2>/dev/null || wait; done
done < "$LIST"
wait

echo
echo "=== 可用镜像（按速度排序） ==="
sort -t' ' -k1 -rn "$TMP/ok"

if [ -s "$TMP/bad" ]; then
  echo
  echo "=== 不可用 ==="
  cat "$TMP/bad"
fi

best="$(head -1 "$TMP/ok" 2>/dev/null | awk '{print $NF}')"
if [ -n "$best" ]; then
  mkdir -p "$HERE/output"
  printf '%s\n' "$best" > "$HERE/output/fastest-mirror.txt"
  echo
  echo "最快镜像已写入 output/fastest-mirror.txt"
  echo "构建时指定：MIRROR=\"$best\" sudo bash main.sh"
else
  echo
  echo "没有可用镜像：请检查网络，或编辑 mirrors.txt"
  exit 1
fi
