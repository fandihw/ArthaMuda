import { readFileSync, writeFileSync, existsSync, renameSync } from 'node:fs';
import { join } from 'node:path';
import { randomBytes } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import assert from 'node:assert/strict';

const dir = join(process.env.LOCALAPPDATA,'ArthaMuda','seaweedfs');
const file = join(dir,'s3.json');
const store = JSON.parse(readFileSync(file));
const profilesFile = join(dir,'gateway-private.json');
const profiles = existsSync(profilesFile) ? JSON.parse(readFileSync(profilesFile)) : {};
const markerProfile = JSON.parse(readFileSync(join(dir,'markers.json')));
const retired = [];
for (const bucket of markerProfile.buckets) {
  const name = bucket + '-gateway';
  profiles[bucket] ??= {accessKey:randomBytes(16).toString('hex'),secretKey:randomBytes(32).toString('hex'),token:randomBytes(32).toString('hex')};
  const {accessKey,secretKey,token} = profiles[bucket];
  const old = store.identities.find(i=>i.name===bucket+'-writer');
  if(old) retired.push({bucket,...old.credentials[0]});
  store.identities = store.identities.filter(i=>i.name!==bucket+'-writer' && i.name!==name);
  store.identities.push({name,credentials:[{accessKey,secretKey}],actions:['Write:'+bucket,'Read:'+bucket]});
  writeFileSync(join(dir,bucket+'-writer.json'), JSON.stringify({endpoint:'http://127.0.0.1:8334',bucket,token}));
}
writeFileSync(profilesFile,JSON.stringify(profiles));
writeFileSync(file+'.pending',JSON.stringify(store));
renameSync(file+'.pending',file);
execFileSync('docker',['compose','-f','infra/seaweedfs/compose.yaml','up','-d','--force-recreate'],{stdio:'inherit'});
for (const profile of retired) {
  // Check authorization without touching an operational marker.
  const url='http://127.0.0.1:8333/'+profile.bucket+'/00000000-0000-0000-0000-000000000000';
  const status=execFileSync('curl.exe',['-s','--retry','20','--retry-all-errors','--retry-delay','1','--max-time','5','--noproxy','*','--config','-','--aws-sigv4','aws:amz:us-east-1:s3','-o','NUL','-w','%{http_code}',url],{encoding:'utf8',input:'user = "'+profile.accessKey+':'+profile.secretKey+'"\n'});
  assert.equal(status,'403');
  console.log('PASS retired S3 credential',profile.bucket,status);
}
