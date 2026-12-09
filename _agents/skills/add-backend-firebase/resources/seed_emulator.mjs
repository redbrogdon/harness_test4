/**
 * Deterministic local Firebase Emulator seed script (`npm --prefix firebase run seed`).
 *
 * Safety invariant: refuses to execute unless targeting loopback (`127.0.0.1` / `localhost`)
 * so local seed data can never accidentally mutate a live cloud project.
 */

process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';
process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8081';

import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';

const PROJECT_ID = process.env.GCLOUD_PROJECT ?? 'demo-app';

/**
 * Ensures emulator host variables point strictly to loopback addresses.
 *
 * @param {string} name Environment variable name.
 * @param {string | undefined} value Configured host:port string.
 */
function assertLoopbackHost(name, value) {
  if (!value || (!value.startsWith('127.0.0.1:') && !value.startsWith('localhost:'))) {
    throw new Error(
      `Refusing to seed: ${name} ("${value ?? ''}") must point to 127.0.0.1 or localhost.`,
    );
  }
}

async function seedLocalEmulators() {
  assertLoopbackHost('FIREBASE_AUTH_EMULATOR_HOST', process.env.FIREBASE_AUTH_EMULATOR_HOST);
  assertLoopbackHost('FIRESTORE_EMULATOR_HOST', process.env.FIRESTORE_EMULATOR_HOST);

  const app = initializeApp({ projectId: PROJECT_ID });
  const auth = getAuth(app);
  const db = getFirestore(app);

  const demoUsers = [
    {
      uid: 'demo_alice',
      email: 'alice@example.test',
      password: 'demo-password-123',
      displayName: 'Alice Demo',
    },
    {
      uid: 'demo_bob',
      email: 'bob@example.test',
      password: 'demo-password-123',
      displayName: 'Bob Demo',
    },
  ];

  for (const user of demoUsers) {
    try {
      await auth.updateUser(user.uid, user);
    } catch {
      await auth.createUser(user);
    }

    await db.collection('users').doc(user.uid).set(
      {
        displayName: user.displayName,
        email: user.email,
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
  }

  console.log(
    `Seeded ${demoUsers.length} local demo users into project "${PROJECT_ID}" ` +
      `(Auth: ${process.env.FIREBASE_AUTH_EMULATOR_HOST}, Firestore: ${process.env.FIRESTORE_EMULATOR_HOST}).`,
  );
}

seedLocalEmulators().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});
