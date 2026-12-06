/**
 * MoonBase firestore.rules — bases/{baseId}/memberSettings/{uid}.
 *
 * A member reads and writes only their own doc, and only while a member.
 * updatedAt must be a server timestamp (request.time). Delete is denied.
 * The owner has no write branch yet.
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

const ALICE = 'alice'; // owner and member
const BOB = 'bob'; // member
const CAROL = 'carol'; // non-member
const BASE = 'base1';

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

function baseDoc(memberUids) {
  return {
    name: 'Family',
    ownerUid: ALICE,
    memberUids,
    createdAt: Timestamp.fromMillis(1_700_000_000_000),
    schemaVersion: 1,
  };
}

function settingsRef(db, uid = BOB) {
  return doc(db, 'bases', BASE, 'memberSettings', uid);
}

function validSettings(overrides = {}) {
  return {
    callStartedMuted: false,
    updatedBy: BOB,
    updatedAt: serverTimestamp(),
    schemaVersion: 1,
    ...overrides,
  };
}

async function seedBase(memberUids = [ALICE, BOB]) {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'bases', BASE), baseDoc(memberUids));
  });
}

async function seedBobsSettings() {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(settingsRef(ctx.firestore()), {
      callStartedMuted: false,
      updatedBy: BOB,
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
  await seedBase();
});

describe('memberSettings — the member', () => {
  test('the member can create, update, and read their own doc', async () => {
    const db = dbFor(BOB);
    const ref = settingsRef(db);

    await assertSucceeds(setDoc(ref, validSettings()));
    await assertSucceeds(updateDoc(ref, {
      callStartedMuted: true,
      updatedBy: BOB,
      updatedAt: serverTimestamp(),
    }));

    const snap = await assertSucceeds(getDoc(ref));
    expect(snap.exists()).toBe(true);
    expect(snap.data().callStartedMuted).toBe(true);
    expect(snap.data().updatedBy).toBe(BOB);
    expect(snap.data().schemaVersion).toBe(1);
  });
});

describe('memberSettings — other people', () => {
  test('another member, including the owner, cannot read or write it', async () => {
    await seedBobsSettings();
    const db = dbFor(ALICE);
    const ref = settingsRef(db);

    await assertFails(getDoc(ref));
    await assertFails(setDoc(ref, validSettings({ updatedBy: ALICE })));
    await assertFails(updateDoc(ref, {
      callStartedMuted: true,
      updatedBy: ALICE,
      updatedAt: serverTimestamp(),
    }));
    await assertFails(deleteDoc(ref));
  });

  test('a non-member and a signed-out user are denied', async () => {
    await seedBobsSettings();

    const carol = dbFor(CAROL);
    await assertFails(getDoc(settingsRef(carol)));
    await assertFails(setDoc(settingsRef(carol), validSettings({ updatedBy: CAROL })));
    await assertFails(updateDoc(settingsRef(carol), {
      callStartedMuted: true,
      updatedBy: CAROL,
      updatedAt: serverTimestamp(),
    }));
    await assertFails(deleteDoc(settingsRef(carol)));

    const signedOut = unauthDb();
    await assertFails(getDoc(settingsRef(signedOut)));
    await assertFails(setDoc(settingsRef(signedOut), validSettings()));
    await assertFails(updateDoc(settingsRef(signedOut), {
      callStartedMuted: true,
      updatedAt: serverTimestamp(),
    }));
    await assertFails(deleteDoc(settingsRef(signedOut)));
  });

  test('a uid that is not in memberUids cannot create their settings doc', async () => {
    await assertFails(setDoc(
      settingsRef(dbFor(CAROL), CAROL),
      validSettings({ updatedBy: CAROL }),
    ));
  });
});

describe('memberSettings — invalid writes', () => {
  test('extra keys, wrong types, a wrong schemaVersion, and updatedBy not the caller are rejected', async () => {
    const db = dbFor(BOB);
    const ref = settingsRef(db);

    await assertFails(setDoc(ref, validSettings({ extra: true })));
    await assertFails(setDoc(ref, validSettings({ callStartedMuted: 'true' })));
    await assertFails(setDoc(ref, validSettings({ updatedBy: 1 })));
    await assertFails(setDoc(ref, validSettings({
      updatedAt: Timestamp.fromMillis(1_700_000_000_000),
    })));
    await assertFails(setDoc(ref, validSettings({ schemaVersion: 2 })));
    await assertFails(setDoc(ref, validSettings({ updatedBy: ALICE })));
  });

  test('delete is rejected', async () => {
    await seedBobsSettings();

    await assertFails(deleteDoc(settingsRef(dbFor(BOB))));
  });

  test('callStartedMuted may be absent on create', async () => {
    const db = dbFor(BOB);
    const ref = settingsRef(db);

    await assertSucceeds(setDoc(ref, {
      updatedBy: BOB,
      updatedAt: serverTimestamp(),
      schemaVersion: 1,
    }));
  });

  test('clients cannot write chatMutedUntil', async () => {
    const db = dbFor(BOB);
    const ref = settingsRef(db);
    const mutedUntil = Timestamp.fromMillis(1_800_000_000_000);

    await assertFails(setDoc(ref, validSettings({ chatMutedUntil: mutedUntil })));

    await seedBobsSettings();
    await assertFails(updateDoc(ref, {
      chatMutedUntil: mutedUntil,
      updatedBy: BOB,
      updatedAt: serverTimestamp(),
    }));
    await assertFails(setDoc(ref, validSettings({ chatMutedUntil: mutedUntil }), {
      merge: true,
    }));
  });

  test('call switch write leaves chatMutedUntil intact', async () => {
    const mutedUntil = Timestamp.fromMillis(1_800_000_000_000);
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(settingsRef(ctx.firestore()), {
        callStartedMuted: false,
        chatMutedUntil: mutedUntil,
        updatedBy: BOB,
        updatedAt: Timestamp.fromMillis(1_700_000_000_000),
        schemaVersion: 1,
      });
    });

    const db = dbFor(BOB);
    const ref = settingsRef(db);
    await assertSucceeds(setDoc(ref, {
      callStartedMuted: true,
      updatedBy: BOB,
      updatedAt: serverTimestamp(),
      schemaVersion: 1,
    }, { merge: true }));

    const snap = await assertSucceeds(getDoc(ref));
    expect(snap.data().callStartedMuted).toBe(true);
    expect(snap.data().chatMutedUntil.toMillis()).toBe(mutedUntil.toMillis());
  });
});
