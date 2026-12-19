// Google Play internal-track upload that survives big bundles.
//
//   node tool/play_upload.mjs upload2 <app-release.aab> <release name>
//   node tool/play_upload.mjs state
//
// Why: fastlane supply commits the edit right after the upload, and for a
// ~300 MB AAB Play is still processing it, so the commit fails with "Some of
// the Android App Bundle uploads are not completed yet" (2.1.0, 2026-12-19).
// This does a resumable upload, asks the session for its result when Google
// hangs up after the last chunk, then retries the commit every minute.
// Key: $PLAY_SERVICE_ACCOUNT_JSON (as deploy.sh), else ~/keystores/monkeyhub-play-key.json.
import fs from 'fs'; import crypto from 'crypto';
const key=JSON.parse(fs.readFileSync(process.env.PLAY_SERVICE_ACCOUNT_JSON||process.env.HOME+'/keystores/monkeyhub-play-key.json','utf8'));
const PKG='com.walhallaa.chattest20241220';
const b64=o=>Buffer.from(JSON.stringify(o)).toString('base64url');
const now=Math.floor(Date.now()/1000);
const un=b64({alg:'RS256',typ:'JWT'})+'.'+b64({iss:key.client_email,scope:'https://www.googleapis.com/auth/androidpublisher',aud:key.token_uri,iat:now,exp:now+3500});
const jwt=un+'.'+crypto.sign('RSA-SHA256',Buffer.from(un),key.private_key).toString('base64url');
const tok=(await (await fetch(key.token_uri,{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:`grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=${jwt}`})).json()).access_token;
const api='https://androidpublisher.googleapis.com/androidpublisher/v3/applications/'+PKG;
export async function call(method,path,body,base=api){const r=await fetch(base+path,{method,headers:{Authorization:'Bearer '+tok,'Content-Type':'application/json'},body:body?JSON.stringify(body):undefined});const t=await r.text();return [r.status,t?JSON.parse(t):null];}
const cmd=process.argv[2];
if(cmd==='state'){
  const [s,e]=await call('POST','/edits',{}); 
  const [s2,b]=await call('GET',`/edits/${e.id}/bundles`);
  console.log('bundles', (b.bundles||[]).map(x=>x.versionCode).sort((a,b)=>a-b).slice(-5));
  const [s3,t]=await call('GET',`/edits/${e.id}/tracks/internal`);
  console.log('internal', JSON.stringify(t.releases?.map(r=>({name:r.name,status:r.status,codes:r.versionCodes}))));
  await call('DELETE',`/edits/${e.id}`);
}
if(cmd==='upload2'){
  const file=process.argv[3]; const buf=fs.readFileSync(file); const N=buf.length;
  const sleep=ms=>new Promise(r=>setTimeout(r,ms));
  const [s,e]=await call('POST','/edits',{}); console.log('edit',s,e.id);
  const up='https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/'+PKG+`/edits/${e.id}/bundles?uploadType=resumable&ackBundleInstallationWarning=true`;
  let r=await fetch(up,{method:'POST',headers:{Authorization:'Bearer '+tok,'X-Upload-Content-Type':'application/octet-stream','X-Upload-Content-Length':String(N),'Content-Type':'application/json'}});
  const loc=r.headers.get('location'); console.log('session',r.status);
  const put=async(h,body)=>{try{return await fetch(loc,{method:'PUT',headers:h,body,signal:AbortSignal.timeout(3600e3)})}catch(err){console.log('  socket:',err.cause?.code||err.message);return null}};
  const CH=16*1024*1024; let off=0, res=null;
  for(let tries=0;tries<200;){
    if(off>=N){ // all bytes sent: ask for the result
      res=await put({'Content-Length':'0','Content-Range':`bytes */${N}`});
      if(res&&res.status===200) break;
      if(res&&res.status===308){const rg=res.headers.get('range'); off=rg?parseInt(rg.split('-')[1])+1:0; continue;}
      console.log('  status poll',res?.status); tries++; await sleep(30000); continue;
    }
    const end=Math.min(off+CH,N);
    res=await put({'Content-Length':String(end-off),'Content-Range':`bytes ${off}-${end-1}/${N}`},buf.subarray(off,end));
    if(res&&res.status===200) break;
    if(res&&res.status===308){const rg=res.headers.get('range'); off=rg?parseInt(rg.split('-')[1])+1:end; process.stdout.write('.'); continue;}
    console.log('\n  chunk end',end,res?.status); off=N; tries++; await sleep(30000); // query status next
  }
  const body=await res.text(); console.log('\nupload',res.status,body.slice(0,300));
  if(res.status!==200) process.exit(1);
  const vc=String(JSON.parse(body).versionCode);
  const [s4]=await call('PUT',`/edits/${e.id}/tracks/internal`,{track:'internal',releases:[{name:process.argv[4],versionCodes:[vc],status:'completed'}]});
  console.log('track',s4);
  for(let i=0;i<40;i++){
    const [s5,c]=await call('POST',`/edits/${e.id}:commit`);
    console.log('commit',s5,JSON.stringify(c).slice(0,200));
    if(s5===200) process.exit(0);
    await sleep(60000);
  }
  process.exit(1);
}
