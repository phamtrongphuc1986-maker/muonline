#!/usr/bin/env bash
# Cài trang thanhkiem.hialo.vn lên VPS (Caddy + máy chủ đếm đăng ký trước).
set -euo pipefail
BASE="https://raw.githubusercontent.com/phamtrongphuc1986-maker/muonline/web-thanhkiem"
DOMAIN="thanhkiem.hialo.vn"
PORT=18741
CADDY=/etc/caddy/Caddyfile

NODE="$(command -v node || true)"
[ -n "$NODE" ] || { echo "LOI: chua co node tren VPS"; exit 1; }
if ss -tlnp | grep -q ":$PORT "; then echo "LOI: cong $PORT dang bi dung"; exit 1; fi

mkdir -p /var/www/thanhkiem /opt/thanhkiem /var/lib/thanhkiem
curl -fsSL "$BASE/index.html" -o /var/www/thanhkiem/index.html
curl -fsSL "$BASE/server.js"  -o /opt/thanhkiem/server.js

cat > /etc/systemd/system/thanhkiem.service <<EOF
[Unit]
Description=Thanh Kiem Dai Luc - dang ky truoc
After=network.target

[Service]
ExecStart=$NODE /opt/thanhkiem/server.js
Environment=PORT=$PORT
Environment=DATA_FILE=/var/lib/thanhkiem/dangky.json
Restart=always

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now thanhkiem
systemctl restart thanhkiem

if ! grep -q "^$DOMAIN" "$CADDY"; then
  cp "$CADDY" "$CADDY.bak-thanhkiem"
  cat >> "$CADDY" <<EOF

$DOMAIN {
    encode gzip
    handle /api/* {
        reverse_proxy 127.0.0.1:$PORT
    }
    handle {
        root * /var/www/thanhkiem
        file_server
    }
}
EOF
  if ! caddy validate --config "$CADDY" >/dev/null 2>&1; then
    cp "$CADDY.bak-thanhkiem" "$CADDY"
    echo "LOI: cau hinh Caddy sai, da khoi phuc file cu"; exit 1
  fi
fi
systemctl reload caddy

sleep 1
curl -fsS "http://127.0.0.1:$PORT/api/count" && echo
echo "CAI XONG: https://$DOMAIN"
