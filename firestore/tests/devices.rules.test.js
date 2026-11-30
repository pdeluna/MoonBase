/**
 * MoonBase firestore.rules — users/{uid}/devices/{deviceId} emulator tests.
 *
 * Device docs are owner-write only. Nobody can read one, including the owner.
 * updatedAt must be a server timestamp (request.time).
 *
 * Run via: npm test (from this folder; starts emulator via firebase emulators:exec).
 */
const fs = require('fs');
const path = require('path');
const {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} = require('@firebase/rules-unit-testing');
const {
  doc,
  getDoc,
  setDoc,
  updateDoc,
  deleteDoc,
  serverTimestamp,
  Timestamp,
} = require('firebase/firestore');

const PROJECT_ID = 'demo-moonbase';
const RULES_PATH = path.resolve(__dirname, '..', '..', 'firestore.rules');

const ALICE = 'alice';
const BOB = 'bob';
const DEVICE = 'device-1';

let testEnv;

function rulesContent() {
  return fs.readFileSync(RULES_PATH, 'utf8');
}

function dbFor(uid) {
  return testEnv.authenticatedContext(uid).firestore();
}

function unauthDb() {
  return testEnv.unauthenticatedContext().firestore();
}

function deviceRef(db, uid = ALICE, deviceId = DEVICE) {
  return doc(db, 'users', uid, 'devices', deviceId);
}

function validDevice(overrides = {}) {
  return {
    platform: 'android',
    fcmToken: 'token-alice',
    updatedAt: serverTimestamp(),
    schemaVersion: 1,
    ...overrides,
  };
}

async function seedAliceDevice() {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users', ALICE, 'devices', DEVICE), {
      platform: 'android',
      fcmToken: 'token-alice',
      updatedAt: Timestamp.fromMillis(1_700_000_000_000),
      schemaVersion: 1,
    });
  });
}

beforeAll(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      rules: rulesContent(),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});

afterAll(async () => {
  if (testEnv) {
    await testEnv.cleanup();
  }
});

beforeEach(async () => {
  await testEnv.clearFirestore();
});

describe('devices — owner writes', () => {
  test('owner can create, update, and delete, and cannot read', async () => {
    const db = dbFor(ALICE);
    const ref = deviceRef(db);

    await assertSucceeds(setDoc(ref, validDevice()));
    await assertFails(getDoc(ref));
    await assertSucceeds(updateDoc(ref, {
      fcmToken: 'token-alice-2',
      updatedAt: serverTimestamp(),
    }));
    await assertSucceeds(deleteDoc(ref));
  });

  test('owner can register an ios device', async () => {
    await assertSucceeds(setDoc(
      deviceRef(dbFor(ALICE)),
      validDevice({ platform: 'ios', fcmToken: 'token-ios' }),
    ));
  });
});

describe('devices — other users and signed-out', () => {
  test('another user cannot read, create, update, or delete', async () => {
    await seedAliceDevice();
    const db = dbFor(BOB);

    await assertFails(getDoc(deviceRef(db)));
    await assertFails(setDoc(deviceRef(db, ALICE, 'device-2'), validDevice()));
    await assertFails(updateDoc(deviceRef(db), {
      fcmToken: 'stolen',
      updatedAt: serverTimestamp(),
    }));
    await assertFails(deleteDoc(deviceRef(db)));
  });

  test('an unauthenticated user is rejected', async () => {
    await seedAliceDevice();
    const db = unauthDb();

    await assertFails(getDoc(deviceRef(db)));
    await assertFails(setDoc(deviceRef(db), validDevice()));
    await assertFails(deleteDoc(deviceRef(db)));
  });
});

describe('devices — invalid writes', () => {
  test('extra keys, a wrong platform, an empty token, and a wrong schemaVersion are rejected', async () => {
    const db = dbFor(ALICE);
    const ref = deviceRef(db);

    await assertFails(setDoc(ref, validDevice({ extra: true })));
    await assertFails(setDoc(ref, validDevice({ platform: 'web' })));
    await assertFails(setDoc(ref, validDevice({ fcmToken: '' })));
    await assertFails(setDoc(ref, validDevice({ schemaVersion: 2 })));
  });

  test('a token of 4096 characters is rejected and 4095 is accepted', async () => {
    const db = dbFor(ALICE);

    await assertFails(setDoc(
      deviceRef(db),
      validDevice({ fcmToken: 'a'.repeat(4096) }),
    ));
    await assertSucceeds(setDoc(
      deviceRef(db),
      validDevice({ fcmToken: 'a'.repeat(4095) }),
    ));
  });
});
