const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {onDocumentCreated}=require('firebase-functions/v2/firestore');
const {initializeApp}=require('firebase-admin/app');
const {getFirestore}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {randomBytes}=require('node:crypto');
initializeApp();
const db=getFirestore();
exports.createStudent=onCall(async ({auth,data})=>{
  if(auth?.token.admin!==true) throw new HttpsError('permission-denied','Admin required');
  const {student_id:id,full_name:name,department='',batch='',age=null,phone=null,sex=null}=data??{};
  if(typeof id!=='string'||!/^bdu[a-z0-9_-]+$/.test(id)||id.length>64||
    typeof name!=='string'||!name.trim()||[department,batch,phone,sex].some(x=>x!=null&&typeof x!=='string')||
    (age!=null&&(!Number.isInteger(age)||age<=0))) throw new HttpsError('invalid-argument','Invalid student details');
  const ref=db.collection('students').doc(id);
  if((await ref.get()).exists || !(await db.collection('students').where('student_id','==',id).limit(1).get()).empty)
    throw new HttpsError('already-exists','Student already exists');
  const email=id+'@bdu.edu.et';
  let user;
  try {
    user=await getAuth().createUser({email,password:randomBytes(32).toString('hex')});
  } catch(e) {
    if(e.code==='auth/email-already-exists') throw new HttpsError('already-exists','Email already registered');
    throw e;
  }
  try{
    await ref.create({student_id:id,full_name:name.trim(),department,batch,age,phone,sex,email,uid:user.uid});
    await db.collection('audit_logs').add({
      action:'create_student',
      target:id,
      actor:auth.uid??'admin',
      created:FieldValue.serverTimestamp(),
    });
  }catch(e){
    if(!(await ref.get()).exists) await getAuth().deleteUser(user.uid);
    throw e;
  }
  return {id};
});

const {FieldValue}=require('firebase-admin/firestore');
const normalize=value=>String(value??'').trim().toUpperCase();
exports.registerCourse=onCall(async ({auth,data})=>{
  if(!auth) throw new HttpsError('unauthenticated','Sign in first.');
  const {course_code:code,semester,request}=data??{};
  const approving=request!==undefined;
  if(approving && auth.token.admin!==true)
    throw new HttpsError('permission-denied','Admin required.');
  const valid=s=>typeof s==='string' && s.trim() && !s.includes('/');
  if(!valid(code)||!valid(semester)||(approving&&!valid(request)))
    throw new HttpsError('invalid-argument','Select a course and semester.');
  const fail=message=>{throw new HttpsError('failed-precondition',message)};
  return db.runTransaction(async tx=>{
    const requests=db.collection('course_registrations');
    const pending=approving?(await tx.get(requests.doc(request))).data():null;
    if(approving && (pending?.status!=='pending'||pending.course_code!==code||pending.semester!==semester))
      fail('Refresh this request before reviewing it.');
    const id=approving?pending.student_id:auth.token.email?.split('@')[0];
    if(!valid(id)) fail('Check the student profile.');
    const student=(await tx.get(db.collection('students').doc(id))).data();
    if(!student?.uid||student.student_id!==id||(!approving&&student.uid!==auth.uid))
      throw new HttpsError('permission-denied','Check the student profile.');
    const courses=await tx.get(db.collection('courses').where('course_code','==',code).limit(2));
    if(courses.size!==1) fail('Check the course code.');
    const course=courses.docs[0], c=course.data();
    if(c.semester!==semester||c.is_active===false) fail('Course unavailable.');
    const terms=(await tx.get(db.doc('academic_settings/semesters'))).data();
    const term=semester.trim().replace(/\s+/g,' ').toLowerCase();
    if(terms?.[term]?.open===false) fail('Registration is closed for this semester.');
    if((c.current_enrolled??0)>=(c.max_capacity??50)) fail('Course full.');
    const grades=await tx.get(db.collection('grades').where('student_id','==',id));
    const results=new Map(grades.docs.map(d=>[normalize(d.get('course_code')),normalize(d.get('letter_grade'))]));
    if(results.has(normalize(code))) fail('This course already has a grade.');
    for(const prerequisite of c.prerequisites??[]){
      const grade=results.get(normalize(prerequisite));
      if(!grade||grade==='F') fail('Missing prerequisite: '+prerequisite);
    }
    const member=db.collection('course_channels').doc(code).collection('members').doc(student.uid);
    if((await tx.get(member)).exists) fail('Student already has course access.');
    const existing=await tx.get(requests.where('student_id','==',id));
    if(existing.docs.some(d=>d.id!==request&&normalize(d.get('course_code'))===normalize(code)))
      fail('Registration already exists.');
    if(!approving){
      tx.create(requests.doc(encodeURIComponent(id+'_'+code)),{
        student_id:id,course_code:code,semester,status:'pending',is_active:false,created:FieldValue.serverTimestamp()
      });
      return {status:'pending'};
    }
    tx.create(member,{active:true});
    tx.update(course.ref,{current_enrolled:FieldValue.increment(1)});
    tx.update(requests.doc(request),{status:'registered',is_active:true,
      reviewed:FieldValue.serverTimestamp(),registration_date:new Date().toISOString()});
    tx.set(db.collection('audit_logs').doc(),{
      action:'approve_registration',
      target:id,
      course_code:code,
      semester,
      actor:auth.uid??'admin',
      created:FieldValue.serverTimestamp(),
    });
    return {status:'registered'};
  });
});

exports.listChatUsers=onCall(async ({auth})=>{
  if(!auth) throw new HttpsError('unauthenticated','Sign in first.');
  const snap=await db.collection('students').get();
  const users=[];
  for(const doc of snap.docs){
    const d=doc.data();
    if(typeof d.uid==='string'&&d.uid&&d.uid!==auth.uid){
      users.push({
        uid:d.uid,
        student_id:d.student_id||doc.id,
        full_name:d.full_name||d.student_id||doc.id,
        department:d.department||'',
        batch:d.batch||'',
      });
    }
  }
  users.sort((a,b)=>a.full_name.localeCompare(b.full_name));
  return {users};
});

exports.onGradeCreated=onDocumentCreated('grades/{gradeId}',async (event)=>{
  const data=event.data?.data();
  if(!data||typeof data.student_id!=='string'||!data.student_id) return;
  const ref=db.collection('notifications').doc();
  const code=String(data.course_code??'Course');
  const sem=String(data.semester??'');
  const total=data.total_score??'';
  const letter=String(data.letter_grade??'');
  await ref.set({
    id:ref.id,
    userId:data.student_id,
    isRead:false,
    type:'grade',
    timestamp:FieldValue.serverTimestamp(),
    title:`New Grade Posted · ${code}`,
    message:`${sem} · Total: ${total}/100${letter?` (${letter})`:''}`,
  });
});

exports.onAdminReplyCreated=onDocumentCreated('direct_messages/{msgId}',async (event)=>{
  const data=event.data?.data();
  if(!data||data.title!=='Administration'||typeof data.student_id!=='string'||!data.student_id) return;
  const ref=db.collection('notifications').doc();
  await ref.set({
    id:ref.id,
    userId:data.student_id,
    isRead:false,
    type:'message',
    timestamp:FieldValue.serverTimestamp(),
    title:'Reply from Administration',
    message:String(data.message??'').slice(0,200),
  });
});
