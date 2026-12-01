/**
 * MoonBase firestore.rules — bases/{baseId}/calls/{callId}/rings/{uid}.
 *
 * A member can read a ring. A non-member cannot. Nobody can write one;
 * Cloud Functions write with the Admin SDK.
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
  Timestamp,
} = require('firebase/firestore');

const PROJECT_ID = 'demo-moonbase';
const RULES_PATH = path.resolve(__dirname, '..', '..', 'firestore.rules');

const ALICE = 'alice'; // owner
const BOB = 'bob'; // member
const CAROL = 'carol'; // non-member
const BASE = 'base1';
const CALL = 'c1';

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

function ringRef(db, uid = BOB) {
  return doc(db, 'bases', BASE, 'calls', CALL, 'rings', uid);
}

function ringDoc() {
  return {
    ringerUid: ALICE,
    status: 'ringing',
    ringCount: 1,
    createdAt: Timestamp.fromMillis(1_700_000_000_000),
    expiresAt: Timestamp.fromMillis(1_700_000_030_000),
    updatedAt: Timestamp.fromMillis(1_700_000_000_000),
    schemaVersion: 1,
  };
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
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'bases', BASE), {
      name: 'Family',
      ownerUid: ALICE,
      memberUids: [ALICE, BOB],
      createdAt: Timestamp.fromMillis(1_700_000_000_000),
      schemaVersion: 1,
    });
    await setDoc(ringRef(db), ringDoc());
  });
});

describe('rings — read', () => {
  test('a member can read a ring; a non-member and a signed-out user cannot', async () => {
    const snap = await assertSucceeds(getDoc(ringRef(dbFor(BOB))));
    expect(snap.data().status).toBe('ringing');
    expect(snap.data().ringCount).toBe(1);

    await assertFails(getDoc(ringRef(dbFor(CAROL))));
    await assertFails(getDoc(ringRef(unauthDb())));
  });
});

describe('rings — client writes denied', () => {
  test('a member and the owner cannot create, update, or delete a ring', async () => {
    for (const uid of [BOB, ALICE]) {
      const db = dbFor(uid);
      await assertFails(setDoc(ringRef(db, 'cara'), ringDoc()));
      await assertFails(updateDoc(ringRef(db), { status: 'cancelled' }));
      await assertFails(deleteDoc(ringRef(db)));
    }
  });
});
