// Shared by seed.mjs and cleanup.mjs: the live project's client config and the seeded accounts file.
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { randomBytes } from 'node:crypto';

export const accountsFile = new URL('./accounts.local.json', import.meta.url);

/// The same public client config the iOS app uses, read from the git-ignored GoogleService-Info.plist.
export function firebaseConfig() {
  if (process.env.SEED_EMULATOR === '1') return { apiKey: 'fake-api-key', projectId: 'demo-blend-seed', appId: '1:0:web:0' };
  const plist = new URL('../../blend-project/GoogleService-Info.plist', import.meta.url).pathname;
  const info = JSON.parse(execFileSync('plutil', ['-convert', 'json', '-o', '-', plist], { encoding: 'utf8' }));
  return { apiKey: info.API_KEY, projectId: info.PROJECT_ID, appId: info.GOOGLE_APP_ID, storageBucket: info.STORAGE_BUCKET };
}

/// Seeded accounts and their shared password. Git-ignored; needed to clean up later.
export function loadAccounts() {
  if (existsSync(accountsFile)) return JSON.parse(readFileSync(accountsFile, 'utf8'));
  return { password: `Blend-${randomBytes(9).toString('base64url')}`, users: {} };
}

export const saveAccounts = accounts => writeFileSync(accountsFile, JSON.stringify(accounts, null, 2));

/// SEED_EMULATOR=1 rehearses against local emulators (Auth 9099, Firestore 8080) instead of the live project.
export async function connectEmulatorsIfRequested(auth, db) {
  if (process.env.SEED_EMULATOR !== '1') return false;
  const { connectAuthEmulator } = await import('firebase/auth');
  const { connectFirestoreEmulator } = await import('firebase/firestore');
  connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
  connectFirestoreEmulator(db, '127.0.0.1', 8080);
  return true;
}
