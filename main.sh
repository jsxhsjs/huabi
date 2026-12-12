#!/usr/bin/env bash
#
# main.sh — 顺序调用各阶段脚本（构建入口）
#
# 用法：
#   sudo bash main.sh                # 按序执行；已成功的步骤自动跳过（断点续跑）
#   sudo bash main.sh --keep-going   # 某步失败也继续跑完，最后汇总
#   sudo bash main.sh --force        # 忽略成功记录，全部重跑
#   sudo bash main.sh 0500           # 只跑指定步骤（前缀匹配，强制执行）
#
# 每个步骤的日志: output/logs/<步骤>.log
# 步骤状态表:   output/logs/status.tsv（OK/FAIL + 时间戳）
#
# 可用环境变量覆盖：SUITE MIRROR ARCH LFS HOSTNAME TIMEZONE USER_NAME ISO_NAME
#
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"

# 共享配置（export 给各阶段脚本）
export SUITE="${SUITE:-bookworm}"
export MIRROR="${MIRROR:-http://deb.debian.org/debian}"
export ARCH="${ARCH:-amd64}"
export LFS="${LFS:-/mnt/lfs}"
export HOSTNAME="${HOSTNAME:-lfsbox}"
export TIMEZONE="${TIMEZONE:-Asia/Shanghai}"
export USER_NAME="${USER_NAME:-lfsuser}"
export ISO_NAME="${ISO_NAME:-debian-lfs.iso}"

STEPS=(
  0100-prepare-host
  0200-debootstrap
  0300-chroot-config
  0400-sanity-check
  0450-install-chrome
  0500-pack-iso
  0600-manifest
)

LOGDIR="$HERE/output/logs"
STATUS="$LOGDIR/status.tsv"
mkdir -p "$LOGDIR"
[ -f "$STATUS" ] || : > "$STATUS"

MODE="run"      # run | keep-going | force
SELECT=()
for arg in "$@"; do
  case "$arg" in
    --keep-going) MODE="keep-going" ;;
    --force)      MODE="force" ;;
    *)            SELECT+=("$arg") ;;
  esac
done

run_step() {
  local s="$1" script="$HERE/${s}.sh" log="$LOGDIR/${s}.log" rc=0
  printf '\n\033[1;36m>>> %s\033[0m\n' "$s"

  # 断点续跑：未显式指定步骤、非 force 模式、且该步骤此前成功 → 跳过
  if [ "${#SELECT[@]}" -eq 0 ] && [ "$MODE" != "force" ] \
     && grep -q "^${s}	OK	" "$STATUS" 2>/dev/null; then
    echo "    已成功，跳过（--force 可重跑）"
    return 0
  fi

  echo "=== 开始 $(date '+%F %T') ===" | tee -a "$log"
  bash "$script" 2>&1 | tee -a "$log" || rc=$?
  echo "=== 结束 rc=$rc $(date '+%F %T') ===" | tee -a "$log"

  if [ "$rc" -eq 0 ]; then
    printf '%s\tOK\t%s\n' "$s" "$(date '+%F %T')" >> "$STATUS"
    echo "    ✓ 成功（日志: $log）"
  else
    printf '%s\tFAIL\t%s\n' "$s" "$(date '+%F %T')" >> "$STATUS"
    echo "    ✗ 失败（日志: $log）"
    if [ "$MODE" != "keep-going" ]; then
      echo
      echo "已停止。修复后从失败步骤继续（已成功步骤自动跳过）："
      echo "  sudo bash main.sh $s"
      exit "$rc"
    fi
  fi
  return 0
}

if [ "${#SELECT[@]}" -gt 0 ]; then
  for want in "${SELECT[@]}"; do
    matched=0
    for s in "${STEPS[@]}"; do
      case "$s" in "$want"*) matched=1 ;; esac
    done
    [ "$matched" -eq 1 ] || { echo "未知步骤: $want（可选: ${STEPS[*]}）"; exit 1; }
    for s in "${STEPS[@]}"; do
      case "$s" in "$want"*) run_step "$s" ;; esac
    done
  done
else
  for s in "${STEPS[@]}"; do
    run_step "$s"
  done
fi

echo
echo "=== 步骤状态 ==="
column -t -s$'\t' "$STATUS" 2>/dev/null || cat "$STATUS"

if grep -q FAIL "$STATUS"; then
  echo
  echo "有失败步骤。修复后重跑即可续上: sudo bash main.sh <失败步骤名>"
  exit 1
fi

echo
echo "全部完成。产出: $HERE/output/$ISO_NAME"
echo "测试: qemu-system-x86_64 -m 2048 -cdrom $HERE/output/$ISO_NAME -boot d"
echo "live 会话里安装到硬盘: sh /cdrom/install.sh"
