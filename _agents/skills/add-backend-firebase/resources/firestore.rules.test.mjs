import { readFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { after, before, beforeEach, describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';

const __dirname = dirname(fileURLToPath(import.meta.url));
const PROJECT_ID = 'demo-app';

/**
 * Resolves the active Firestore Emulator host/port, defaulting to 127.0.0.1:8081
 * (matching root `firebase.json` so port 8080 remains free for Cloud Run).
 */
function parseFirestoreEmulatorEndpoint() {
  const raw = process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8081';
  const [host, portText] = raw.split(':');
  return { host: host || '127.0.0.1', port: Number(portText || '8081') };
}

describe('Firestore Security Rules (firestore.rules)', () => {
  /** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
  let testEnv;

  before(async () => {
    const rules = await readFile(
      resolve(__dirname, '../firestore.rules'),
      'utf8',
    );
    const { host, port } = parseFirestoreEmulatorEndpoint();
    testEnv = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: { rules, host, port },
    });
  });

  beforeEach(async () => {
    await testEnv.clearFirestore();
  });

  after(async () => {
    if (testEnv) {
      await testEnv.cleanup();
    }
  });

  it('denies unauthenticated reads and writes on arbitrary paths by default', async () => {
    const anonDb = testEnv.unauthenticatedContext().firestore();
    await assertFails(anonDb.collection('unknown_collection').doc('doc1').get());
    await assertFails(
      anonDb.collection('unknown_collection').doc('doc1').set({ foo: 'bar' }),
    );
  });

  it('denies authenticated reads and writes to undeclared collections (catch-all default-deny)', async () => {
    const aliceDb = testEnv.authenticatedContext('user_alice').firestore();
    await assertFails(aliceDb.collection('undeclared').doc('doc1').get());
    await assertFails(
      aliceDb.collection('undeclared').doc('doc1').set({ ownerId: 'user_alice' }),
    );
  });

  /**
   * Template example: once `firebase-rules-specialist` adds a domain collection
   * in `firebase/firestore.rules`, add positive (`assertSucceeds`) and negative
   * (`assertFails`) tests covering:
   *  1. Unauthenticated access denied
   *  2. Cross-user read/update/delete denied (`user_bob` touching `user_alice`)
   *  3. Unbounded `list` queries without `.limit(<= 50)` denied
   *  4. Unexpected extra fields (`hasOnly`) or mutated `ownerId` denied
   *  5. Valid owner create/get/bounded-list/update allowed (`assertSucceeds`)
   */
  it('verifies seed setup helper works via withSecurityRulesDisabled', async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await assertSucceeds(
        context.firestore().collection('_healthcheck').doc('seed').set({
          seededBy: 'test-harness',
        }),
      );
    });
  });
});
