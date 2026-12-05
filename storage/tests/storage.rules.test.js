/**
 * MoonBase storage.rules — emulator unit tests.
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
  ref,
  uploadBytes,
  getBytes,
  deleteObject,
} = require('firebase/storage');

const PROJECT_ID = 'demo-moonbase';
const RULES_PATH = path.resolve(__dirname, '..', '..', 'storage.rules');

const ALICE = 'alice';
const BASE = 'base1';
const JPG_PATH = `bases/${BASE}/media/photo.jpg`;
const MP4_PATH = `bases/${BASE}/media/clip.mp4`;
const POSTER_PATH =
  `bases/${BASE}/media/550e8400-e29b-41d4-a716-446655440000.poster.jpg`;
const OUTSIDE_PATH = `bases/${BASE}/not-media/photo.jpg`;

/** Image ceiling mirrored from storage.rules (< 10 MB). */
const MAX_JPG_BYTES = 10 * 1024 * 1024;
/** Video ceiling mirrored from storage.rules (< 50 MB). */
const MAX_MP4_BYTES = 50 * 1024 * 1024;
/** Poster ceiling mirrored from storage.rules (< 1 MB). */
const MAX_POSTER_BYTES = 1 * 1024 * 1024;

let testEnv;

function rulesContent() {
  return fs.readFileSync(RULES_PATH, 'utf8');
}

function smallJpegBytes() {
  // Minimal payload; content-type is what the rules inspect, not magic bytes.
  return new Uint8Array([0xff, 0xd8, 0xff, 0xd9]);
}

function smallVideoBytes() {
  return new Uint8Array([0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70]);
}

function oversizedJpgBytes() {
  return new Uint8Array(MAX_JPG_BYTES);
}

function oversizedMp4Bytes() {
  return new Uint8Array(MAX_MP4_BYTES);
}

function aliceStorage() {
  return testEnv.authenticatedContext(ALICE).storage();
}

function anonStorage() {
  return testEnv.unauthenticatedContext().storage();
}

async function seedMediaObject(objectPath = JPG_PATH, contentType = 'image/jpeg') {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await uploadBytes(ref(ctx.storage(), objectPath), smallJpegBytes(), {
      contentType,
    });
  });
}

beforeAll(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    storage: {
      rules: rulesContent(),
      host: '127.0.0.1',
      port: 9199,
    },
  });
});

afterAll(async () => {
  if (testEnv) {
    await testEnv.cleanup();
  }
});

afterEach(async () => {
  await testEnv.clearStorage();
});

describe('storage.rules media path', () => {
  test('1 signed-in upload under media path (small image/jpeg) succeeds', async () => {
    await assertSucceeds(
      uploadBytes(ref(aliceStorage(), JPG_PATH), smallJpegBytes(), {
        contentType: 'image/jpeg',
      }),
    );
  });

  test('2 anonymous upload denied', async () => {
    await assertFails(
      uploadBytes(ref(anonStorage(), JPG_PATH), smallJpegBytes(), {
        contentType: 'image/jpeg',
      }),
    );
  });

  test('3 signed-in oversized jpg (>= 10 MB) denied', async () => {
    await assertFails(
      uploadBytes(ref(aliceStorage(), JPG_PATH), oversizedJpgBytes(), {
        contentType: 'image/jpeg',
      }),
    );
  });

  test('4 signed-in non-image content-type on .jpg denied', async () => {
    await assertFails(
      uploadBytes(ref(aliceStorage(), JPG_PATH), smallJpegBytes(), {
        contentType: 'application/pdf',
      }),
    );
  });

  test('5 otherwise-valid write outside media path denied (path only)', async () => {
    await assertFails(
      uploadBytes(ref(aliceStorage(), OUTSIDE_PATH), smallJpegBytes(), {
        contentType: 'image/jpeg',
      }),
    );
  });

  test('6 signed-in read of seeded media object succeeds', async () => {
    await seedMediaObject();
    await assertSucceeds(getBytes(ref(aliceStorage(), JPG_PATH)));
  });

  test('7 anonymous read of seeded media object denied', async () => {
    await seedMediaObject();
    await assertFails(getBytes(ref(anonStorage(), JPG_PATH)));
  });

  test('8 signed-in delete under media path denied (MVP)', async () => {
    await seedMediaObject();
    await assertFails(deleteObject(ref(aliceStorage(), JPG_PATH)));
  });

  test('9 .mp4 + video/mp4 under 50 MB allowed', async () => {
    await assertSucceeds(
      uploadBytes(ref(aliceStorage(), MP4_PATH), smallVideoBytes(), {
        contentType: 'video/mp4',
      }),
    );
  });

  test('10 .mp4 with image/jpeg denied', async () => {
    await assertFails(
      uploadBytes(ref(aliceStorage(), MP4_PATH), smallJpegBytes(), {
        contentType: 'image/jpeg',
      }),
    );
  });

  test('11 .jpg with video/mp4 denied', async () => {
    await assertFails(
      uploadBytes(ref(aliceStorage(), JPG_PATH), smallVideoBytes(), {
        contentType: 'video/mp4',
      }),
    );
  });

  test('12 .mp4 at or above 50 MB denied', async () => {
    await assertFails(
      uploadBytes(ref(aliceStorage(), MP4_PATH), oversizedMp4Bytes(), {
        contentType: 'video/mp4',
      }),
    );
  });

  test('13 unauthenticated .mp4 upload denied', async () => {
    await assertFails(
      uploadBytes(ref(anonStorage(), MP4_PATH), smallVideoBytes(), {
        contentType: 'video/mp4',
      }),
    );
  });

  test('14 signed-in delete of .mp4 denied', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await uploadBytes(ref(ctx.storage(), MP4_PATH), smallVideoBytes(), {
        contentType: 'video/mp4',
      });
    });
    await assertFails(deleteObject(ref(aliceStorage(), MP4_PATH)));
  });

  test('15 .poster.jpg as image/jpeg under 1 MB allowed', async () => {
    await assertSucceeds(
      uploadBytes(ref(aliceStorage(), POSTER_PATH), smallJpegBytes(), {
        contentType: 'image/jpeg',
      }),
    );
  });

  test('16 .poster.jpg at or above 1 MB denied', async () => {
    await assertFails(
      uploadBytes(
        ref(aliceStorage(), POSTER_PATH),
        new Uint8Array(MAX_POSTER_BYTES),
        { contentType: 'image/jpeg' },
      ),
    );
  });

  test('17 .poster.jpg as video/mp4 denied', async () => {
    await assertFails(
      uploadBytes(ref(aliceStorage(), POSTER_PATH), smallVideoBytes(), {
        contentType: 'video/mp4',
      }),
    );
  });

  test('18 unauthenticated .poster.jpg upload denied', async () => {
    await assertFails(
      uploadBytes(ref(anonStorage(), POSTER_PATH), smallJpegBytes(), {
        contentType: 'image/jpeg',
      }),
    );
  });
});
