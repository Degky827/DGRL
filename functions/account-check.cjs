const assert=require('node:assert/strict');
const {FIRESTORE_EMULATOR_HOST:db,FIREBASE_AUTH_EMULATOR_HOST:auth,FIREBASE_STORAGE_EMULATOR_HOST:storage}=process.env;
for(const host of [db,auth,storage])assert.match(host||'',/^(localhost|127[.]0[.]0[.]1):[0-9]+$/);
async function run(){
 const project='demo-dgrl';
 const root='projects/'+project+'/databases/(default)/documents/';
 const endpoint='http://'+db+'/v1/'+root;
 const json={'Content-Type':'application/json'};
 async function user(name){
   const res=await fetch('http://'+auth+'/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake',{method:'POST',headers:json,body:JSON.stringify({email:name+'@example.test',password:'demo-local-only',returnSecureToken:true})});
   assert.equal(res.status,200);return res.json();
 }
 const a=await user('account1'),b=await user('account2');
 const path='students/bduaccount1';
 const seed=await fetch(endpoint+path,{method:'PATCH',headers:{...json,Authorization:'Bearer owner'},body:JSON.stringify({fields:{uid:{stringValue:a.localId}}})});
 assert.equal(seed.status,200);
 const writes=[
   {update:{name:root+path,fields:{phone:{stringValue:'0912345678'}}},updateMask:{fieldPaths:['phone']}},
   {update:{name:root+'notifications/profile-test',fields:{student_id:{stringValue:'bduaccount1'},type:{stringValue:'profile_update'}}}}
 ];
 for(const [user,status] of [[b,403],[a,200]]){
   const res=await fetch(endpoint.slice(0,-1)+':commit',{method:'POST',headers:{...json,Authorization:'Bearer '+user.idToken},body:JSON.stringify({writes})});
   assert.equal(res.status,status,await res.text());
 }
 console.log('Profile transaction and ownership checks passed');
 const base='http://'+storage+'/v0/b/demo-dgrl.appspot.com/o';
 const name=encodeURIComponent('profile_pictures/'+a.localId+'/sample.png');
 const png=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aZxsAAAAASUVORK5CYII=','base64');
 for(const [user,type,status] of [[a,'text/plain',403],[b,'image/png',403],[a,'image/png',200]]){
   const metadata=JSON.stringify({name:decodeURIComponent(name),contentType:type});
   const body=Buffer.concat([Buffer.from('--demo\r\nContent-Type: application/json; charset=utf-8\r\n\r\n'+metadata+'\r\n--demo\r\nContent-Type: '+type+'\r\n\r\n'),png,Buffer.from('\r\n--demo--\r\n')]);
   const res=await fetch(base+'?name='+name,{method:'POST',headers:{Authorization:'Firebase '+user.idToken,'X-Goog-Upload-Protocol':'multipart','Content-Type':'multipart/related; boundary=demo'},body});
   assert.equal(res.status,status,await res.text());
 }
 for(const [user,status] of [[a,200],[b,403]]){
   const res=await fetch(base+'/'+name+'?alt=media',{headers:{Authorization:'Firebase '+user.idToken}});
   assert.equal(res.status,status);
   if(status===200)assert.deepEqual(Buffer.from(await res.arrayBuffer()),png);
 }
 console.log('Photo type, ownership and download checks passed');
}
run().catch(e=>{console.error(e);process.exitCode=1});
