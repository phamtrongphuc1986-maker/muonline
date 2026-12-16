// Máy chủ nhỏ cho thanhkiem.hialo.vn: đếm đăng ký trước + nạp tiền qua SePay.
// Chỉ nghe ở 127.0.0.1, Caddy chuyển /api/* vào đây.
// Cấu hình trong /etc/thanhkiem.env (NAP_BAT, SEPAY_BANK, SEPAY_ACC, SEPAY_NAME, SEPAY_APIKEY).
const http = require('http');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const PORT = Number(process.env.PORT || 18741);
const DIR = process.env.DATA_DIR || '/var/lib/thanhkiem';
const F_DK = path.join(DIR, 'dangky.json');
const F_NAP = path.join(DIR, 'napthe.json');
const CFG = {
  bat: process.env.NAP_BAT === '1',
  bank: process.env.SEPAY_BANK || '',
  acc: process.env.SEPAY_ACC || '',
  name: process.env.SEPAY_NAME || '',
  key: process.env.SEPAY_APIKEY || '',
};
const napBat = () => CFG.bat && CFG.bank && CFG.acc && CFG.key;
const GOI = [20000, 50000, 100000, 200000, 500000, 1000000];

function load(f) { try { return JSON.parse(fs.readFileSync(f, 'utf8')); } catch { return []; } }
function save(f, list) {
  fs.mkdirSync(DIR, { recursive: true });
  fs.writeFileSync(f + '.tmp', JSON.stringify(list, null, 1));
  fs.renameSync(f + '.tmp', f);
}

let dk = load(F_DK);
let nap = load(F_NAP);
const recent = new Map();

function send(res, code, obj) {
  res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
  res.end(JSON.stringify(obj));
}
function readBody(req, max, cb) {
  let body = '';
  req.on('data', c => { body += c; if (body.length > max) req.destroy(); });
  req.on('end', () => { let j = {}; try { j = JSON.parse(body); } catch {} cb(j); });
}
function tooFast(req, ms) {
  const ip = req.headers['x-forwarded-for'] || req.socket.remoteAddress || '';
  const now = Date.now(), last = recent.get(ip) || 0;
  recent.set(ip, now);
  return now - last < ms;
}
function newCode() {
  const A = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  let s; do { s = 'TK' + Array.from(crypto.randomBytes(6), b => A[b % A.length]).join(''); } while (nap.some(o => o.ma === s));
  return s;
}
function safeEq(a, b) {
  const x = Buffer.from(a), y = Buffer.from(b);
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}

http.createServer((req, res) => {
  const url = new URL(req.url, 'http://x');

  // ----- Đăng ký trước -----
  if (req.method === 'GET' && url.pathname === '/api/count') return send(res, 200, { count: dk.length });
  if (req.method === 'POST' && url.pathname === '/api/dangky') {
    if (tooFast(req, 5000)) return send(res, 429, { error: 'Thao tác quá nhanh, thử lại sau vài giây.' });
    return readBody(req, 1000, j => {
      const phone = String(j.phone || '').replace(/\D/g, '');
      if (!/^0\d{9}$/.test(phone)) return send(res, 400, { error: 'Số điện thoại không hợp lệ.' });
      const existed = dk.some(x => x.phone === phone);
      if (!existed) { dk.push({ phone, at: new Date().toISOString() }); save(F_DK, dk); }
      send(res, 200, { count: dk.length, existed });
    });
  }

  // ----- Nạp tiền -----
  if (req.method === 'GET' && url.pathname === '/api/nap/cauhinh') return send(res, 200, { bat: !!napBat() });

  if (req.method === 'POST' && url.pathname === '/api/nap/tao') {
    if (!napBat()) return send(res, 403, { error: 'Cổng nạp chưa mở.' });
    if (tooFast(req, 3000)) return send(res, 429, { error: 'Thao tác quá nhanh, thử lại sau vài giây.' });
    return readBody(req, 1000, j => {
      const user = String(j.user || '').trim(), amount = Number(j.amount);
      if (!/^[A-Za-z0-9_]{3,30}$/.test(user)) return send(res, 400, { error: 'Tên tài khoản không hợp lệ.' });
      if (!GOI.includes(amount)) return send(res, 400, { error: 'Mệnh giá không hợp lệ.' });
      const ma = newCode();
      nap.push({ ma, user, amount, status: 'cho', at: new Date().toISOString() });
      save(F_NAP, nap);
      const qr = 'https://qr.sepay.vn/img?' + new URLSearchParams({ acc: CFG.acc, bank: CFG.bank, amount: String(amount), des: ma });
      send(res, 200, { ma, amount, qr, bank: CFG.bank, acc: CFG.acc, name: CFG.name });
    });
  }

  if (req.method === 'GET' && url.pathname === '/api/nap/trangthai') {
    const o = nap.find(x => x.ma === url.searchParams.get('ma'));
    return o ? send(res, 200, { status: o.status, paid: o.paid || 0 }) : send(res, 404, { error: 'Không có mã này.' });
  }

  // Webhook SePay gọi về khi có tiền vào tài khoản
  if (req.method === 'POST' && url.pathname === '/api/sepay/webhook') {
    const auth = String(req.headers.authorization || '');
    if (!CFG.key || !safeEq(auth, 'Apikey ' + CFG.key)) return send(res, 401, { success: false });
    return readBody(req, 20000, t => {
      if (t.transferType !== 'in') return send(res, 200, { success: true });
      const text = String((t.content || '') + ' ' + (t.code || '') + ' ' + (t.description || '')).toUpperCase();
      const m = text.match(/TK[A-Z0-9]{6}/g) || [];
      const o = nap.find(x => m.includes(x.ma) && x.status === 'cho');
      if (o && !nap.some(x => x.sepayId === t.id)) {
        o.paid = Number(t.transferAmount) || 0;
        o.status = o.paid >= o.amount ? 'da_nhan' : 'thieu_tien';
        o.sepayId = t.id;
        o.paidAt = new Date().toISOString();
        o.kimcuong = Math.floor(o.paid / 100);
        save(F_NAP, nap);
        console.log('NAP', o.ma, o.user, o.paid, o.status);
      }
      send(res, 200, { success: true });
    });
  }

  send(res, 404, { error: 'Không tìm thấy.' });
}).listen(PORT, '127.0.0.1', () => console.log('thanhkiem api on 127.0.0.1:' + PORT + (napBat() ? ' (nap BAT)' : ' (nap TAT)')));
