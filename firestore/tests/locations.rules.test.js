/**
 * MoonBase firestore.rules — bases/{baseId}/locations/{uid}.
 *
 * The doc existing is the opt-in. Members read every doc in the base. A
 * member creates, updates and deletes only their own doc, and only while a
 * member. The owner may delete anyone's doc but never write one.
 * updatedAt must be a server timestamp (request.time). capturedAt is the
 * phone's fix time: anything in the past is allowed (the write may have
 * waited offline), more than 5 minutes in the future is not.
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
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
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

function locationRef(db, uid = BOB) {
  return doc(db, 'bases', BASE, 'locations', uid);
}

function locationsCol(db) {
  return collection(db, 'bases', BASE, 'locations');
}

function minutesFromNow(minutes) {
  return Timestamp.fromMillis(Date.now() + minutes * 60 * 1000);
}

function validLocation(overrides = {}) {
  return {
    lat: 35.6595,
    lng: 139.7005,
    accuracyM: 12.5,
    capturedAt: minutesFromNow(-1),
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

async function seedLocation(uid = BOB) {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(locationRef(ctx.firestore(), uid), {
      lat: 49.8951,
      lng: -97.1384,
      accuracyM: 20,
      capturedAt: Timestamp.fromMillis(1_700_000_000_000),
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

describe('locations — the member', () => {
  test('the member can create, update, read, and delete their own doc', async () => {
    const db = dbFor(BOB);
    const ref = locationRef(db);

    await assertSucceeds(setDoc(ref, validLocation()));
    await assertSucceeds(setDoc(ref, validLocation({ lat: 14.5995, lng: 120.9842 })));
    await assertSucceeds(updateDoc(ref, {
      accuracyM: 900,
      capturedAt: minutesFromNow(0),
      updatedAt: serverTimestamp(),
    }));

    const snap = await assertSucceeds(getDoc(ref));
    expect(snap.exists()).toBe(true);
    expect(snap.data().lat).toBe(14.5995);
    expect(snap.data().accuracyM).toBe(900);
    expect(snap.data().schemaVersion).toBe(1);

    await assertSucceeds(deleteDoc(ref));
  });

  test('a capturedAt an hour old is accepted (the write waited offline)', async () => {
    await assertSucceeds(setDoc(
      locationRef(dbFor(BOB)),
      validLocation({ capturedAt: minutesFromNow(-60) }),
    ));
  });

  test('integer coordinates and accuracy are accepted', async () => {
    await assertSucceeds(setDoc(
      locationRef(dbFor(BOB)),
      validLocation({ lat: 50, lng: -97, accuracyM: 0 }),
    ));
  });
});

describe('locations — other members', () => {
  test('another member can read one doc and list the collection', async () => {
    await seedLocation(BOB);
    const db = dbFor(ALICE);

    const snap = await assertSucceeds(getDoc(locationRef(db, BOB)));
    expect(snap.exists()).toBe(true);

    const list = await assertSucceeds(getDocs(locationsCol(db)));
    expect(list.size).toBe(1);
  });

  test('a member cannot create, update, or delete another member\'s doc', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'bases', BASE), baseDoc([ALICE, BOB, 'dave']));
    });
    await seedLocation(BOB);
    const db = dbFor('dave');

    await assertFails(setDoc(locationRef(db, BOB), validLocation()));
    await assertFails(updateDoc(locationRef(db, BOB), {
      lat: 0,
      updatedAt: serverTimestamp(),
    }));
    await assertFails(deleteDoc(locationRef(db, BOB)));
    await assertFails(setDoc(locationRef(db, CAROL), validLocation()));
  });

  test('the owner can delete another member\'s doc but cannot write it', async () => {
    await seedLocation(BOB);
    const db = dbFor(ALICE);

    await assertFails(setDoc(locationRef(db, BOB), validLocation()));
    await assertFails(updateDoc(locationRef(db, BOB), {
      lat: 0,
      updatedAt: serverTimestamp(),
    }));
    await assertSucceeds(deleteDoc(locationRef(db, BOB)));
  });
});

describe('locations — outsiders', () => {
  test('a non-member cannot read, list, or write', async () => {
    await seedLocation(BOB);
    const db = dbFor(CAROL);

    await assertFails(getDoc(locationRef(db, BOB)));
    await assertFails(getDocs(locationsCol(db)));
    await assertFails(setDoc(locationRef(db, CAROL), validLocation()));
    await assertFails(deleteDoc(locationRef(db, BOB)));
  });

  test('a signed-out user is denied everything', async () => {
    await seedLocation(BOB);
    const db = unauthDb();

    await assertFails(getDoc(locationRef(db, BOB)));
    await assertFails(getDocs(locationsCol(db)));
    await assertFails(setDoc(locationRef(db, BOB), validLocation()));
    await assertFails(deleteDoc(locationRef(db, BOB)));
  });

  test('a member taken out of memberUids cannot read or write; the owner can still delete', async () => {
    await seedLocation(BOB);
    await seedBase([ALICE]);
    const bob = dbFor(BOB);

    await assertFails(getDoc(locationRef(bob, BOB)));
    await assertFails(setDoc(locationRef(bob, BOB), validLocation()));
    await assertFails(deleteDoc(locationRef(bob, BOB)));

    await assertSucceeds(deleteDoc(locationRef(dbFor(ALICE), BOB)));
  });

  test('nothing works for a base that does not exist', async () => {
    const db = dbFor(BOB);
    const ref = doc(db, 'bases', 'missing', 'locations', BOB);

    await assertFails(getDoc(ref));
    await assertFails(setDoc(ref, validLocation()));
  });
});

describe('locations — shape', () => {
  const rejected = [
    ['an extra key', { nickname: 'Bob' }],
    ['lat above 90', { lat: 90.0001 }],
    ['lat below -90', { lat: -90.5 }],
    ['lng above 180', { lng: 180.5 }],
    ['lng below -180', { lng: -181 }],
    ['lat as a string', { lat: '35.6' }],
    ['negative accuracy', { accuracyM: -1 }],
    ['accuracy as a string', { accuracyM: '12' }],
    ['schemaVersion 2', { schemaVersion: 2 }],
    ['a client-chosen updatedAt', { updatedAt: minutesFromNow(0) }],
    ['capturedAt 10 minutes in the future', { capturedAt: minutesFromNow(10) }],
    ['capturedAt as a number', { capturedAt: Date.now() }],
  ];

  test.each(rejected)('rejects %s', async (_label, overrides) => {
    await assertFails(setDoc(locationRef(dbFor(BOB)), validLocation(overrides)));
  });

  test.each(['lat', 'lng', 'accuracyM', 'capturedAt', 'updatedAt', 'schemaVersion'])(
    'rejects a doc missing %s',
    async (key) => {
      const data = validLocation();
      delete data[key];
      await assertFails(setDoc(locationRef(dbFor(BOB)), data));
    },
  );

  test('an update that adds a key is rejected', async () => {
    const ref = locationRef(dbFor(BOB));
    await assertSucceeds(setDoc(ref, validLocation()));
    await assertFails(updateDoc(ref, {
      placeLabel: 'Shibuya',
      updatedAt: serverTimestamp(),
    }));
  });

  test('an update that keeps the old updatedAt is rejected', async () => {
    await seedLocation(BOB);
    await assertFails(updateDoc(locationRef(dbFor(BOB)), { lat: 10 }));
  });

  test('accepts a write with no liveUntil', async () => {
    await assertSucceeds(setDoc(locationRef(dbFor(BOB)), validLocation()));
  });

  test('accepts liveUntil two hours ahead', async () => {
    await assertSucceeds(setDoc(locationRef(dbFor(BOB)), validLocation({
      liveUntil: minutesFromNow(120),
    })));
  });

  test('rejects liveUntil more than two hours five minutes ahead', async () => {
    await assertFails(setDoc(locationRef(dbFor(BOB)), validLocation({
      liveUntil: minutesFromNow(126),
    })));
  });

  test('rejects liveUntil that is not a timestamp', async () => {
    await assertFails(setDoc(locationRef(dbFor(BOB)), validLocation({
      liveUntil: 'later',
    })));
  });
});

function requestRef(db, uid = BOB) {
  return doc(db, 'bases', BASE, 'locationRequests', uid);
}

function requestDoc(requestedAt = serverTimestamp()) {
  return { requestedAt, schemaVersion: 1 };
}

async function seedRequest(uid, requestedAt) {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(requestRef(ctx.firestore(), uid), {
      requestedAt,
      schemaVersion: 1,
    });
  });
}

describe('locationRequests', () => {
  test('a member creates their own request and other members can read it', async () => {
    await assertSucceeds(setDoc(requestRef(dbFor(BOB)), requestDoc()));
    await assertSucceeds(getDoc(requestRef(dbFor(ALICE), BOB)));
  });

  test('a non-member cannot read or create', async () => {
    await seedRequest(BOB, Timestamp.fromMillis(Date.now()));
    await assertFails(getDoc(requestRef(dbFor(CAROL), BOB)));
    await assertFails(setDoc(requestRef(dbFor(CAROL)), requestDoc()));
  });

  test('the doc id has to be the signed-in member', async () => {
    await assertFails(setDoc(requestRef(dbFor(BOB), ALICE), requestDoc()));
  });

  test('an update inside five minutes is rejected', async () => {
    await seedRequest(BOB, Timestamp.fromMillis(Date.now()));
    await assertFails(updateDoc(requestRef(dbFor(BOB)), requestDoc()));
  });

  test('an update after five minutes is allowed', async () => {
    await seedRequest(BOB, Timestamp.fromMillis(Date.now() - 6 * 60 * 1000));
    await assertSucceeds(updateDoc(requestRef(dbFor(BOB)), requestDoc()));
  });

  test('a client timestamp, an extra field, and delete are rejected', async () => {
    await assertFails(setDoc(requestRef(dbFor(BOB)), requestDoc(
      Timestamp.fromMillis(Date.now()),
    )));
    await assertFails(setDoc(requestRef(dbFor(BOB)), {
      requestedAt: serverTimestamp(),
      schemaVersion: 1,
      note: 'hi',
    }));
    await seedRequest(BOB, Timestamp.fromMillis(Date.now() - 6 * 60 * 1000));
    await assertFails(deleteDoc(requestRef(dbFor(BOB))));
  });
});
