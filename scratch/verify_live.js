const mongoose = require('mongoose');
const bcrypt = require('bcryptjs');
const https = require('https');

const uri = 'mongodb+srv://rizlaah01_db_user:j8qWhyvSFCBQbnBg@cluster0.fhwuccm.mongodb.net/test?retryWrites=true&w=majority';

async function setupAndTest() {
  await mongoose.connect(uri, { family: 4 });
  const db = mongoose.connection.db;

  const testEmail = 'automated_test_student@whitecoat.academy';
  const hashedPassword = await bcrypt.hash('InitialPass@123', 10);

  // Upsert a test student user
  await db.collection('users').updateOne(
    { email: testEmail },
    {
      $set: {
        name: 'Automated Test Student',
        email: testEmail,
        password: hashedPassword,
        role: 'student',
        status: 'Active',
        accountStatus: 'Approved',
        isApproved: true,
        updatedAt: new Date()
      },
      $setOnInsert: {
        createdAt: new Date()
      }
    },
    { upsert: true }
  );
  console.log('Ensured test user in DB:', testEmail);
  await mongoose.disconnect();

  // Now test live server HTTP requests
  function makeReq(method, path, body) {
    return new Promise((resolve, reject) => {
      const payload = JSON.stringify(body);
      const req = https.request({
        hostname: 'homeopathybackend-1.onrender.com',
        port: 443,
        path: path,
        method: method,
        family: 4,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Content-Length': Buffer.byteLength(payload)
        }
      }, res => {
        let resp = '';
        res.on('data', chunk => resp += chunk);
        res.on('end', () => resolve({ status: res.statusCode, body: resp }));
      });
      req.on('error', reject);
      req.write(payload);
      req.end();
    });
  }

  console.log('\n1. Testing POST /api/auth/reset-password for real user:');
  const resetRes = await makeReq('POST', '/api/auth/reset-password', {
    email: testEmail,
    newPassword: 'BrandNewPassword@456',
    confirmPassword: 'BrandNewPassword@456'
  });
  console.log('Reset Response:', resetRes.status, resetRes.body);

  console.log('\n2. Testing POST /api/auth/login with the new password:');
  const loginRes = await makeReq('POST', '/api/auth/login', {
    email: testEmail,
    password: 'BrandNewPassword@456'
  });
  console.log('Login Response:', loginRes.status, loginRes.body);
}

setupAndTest().catch(console.error);
