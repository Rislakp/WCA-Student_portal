const https = require('https');

function request(options, data) {
  return new Promise((resolve, reject) => {
    const req = https.request({
      hostname: 'homeopathybackend-1.onrender.com',
      port: 443,
      ...options,
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        ...(data ? { 'Content-Length': Buffer.byteLength(data) } : {}),
        ...(options.headers || {})
      }
    }, (res) => {
      let body = '';
      res.on('data', chunk => body += chunk);
      res.on('end', () => resolve({ status: res.statusCode, body: body }));
    });
    req.on('error', reject);
    req.setTimeout(60000, () => {
      req.destroy();
      reject(new Error('Timeout'));
    });
    if (data) req.write(data);
    req.end();
  });
}

async function testFlow() {
  const email = 'portal_test_' + Date.now() + '@whitecoat.academy';
  console.log('1. Testing Register with email:', email);
  const regPayload = JSON.stringify({
    name: 'Portal Test Student',
    email: email,
    password: 'InitialPassword@123',
    phone: '9876543210',
    contactNumber: '9876543210',
    qualification: 'BHMS',
    preferredCourse: 'BHMS Regular'
  });
  const regRes = await request({ method: 'POST', path: '/api/auth/register' }, regPayload);
  console.log('Register Response:', regRes.status, regRes.body);

  console.log('\n2. Testing Reset Password with POST /api/auth/reset-password:');
  const resetPayload = JSON.stringify({
    email: email,
    newPassword: 'UpdatedPassword@456',
    confirmPassword: 'UpdatedPassword@456'
  });
  const resetRes = await request({ method: 'POST', path: '/api/auth/reset-password' }, resetPayload);
  console.log('Reset Password Response:', resetRes.status, resetRes.body);

  console.log('\n3. Testing Login with OLD password (should fail 401):');
  const oldLoginPayload = JSON.stringify({
    email: email,
    password: 'InitialPassword@123'
  });
  const oldLoginRes = await request({ method: 'POST', path: '/api/auth/login' }, oldLoginPayload);
  console.log('Old Password Login Response:', oldLoginRes.status, oldLoginRes.body);

  console.log('\n4. Testing Login with NEW password (should succeed 200):');
  const newLoginPayload = JSON.stringify({
    email: email,
    password: 'UpdatedPassword@456'
  });
  const newLoginRes = await request({ method: 'POST', path: '/api/auth/login' }, newLoginPayload);
  console.log('New Password Login Response:', newLoginRes.status, newLoginRes.body);

  console.log('\n5. Testing Reset Password with NON-EXISTENT email (should return 404):');
  const notFoundPayload = JSON.stringify({
    email: 'nonexistent_user_' + Date.now() + '@whitecoat.academy',
    newPassword: 'SomePassword@123'
  });
  const notFoundRes = await request({ method: 'POST', path: '/api/auth/reset-password' }, notFoundPayload);
  console.log('Non-existent user Response:', notFoundRes.status, notFoundRes.body);
}

testFlow().catch(console.error);
