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
 for(const table of ['attendance','clearance_requests','direct_messages','course_registrations']){
   const path=table+'/sample';
   await check(path,'owner',200,{student_id:{stringValue:'bdu1'}});
   await check(path,a.idToken,200);
   await check(path,b.idToken,403);
   await check(path,null,403);
 }
 await check('course_messages/sample','owner',200,{channel:{stringValue:'CS101'}});
 await check('course_messages/sample',a.idToken,403);
 await check('course_channels/CS101/members/'+a.localId,'owner',200,{active:{booleanValue:true}});
 await check('course_messages/sample',a.idToken,200);
 await check('course_messages/sample',b.idToken,403);
 await check('course_registrations/forged',a.idToken,403,{student_id:{stringValue:'bdu1'},status:{stringValue:'registered'}});
 await check('conversations/private','owner',200,{members:{arrayValue:{values:[{stringValue:a.localId}]}}});
 await check('conversations/private',a.idToken,200);
 await check('conversations/private',b.idToken,403);
 await check('conversation_messages/test','owner',200,{channel:{stringValue:'private'},message:{stringValue:'test'}});
 await check('conversation_messages/test',a.idToken,200);
 await check('conversation_messages/test',b.idToken,403);
 await check('conversations/private',b.idToken,403,{members:{arrayValue:{values:[{stringValue:b.localId}]}}});
 async function submit(path,token,fields,status){
   const name='projects/demo-dgrl/databases/(default)/documents/'+path;
   const write={update:{name,fields:Object.fromEntries(Object.entries(fields).map(([k,stringValue])=>[k,{stringValue}]))},updateTransforms:[{fieldPath:'created',setToServerValue:'REQUEST_TIME'}]};
   const res=await fetch(endpoint.slice(0,-1)+':commit',{method:'POST',headers:{'Content-Type':'application/json',Authorization:'Bearer '+token},body:JSON.stringify({writes:[write]})});
   assert.equal(res.status,status,await res.text());
 }
 const receipt='students/bdu1/read_receipts/announcements_notice';
 await check('announcements/notice','owner',200,{title:{stringValue:'Notice'}});
 await check('announcements/notice',a.idToken,200);
 await check('announcements/notice',a.idToken,403,{title:{stringValue:'Fake'}});
 const receiptWrite={update:{name:'projects/demo-dgrl/databases/(default)/documents/'+receipt,fields:{}},updateTransforms:[{fieldPath:'readAt',setToServerValue:'REQUEST_TIME'}]};
 for(const [token,status] of [[a.idToken,200],[b.idToken,403]]){
   const response=await fetch(endpoint.slice(0,-1)+':commit',{method:'POST',headers:{'Content-Type':'application/json',Authorization:'Bearer '+token},body:JSON.stringify({writes:[receiptWrite]})});
   assert.equal(response.status,status,await response.text());
   await check(receipt,token,status);
 }
 const note={userId:{stringValue:'bdu1'},message:{stringValue:'Grade posted'}};
 await check('notifications/n','owner',200,{...note,isRead:{booleanValue:false}});
 await check('notifications/n',b.idToken,403);
 await check('notifications/n',a.idToken,200,{...note,isRead:{booleanValue:true}});
 await check('notifications/n',a.idToken,403,{...note,isRead:{stringValue:'yes'}});
 await check('notifications/n',a.idToken,403,{...note,message:{stringValue:'changed'},isRead:{booleanValue:true}});
 console.log('Inbox isolation and read status checks passed');
 const request={student_id:'bdu1',status:'pending',department:'Library',title:'Book return',message:'Test'};
 await submit('clearance_requests/new',a.idToken,request,200);
 await submit('clearance_requests/forged',b.idToken,request,403);
 await submit('clearance_requests/self',a.idToken,{...request,status:'approved'},403);
 await submit('conversation_messages/new',a.idToken,{student_id:'bdu1',channel:'private',message:'Test'},200);
 const {createStudent}=require('./index.js');
 const data={student_id:'bdu3',full_name:'Test',department:'CS',batch:'2025',age:null,phone:null,sex:null};
 const admin={token:{admin:true}};
 await assert.rejects(createStudent.run({data}),{code:'permission-denied'});
 await assert.rejects(createStudent.run({auth:admin,data:{...data,student_id:'bad'}}),{code:'invalid-argument'});
 assert.deepEqual(await createStudent.run({auth:admin,data}),{id:'bdu3'});
 await assert.rejects(createStudent.run({auth:admin,data}),{code:'already-exists'});
 const record=(await require('firebase-admin/firestore').getFirestore().doc('students/bdu3').get()).data();
 assert.ok(record.uid);assert.equal(record.email,'bdu3@bdu.edu.et');assert.ok(!('password' in record));
 const {registerCourse}=require('./index.js');
 const store=require('firebase-admin/firestore').getFirestore();
 const student={uid:record.uid,token:{email:record.email}};
 const course={course_code:'CS1',semester:'Spring'};
 const apply=()=>registerCourse.run({auth:student,data:course});
 const review={...course,request:'bdu3_CS1'};
 const approve=()=>registerCourse.run({auth:admin,data:review});
 const ref=store.doc('courses/CS1');
 await ref.set({...course,max_capacity:1,current_enrolled:1});
 await assert.rejects(apply,/full/);
 await ref.update({current_enrolled:0,prerequisites:['CS0']});
 await assert.rejects(apply,/prerequisite/);
 await store.doc('grades/base').set({student_id:'bdu3',course_code:'CS0',letter_grade:'B'});
 const terms=store.doc('academic_settings/semesters');
 await terms.set({spring:{name:'Spring',open:false}});
 await check('academic_settings/semesters',a.idToken,200);
 await check('academic_settings/semesters',a.idToken,403,{spring:{stringValue:'open'}});
 await assert.rejects(apply,/closed/);
 await terms.update({'spring.open':true});
 assert.equal((await apply()).status,'pending');
 await terms.update({'spring.open':false});
 await assert.rejects(approve,/closed/);
 await terms.update({'spring.open':true});
 await assert.rejects(apply,/already exists/);
 await assert.rejects(registerCourse.run({auth:student,data:review}),{code:'permission-denied'});
 const grade=store.doc('grades/current');
 await grade.set({student_id:'bdu3',course_code:' cs1 ',letter_grade:'A'});
 await assert.rejects(apply,/already has a grade/);
 await assert.rejects(approve,/already has a grade/);
 await grade.delete();
 assert.equal((await approve()).status,'registered');
 await assert.rejects(approve,/Refresh/);
 assert.equal((await ref.get()).get('current_enrolled'),1);
 assert.ok((await store.doc('course_channels/CS1/members/'+record.uid).get()).exists);
 console.log('Registration checks passed');
 await require('firebase-admin/app').deleteApp(require('firebase-admin/app').getApp());
 console.log('Isolation and provisioning checks passed');
}
run().catch(e=>{console.error(e);process.exitCode=1});
