// 開発用の小さな静的サーバー(web/ を配信)。wasm の MIME を正しく返す。FiveM の NUI の代わりに、普通のブラウザで試すためのもの。
const http = require('http'), fs = require('fs'), path = require('path');
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.css': 'text/css', '.wasm': 'application/wasm', '.txt': 'text/plain; charset=utf-8', '.json': 'application/json' };

exports.serve = function (root, port = 0) {
  if (process.env.WEBROOT) { root = require('path').resolve(process.env.WEBROOT); }       // 別の web フォルダ(改造した TIC-80 の試験など)で試すとき
  const server = http.createServer((req, res) => {
    let p = decodeURIComponent(new URL(req.url, 'http://x').pathname);
    if (p.endsWith('/')) p += 'index.html';
    const file = path.join(root, path.normalize(p));
    if (!file.startsWith(root)) { res.writeHead(403); return res.end(); }
    fs.readFile(file, (err, data) => {
      if (err) { res.writeHead(404); return res.end('not found'); }
      res.writeHead(200, { 'Content-Type': MIME[path.extname(file)] || 'application/octet-stream' });
      res.end(data);
    });
  });
  return new Promise(r => server.listen(port, '127.0.0.1', () => r({ server, port: server.address().port })));
};
