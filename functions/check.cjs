const assert=require('node:assert/strict');
const {FIRESTORE_EMULATOR_HOST:db,FIREBASE_AUTH_EMULATOR_HOST:auth}=process.env;
for(const host of [db,auth])assert.match(host||'',/^(localhost|127[.]0[.]0[.]1):[0-9]+$/);
async function run(){
 const endpoint='http://'+db+'/v1/projects/demo-dgrl/databases/(default)/documents/';
 async function user(email){
   const res=await fetch('http://'+auth+'/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password:'demo-local-only',returnSecureToken:true})});
   assert.equal(res.status,200);return res.json();
 }
 const a=await user('bdu1@example.org'), b=await user('bdu2@example.org');
 async function check(path,token,status,fields){
   const res=await fetch(endpoint+path,{method:fields?'PATCH':'GET',headers:{'Content-Type':'application/json',...(token?{Authorization:'Bearer '+token}:{})},body:fields?JSON.stringify({fields}):undefined});
   assert.equal(res.status,status,path+' '+await res.text());
 }
 await check('students/bdu1','owner',200,{uid:{stringValue:a.localId}});
 await check('grades/sample','owner',200,{student_id:{stringValue:'bdu1'}});
 for(const path of ['students/bdu1','grades/sample']){
  await check(path,a.idToken,200);
  await check(path,b.idToken,403);
  await check(path,null,403);
 }
 await check('students/bdu1',a.idToken,403,{uid:{stringValue:b.localId}});
 await check('courses/sample',a.idToken,403,{credit_hours:{integerValue:3}});
 const {createStudent}=require('./index.js');
 const data={student_id:'bdu3',full_name:'Test',department:'CS',batch:'2025',age:null,phone:null,sex:null};
 const admin={token:{admin:true}};
 await assert.rejects(createStudent.run({data}),{code:'permission-denied'});
 await assert.rejects(createStudent.run({auth:admin,data:{...data,student_id:'bad'}}),{code:'invalid-argument'});
 assert.deepEqual(await createStudent.run({auth:admin,data}),{id:'bdu3'});
 await assert.rejects(createStudent.run({auth:admin,data}),{code:'already-exists'});
 const record=(await require('firebase-admin/firestore').getFirestore().doc('students/bdu3').get()).data();
 assert.ok(record.uid);assert.equal(record.email,'bdu3@bdu.edu.et');assert.ok(!('password' in record));
 await require('firebase-admin/app').deleteApp(require('firebase-admin/app').getApp());
 console.log('Isolation and provisioning checks passed');
}
run().catch(e=>{console.error(e);process.exitCode=1});
