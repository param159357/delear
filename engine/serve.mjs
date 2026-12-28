// Local server for checking the viewer in a desktop browser. Not part of the app.
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { join, normalize } from 'node:path';

const root = normalize(join(import.meta.dirname, '..'));
createServer(async (req, res) => {
  const path = normalize(join(root, decodeURIComponent(new URL(req.url, 'http://x').pathname)));
  try {
    if (!path.startsWith(root)) throw 0;
    let body = await readFile(path);
    if (path.endsWith('index.html')) body = body.toString().replace('connect-src', "connect-src 'self'");
    res.setHeader('content-type', path.endsWith('.html') ? 'text/html' : path.endsWith('.js') ? 'text/javascript' : 'application/json').end(body);
  } catch {
    res.writeHead(404).end();
  }
}).listen(5178, '127.0.0.1');
