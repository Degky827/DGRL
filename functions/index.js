const {onCall,HttpsError}=require('firebase-functions/v2/https');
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
  }catch(e){
    if(!(await ref.get()).exists) await getAuth().deleteUser(user.uid);
    throw e;
  }
  return {id};
});
