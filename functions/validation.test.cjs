const test = require('node:test');
const assert = require('node:assert/strict');
const {createStudent} = require('./index.js');

test('provisioning requires the admin claim',async()=>{
  for(const auth of [null,{token:{}},{token:{admin:false}}]){
    await assert.rejects(createStudent.run({auth,data:{}}),{code:'permission-denied'});
  }
});
test('invalid rows fail before any database operation',async()=>{
  const auth={token:{admin:true}};
  const valid={student_id:'bdu123',full_name:'Test'};
  for(const data of [null,{}, {...valid,age:-1},{...valid,age:1.5},{...valid,full_name:' '},{...valid,student_id:'bdu/'},{...valid,phone:123}]){
    await assert.rejects(createStudent.run({auth,data}),{code:'invalid-argument'});
  }
});
