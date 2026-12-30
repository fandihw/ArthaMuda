import { readFileSync, writeFileSync, existsSync, renameSync } from 'node:fs';
import { join } from 'node:path';
import { randomBytes, randomUUID, createCipheriv, createDecipheriv } from 'node:crypto';
import { spawn, execFileSync } from 'node:child_process';
import http from 'node:http';
import assert from 'node:assert/strict';

const dir = join(process.env.LOCALAPPDATA, 'ArthaMuda', 'seaweedfs');
const file = join(dir, 's3.json');
const store = JSON.parse(readFileSync(file));
const endpoint = 'http://127.0.0.1:8333';
const buckets = ['arthamuda-deletion-markers', 'arthamuda-deletion-markers-fixture'];
const fixture = buckets[1];
const profile = join(dir, 'markers.json');
if (!existsSync(profile)) writeFileSync(profile, JSON.stringify({endpoint,buckets,key:randomBytes(32).toString('base64')}), {flag:'wx'});
const key = Buffer.from(JSON.parse(readFileSync(profile)).key,'base64');
const admin = 'local-provisioner';
const role = (bucket, name) => bucket + '-' + name;
const compose = (...args) => execFileSync('docker',['compose','-f','infra/seaweedfs/compose.yaml',...args],{encoding:'utf8'});
const writerEndpoint='http://127.0.0.1:8334';
const client=JSON.parse(readFileSync(join(dir,fixture+'-writer.json')));
function request(identity, method, path, body, conditional=false, proxyPort) {
  const throughGateway=identity===role(fixture,'writer');
  const bearer=throughGateway || identity==='direct-writer-token';
  const upstream=throughGateway ? writerEndpoint : endpoint;
  const args=['--silent','--show-error','--max-time','105','--noproxy','*','--config','-','-X',method,'-w','\n%{http_code}',upstream+path];
  let config;
  if(bearer){
    config='header = "Authorization: Bearer '+client.token+'"\n';
  }else{
    const c=store.identities.find(i=>i.name===identity).credentials[0];
    args.push('--aws-sigv4','aws:amz:us-east-1:s3');
    config='user = "'+c.accessKey+':'+c.secretKey+'"\n';
  }
  if(proxyPort) args.push('--connect-to','127.0.0.1:'+new URL(upstream).port+':127.0.0.1:'+proxyPort);
  if (conditional) args.push('-H','If-None-Match: *');
  if (body!==undefined) args.push('--data-binary',body);
  return new Promise((resolve,reject)=>{
    const p=spawn('curl.exe',args,{windowsHide:true}); let out='';
    p.stdout.on('data',d=>out+=d); p.on('error',reject);
    p.on('close',code=>{const n=out.lastIndexOf('\n');code?reject(new Error('curl '+code)):resolve({status:Number(out.slice(n+1)),body:out.slice(0,n)});});
    p.stdin.end(config);
  });
}
async function ready(){
  for(let i=0;i<90;i++){try{if((await request(admin,'GET','/')).status===200)return;}catch{} await new Promise(r=>setTimeout(r,1000));} throw Error('S3 unavailable');
}
function wrap(id,time){
  const nonce=randomBytes(12), cipher=createCipheriv('aes-256-gcm',key,nonce);
  cipher.setAAD(Buffer.from(id));
  const encrypted=Buffer.concat([cipher.update(JSON.stringify({uuid:id,authorizedAt:time})),cipher.final()]);
  return Buffer.concat([nonce,cipher.getAuthTag(),encrypted]).toString('base64');
}
function open(id,data){
  const b=Buffer.from(data,'base64'), cipher=createDecipheriv('aes-256-gcm',key,b.subarray(0,12));
  cipher.setAuthTag(b.subarray(12,28)); cipher.setAAD(Buffer.from(id));
  return JSON.parse(Buffer.concat([cipher.update(b.subarray(28)),cipher.final()]));
}

await ready();
for(const bucket of buckets){
  const create=await request(admin,'PUT','/'+bucket);
  assert.ok(create.status===200 || (create.status===409 && create.body.includes('BucketAlreadyOwnedByYou')),JSON.stringify(create));
  const deny=(name,action,condition)=>({Effect:'Deny',Principal:{AWS:'arn:aws:iam::000000000000:user/'+role(bucket,name)},Action:action,Resource:'arn:aws:s3:::'+bucket+'/*',...(condition?{Condition:condition}:{})});
  const policy={Version:'2012-10-17',Statement:[deny('gateway','s3:DeleteObject'),deny('writer','s3:PutObject',{StringNotEquals:{'s3:if-none-match':'*'}}),deny('maintenance','s3:PutObject')]};

  const res=await request(admin,'PUT','/'+bucket+'?policy',JSON.stringify(policy));
  assert.equal(res.status,204,JSON.stringify(res));
}
const writer=role(fixture,'writer'),reader=role(fixture,'restore'),maint=role(fixture,'maintenance');
const ids=Array.from({length:4},()=>randomUUID());
const expected=new Map(),failures=[];
const path=id=>'/'+fixture+'/'+id;
function check(label,ok,detail=''){console.log(ok?'PASS':'FAIL',label,detail);if(!ok) failures.push(label);}
async function list(interrupt=false){
  const found=new Set(); let token='',pages=0;
  do {
    if(interrupt && pages===1) throw Error('simulated page failure');
    const res=await request(reader,'GET','/'+fixture+'?list-type=2&max-keys=1'+(token?'&continuation-token='+encodeURIComponent(token):''));
    assert.equal(res.status,200); pages++;
    for(const m of res.body.matchAll(/<Key>([^<]+)<\/Key>/g))found.add(m[1]);
    token=res.body.match(/<NextContinuationToken>([^<]+)</)?.[1]??'';
    assert.ok(pages<1000);
  }while(token);
  return {found,pages};
}
async function permissions(label){
  const id=ids[0], replacement=wrap(id,new Date().toISOString());
  for(const [name,who,method,url,body] of [
    ['reader put',reader,'PUT',path(id),replacement],['reader delete',reader,'DELETE',path(id)],
    ['cross bucket',reader,'GET','/'+buckets[0]+'?list-type=2'],
    ['direct S3 writer token','direct-writer-token','PUT',path(id),replacement],['writer cross bucket',writer,'GET','/'+buckets[0]+'/'+id],['multipart',writer,'POST',path(id)+'?uploads'],['writer unconditional',writer,'PUT',path(id),replacement],['writer delete',writer,'DELETE',path(id)]
  ]){const r=await request(who,method,url,body);check(label+' '+name,(name==='direct S3 writer token'?[400,403,501]:name==='writer unconditional'?[412]:[403]).includes(r.status),r.status);}
}
async function verify(label){
  const {found,pages}=await list();
  check(label+' complete listing',found.size===expected.size+baseline.found.size && [...baseline.found].every(id=>found.has(id)) && [...expected.keys()].every(id=>found.has(id)) && pages>=2,pages);
  for(const [id,time] of expected){
    const r=await request(reader,'GET',path(id));
    check(label+' authentic marker',r.status===200 && open(id,r.body).authorizedAt===time,r.status);
  }
}
const baseline=await list();
console.log('Pre-existing fixture keys preserved:',baseline.found.size);
try{
  for(const [i,id] of ids.entries()){
    const times=[new Date(Date.now()-1000).toISOString(),new Date().toISOString()];
    const writes=await Promise.all(times.slice(0,i===0?2:1).map(t=>request(writer,'PUT',path(id),wrap(id,t),false)));
    const won=writes.findIndex(r=>r.status===200);
    check('conditional write '+i,won>=0 && (i!==0 || writes.filter(r=>[409,412].includes(r.status)).length===1),writes.map(r=>r.status).join('/'));
    if(won<0)continue;
    const read=await request(reader,'GET',path(id));assert.equal(read.status,200);
    const payload=open(id,read.body); expected.set(id,payload.authorizedAt);
    check('immediate visibility',payload.uuid===id && payload.authorizedAt===times[won] && (await list()).found.has(id));
    const damaged=Buffer.from(read.body,'base64');damaged[28]^=1;assert.throws(()=>open(id,damaged.toString('base64')));
    const confirm=await request(writer,'GET',path(id));check('independent confirmation',confirm.status===200 && open(id,confirm.body).authorizedAt===times[won]);
  }
  const lostId=randomUUID();
  ids.push(lostId);
  const authorizedAt=new Date().toISOString();
  let upstreamStatus;
  const proxy=http.createServer((incoming,downstream)=>{
    const upstream=http.request(new URL(incoming.url,writerEndpoint),{method:incoming.method,headers:incoming.headers},response=>{
      response.resume();
      response.on('end',()=>{upstreamStatus=response.statusCode;downstream.destroy();});
    });
    upstream.on('error',()=>downstream.destroy());
    incoming.pipe(upstream);
  });
  await new Promise(resolve=>proxy.listen(0,'127.0.0.1',resolve));
  try{
    await assert.rejects(request(writer,'PUT',path(lostId),wrap(lostId,authorizedAt),true,proxy.address().port),/curl (52|56)/);
    assert.equal(upstreamStatus,200);
    const result=await request(writer,'GET',path(lostId));
    assert.equal(result.status,200);
    assert.deepEqual(open(lostId,result.body),{uuid:lostId,authorizedAt});
    expected.set(lostId,authorizedAt);
    console.log('PASS response lost after upstream 200; independent authenticated GET');
  }finally{await new Promise(resolve=>proxy.close(resolve));}
  const offlineId=randomUUID();
  try{
    compose('stop','seaweedfs');
    assert.equal((await request(writer,'PUT',path(offlineId),wrap(offlineId,authorizedAt),true)).status,503);
    assert.equal((await request(writer,'GET',path(lostId))).status,503);
    console.log('PASS offline PUT and independent confirmation unavailable');
  }finally{compose('start','seaweedfs');await ready();}
  assert.equal((await request(writer,'GET',path(offlineId))).status,404);
  // ListBuckets can be ready before volume reads. Wait for a known committed marker.
  let recovered=false;
  for(let attempt=0;attempt<60;attempt++){
    const r=await request(reader,'GET',path(lostId));
    if(r.status===200){assert.deepEqual(open(lostId,r.body),{uuid:lostId,authorizedAt});recovered=true;break;}
    await new Promise(resolve=>setTimeout(resolve,1000));
  }
  assert.ok(recovered,'data volume failed to recover');

  if(expected.size){await verify('before');await assert.rejects(list(true),/simulated page failure/);}

  await permissions('before');
  const old=compose('ps','-q','seaweedfs').trim();
  compose('up','-d','--force-recreate','--pull','never');await ready();
  check('container replaced',old!==compose('ps','-q','seaweedfs').trim());
  if(expected.size)await verify('after');
  await permissions('after');await verify('after denied overwrite');
}finally{

  for(const id of ids){const r=await request(maint,'DELETE',path(id));check('fixture cleanup',[204,404].includes(r.status),r.status);}
  assert.deepEqual((await list()).found,baseline.found); console.log('PASS fixture baseline restored');
}
if(failures.length)process.exitCode=1;
