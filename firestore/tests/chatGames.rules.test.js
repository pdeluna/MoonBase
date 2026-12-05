/**
 * MoonBase firestore.rules — chat games (offline/local results).
 *
 * Server results are Admin-written and bypass rules; those are covered by
 * functions/test/emulator/playChatGame.test.ts.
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
const { doc, setDoc, deleteDoc, Timestamp } = require('firebase/firestore');

const PROJECT_ID = 'demo-moonbase';
const RULES_PATH = path.resolve(__dirname, '..', '..', 'firestore.rules');
const CASES = JSON.parse(
  fs.readFileSync(
    path.resolve(__dirname, '..', '..', 'fixtures', 'chat_game_cases.json'),
    'utf8',
  ),
);

// Rules check shape and consistency, not everything the app and server check.
const RULES_CANNOT_CHECK = new Set(['pick, case-insensitive duplicate']);

const ALICE = 'alice'; // owner
const BOB = 'bob'; // member
const BASE = 'base1';

let testEnv;

function dbFor(uid) {
  return testEnv.authenticatedContext(uid).firestore();
}

function msgRef(db, id) {
  return doc(db, 'bases', BASE, 'messages', id);
}

function slug(name) {
  return name.replace(/[^a-z0-9]+/gi, '-');
}

function gameMessage(authorUid, game, extra = {}) {
  return {
    authorUid,
    text: 'game',
    createdAt: Timestamp.fromMillis(1_700_000_000_200),
    schemaVersion: 1,
    mediaPaths: [],
    game,
    ...extra,
  };
}

/** Builds a consistent local game from a wire request (first option, all 1s, heads). */
function localGameFromWire(req, overrides = {}) {
  const base = { kind: req.kind, source: 'local', playedAt: Timestamp.now() };
  if (req.prompt !== undefined) base.prompt = req.prompt;
  let shaped;
  switch (req.kind) {
    case 'coin':
      shaped = { input: {}, result: { face: 'heads' } };
      break;
    case 'dice': {
      const rolls = Array.from({ length: Math.max(req.count, 0) }, () => 1);
      shaped = {
        input: { count: req.count, sides: req.sides },
        result: { rolls, total: rolls.length },
      };
      break;
    }
    case 'pick':
      shaped = {
        input: { options: req.options },
        result: { index: 0, choice: req.options[0] },
      };
      break;
    default:
      shaped = { input: {}, result: {} };
  }
  return { ...base, ...shaped, ...overrides };
}

const DICE_2D6 = { kind: 'dice', count: 2, sides: 6 };
const PICK_3 = { kind: 'pick', options: ['Tacos', 'Pizza', 'Sushi'] };

beforeAll(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      rules: fs.readFileSync(RULES_PATH, 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});

afterAll(async () => {
  if (testEnv) await testEnv.cleanup();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'bases', BASE), {
      name: 'Family',
      ownerUid: ALICE,
      memberUids: [ALICE, BOB],
      createdAt: Timestamp.fromMillis(1_700_000_000_000),
      schemaVersion: 1,
    });
  });
});

describe('shared cases as local games', () => {
  for (const c of CASES.valid) {
    test(`allows: ${c.name}`, async () => {
      await assertSucceeds(
        setDoc(msgRef(dbFor(BOB), `v-${slug(c.name)}`), gameMessage(BOB, localGameFromWire(c.request))),
      );
    });
  }
  for (const c of CASES.invalid) {
    if (RULES_CANNOT_CHECK.has(c.name)) continue;
    test(`denies: ${c.name}`, async () => {
      await assertFails(
        setDoc(msgRef(dbFor(BOB), `i-${slug(c.name)}`), gameMessage(BOB, localGameFromWire(c.request))),
      );
    });
  }
});

describe('local game consistency', () => {
  test('denies source server from a client', async () => {
    await assertFails(
      setDoc(msgRef(dbFor(BOB), 'forged'), gameMessage(BOB, localGameFromWire(DICE_2D6, { source: 'server' }))),
    );
  });

  test('denies a roll count that does not match the dice count', async () => {
    const game = localGameFromWire(DICE_2D6, { result: { rolls: [1], total: 1 } });
    await assertFails(setDoc(msgRef(dbFor(BOB), 'short'), gameMessage(BOB, game)));
  });

  test('denies a total above count * sides', async () => {
    const game = localGameFromWire(DICE_2D6, { result: { rolls: [6, 6], total: 13 } });
    await assertFails(setDoc(msgRef(dbFor(BOB), 'big'), gameMessage(BOB, game)));
  });

  test('denies a pick whose choice is not options[index]', async () => {
    const game = localGameFromWire(PICK_3, { result: { index: 1, choice: 'Tacos' } });
    await assertFails(setDoc(msgRef(dbFor(BOB), 'mismatch'), gameMessage(BOB, game)));
  });

  test('denies a pick index out of range', async () => {
    const game = localGameFromWire(PICK_3, { result: { index: 3, choice: 'Tacos' } });
    await assertFails(setDoc(msgRef(dbFor(BOB), 'range'), gameMessage(BOB, game)));
  });

  test('allows playedAt a minute ahead (clock skew)', async () => {
    const game = localGameFromWire(DICE_2D6, { playedAt: Timestamp.fromMillis(Date.now() + 60_000) });
    await assertSucceeds(setDoc(msgRef(dbFor(BOB), 'skew'), gameMessage(BOB, game)));
  });

  test('denies playedAt an hour ahead', async () => {
    const game = localGameFromWire(DICE_2D6, { playedAt: Timestamp.fromMillis(Date.now() + 3_600_000) });
    await assertFails(setDoc(msgRef(dbFor(BOB), 'future'), gameMessage(BOB, game)));
  });

  test('denies a missing playedAt', async () => {
    const game = localGameFromWire(DICE_2D6);
    delete game.playedAt;
    await assertFails(setDoc(msgRef(dbFor(BOB), 'noTime'), gameMessage(BOB, game)));
  });

  test('denies an unknown key in game', async () => {
    const game = localGameFromWire(DICE_2D6, { seed: 42 });
    await assertFails(setDoc(msgRef(dbFor(BOB), 'extra'), gameMessage(BOB, game)));
  });

  test('denies a game with media attached', async () => {
    const game = localGameFromWire(DICE_2D6);
    await assertFails(
      setDoc(
        msgRef(dbFor(BOB), 'media'),
        gameMessage(BOB, game, { mediaPaths: [`bases/${BASE}/media/abc.jpg`] }),
      ),
    );
  });

  test('denies a game with an .mp4 mediaPath', async () => {
    const game = localGameFromWire(DICE_2D6);
    await assertFails(
      setDoc(
        msgRef(dbFor(BOB), 'mediaMp4'),
        gameMessage(BOB, game, {
          mediaPaths: [
            `bases/${BASE}/media/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee.mp4`,
          ],
        }),
      ),
    );
  });

  test('still allows a plain message with no game', async () => {
    const plain = gameMessage(BOB, undefined);
    delete plain.game;
    await assertSucceeds(setDoc(msgRef(dbFor(BOB), 'plain'), plain));
  });
});

describe('deleting game messages', () => {
  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(msgRef(ctx.firestore(), 'g1'), gameMessage(BOB, localGameFromWire(DICE_2D6)));
      const plain = gameMessage(BOB, undefined);
      delete plain.game;
      await setDoc(msgRef(ctx.firestore(), 'p1'), plain);
    });
  });

  test('the author cannot delete their own game message', async () => {
    await assertFails(deleteDoc(msgRef(dbFor(BOB), 'g1')));
  });

  test('the base owner can delete a game message', async () => {
    await assertSucceeds(deleteDoc(msgRef(dbFor(ALICE), 'g1')));
  });

  test('the author can still delete a plain message', async () => {
    await assertSucceeds(deleteDoc(msgRef(dbFor(BOB), 'p1')));
  });
});
