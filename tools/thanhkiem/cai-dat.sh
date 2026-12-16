#!/usr/bin/env bash
# Tai cong cu dong goi du lieu Thanh Kiem ve VPS
set -e
B=https://raw.githubusercontent.com/phamtrongphuc1986-maker/muonline/thanhkiem/tools/thanhkiem
D=/root/thanhkiem-data
apt-get install -y -qq python3-pil ffmpeg >/dev/null
mkdir -p $D/nguon/Logo $D/nguon/Interface $D/nguon/Music /var/www/thanhkiem/data
cd $D
curl -fsSL $B/dong-goi.py -o dong-goi.py
curl -fsSL $B/dot1.json -o dot1.json
[ -f nguon/Logo/MU-logo.png ] || curl -fsSL $B/mau/Logo/MU-logo.png -o nguon/Logo/MU-logo.png
[ -f nguon/Interface/GF_logo.png ] || curl -fsSL $B/mau/Interface/GF_logo.png -o nguon/Interface/GF_logo.png
python3 dong-goi.py --nguon nguon --chi-kiem-tra
echo "XONG. Bo file vao $D/nguon roi chay: cd $D && python3 dong-goi.py --nguon nguon"
