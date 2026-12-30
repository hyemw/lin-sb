#!/usr/bin/env bash
# lin-sb.sh — Lin 版 sing-box 一键部署
# 基于 yonggekkk/sing-box-yg 的思路复刻改造（GPLv3，保留出处），
# 砍掉菜单/WARP/BBR/serv00/Telegram/预编译二进制，参数化无交互。
# 用法:
#   lin-sb.sh --template google|standard --domain <子域名> --name <机器名> [--dry-run] [--rotate]
#   lin-sb.sh --uninstall
set -euo pipefail

SB_VERSION="${SB_VERSION:-1.14.12}"   # 固定版本，不追 latest
# 官方包 SHA256（升级版本时同步更新，2026-12-30 实测下载计算）
declare -A SB_SHA256=(
  [amd64]=46c37c49897680f296d2af2b142ddc02fce6f9db139ffbf51b61389f6c22be2a
  [arm64]=7dcf7445d816d8a0069255625a70836bb1ff5750c7422d8a13ce74c0a3a19ff6
  [amd64-musl]=af599c3122826740e6bf7fd17f5bda17727d997a7c84e915715ca2c3602568ba
)
ROOT="${LIN_SB_ROOT:-/etc/lin-sb}"
FLAG=""
BIN="${LIN_SB_BIN:-/usr/local/bin/sing-box}"
TEMPLATE="" DOMAIN="" NAME="" DRY_RUN=0 ROTATE=0 UNINSTALL=0 ARGO=0 ARGO_FIXED=0 ORIG_ARGC=$#

while [ $# -gt 0 ]; do
  case "$1" in
    --template) TEMPLATE="$2"; shift 2;;
    --domain)   DOMAIN="$2"; shift 2;;
    --name)     NAME="$2"; shift 2;;
    --dry-run)  DRY_RUN=1; shift;;
    --rotate)   ROTATE=1; shift;;
    --uninstall) UNINSTALL=1; shift;;
    --argo) ARGO=1; shift;;
    --argo-fixed) ARGO_FIXED=1; ARGO_HOST="$2"; ARGO_TOKEN="$3"; shift 3;;
    *) echo "未知参数: $1" >&2; exit 2;;
  esac
done

log() { [ "${LIN_SB_QUIET:-0}" = 1 ] || echo "[lin-sb] $*"; }

show_qr() { # $1=链接
  command -v qrencode >/dev/null 2>&1 || { apt-get install -y qrencode >/dev/null 2>&1 || apk add libqrencode-tools >/dev/null 2>&1 || true; }
  qrencode -t ANSIUTF8 -m 2 "$1" 2>/dev/null || echo "二维码生成失败（缺 qrencode）"
}
# ---------- 交互菜单（无参数时进入；一键是默认路径，选择权保留） ----------
if [ "$ORIG_ARGC" -eq 0 ] && [ -t 0 ]; then
  while true; do
    C="\033[36;1m"; Y="\033[33;1m"; R="\033[31;1m"; G="\033[32;1m"; N="\033[0m"
    mname="未安装"; mdom=""; mstat="${R}● 未运行${N}"
    if [ -f "$ROOT/state.env" ]; then . "$ROOT/state.env"; mname="$NAME"; mdom="$DOMAIN"; fi
    systemctl is-active --quiet lin-sb 2>/dev/null && mstat="${G}● 运行中${N}"
    rc-service lin-sb status >/dev/null 2>&1 && mstat="${G}● 运行中${N}"
    clear 2>/dev/null || true
    printf "${C}━━ lin-sb ━━━━━━━━━━━━━━━━━━━━━━━${N}\n"
    printf "  %s  %s  %b\n" "$mname" "$mdom" "$mstat"
    printf "${C}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${N}\n"
    printf " ${C}[安装]${N}  ${Y}1${N}) 一键安装\n"
    printf " ${C}[使用]${N}  ${Y}2${N}) 状态  ${Y}3${N}) 节点与订阅链接  ${Y}10${N}) 分享链接\n"
    printf " ${C}[扩展]${N}  ${Y}8${N}) 中转  ${Y}9${N}) Argo隧道\n"
    printf " ${C}[维护]${N}  ${R}4${N}) 轮换凭据  ${Y}5${N}) 更新核心  ${R}6${N}) 卸载  ${Y}0${N}) 退出\n"
    printf "${C}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${N}\n"
    read -erp "选择: " choice
    case "$choice" in
      1) echo "模板: 1) standard 非谷歌全套(含VMess+Argo)  2) google 谷歌四件套(无Argo)  0) 返回"
         read -erp "选模板 [1]: " tc
         if [ "$tc" != 0 ]; then
           case "$tc" in 2) t=google;; *) t=standard;; esac
           curd=""; [ -f "$ROOT/state.env" ] && curd=$(grep '^DOMAIN=' "$ROOT/state.env" | cut -d= -f2 || true)
           read -erp "域名 [${curd:-例: rb.example.ccwu.cc}]（0 返回）: " d; d=${d:-$curd}
           [ "$d" != 0 ] && [ -n "$d" ] && bash "$0" --template "$t" --domain "$d"
         fi;;
      2) echo "节点服务: $(systemctl is-active lin-sb 2>/dev/null)  订阅服务: $(systemctl is-active lin-sb-sub 2>/dev/null)"
         ss -tlnp 2>/dev/null | grep -E ':(443|8443|2053|29897) ' | awk '{print "监听 TCP " $4}'
         ss -ulnp 2>/dev/null | grep -E ':(443|8443) ' | awk '{print "监听 UDP " $4}'
         /usr/local/bin/sing-box version 2>/dev/null | head -1;;
      3) echo "── 节点链接 ──"
         cat "$ROOT/links.txt" 2>/dev/null || echo "暂无链接"
         echo "── HTTPS 订阅链接 ──"
         if [ -f "$ROOT/state.env" ] && [ -f "$ROOT/creds.env" ]; then
           . "$ROOT/state.env"; . "$ROOT/creds.env"
           echo "Clash/Mihomo: https://$DOMAIN:29897/$SUB_PATH/clmi.yaml"
           echo "sing-box:     https://$DOMAIN:29897/$SUB_PATH/jhsub.txt"
           echo "── 订阅链接二维码（手机扫码导入）──"
           show_qr "https://$DOMAIN:29897/$SUB_PATH/clmi.yaml"
         else echo "暂无订阅，先安装"; fi;;
      4) if [ -f "$ROOT/state.env" ]; then . "$ROOT/state.env"
           echo "轮换凭据: $NAME ($DOMAIN)，旧链接立即失效"
           read -erp "确认轮换? 1) 确认  0) 返回 [0]: " rc
           [ "$rc" = 1 ] && bash "$0" --template "$TEMPLATE" --domain "$DOMAIN" --name "$NAME" --rotate
         else echo "暂无安装"; fi;;
      5) echo "当前核心: $(/usr/local/bin/sing-box version 2>/dev/null | head -1)"
         echo "更新方法: 重新下载最新 lin-sb.sh 后选 1 重装，凭据和证书自动保留";;
      6) read -erp "确认卸载? 1) 确认  0) 返回 [0]: " uc
         [ "$uc" = 1 ] && bash "$0" --uninstall;;
      8) echo "添加中转出口（本机作中转，美国 VPS 作最后出口）"
         echo "操作说明:"
         echo "  1. 先在出口机(美国VPS)装好本脚本，输 sb 选 3，复制第一条 vless:// Reality 链接"
         echo "  2. 回到本机选 8，输入出口 IP，再把那条链接整条粘贴进来"
         echo "  3. 脚本自动解析存好，以后只需输入出口 IP"
         echo "  4. 生成的中转节点在本机 8444 端口，sb 选 3 查看，名字带 Relay-US"
         read -erp "出口 IP (例: 203.0.113.10，0 返回): " eip
         if [ "$eip" != 0 ] && [ -n "$eip" ]; then
         mkdir -p "$ROOT"
         rf=$(grep -l "EXIT_IP=$eip" "$ROOT"/relay-*.env 2>/dev/null | head -1 || true)
         if [ -n "$rf" ]; then
           echo "该出口参数已存，直接启用"
         else
           echo "首次添加该出口，把出口机器的 Reality 节点链接整条粘贴进来（sb 菜单 3 里第一条）:"
           read -erp "vless://... : " link
           eu=$(echo "$link" | sed -E 's|vless://([^@]+)@.*|\1|')
           ed=$(echo "$link" | sed -E 's|vless://[^@]+@([^:]+):.*|\1|')
           ep=$(echo "$link" | sed -E 's|vless://[^@]+@[^:]+:([0-9]+).*|\1|')
           ek=$(echo "$link" | sed -nE 's|.*[?&]pbk=([^&]+).*|\1|p')
           es=$(echo "$link" | sed -nE 's|.*[?&]sid=([^&]+).*|\1|p')
           en=$(echo "$link" | sed -nE 's|.*[?&]sni=([^&]+).*|\1|p'); en=${en:-www.microsoft.com}
           if [ -z "$eu" ] || [ -z "$ek" ]; then echo "链接解析失败，检查粘贴是否完整"; continue; fi
           n=1; while [ -f "$ROOT/relay-$n.env" ]; do n=$((n+1)); done
           rport=$((8443+n))
           printf 'EXIT_IP=%s\nEXIT_DOMAIN=%s\nEXIT_PORT=%s\nEXIT_UUID=%s\nEXIT_PUB=%s\nEXIT_SID=%s\nEXIT_SNI=%s\nRELAY_PORT=%s\nRELAY_IDX=%s\n' \
             "$eip" "$ed" "$ep" "$eu" "$ek" "$es" "$en" "$rport" "$n" > "$ROOT/relay-$n.env"
           chmod 600 "$ROOT/relay-$n.env"
           echo "中转节点端口: $rport"
           echo "出口参数已解析保存: $ed:$ep"
         fi
         . "$ROOT/state.env"
         LIN_SB_QUIET=1 bash "$0" --template "$TEMPLATE" --domain "$DOMAIN" --name "$NAME"
         echo "中转已添加，sb 选 3 查看节点"
         fi;;
      9) echo "Argo 隧道: 1) 临时隧道(trycloudflare，重启换域名)  2) 固定隧道(自己域名，永久不变)  0) 返回"
         read -erp "选择 [1]: " ac; ac=${ac:-1}
         if [ "$ac" = 2 ]; then
           read -erp "固定隧道域名 (例: argo.example.ccwu.cc，0 返回): " ah
           if [ "$ah" != 0 ] && [ -n "$ah" ]; then
             read -ersp "隧道 Token (Cloudflare Zero Trust 里建隧道后复制): " at; echo
             [ -n "$at" ] && bash "$0" --argo-fixed "$ah" "$at"
           fi
         elif [ "$ac" = 1 ]; then bash "$0" --argo; fi;;
      10) while true; do
         echo "分享链接（访客独立凭据，只含本机直连节点，不含中转/Argo；删掉即吊销）"
         echo "1) 新建分享  2) 查看已有分享  3) 删除分享  0) 返回主菜单"
         read -erp "选择 [1]: " gc; gc=${gc:-1}
         case "$gc" in
           0) break;;
           2) ls "$ROOT"/guest-*.env >/dev/null 2>&1 || echo "暂无分享"
              for gf in "$ROOT"/guest-*.env; do [ -f "$gf" ] || continue; . "$gf"; . "$ROOT/state.env"
                echo "分享 [$GUEST_NAME]: https://$DOMAIN:29897/$GUEST_PATH/clmi.yaml"
                show_qr "https://$DOMAIN:29897/$GUEST_PATH/clmi.yaml"; done;;
           3) echo "已有分享:"
              i=0; for gf in "$ROOT"/guest-*.env; do [ -f "$gf" ] || continue; i=$((i+1)); . "$gf"; echo "  $i) $GUEST_NAME"; done
              if [ "$i" = 0 ]; then echo "暂无分享"; continue; fi
              read -erp "输入要删除的编号（0 返回）: " num
              i=0; gn=""; for gf in "$ROOT"/guest-*.env; do [ -f "$gf" ] || continue; i=$((i+1)); if [ "$i" = "$num" ]; then . "$gf"; gn="$GUEST_NAME"; fi; done
              if [ -n "$gn" ] && [ -f "$ROOT/guest-$gn.env" ]; then . "$ROOT/guest-$gn.env"; rm -f "$ROOT/guest-$gn.env"; rm -rf "$ROOT/sub/$GUEST_PATH"
                . "$ROOT/state.env"; LIN_SB_QUIET=1 bash "$0" --template "$TEMPLATE" --domain "$DOMAIN" --name "$NAME"
                echo "分享 [$gn] 已删除，对方链接立即失效"
              else echo "编号不对"; fi;;
           *) read -erp "分享名 (例: friend1，只用字母数字，0 返回): " gn
              if [ "$gn" = 0 ]; then continue; fi
              gn=$(echo "$gn" | tr -cd 'A-Za-z0-9_-'); [ -n "$gn" ] || gn=guest1
              if [ -f "$ROOT/guest-$gn.env" ]; then echo "分享名已存在，换一个"; continue; fi
              umask 077
              printf 'GUEST_NAME=%s\nGUEST_UUID=%s\nGUEST_HY2_PASS=%s\nGUEST_TUIC_PASS=%s\nGUEST_ANYTLS_PASS=%s\nGUEST_PATH=share-%s\n' \
                "$gn" "$(/usr/local/bin/sing-box generate uuid)" \
                "$(openssl rand -base64 18 | tr -d '/+=')" "$(openssl rand -base64 18 | tr -d '/+=')" \
                "$(openssl rand -base64 18 | tr -d '/+=')" "$(openssl rand -hex 8)" > "$ROOT/guest-$gn.env"
              chmod 600 "$ROOT/guest-$gn.env"
              . "$ROOT/state.env"; LIN_SB_QUIET=1 bash "$0" --template "$TEMPLATE" --domain "$DOMAIN" --name "$NAME"
              . "$ROOT/guest-$gn.env"
              echo "分享链接 [$gn]（发给对方即可）:"
              echo "  Clash/Mihomo: https://$DOMAIN:29897/$GUEST_PATH/clmi.yaml"
              echo "  sing-box:     https://$DOMAIN:29897/$GUEST_PATH/jhsub.txt"
              echo "── 分享二维码（对方扫码导入）──"
              show_qr "https://$DOMAIN:29897/$GUEST_PATH/clmi.yaml";;
         esac
         done;;
      0) exit 0;;
      *) echo "无效选择";;
    esac
    read -erp "按回车返回菜单..." _
  done
fi
run() { if [ "$DRY_RUN" = 1 ]; then echo "DRY-RUN: $*"; else "$@"; fi; }


# ---------- 服务管理（systemd / OpenRC 双支持） ----------
HAS_SYSTEMD=0; command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ] && HAS_SYSTEMD=1
svc_install() { # name command...
  local name="$1"; shift
  if [ "$HAS_SYSTEMD" = 1 ]; then
    cat > "/etc/systemd/system/$name.service" <<EOF2
[Unit]
Description=$name
After=network.target
[Service]
ExecStart=$*
Restart=on-failure
RestartSec=3
LimitNOFILE=1048576
[Install]
WantedBy=multi-user.target
EOF2
    systemctl daemon-reload; systemctl enable "$name" >/dev/null 2>&1; systemctl restart "$name"
  else
    cat > "/etc/init.d/$name" <<EOF2
#!/sbin/openrc-run
command="$1"
command_args="${*:2}"
command_background=true
pidfile="/run/$name.pid"
output_log="/var/log/$name.log"
error_log="/var/log/$name.log"
depend() { need net; }
EOF2
    chmod +x "/etc/init.d/$name"
    rc-update add "$name" default >/dev/null 2>&1 || true
    rc-service "$name" restart >/dev/null 2>&1 || rc-service "$name" start
  fi
}
svc_active() {
  if [ "$HAS_SYSTEMD" = 1 ]; then systemctl is-active --quiet "$1"; else rc-service "$1" status >/dev/null 2>&1; fi
}
svc_log() {
  if [ "$HAS_SYSTEMD" = 1 ]; then journalctl -u "$1" --no-pager -n 50 2>/dev/null; else tail -50 "/var/log/$1.log" 2>/dev/null; fi
}

# ---------- 卸载 ----------
if [ "$UNINSTALL" = 1 ]; then
  log "卸载: 停服务、删 $ROOT 与 $BIN（防火墙规则按记录撤销）"
  run systemctl disable --now lin-sb lin-sb-sub 2>/dev/null || true
  run rm -f /etc/systemd/system/lin-sb.service /etc/systemd/system/lin-sb-sub.service
  run rm -rf "$ROOT" "$BIN"
  run systemctl daemon-reload 2>/dev/null || true
  log "卸载完成"
  exit 0
fi

# ---------- Argo 隧道（VMess-WS 经 Cloudflare 隧道出站） ----------
if [ "$ARGO" = 1 ]; then
  [ -f "$ROOT/state.env" ] || { echo "先安装再开 Argo" >&2; exit 1; }
  # shellcheck disable=SC1091
  . "$ROOT/state.env"; . "$ROOT/creds.env"
  if [ ! -x /usr/local/bin/cloudflared ]; then
    arch=$(uname -m); case "$arch" in x86_64) arch=amd64;; aarch64) arch=arm64;; esac
    curl -fsSL -o /usr/local/bin/cloudflared \
      "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-$arch"
    chmod +x /usr/local/bin/cloudflared
  fi
  svc_install lin-sb-argo /usr/local/bin/cloudflared tunnel --no-autoupdate --protocol http2 --url http://localhost:2053
  log "Argo 隧道启动中，等隧道域名..."
  ARGO_DOMAIN=""
  for i in $(seq 1 30); do
    ARGO_DOMAIN=$(svc_log lin-sb-argo \
      | grep -oE '[a-z0-9-]+\.trycloudflare\.com' | tail -1)
    [ -n "$ARGO_DOMAIN" ] && break
    sleep 2
  done
  [ -n "$ARGO_DOMAIN" ] || { echo "Argo 域名没拿到，看 journalctl -u lin-sb-argo" >&2; exit 1; }
  echo "ARGO_DOMAIN=$ARGO_DOMAIN" > "$ROOT/argo.env"
  vmess_json="{\"v\":\"2\",\"ps\":\"$FLAG$NAME-VMess-Argo\",\"add\":\"$ARGO_DOMAIN\",\"port\":\"443\",\"id\":\"$UUID\",\"aid\":\"0\",\"scy\":\"auto\",\"net\":\"ws\",\"type\":\"none\",\"host\":\"$ARGO_DOMAIN\",\"path\":\"/ws\",\"tls\":\"tls\",\"sni\":\"$ARGO_DOMAIN\"}"
  grep -v "VMess-Argo" "$ROOT/links.txt" > "$ROOT/links.tmp" 2>/dev/null || true
  # links.txt 无名字段，按 vmess 隧道域名去重: 简单追加前删旧 argo 行
  grep -v "trycloudflare" "$ROOT/links.tmp" > "$ROOT/links.txt" 2>/dev/null || true
  echo "vmess://$(echo -n "$vmess_json" | base64 -w0)" >> "$ROOT/links.txt"
  rm -f "$ROOT/links.tmp"
  log "Argo 节点已生成: $ARGO_DOMAIN:443 (VMess-WS-TLS)"
  log "提醒: 快速隧道域名重启会变，变了重选菜单 9 刷新链接"
  exit 0
fi

# ---------- Argo 固定隧道（named tunnel，自己域名） ----------
if [ "$ARGO_FIXED" = 1 ]; then
  [ -f "$ROOT/state.env" ] || { echo "先安装再开 Argo" >&2; exit 1; }
  [ -n "${ARGO_HOST:-}" ] && [ -n "${ARGO_TOKEN:-}" ] || { echo "缺固定隧道域名或 Token" >&2; exit 2; }
  # shellcheck disable=SC1091
  . "$ROOT/state.env"; . "$ROOT/creds.env"
  if [ ! -x /usr/local/bin/cloudflared ]; then
    arch=$(uname -m); case "$arch" in x86_64) arch=amd64;; aarch64) arch=arm64;; esac
    curl -fsSL -o /usr/local/bin/cloudflared \
      "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-$arch"
    chmod +x /usr/local/bin/cloudflared
  fi
  umask 077
  printf 'ARGO_TOKEN=%s\n' "$ARGO_TOKEN" > "$ROOT/argo-token.env"
  cat > /etc/systemd/system/lin-sb-argo-fixed.service <<EOF
[Unit]
Description=lin-sb Argo fixed tunnel ($NAME)
After=network.target lin-sb.service
[Service]
EnvironmentFile=$ROOT/argo-token.env
ExecStart=/usr/local/bin/cloudflared tunnel --no-autoupdate --protocol http2 run --token \${ARGO_TOKEN}
Restart=on-failure
RestartSec=5
[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  systemctl enable --now lin-sb-argo-fixed
  sleep 5
  svc_active lin-sb-argo-fixed || { echo "固定隧道未起来，看 journalctl -u lin-sb-argo-fixed" >&2; exit 1; }
  echo "ARGO_FIXED_DOMAIN=$ARGO_HOST" > "$ROOT/argo-fixed.env"
  vmess_json="{\"v\":\"2\",\"ps\":\"$FLAG$NAME-VMess-ArgoFixed\",\"add\":\"$ARGO_HOST\",\"port\":\"443\",\"id\":\"$UUID\",\"aid\":\"0\",\"scy\":\"auto\",\"net\":\"ws\",\"type\":\"none\",\"host\":\"$ARGO_HOST\",\"path\":\"/ws\",\"tls\":\"tls\",\"sni\":\"$ARGO_HOST\"}"
  echo "vmess://$(echo -n "$vmess_json" | base64 -w0)" >> "$ROOT/links.txt"
  log "Argo 固定节点已生成: $ARGO_HOST:443 (VMess-WS-TLS，域名永久不变)"
  log "提醒: Cloudflare 隧道里把 $ARGO_HOST 的服务地址设为 http://localhost:2053"
  exit 0
fi

# ---------- 参数校验（缺参数且是终端时交互询问，带例子） ----------
if [ -t 0 ]; then
  if [ -z "$TEMPLATE" ]; then
    echo "模板: 1) standard 非谷歌全套(含VMess+Argo)  2) google 谷歌四件套(无Argo)"
    read -erp "选模板 [1]: " tc; case "$tc" in 2) TEMPLATE=google;; *) TEMPLATE=standard;; esac
  fi
  [ -n "$DOMAIN" ] || read -erp "域名 (例: rb.example.ccwu.cc): " DOMAIN
  if [ -z "$NAME" ]; then
    # 建议名: 按域名前缀映射已知机器，未知则用主机名
    case "${DOMAIN%%.*}" in
      rb) SUGGEST=JP-Aliyun-01;; ha) SUGGEST=HK-Aliyun-01;; hg) SUGGEST=HK-Google-01;;
      sb) SUGGEST=US-Aliyun-01;; g) SUGGEST=US-Google-Exit-01;; g2) SUGGEST=US-Google-Node-02;;
      *) SUGGEST=$(hostname | tr 'a-z' 'A-Z');;
    esac
    read -erp "机器名 [建议: $SUGGEST，直接回车采用]: " NAME
    NAME=${NAME:-$SUGGEST}
  fi
fi
case "$TEMPLATE" in google|standard) ;; *) echo "--template 必须是 google 或 standard" >&2; exit 2;; esac
[ -n "$DOMAIN" ] || { echo "缺 --domain" >&2; exit 2; }
[ -n "$NAME" ] || NAME="$DOMAIN"

# 固定端口模板（2026-12-30 定版）
P_REALITY=${LIN_SB_P_REALITY:-443} P_ANYTLS=8443 P_VMESS=2053 P_HY2=443 P_TUIC=8443 P_SUB=29897
HOP_HY2="20000:20999" HOP_TUIC="21000:21999"   # iptables 区间语法用冒号

case "$(echo "$NAME" | tr 'a-z' 'A-Z')" in JP*|JAPAN*) FLAG="🇯🇵";; HK*|HONGKONG*|HONG-KONG*) FLAG="🇭🇰";; US*|USA*|AMERICA*) FLAG="🇺🇸";; SG*|SINGAPORE*) FLAG="🇸🇬";; DE*|GERMANY*|GERMAN*) FLAG="🇩🇪";; GB*|UK*|LONDON*) FLAG="🇬🇧";; FR*|FRANCE*|PARIS*) FLAG="🇫🇷";; NL*|NETHERLANDS*|AMSTERDAM*) FLAG="🇳🇱";; KR*|KOREA*|SEOUL*) FLAG="🇰🇷";; TW*|TAIWAN*) FLAG="🇹🇼";; AU*|AUSTRALIA*|SYDNEY*) FLAG="🇦🇺";; CA*|CANADA*) FLAG="🇨🇦";; IN*|INDIA*) FLAG="🇮🇳";; *) FLAG="🌍";; esac
log "模板=$TEMPLATE 域名=$DOMAIN 机器=$NAME 版本=$SB_VERSION dry_run=$DRY_RUN"
log "将放行端口: 443/tcp 8443/tcp 2053/tcp 29897/tcp 443/udp 8443/udp $HOP_HY2/udp $HOP_TUIC/udp"

# ---------- 装核心（固定版本 + 校验） ----------
install_core() {
  if [ -x "$BIN" ] && "$BIN" version 2>/dev/null | grep -q "$SB_VERSION"; then
    log "核心已是 $SB_VERSION，跳过下载"; return
  fi
  local arch; arch=$(uname -m); case "$arch" in x86_64) arch=amd64;; aarch64) arch=arm64;; *) echo "不支持架构 $arch" >&2; exit 1;; esac
  if [ -f /etc/alpine-release ] || ldd /bin/sh 2>&1 | grep -qi musl; then arch="$arch-musl"; fi
  local pkg="sing-box-${SB_VERSION}-linux-${arch}"
  local url="https://github.com/SagerNet/sing-box/releases/download/v${SB_VERSION}/${pkg}.tar.gz"
  log "下载 $url"
  if [ "$DRY_RUN" = 1 ]; then echo "DRY-RUN: curl -fsSL $url | tar xz; install $pkg/sing-box $BIN"; return; fi
  local tmp; tmp=$(mktemp -d)
  curl -fsSL "$url" -o "$tmp/sb.tar.gz"
  echo "${SB_SHA256[$arch]}  $tmp/sb.tar.gz" | sha256sum -c - >/dev/null \
    || { echo "SHA256 校验失败，中止" >&2; exit 1; }
  log "SHA256 校验通过"
  tar -xzf "$tmp/sb.tar.gz" -C "$tmp"
  install -m 0755 "$tmp/$pkg/sing-box" "$BIN"
  rm -rf "$tmp"
  log "核心安装完成: $("$BIN" version | head -1)"
}

# ---------- 凭据（幂等: 已有不覆盖，--rotate 才换） ----------
gen_creds() {
  run mkdir -p "$ROOT"
  if [ -f "$ROOT/creds.env" ] && [ "$ROTATE" = 0 ]; then
    log "凭据已存在，保留（--rotate 才轮换）"
  elif [ "$DRY_RUN" = 1 ]; then
    echo "DRY-RUN: 生成 UUID/密码/Reality 密钥对写入 $ROOT/creds.env (600)"
  else
    local kp; kp=$("$BIN" generate reality-keypair)
    umask 077
    cat > "$ROOT/creds.env" <<EOF
UUID=$("$BIN" generate uuid)
HY2_PASS=$(openssl rand -base64 18 | tr -d '/+=')
TUIC_PASS=$(openssl rand -base64 18 | tr -d '/+=')
ANYTLS_PASS=$(openssl rand -base64 18 | tr -d '/+=')
REALITY_PRIV=$(echo "$kp" | awk '/PrivateKey/{print $2}')
REALITY_PUB=$(echo "$kp" | awk '/PublicKey/{print $2}')
SHORT_ID=$(openssl rand -hex 4)
SUB_PATH=$(openssl rand -hex 12)
EOF
    chmod 600 "$ROOT/creds.env"
    log "凭据已生成"
  fi
}

# ---------- 生成配置（备份 -> 生成 -> check -> 失败恢复） ----------
gen_config() {
  if [ "$DRY_RUN" = 1 ]; then echo "DRY-RUN: 生成 $ROOT/config.json 并 sing-box check"; return; fi
  # shellcheck disable=SC1091
  . "$ROOT/creds.env"
  [ -f "$ROOT/config.json" ] && cp "$ROOT/config.json" "$ROOT/config.json.bak"
  local vmess_in="" argo_note=""
  local g_reality="" g_hy2="" g_tuic="" g_anytls="" g_vmess=""
  for gf in "$ROOT"/guest-*.env; do
    [ -f "$gf" ] || continue
    . "$gf"
    g_reality="$g_reality,{\"uuid\":\"$GUEST_UUID\",\"flow\":\"xtls-rprx-vision\"}"
    g_hy2="$g_hy2,{\"password\":\"$GUEST_HY2_PASS\"}"
    g_tuic="$g_tuic,{\"uuid\":\"$GUEST_UUID\",\"password\":\"$GUEST_TUIC_PASS\"}"
    g_anytls="$g_anytls,{\"password\":\"$GUEST_ANYTLS_PASS\"}"
    g_vmess="$g_vmess,{\"uuid\":\"$GUEST_UUID\"}"
  done
  . "$ROOT/creds.env"
  if [ "$TEMPLATE" = standard ]; then
    vmess_in=",{\"type\":\"vmess\",\"tag\":\"vmess-ws\",\"listen\":\"::\",\"listen_port\":$P_VMESS,\"users\":[{\"uuid\":\"$UUID\"}$g_vmess],\"transport\":{\"type\":\"ws\",\"path\":\"/ws\"}}"
    argo_note="standard 模板含 VMess-WS，Argo 隧道单独由 cloudflared 出站接入"
  fi
  local relay_in="" relay_out="" relay_route=""
  for rf in "$ROOT"/relay-*.env; do
    [ -f "$rf" ] || continue
    # shellcheck disable=SC1090
    . "$rf"
    relay_in="$relay_in,{\"type\":\"vless\",\"tag\":\"relay-in-$RELAY_IDX\",\"listen\":\"::\",\"listen_port\":$RELAY_PORT,\"users\":[{\"uuid\":\"$UUID\",\"flow\":\"xtls-rprx-vision\"}],\"tls\":{\"enabled\":true,\"server_name\":\"www.microsoft.com\",\"reality\":{\"enabled\":true,\"handshake\":{\"server\":\"www.microsoft.com\",\"server_port\":443},\"private_key\":\"$REALITY_PRIV\",\"short_id\":[\"$SHORT_ID\"]}}}"
    relay_out="$relay_out,{\"type\":\"vless\",\"tag\":\"relay-out-$RELAY_IDX\",\"server\":\"$EXIT_DOMAIN\",\"server_port\":$EXIT_PORT,\"uuid\":\"$EXIT_UUID\",\"flow\":\"xtls-rprx-vision\",\"tls\":{\"enabled\":true,\"server_name\":\"$EXIT_SNI\",\"utls\":{\"enabled\":true,\"fingerprint\":\"chrome\"},\"reality\":{\"enabled\":true,\"public_key\":\"$EXIT_PUB\",\"short_id\":\"$EXIT_SID\"}}}"
    relay_route="$relay_route{\"inbound\":[\"relay-in-$RELAY_IDX\"],\"outbound\":\"relay-out-$RELAY_IDX\"},"
    log "中转$RELAY_IDX 已启用: 本机:$RELAY_PORT -> $EXIT_DOMAIN:$EXIT_PORT"
  done
  cat > "$ROOT/config.json" <<EOF
{
  "log": {"level": "info", "timestamp": true},
  "dns": {"servers": [{"type": "https", "tag": "doh", "server": "1.1.1.1"}], "final": "doh"},
  "inbounds": [
    {"type": "vless", "tag": "reality", "listen": "::", "listen_port": $P_REALITY,
     "users": [{"uuid": "$UUID", "flow": "xtls-rprx-vision"}$g_reality],
     "tls": {"enabled": true, "server_name": "www.microsoft.com",
             "reality": {"enabled": true, "handshake": {"server": "www.microsoft.com", "server_port": 443},
                         "private_key": "$REALITY_PRIV", "short_id": ["$SHORT_ID"]}}},
    {"type": "hysteria2", "tag": "hy2", "listen": "::", "listen_port": $P_HY2,
     "users": [{"password": "$HY2_PASS"}$g_hy2],
     "tls": {"enabled": true, "server_name": "$DOMAIN",
             "certificate_path": "$ROOT/cert.pem", "key_path": "$ROOT/key.pem"}},
    {"type": "tuic", "tag": "tuic", "listen": "::", "listen_port": $P_TUIC,
     "users": [{"uuid": "$UUID", "password": "$TUIC_PASS"}$g_tuic], "congestion_control": "bbr",
     "tls": {"enabled": true, "server_name": "$DOMAIN", "alpn": ["h3"],
             "certificate_path": "$ROOT/cert.pem", "key_path": "$ROOT/key.pem"}},
    {"type": "anytls", "tag": "anytls", "listen": "::", "listen_port": $P_ANYTLS,
     "users": [{"password": "$ANYTLS_PASS"}$g_anytls],
     "tls": {"enabled": true, "server_name": "$DOMAIN",
             "certificate_path": "$ROOT/cert.pem", "key_path": "$ROOT/key.pem"}}
    $vmess_in
    $relay_in
  ],
  "outbounds": [{"type": "direct", "tag": "direct"} $relay_out],
  "route": {"rules": [$relay_route {"outbound": "direct"}], "final": "direct", "auto_detect_interface": true}
}
EOF
  if ! "$BIN" check -c "$ROOT/config.json"; then
    log "配置校验失败，恢复备份"
    [ -f "$ROOT/config.json.bak" ] && mv "$ROOT/config.json.bak" "$ROOT/config.json"
    exit 1
  fi
  log "配置校验通过。$argo_note"
}

# ---------- 防火墙（只加模板端口，不清规则） ----------
firewall() {
  local rules=(
    "-p tcp --dport $P_REALITY" "-p tcp --dport $P_ANYTLS" "-p tcp --dport $P_VMESS" "-p tcp --dport 8444" "-p tcp --dport 8445"
    "-p tcp --dport $P_SUB" "-p udp --dport $P_HY2" "-p udp --dport $P_TUIC"
    "-p udp --dport $HOP_HY2" "-p udp --dport $HOP_TUIC"
  )
  # 跳跃: DNAT 到监听端口
  for spec in "${rules[@]}"; do
    if [ "$DRY_RUN" = 1 ]; then echo "DRY-RUN: iptables -C INPUT $spec -j ACCEPT || iptables -A INPUT $spec -j ACCEPT"
    else
      # shellcheck disable=SC2086
      iptables -C INPUT $spec -j ACCEPT 2>/dev/null || iptables -A INPUT $spec -j ACCEPT
    fi
  done
  for hop in "$HOP_HY2=$P_HY2" "$HOP_TUIC=$P_TUIC"; do
    local range="${hop%%=*}" target="${hop##*=}"
    if [ "$DRY_RUN" = 1 ]; then echo "DRY-RUN: iptables -t nat -A PREROUTING -p udp --dport $range -j DNAT --to-destination :$target"
    else
      iptables -t nat -C PREROUTING -p udp --dport "$range" -j DNAT --to-destination ":$target" 2>/dev/null \
        || iptables -t nat -A PREROUTING -p udp --dport "$range" -j DNAT --to-destination ":$target"
    fi
  done
  log "防火墙规则已就位（幂等，未动其它规则）"
}

# ---------- systemd + 启动 + 自检 ----------
service() {
  if [ "$DRY_RUN" = 1 ]; then echo "DRY-RUN: 写 lin-sb.service 并 systemctl enable --now"; return; fi
  svc_install lin-sb "$BIN" run -c "$ROOT/config.json"
  sleep 2
  svc_active lin-sb || { echo "服务未起来，最近日志:" >&2; svc_log lin-sb | tail -15 >&2; exit 1; }
  log "服务运行中"
}

# ---------- 输出节点链接 ----------
output_links() {
  if [ "$DRY_RUN" = 1 ]; then echo "DRY-RUN: 输出节点链接到 $ROOT/links.txt"; return; fi
  # shellcheck disable=SC1091
  . "$ROOT/creds.env"
  umask 077
  cat > "$ROOT/links.txt" <<EOF
vless://$UUID@$DOMAIN:$P_REALITY?encryption=none&flow=xtls-rprx-vision&security=reality&sni=www.microsoft.com&fp=chrome&pbk=$REALITY_PUB&sid=$SHORT_ID&type=tcp#$FLAG$NAME-Reality
hysteria2://$HY2_PASS@$DOMAIN:$P_HY2?sni=$DOMAIN&mport=$P_HY2,${HOP_HY2/:/-}#$FLAG$NAME-Hy2
tuic://$UUID:$TUIC_PASS@$DOMAIN:$P_TUIC?sni=$DOMAIN&congestion_control=bbr&alpn=h3#$FLAG$NAME-TUIC
anytls://$ANYTLS_PASS@$DOMAIN:$P_ANYTLS?sni=$DOMAIN#$FLAG$NAME-AnyTLS
EOF
  if [ "$TEMPLATE" = standard ]; then
    local vmess_json="{\"v\":\"2\",\"ps\":\"$FLAG$NAME-VMessWS\",\"add\":\"$DOMAIN\",\"port\":\"$P_VMESS\",\"id\":\"$UUID\",\"aid\":\"0\",\"scy\":\"auto\",\"net\":\"ws\",\"type\":\"none\",\"host\":\"$DOMAIN\",\"path\":\"/ws\",\"tls\":\"\"}"
    echo "vmess://$(echo -n "$vmess_json" | base64 -w0)" >> "$ROOT/links.txt"
  fi
  for rf in "$ROOT"/relay-*.env; do
    [ -f "$rf" ] || continue
    . "$rf"
    echo "vless://$UUID@$DOMAIN:$RELAY_PORT?encryption=none&flow=xtls-rprx-vision&security=reality&sni=www.microsoft.com&fp=chrome&pbk=$REALITY_PUB&sid=$SHORT_ID&type=tcp#🇺🇸US-Relay$RELAY_IDX-via-${DOMAIN%%.*}" >> "$ROOT/links.txt"
  done
  if [ -f "$ROOT/argo.env" ]; then
    . "$ROOT/argo.env"
    vmess_json="{\"v\":\"2\",\"ps\":\"$FLAG$NAME-VMess-Argo\",\"add\":\"$ARGO_DOMAIN\",\"port\":\"443\",\"id\":\"$UUID\",\"aid\":\"0\",\"scy\":\"auto\",\"net\":\"ws\",\"type\":\"none\",\"host\":\"$ARGO_DOMAIN\",\"path\":\"/ws\",\"tls\":\"tls\",\"sni\":\"$ARGO_DOMAIN\"}"
    echo "vmess://$(echo -n "$vmess_json" | base64 -w0)" >> "$ROOT/links.txt"
  fi
  if [ -f "$ROOT/argo-fixed.env" ]; then
    . "$ROOT/argo-fixed.env"
    vmess_json="{\"v\":\"2\",\"ps\":\"$FLAG$NAME-VMess-ArgoFixed\",\"add\":\"$ARGO_FIXED_DOMAIN\",\"port\":\"443\",\"id\":\"$UUID\",\"aid\":\"0\",\"scy\":\"auto\",\"net\":\"ws\",\"type\":\"none\",\"host\":\"$ARGO_FIXED_DOMAIN\",\"path\":\"/ws\",\"tls\":\"tls\",\"sni\":\"$ARGO_FIXED_DOMAIN\"}"
    echo "vmess://$(echo -n "$vmess_json" | base64 -w0)" >> "$ROOT/links.txt"
  fi
  chmod 600 "$ROOT/links.txt"
  log "节点链接已写入 $ROOT/links.txt"
  log "订阅服务端口 $P_SUB（内置服务托管）"
}

# ---------- 内置订阅服务（一键装完输出单机 HTTPS 订阅链接） ----------
gen_sub() {
  if [ "$DRY_RUN" = 1 ]; then echo "DRY-RUN: 生成订阅文件并启动 lin-sb-sub HTTPS :$P_SUB"; return; fi
  # shellcheck disable=SC1091
  . "$ROOT/creds.env"
  local dir="$ROOT/sub/$SUB_PATH"
  mkdir -p "$dir"
  cat > "$dir/clmi.yaml" <<EOF
proxies:
  - {name: "$FLAG$NAME-Reality", type: vless, server: $DOMAIN, port: $P_REALITY, uuid: $UUID, network: tcp, tls: true, udp: true, flow: xtls-rprx-vision, servername: www.microsoft.com, client-fingerprint: chrome, reality-opts: {public-key: $REALITY_PUB, short-id: "$SHORT_ID"}}
  - {name: "$FLAG$NAME-Hy2", type: hysteria2, server: $DOMAIN, port: $P_HY2, ports: ${HOP_HY2/:/-}, password: $HY2_PASS, sni: $DOMAIN}
  - {name: "$FLAG$NAME-TUIC", type: tuic, server: $DOMAIN, port: $P_TUIC, uuid: $UUID, password: $TUIC_PASS, sni: $DOMAIN, alpn: [h3], congestion-controller: bbr}
  - {name: "$FLAG$NAME-AnyTLS", type: anytls, server: $DOMAIN, port: $P_ANYTLS, password: $ANYTLS_PASS, sni: $DOMAIN}
EOF
  if [ "$TEMPLATE" = standard ]; then
    echo "  - {name: \"$FLAG$NAME-VMessWS\", type: vmess, server: $DOMAIN, port: $P_VMESS, uuid: $UUID, alterId: 0, cipher: auto, network: ws, ws-opts: {path: /ws}}" >> "$dir/clmi.yaml"
  fi
  for rf in "$ROOT"/relay-*.env; do
    [ -f "$rf" ] || continue
    . "$rf"
    echo "  - {name: \"🇺🇸US-Relay$RELAY_IDX-via-${DOMAIN%%.*}\", type: vless, server: $DOMAIN, port: $RELAY_PORT, uuid: $UUID, network: tcp, tls: true, udp: true, flow: xtls-rprx-vision, servername: www.microsoft.com, client-fingerprint: chrome, reality-opts: {public-key: $REALITY_PUB, short-id: \"$SHORT_ID\"}}" >> "$dir/clmi.yaml"
  done
  if [ -f "$ROOT/argo.env" ]; then
    . "$ROOT/argo.env"
    echo "  - {name: \"$FLAG$NAME-VMess-Argo\", type: vmess, server: $ARGO_DOMAIN, port: 443, uuid: $UUID, alterId: 0, cipher: auto, network: ws, tls: true, servername: $ARGO_DOMAIN, ws-opts: {path: /ws, headers: {Host: $ARGO_DOMAIN}}}" >> "$dir/clmi.yaml"
  fi
  if [ -f "$ROOT/argo-fixed.env" ]; then
    . "$ROOT/argo-fixed.env"
    echo "  - {name: \"$FLAG$NAME-VMess-ArgoFixed\", type: vmess, server: $ARGO_FIXED_DOMAIN, port: 443, uuid: $UUID, alterId: 0, cipher: auto, network: ws, tls: true, servername: $ARGO_FIXED_DOMAIN, ws-opts: {path: /ws, headers: {Host: $ARGO_FIXED_DOMAIN}}}" >> "$dir/clmi.yaml"
  fi
  grep '://' "$ROOT/links.txt" > "$dir/jhsub.txt" || true
  for gf in "$ROOT"/guest-*.env; do
    [ -f "$gf" ] || continue
    . "$gf"; . "$ROOT/creds.env"
    local gdir="$ROOT/sub/$GUEST_PATH"; mkdir -p "$gdir"
    cat > "$gdir/clmi.yaml" <<GEOF
proxies:
  - {name: "$FLAG$NAME-Reality", type: vless, server: $DOMAIN, port: $P_REALITY, uuid: $GUEST_UUID, network: tcp, tls: true, udp: true, flow: xtls-rprx-vision, servername: www.microsoft.com, client-fingerprint: chrome, reality-opts: {public-key: $REALITY_PUB, short-id: "$SHORT_ID"}}
  - {name: "$FLAG$NAME-Hy2", type: hysteria2, server: $DOMAIN, port: $P_HY2, ports: ${HOP_HY2/:/-}, password: $GUEST_HY2_PASS, sni: $DOMAIN}
  - {name: "$FLAG$NAME-TUIC", type: tuic, server: $DOMAIN, port: $P_TUIC, uuid: $GUEST_UUID, password: $GUEST_TUIC_PASS, sni: $DOMAIN, alpn: [h3], congestion-controller: bbr}
  - {name: "$FLAG$NAME-AnyTLS", type: anytls, server: $DOMAIN, port: $P_ANYTLS, password: $GUEST_ANYTLS_PASS, sni: $DOMAIN}
GEOF
    if [ "$TEMPLATE" = standard ]; then
      echo "  - {name: \"$FLAG$NAME-VMessWS\", type: vmess, server: $DOMAIN, port: $P_VMESS, uuid: $GUEST_UUID, alterId: 0, cipher: auto, network: ws, ws-opts: {path: /ws}}" >> "$gdir/clmi.yaml"
    fi
    cat > "$gdir/jhsub.txt" <<GEOF
vless://$GUEST_UUID@$DOMAIN:$P_REALITY?encryption=none&flow=xtls-rprx-vision&security=reality&sni=www.microsoft.com&fp=chrome&pbk=$REALITY_PUB&sid=$SHORT_ID&type=tcp#$FLAG$NAME-Reality
hysteria2://$GUEST_HY2_PASS@$DOMAIN:$P_HY2?sni=$DOMAIN&mport=$P_HY2,${HOP_HY2/:/-}#$FLAG$NAME-Hy2
tuic://$GUEST_UUID:$GUEST_TUIC_PASS@$DOMAIN:$P_TUIC?sni=$DOMAIN&congestion_control=bbr&alpn=h3#$FLAG$NAME-TUIC
anytls://$GUEST_ANYTLS_PASS@$DOMAIN:$P_ANYTLS?sni=$DOMAIN#$FLAG$NAME-AnyTLS
GEOF
    log "分享 [$GUEST_NAME]: https://$DOMAIN:$P_SUB/$GUEST_PATH/clmi.yaml"
  done
  cat > "$ROOT/sub_server.py" <<'PYEOF'
import http.server, ssl, sys, os
root, port, cert, key = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4]
os.chdir(root)
ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
ctx.load_cert_chain(cert, key)
httpd = http.server.HTTPServer(("0.0.0.0", port), http.server.SimpleHTTPRequestHandler)
httpd.socket = ctx.wrap_socket(httpd.socket, server_side=True)
httpd.serve_forever()
PYEOF
  svc_install lin-sb-sub /usr/bin/python3 "$ROOT/sub_server.py" "$ROOT/sub" "$P_SUB" "$ROOT/cert.pem" "$ROOT/key.pem"
  sleep 1
  svc_active lin-sb-sub || { echo "订阅服务未起来" >&2; exit 1; }
  log "单机订阅链接:"
  log "  Clash/Mihomo: https://$DOMAIN:$P_SUB/$SUB_PATH/clmi.yaml"
  log "  sing-box:     https://$DOMAIN:$P_SUB/$SUB_PATH/jhsub.txt"
}

# ---------- 证书自动处理（通用: 已有证书复用 -> acme签发 -> 自签兜底） ----------
# 正规证书判定: 能解析且 issuer != subject（自签证书不算，允许重跑时自动换正规）
cert_is_real() {
  [ -f "$ROOT/cert.pem" ] && [ -f "$ROOT/key.pem" ] || return 1
  local subj iss
  subj=$(openssl x509 -in "$ROOT/cert.pem" -noout -subject 2>/dev/null) || return 1
  iss=$(openssl x509 -in "$ROOT/cert.pem" -noout -issuer 2>/dev/null) || return 1
  [ "${subj#subject=}" != "${iss#issuer=}" ] || return 1
  # 证书与私钥必须配对
  local cp kp
  cp=$(openssl x509 -in "$ROOT/cert.pem" -noout -pubkey 2>/dev/null) || return 1
  kp=$(openssl pkey -in "$ROOT/key.pem" -pubout 2>/dev/null) || return 1
  [ -n "$cp" ] && [ "$cp" = "$kp" ]
}
# reload 命令: 首次安装时服务还不存在，重启失败不能拖累签发判定；续期时服务在则正常重启
CERT_RELOAD='for s in lin-sb lin-sb-sub; do systemctl restart $s 2>/dev/null || true; done'
gen_cert() {
  run mkdir -p "$ROOT"
  if cert_is_real; then log "证书已就位，复用"; return; fi
  if [ -f "$ROOT/cert.pem" ]; then log "现有证书为自签，尝试换正规证书"; fi
  local cand
  for cand in "$HOME/.acme.sh/${DOMAIN}_ecc" "/root/.acme.sh/${DOMAIN}_ecc" "$HOME/.acme.sh/$DOMAIN"; do
    if [ -f "$cand/fullchain.cer" ] && [ -f "$cand/$DOMAIN.key" ]; then
      run cp "$cand/fullchain.cer" "$ROOT/cert.pem"; run cp "$cand/$DOMAIN.key" "$ROOT/key.pem"
      log "复用已有证书: $cand"; return
    fi
    if [ -f "$cand/cert.crt" ] && [ -f "$cand/private.key" ]; then
      run cp "$cand/cert.crt" "$ROOT/cert.pem"; run cp "$cand/private.key" "$ROOT/key.pem"
      log "复用已有证书: $cand"; return
    fi
  done
  if [ -n "${CF_Token:-}" ] && [ "$DRY_RUN" = 0 ]; then
    log "用 Cloudflare DNS-01 签发证书: $DOMAIN"
    export CF_Token
    CF_Zone_ID=$(curl -s -H "Authorization: Bearer $CF_Token" "https://api.cloudflare.com/client/v4/zones?name=${DOMAIN#*.}" | grep -o '"id":"[^"]*"' | head -1 | cut -d'"' -f4 || true)
    export CF_Zone_ID
    [ -x "$HOME/.acme.sh/acme.sh" ] || curl -fsSL https://get.acme.sh | sh -s email=admin@example.com
    "$HOME/.acme.sh/acme.sh" --issue --dns dns_cf -d "$DOMAIN" --keylength ec-384 \
      && "$HOME/.acme.sh/acme.sh" --install-cert -d "$DOMAIN" --ecc \
           --fullchain-file "$ROOT/cert.pem" --key-file "$ROOT/key.pem" \
           --reloadcmd "$CERT_RELOAD" || true
    # 成败只看证书文件本身，不看 reload 退出码（首次安装服务未建，reload 必然失败）
    if cert_is_real; then log "证书签发完成，自动续期已挂"; return; fi
    log "证书签发失败，降级自签"
  fi
  if [ "$DRY_RUN" = 0 ]; then
    # HTTP-01: 域名已解析到本机且 80 空闲时自动签正规证书，无需 token
    log "尝试 HTTP 验证签发证书: $DOMAIN"
    [ -x "$HOME/.acme.sh/acme.sh" ] || curl -fsSL https://get.acme.sh | sh -s email=admin@example.com
    "$HOME/.acme.sh/acme.sh" --issue --standalone -d "$DOMAIN" --keylength ec-384 \
      && "$HOME/.acme.sh/acme.sh" --install-cert -d "$DOMAIN" --ecc \
           --fullchain-file "$ROOT/cert.pem" --key-file "$ROOT/key.pem" \
           --reloadcmd "$CERT_RELOAD" || true
    # 成败只看证书文件本身，不看 reload 退出码（首次安装服务未建，reload 必然失败）
    if cert_is_real; then log "证书签发完成（HTTP 验证），自动续期已挂"; return; fi
    log "HTTP 签发失败（域名未解析到本机、80 被封或被占）"
    # 80 被封的退路: 贴 CF token 走 DNS-01，不依赖 80 端口
    if [ -z "${CF_Token:-}" ] && [ -t 0 ]; then
      unlock_cf_token "DNS 验证签证书" || read -ersp "贴 Cloudflare API token 走 DNS 验证签证书（80 被封时用，直接回车降级自签）: " CF_Token; echo
    fi
    if [ -n "${CF_Token:-}" ]; then
      export CF_Token
      CF_Zone_ID=$(curl -s -H "Authorization: Bearer $CF_Token" "https://api.cloudflare.com/client/v4/zones?name=${DOMAIN#*.}" | grep -o '"id":"[^"]*"' | head -1 | cut -d'"' -f4 || true)
      export CF_Zone_ID
      log "用 Cloudflare DNS-01 签发证书: $DOMAIN"
      "$HOME/.acme.sh/acme.sh" --issue --dns dns_cf -d "$DOMAIN" --keylength ec-384 \
        && "$HOME/.acme.sh/acme.sh" --install-cert -d "$DOMAIN" --ecc \
             --fullchain-file "$ROOT/cert.pem" --key-file "$ROOT/key.pem" \
             --reloadcmd "$CERT_RELOAD" || true
      if cert_is_real; then log "证书签发完成（DNS 验证），自动续期已挂"; return; fi
      log "DNS 签发也失败，降级自签"
    fi
  fi
  if [ "$DRY_RUN" = 1 ]; then echo "DRY-RUN: 无证书则 HTTP签发/自签兜底"; return; fi
  openssl req -x509 -newkey rsa:2048 -keyout "$ROOT/key.pem" -out "$ROOT/cert.pem" \
    -days 365 -nodes -subj "/CN=$DOMAIN" 2>/dev/null
  log "警告: 自签证书，客户端需 skip-cert-verify；正式机器请给域名+CF_Token 签正规证书"
}

# ---------- root 密钥登录（GCP 等默认 PermitRootLogin no，装完进不去） ----------
ensure_root_ssh() {
  [ "$DRY_RUN" = 1 ] && return
  [ "${LIN_SB_SKIP_SYSTEM:-0}" = 1 ] && return
  [ "$(id -u)" = 0 ] || { log "非 root 运行，跳过 PermitRootLogin 处理"; return; }
  command -v sshd >/dev/null 2>&1 || return
  local cur
  cur=$(sshd -T 2>/dev/null | awk '$1=="permitrootlogin"{print $2}')
  case "$cur" in
    without-password|prohibit-password|forced-commands-only|yes)
      log "root 密钥登录已放行（permitrootlogin $cur）"; return ;;
  esac
  mkdir -p /etc/ssh/sshd_config.d
  printf 'PermitRootLogin prohibit-password\n' > /etc/ssh/sshd_config.d/99-lin-root.conf
  if sshd -t 2>/dev/null; then
    systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || true
    log "已放行 root 密钥登录（PermitRootLogin prohibit-password，原值 ${cur:-未知}）"
  else
    rm -f /etc/ssh/sshd_config.d/99-lin-root.conf
    log "警告: sshd 配置校验失败，已撤销 PermitRootLogin 修改，root 密钥登录未放行"
  fi
}


# ---------- Lin 专属: CF token 加密内置，菜单密码解锁（仓库私有才可放） ----------
CF_TOKEN_ENC="U2FsdGVkX19Zht7Po8T0DsNr9QKytjpZvKuahhmXLBHSB5TD8SC2fkNupAesIUs1lMxQ5Pij4zdO3u/H0YABzX4A59m9TCMyn9HZJes8VjQ="
unlock_cf_token() { # $1=提示语; 成功设 CF_Token
  [ -n "${CF_Token:-}" ] && return 0
  [ -t 0 ] || return 1
  local pw dec
  read -ersp "$1（输专属密码解锁内置令牌，直接回车跳过）: " pw; echo
  [ -n "$pw" ] || return 1
  dec=$(printf %s "$CF_TOKEN_ENC" | openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass pass:"$pw" -base64 -A 2>/dev/null) || { log "密码不对，令牌未解锁"; return 1; }
  case "$dec" in cfut_*) CF_Token="$dec"; log "内置令牌已解锁";; *) log "密码不对，令牌未解锁"; return 1;; esac
}

# ---------- Cloudflare 配合提醒（域名解析是部署前提） ----------
cf_remind() {
  [ "${LIN_SB_QUIET:-0}" = 1 ] && return
  local pub_ip resolved
  pub_ip=$(curl -s4m5 icanhazip.com || echo "未知")
  resolved=$(getent hosts "$DOMAIN" | awk '{print $1}' | head -1)
  echo "=== Cloudflare 检查 ==="
  echo "本机公网 IP: $pub_ip"
  echo "域名 $DOMAIN 当前解析: ${resolved:-无解析}"
  if [ "$resolved" = "$pub_ip" ]; then
    log "解析已指向本机。提醒: 该记录必须是灰云(仅DNS)，不能开橙云代理，否则节点不通"
    return
  fi
  echo "提醒: 域名还没解析到本机，这样装完证书签不下、节点指不到机器。"
  echo "请在 Cloudflare 给 $DOMAIN 建 A 记录 -> $pub_ip，代理状态选灰云(仅DNS)。"
  if [ -t 0 ]; then
    unlock_cf_token "自动建 DNS 记录" || read -ersp "贴 Cloudflare API token 可自动建记录（直接回车跳过，手动建）: " CF_Token; echo
    if [ -n "${CF_Token:-}" ]; then
      local zone="${DOMAIN#*.}" zid
      zid=$(curl -s -H "Authorization: Bearer $CF_Token" "https://api.cloudflare.com/client/v4/zones?name=$zone" \
        | grep -o '"id":"[^"]*"' | head -1 | cut -d'"' -f4)
      if [ -n "$zid" ]; then
        curl -s -X POST -H "Authorization: Bearer $CF_Token" -H "Content-Type: application/json" \
          "https://api.cloudflare.com/client/v4/zones/$zid/dns_records" \
          --data "{\"type\":\"A\",\"name\":\"$DOMAIN\",\"content\":\"$pub_ip\",\"proxied\":false,\"ttl\":120}" \
          | grep -q '"success":true' && log "A 记录已建（灰云），等解析生效" || log "建记录失败，请手动建"
      else log "找不到域名区 $zone，请手动建记录"; fi
    fi
    read -erp "解析建好后回车继续（Ctrl+C 退出）: " _
  fi
}

# sb 快捷命令先装，任何一步失败菜单都在
if [ "$DRY_RUN" = 0 ] && [ -w /usr/local/bin ]; then
  printf '#!/bin/sh\nexec bash %s "$@"\n' "$(readlink -f "$0")" > /usr/local/bin/sb
  chmod +x /usr/local/bin/sb
fi
ensure_root_ssh
cf_remind
mkdir -p "$ROOT" && printf 'DOMAIN=%s\nNAME=%s\nTEMPLATE=%s\n' "$DOMAIN" "$NAME" "$TEMPLATE" > "$ROOT/state.env"
install_core
gen_creds
gen_cert
gen_config
if [ "${LIN_SB_SKIP_SYSTEM:-0}" = 1 ]; then log "跳过防火墙/systemd（测试模式）"
else firewall; service; fi
output_links
if [ "${LIN_SB_SKIP_SYSTEM:-0}" = 1 ]; then log "跳过订阅服务（测试模式）"
else gen_sub; fi
# sb 快捷命令（保持习惯: SSH 进去输 sb 进菜单）
if [ "$DRY_RUN" = 0 ] && [ -w /usr/local/bin ]; then
  printf '#!/bin/sh\nexec bash %s "$@"\n' "$(readlink -f "$0")" > /usr/local/bin/sb
  chmod +x /usr/local/bin/sb
fi
log "完成。外部实测过关卡后才算交付。"
