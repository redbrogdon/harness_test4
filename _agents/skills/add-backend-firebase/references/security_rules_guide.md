# Firebase Security Rules Authoring & Red-Team Audit Guide

> **Delegation Mandate:** Whenever creating or modifying `firebase/firestore.rules` or `firebase/storage.rules`, delegate rules authoring to `firebase-rules-specialist` and validate with `security-auditor`. Follow this guide directly when acting inside `firebase-rules-specialist`.

---

## 1. Non-Negotiable Authoring Principles

1. **Default-Deny Catch-All Always Present:**
   Every `firestore.rules` and `storage.rules` file MUST retain a catch-all `allow read, write: if false;` block so newly added collections or buckets never accidentally become world-readable.
2. **Never Ship `if true` or Time-Bombed Rules:**
   Use the **Firebase Local Emulator Suite** locally (`USE_EMULATORS=true`), never permissive cloud rules.
3. **Split Coarse `read` and `write` Operations:**
   - Split `read` into **`get`** (single document fetch) and **`list`** (collection queries).
   - Split `write` into **`create`**, **`update`**, and **`delete`**.
4. **Bound Every `list` Query (`request.query.limit`):**
   Unbounded collection reads allow malicious clients to scrape thousands of documents in one query, inflating billing and leaking data:
   ```cel
   allow list: if isSignedIn()
     && resource.data.ownerId == request.auth.uid
     && request.query.limit != null
     && request.query.limit <= 50;
   ```
5. **Enforce Schema Allowlists (`hasOnly` + `hasAll`), Types, and Size Bounds:**
   Never validate only individual fields without restricting extra fields—otherwise an attacker can attach arbitrary megabyte payloads or privilege flags (`isAdmin: true`) alongside valid fields:
   ```cel
   function isValidTaskPayload(data) {
     return data.keys().hasAll(['ownerId', 'title', 'completed', 'createdAt', 'updatedAt'])
       && data.keys().hasOnly(['ownerId', 'title', 'notes', 'completed', 'createdAt', 'updatedAt'])
       && data.ownerId is string
       && data.title is string && data.title.size() >= 1 && data.title.size() <= 140
       && (!('notes' in data) || (data.notes is string && data.notes.size() <= 2000))
       && data.completed is bool
       && data.createdAt is timestamp
       && data.updatedAt is timestamp;
   }
   ```
6. **Prevent the "Update Bypass" (Ownership & Timestamp Immutability):**
   On `create`, assert `request.resource.data.ownerId == request.auth.uid` and `request.resource.data.createdAt == request.time`.
   On `update`, you MUST check **both** existing ownership (`resource.data.ownerId == request.auth.uid`) **and** immutability of sensitive fields:
   ```cel
   allow update: if isSignedIn()
     && resource.data.ownerId == request.auth.uid
     && request.resource.data.ownerId == resource.data.ownerId
     && request.resource.data.createdAt == resource.data.createdAt
     && request.resource.data.updatedAt == request.time
     && isValidTaskPayload(request.resource.data);
   ```
   Using `request.resource.data.diff(resource.data).affectedKeys().hasOnly(['title', 'notes', 'completed', 'updatedAt'])` is an excellent defense-in-depth check, **provided it is paired with `resource.data.ownerId == request.auth.uid`**.

---

## 2. Cloud Storage Rules Hardening (`firebase/storage.rules`)

Storage uploads bypass Firestore schema checks and can become malware hosting or egress bombs if left unconstrained:
- Scope user uploads under `/users/{userId}/...` and enforce `request.auth.uid == userId`.
- Enforce **strict byte limits** (`request.resource.size <= 5 * 1024 * 1024`).
- Enforce **strict MIME types** (`request.resource.contentType.matches('image/(jpeg|png|webp)')`).
- Bound path segment and filename lengths (`fileName.size() <= 128`).
- Disable directory listing (`allow list: if false;`) unless explicitly required and scoped to `isOwner(userId)`.

---

## 3. Red-Team Audit Checklist (`security-auditor` Rubric)

Before signing off at **Gate 3** or running `firebase deploy`, walk every `match` block through these 7 adversarial attacks:

| # | Attack Vector | What to Verify |
| :--- | :--- | :--- |
| 1 | **Update Escalation Bypass** | Can a user `create` a valid doc and then `update` `ownerId`, `role`, `planTier`, or `createdAt`? |
| 2 | **Identity vs. Field-Diff Confusion** | Does an `update` rule use `.diff(...).affectedKeys().hasOnly(...)` *without* verifying `resource.data.ownerId == request.auth.uid`? |
| 3 | **Self-Assigned Authority** | Are roles/entitlements read from `request.auth.token` custom claims or server-only admin collections (`allow write: if false;` for clients) rather than user-writable fields? |
| 4 | **Unbounded `list` Scraping** | Does every `allow list` require `request.query.limit != null && request.query.limit <= N` and filter by ownership/membership? |
| 5 | **Payload Bloat / Storage DoS** | Does every string/list/map field have `.size() <= MAX` bounds, and every Storage path enforce `request.resource.size` and `contentType`? |
| 6 | **Recursive Wildcard Bleed** | Remember that `match /orgs/{orgId}/{document=**}` applies `allow` rules to *all nested subcollections*! Prefer explicit subcollection matches (`match /orgs/{orgId}/members/{memberId}`). |
| 7 | **`get()` / `exists()` Call Quota** | Firestore allows at most 10 `get()`/`exists()` calls per single-doc request (20 for multi-doc). Prefer Firebase Auth custom claims or denormalized `memberIds` maps/arrays where appropriate. |

---

## 4. Automated Rules Unit Testing (`@firebase/rules-unit-testing`)

Always pair custom security rules with deterministic unit tests executed against the local Firestore (`127.0.0.1:8081`) and Storage (`127.0.0.1:9199`) emulators.

### Minimal Test Setup (`firebase/tests/firestore.rules.test.mjs`)

```js
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, it } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import { doc, getDoc, serverTimestamp, setDoc, updateDoc } from 'firebase/firestore';

let testEnv;

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: 'demo-app',
    firestore: {
      host: '127.0.0.1',
      port: 8081,
      rules: readFileSync('../firestore.rules', 'utf8'),
    },
  });
});

beforeEach(async () => {
  await testEnv.clearFirestore();
});

after(async () => {
  await testEnv.cleanup();
});

describe('Default-deny & ownership invariants', () => {
  it('blocks unauthenticated reads and writes on arbitrary collections', async () => {
    const anonDb = testEnv.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(anonDb, 'secrets/config')));
    await assertFails(setDoc(doc(anonDb, 'secrets/config'), { leaked: true }));
  });

  it('prevents an authenticated user from reading or mutating another user document', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'users/alice'), {
        displayName: 'Alice',
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      });
    });

    const bobDb = testEnv.authenticatedContext('bob').firestore();
    await assertFails(getDoc(doc(bobDb, 'users/alice')));
    await assertFails(updateDoc(doc(bobDb, 'users/alice'), { displayName: 'Pwned' }));
  });
});
```

### Running Rules Tests Locally

```bash
npx firebase-tools@latest emulators:exec \
  --only firestore,storage \
  --project demo-app \
  "npm --prefix firebase/tests test"
```
