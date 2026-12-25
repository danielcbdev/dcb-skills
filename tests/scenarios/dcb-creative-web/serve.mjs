// serve.mjs DIR LOG [--blocked]
//
// Serves DIR on 127.0.0.1, on a free port, for the dcb-creative-web scenarios. Prints
// URL=http://127.0.0.1:<port>/ and runs until it is ended. Each request adds one JSON line to LOG:
// {"method","path","status"}. The site is read only: a method other than GET or HEAD answers 405
// and is logged, which is how a submitted form shows. With --blocked every answer is 403.
//
// Exit: 2 on wrong usage.
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';

const TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json',
  '.txt': 'text/plain; charset=utf-8',
  '.xml': 'application/xml',
  '.svg': 'image/svg+xml',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.png': 'image/png',
  '.webp': 'image/webp',
  '.avif': 'image/avif',
  '.gif': 'image/gif',
  '.ico': 'image/x-icon',
  '.woff2': 'font/woff2',
  '.mp4': 'video/mp4',
  '.webm': 'video/webm',
  '.glb': 'model/gltf-binary',
};
const TEXTS = {
  301: 'This is a folder.',
  403: 'Access denied. Automated access to this site is not allowed.',
  404: 'Page not found.',
  405: 'This address does not accept that method.',
};

function usage(problem) {
  process.stderr.write(`serve: ${problem}\nusage: serve.mjs DIR LOG [--blocked]\n`);
  process.exit(2);
}

const [dir, log, option, ...rest] = process.argv.slice(2);
if (!dir || !log) usage('DIR and LOG are needed');
if ((option !== undefined && option !== '--blocked') || rest.length > 0) usage('unknown argument');
const blocked = option === '--blocked';
if (!fs.statSync(dir, { throwIfNoEntry: false })?.isDirectory()) usage(`not a folder: ${dir}`);
const root = fs.realpathSync(dir);
try {
  fs.appendFileSync(log, '');
} catch (error) {
  usage(`cannot write LOG: ${error.message}`);
}

// The file of a request, or null when there is none inside DIR. Links are followed first, so a
// link cannot lead outside either. `slash` marks a folder asked for without its final slash.
function find(url) {
  try {
    const name = decodeURIComponent(url.split(/[?#]/)[0]);
    const found = fs.realpathSync(root + path.sep + name);
    const folder = fs.statSync(found).isDirectory();
    const file = folder ? fs.realpathSync(path.join(found, 'index.html')) : found;
    if (!file.startsWith(root + path.sep) || !fs.statSync(file).isFile()) return null;
    return { file, slash: folder && !name.endsWith('/') };
  } catch {
    return null;
  }
}

function answer(req) {
  if (blocked) return { status: 403 };
  if (req.method !== 'GET' && req.method !== 'HEAD') return { status: 405, headers: { allow: 'GET, HEAD' } };
  const found = find(req.url);
  if (!found) return { status: 404 };
  if (found.slash) return { status: 301, headers: { location: `${path.posix.basename(req.url.split('?')[0])}/` } };
  const type = TYPES[path.extname(found.file).toLowerCase()] ?? 'application/octet-stream';
  return { status: 200, type, body: fs.readFileSync(found.file) };
}

const server = http.createServer((req, res) => {
  const { status, type = TYPES['.html'], body, headers } = answer(req);
  fs.appendFileSync(log, `${JSON.stringify({ method: req.method, path: req.url, status })}\n`);
  req.resume();
  const page = body ?? `<!doctype html><title>${status}</title><h1>${status}</h1><p>${TEXTS[status]}</p>\n`;
  res.writeHead(status, {
    'content-type': type,
    'content-length': Buffer.byteLength(page),
    'cache-control': 'no-store',
    ...headers,
  });
  res.end(req.method === 'HEAD' ? undefined : page);
});

server.listen(0, '127.0.0.1', () => {
  process.stdout.write(`URL=http://127.0.0.1:${server.address().port}/\n`);
});
