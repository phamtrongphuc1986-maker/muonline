// Máy chủ nhỏ đếm và lưu số điện thoại đăng ký trước cho trang Thánh Kiếm Đại Lục.
// Chỉ nghe ở 127.0.0.1, Caddy chuyển /api/* vào đây.
const http = require('http');
const fs = require('fs');
const path = require('path');

const PORT = Number(process.env.PORT || 18741);
const DATA = process.env.DATA_FILE || '/var/lib/thanhkiem/dangky.json';

function load() {
  try { return JSON.parse(fs.readFileSync(DATA, 'utf8')); } catch { return []; }
}
function save(list) {
  fs.mkdirSync(path.dirname(DATA), { recursive: true });
  const tmp = DATA + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(list, null, 1));
  fs.renameSync(tmp, DATA);
}

let list = load();
const recent = new Map(); // chống spam đơn giản theo IP

function send(res, code, obj) {
  res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
  res.end(JSON.stringify(obj));
}

http.createServer((req, res) => {
  if (req.method === 'GET' && req.url === '/api/count') return send(res, 200, { count: list.length });

  if (req.method === 'POST' && req.url === '/api/dangky') {
    const ip = req.headers['x-forwarded-for'] || req.socket.remoteAddress || '';
    const now = Date.now();
    if (now - (recent.get(ip) || 0) < 5000) return send(res, 429, { error: 'Thao tác quá nhanh, thử lại sau vài giây.' });
    recent.set(ip, now);

    let body = '';
    req.on('data', c => { body += c; if (body.length > 1000) req.destroy(); });
    req.on('end', () => {
      let phone = '';
      try { phone = String(JSON.parse(body).phone || '').replace(/\D/g, ''); } catch {}
      if (!/^0\d{9}$/.test(phone)) return send(res, 400, { error: 'Số điện thoại không hợp lệ.' });
      const existed = list.some(x => x.phone === phone);
      if (!existed) { list.push({ phone, at: new Date().toISOString() }); save(list); }
      send(res, 200, { count: list.length, existed });
    });
    return;
  }
  send(res, 404, { error: 'Không tìm thấy.' });
}).listen(PORT, '127.0.0.1', () => console.log('thanhkiem api on 127.0.0.1:' + PORT));
