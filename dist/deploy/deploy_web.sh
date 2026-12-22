#!/usr/bin/env bash
# 部署 Web 构建 + 参数包到静态托管主机（示例模板）。
# 用法：在仓库根目录执行 YUSHI_SSH_HOST=user@host YUSHI_SSH_PW=*** bash dist/deploy/deploy_web.sh
# 注意：主机地址、用户名与口令只通过环境变量传入，不要写进仓库。
set -euo pipefail

HOST="${YUSHI_SSH_HOST:-}"
PW="${YUSHI_SSH_PW:-}"
ROOT="${YUSHI_REMOTE_ROOT:-/srv/yushi-update}"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
PLINK="${YUSHI_PLINK:-plink}"
PSCP="${YUSHI_PSCP:-pscp}"

if [ -z "$HOST" ]; then
  echo "缺少 YUSHI_SSH_HOST（例如 user@host）" >&2
  exit 1
fi
if [ -z "$PW" ]; then
  echo "缺少 YUSHI_SSH_PW（SSH 口令）" >&2
  exit 1
fi

run() { "$PLINK" -ssh -batch -pw "$PW" "$HOST" "$@"; }

echo "1/4 准备远端目录"
run "rm -rf $ROOT/web_new && mkdir -p $ROOT/web_new"

echo "2/4 上传 Web 与参数包"
"$PSCP" -r -batch -pw "$PW" "$REPO/app/build/web" "$HOST:$ROOT/web_new/"
"$PSCP" -batch -pw "$PW" "$REPO/dist/params-pack.json" "$REPO/dist/manifest.json" "$HOST:$ROOT/update/"

echo "3/4 覆盖发布"
run "cp -rf $ROOT/web_new/web/. $ROOT/ && rm -rf $ROOT/web_new"

echo "4/4 校验线上 manifest 与包哈希"
run "curl -s http://127.0.0.1/update/manifest.json | grep -E '\"version\"|\"schema_version\"|sha256'"
run "curl -s http://127.0.0.1/update/params-pack.json | sha256sum | cut -d' ' -f1"
echo "完成。再用 verify_manifest 复核签名即可。"
