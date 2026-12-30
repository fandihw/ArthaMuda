import http from 'node:http';
import { readFileSync } from 'node:fs';
import { createHash, createHmac, timingSafeEqual } from 'node:crypto';

const profiles = JSON.parse(readFileSync('/run/secrets/gateway.json'));
const host = 'seaweedfs:8333';
const digest = data => createHash('sha256').update(data).digest('hex');
const mac = (key, text) => createHmac('sha256', key).update(text).digest();
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

// Sign a new request. No client headers, query strings or S3 operations pass through.
function sign(profile, method, path, body) {
  const stamp = new Date().toISOString().replace(/[:-]|\.\d{3}/g, '');
  const date = stamp.slice(0, 8);
  const scope = date + '/us-east-1/s3/aws4_request';
  const hash = digest(body);
  const headers = { host, 'x-amz-content-sha256': hash, 'x-amz-date': stamp };
  if (method === 'PUT') headers['if-none-match'] = '*';
  const names = Object.keys(headers).sort();
  const signed = names.join(';');
  const canonical = [method, path, '', names.map(n => n + ':' + headers[n] + '\n').join(''), signed, hash].join('\n');
  const key = [date, 'us-east-1', 's3', 'aws4_request'].reduce(mac, 'AWS4' + profile.secretKey);
  const signature = mac(key, ['AWS4-HMAC-SHA256', stamp, scope, digest(canonical)].join('\n')).toString('hex');
  headers.authorization = 'AWS4-HMAC-SHA256 Credential=' + profile.accessKey + '/' + scope + ', SignedHeaders=' + signed + ', Signature=' + signature;
  return headers;
}

http.createServer(async (req, res) => {
  const finish = (status, body) => {res.writeHead(status, {'Cache-Control':'no-store'}); res.end(body);};
  const [, bucket, id, ...extra] = req.url.split('/');
  const profile = Object.hasOwn(profiles, bucket) && profiles[bucket];
  const auth = Buffer.from(req.headers.authorization ?? '');
  const wanted = Buffer.from('Bearer ' + (profile?.token ?? ''));
  if (!profile || auth.length !== wanted.length || !timingSafeEqual(auth, wanted)) return finish(403);
  if (extra.length || !uuid.test(id ?? '') || !['GET','PUT'].includes(req.method)) return finish(403);
  try {
    const chunks = [];
    let size = 0;
    for await (const chunk of req) {
      size += chunk.length;
      if (size > 4096) return finish(413);
      chunks.push(chunk);
    }
    const body = Buffer.concat(chunks);
    if (req.method === 'PUT' && !size) return finish(400);
    const upstream = await fetch('http://' + host + req.url, {
      method: req.method, headers: sign(profile, req.method, req.url, body),
      body: req.method === 'PUT' ? body : undefined, redirect:'error', signal:AbortSignal.timeout(90000)
    });
    finish(upstream.status, Buffer.from(await upstream.arrayBuffer()));
  } catch (error) { console.error('storage request failed', error.name, error.cause?.code ?? ''); finish(503); }
}).listen(8334, '0.0.0.0');
