// Intentionally fixed to a dedicated, non-production emulator project and loopback ports.
export const projectId='demo-blend-showcase';
export const authHost='http://127.0.0.1:9198';
export const firestoreHost='127.0.0.1:8288';
export const password='BlendDemo123!';
export function enforceLocal() {
  if ((process.env.GCLOUD_PROJECT && process.env.GCLOUD_PROJECT!==projectId)
      || (process.env.FIRESTORE_EMULATOR_HOST && process.env.FIRESTORE_EMULATOR_HOST!==firestoreHost)
      || (process.env.FIREBASE_AUTH_EMULATOR_HOST && process.env.FIREBASE_AUTH_EMULATOR_HOST!=='127.0.0.1:9198')) {
    throw Error('This script only supports the local demo-blend-showcase emulators.');
  }
  process.env.FIRESTORE_EMULATOR_HOST=firestoreHost;
  process.env.FIREBASE_AUTH_EMULATOR_HOST='127.0.0.1:9198';
}
export async function signIn(key,create=false) {
  const body={email:`${key}@blend.test`,password,returnSecureToken:true};
  const request=async action=>{
    const response=await fetch(`${authHost}/identitytoolkit.googleapis.com/v1/accounts:${action}?key=fake-api-key`,{
      method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)});
    return response.json();
  };
  let result=await request(create?'signUp':'signInWithPassword');
  if(create&&result.error?.message==='EMAIL_EXISTS') result=await request('signInWithPassword');
  if(!result.localId) throw Error(result.error?.message??'Local sign-in failed');
  return result;
}
