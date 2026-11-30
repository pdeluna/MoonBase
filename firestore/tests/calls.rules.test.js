/**
 * MoonBase firestore.rules — call-doc emulator tests.
 *
 * Covers bases/{baseId}/calls/{callId} and calls/{callId}/private/{docId}.
 * Call docs are seeded with rules disabled: clients cannot write them.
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

function baseDoc(ownerUid, memberUids, name = 'Family') {
  return {
    name,
    ownerUid,
    memberUids,
    createdAt: Timestamp.fromMillis(1_700_000_000_000),
    schemaVersion: 1,
  };
}

function callDoc() {
  return {
    schemaVersion: 1,
    status: 'live',
    roomName: `base:${BASE}:${CALL}`,
    createdBy: ALICE,
    createdAt: Timestamp.fromMillis(1_700_000_000_000),
    endedAt: null,
    endedReason: null,
  };
}

function callRef(db, callId = CALL) {
  return doc(db, 'bases', BASE, 'calls', callId);
}

function privateRef(db, docId = 'token') {
  return doc(db, 'bases', BASE, 'calls', CALL, 'private', docId);
}

/** Alice owns BASE; Bob is a member; Carol is not. */
async function seedBaseWithOwnerAndMember() {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'bases', BASE), baseDoc(ALICE, [ALICE, BOB]));
  });
}

async function seedCall() {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(callRef(ctx.firestore()), callDoc());
  });
}

async function seedPrivate() {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(privateRef(ctx.firestore()), { reserved: true });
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
  await seedBaseWithOwnerAndMember();
});

describe('calls — read', () => {
  test('member can read a call doc; non-member and signed-out user cannot', async () => {
    await seedCall();

    const snap = await assertSucceeds(getDoc(callRef(dbFor(BOB))));
    expect(snap.data().status).toBe('live');
    expect(snap.data().roomName).toBe(`base:${BASE}:${CALL}`);

    await assertFails(getDoc(callRef(dbFor(CAROL))));
    await assertFails(getDoc(callRef(unauthDb())));
  });
});

describe('calls — client writes denied', () => {
  test('member create, update, and delete are denied', async () => {
    await seedCall();
    const db = dbFor(BOB);

    await assertFails(setDoc(callRef(db, 'c2'), callDoc()));
    await assertFails(updateDoc(callRef(db), { status: 'ended' }));
    await assertFails(deleteDoc(callRef(db)));
  });
});

describe('locks/call — locked', () => {
  test('member read and write of locks/call are denied', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'bases', BASE, 'locks', 'call'), {
        schemaVersion: 1,
        touchedAt: Timestamp.fromMillis(1_700_000_000_000),
      });
    });
    const db = dbFor(BOB);
    const lockRef = doc(db, 'bases', BASE, 'locks', 'call');

    await assertFails(getDoc(lockRef));
    await assertFails(setDoc(lockRef, {
      schemaVersion: 1,
      touchedAt: Timestamp.fromMillis(1_700_000_000_000),
    }));
    await assertFails(updateDoc(lockRef, { schemaVersion: 1 }));
    await assertFails(deleteDoc(lockRef));
  });
});

describe('calls/private — locked', () => {
  test('member read and write of private/* are denied', async () => {
    await seedPrivate();
    const db = dbFor(BOB);

    await assertFails(getDoc(privateRef(db)));
    await assertFails(setDoc(privateRef(db, 'other'), { reserved: true }));
    await assertFails(updateDoc(privateRef(db), { reserved: false }));
    await assertFails(deleteDoc(privateRef(db)));
  });
});
