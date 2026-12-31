// Google girişi testi için yerel sahte sunucu: node tests/sahte_google.cjs
const http = require('http'), { createHash } = require('crypto');
let challenge = '', son = '{}';
http.createServer((q, r) => {
  const u = new URL(q.url, 'http://x'), parca = [];
  q.on('data', d => parca.push(d)).on('end', () => {
    const g = Buffer.concat(parca).toString(), json = o => { r.writeHead(200, { 'Content-Type': 'application/json' }); r.end(typeof o === 'string' ? o : JSON.stringify(o)); };
    if (u.pathname === '/auth') { challenge = u.searchParams.get('code_challenge'); r.writeHead(302, { Location: `${u.searchParams.get('redirect_uri')}/?state=${u.searchParams.get('state')}&code=kod%2F1` }); return r.end(); }
    if (u.pathname === '/token') { const p = new URLSearchParams(g), ok = p.get('code') === 'kod/1' && createHash('sha256').update(p.get('code_verifier')).digest('base64url') === challenge; return ok ? json({ access_token: 'T' }) : (r.writeHead(400), r.end('{}')); }
    if (u.pathname === '/son') return json(son);
    if (q.headers.authorization !== 'Bearer T') { r.writeHead(401); return r.end('{}'); }
    if (u.pathname === '/oauth2/v3/userinfo') return json({ sub: '1', given_name: 'Deneme' });
    if (u.pathname === '/drive/v3/files') return json({ files: [{ id: 'F' }] });
    if (u.pathname === '/drive/v3/files/F') return json({ name: 'Bulut', xp: 900, money: 5, achievements: { a: 2, b: 7 }, scores: [] });
    if (u.pathname === '/upload/drive/v3/files/F' && q.method === 'PATCH') { son = g.split('\r\n\r\n')[2].split('\r\n--')[0]; return json({ id: 'F' }); }
    r.writeHead(404); r.end('{}');
  });
}).listen(9124, '127.0.0.1');
