import { setGlobalOptions } from 'firebase-functions/v2';

/**
 * All server code runs in Johannesburg, next to the Firestore database.
 * The Flutter app must call functions in the same region (app/lib/config/env.dart).
 */
export const REGION = 'africa-south1';

setGlobalOptions({
  region: REGION,
  // Keep costs predictable while small. Raise when real traffic needs it.
  maxInstances: 10,
});
