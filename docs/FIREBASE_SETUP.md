# BEYOND 11 – Firebase Setup Guide

## 1. Create Firebase Project
1. Go to the [Firebase Console](https://console.firebase.google.com/) and create a project (e.g., `beyond-11-official`).
2. Enable **Authentication** → **Email/Password** provider.
3. Create **Cloud Firestore** in production mode.
4. Enable **Firebase Storage**.
5. Enable **Firebase Cloud Messaging (FCM)**.

## 2. Configure Flutter App (No Hardcoded Secrets)
Option A (Recommended): Run `flutterfire configure`:
```bash
dart pub global activate flutterfire_cli
flutterfire configure
```
And place `google-services.json` in `android/app/google-services.json`.

Option B: Pass environment variables via `--dart-define-from-file=.env.json`:
```json
{
  "FIREBASE_API_KEY": "your-api-key",
  "FIREBASE_APP_ID": "your-app-id",
  "FIREBASE_MESSAGING_SENDER_ID": "your-sender-id",
  "FIREBASE_PROJECT_ID": "your-project-id",
  "FIREBASE_STORAGE_BUCKET": "your-project.appspot.com"
}
```
Run with:
```bash
flutter run --dart-define-from-file=.env.json
```

## 3. Deploy Security Rules & Cloud Functions
```bash
firebase deploy --only firestore:rules,storage
cd firebase/functions && npm install && npm run deploy
```

## 4. Bootstrap the ONLY Super Admin (AK – Jersey #33)
1. Create AK's user in Firebase Console → Authentication → Add User.
2. Assign the `super_admin` custom claim once using the Firebase Admin SDK (node script or Cloud Shell):
```js
const admin = require('firebase-admin');
admin.initializeApp();
admin.auth().setCustomUserClaims('<AK_UID>', { role: 'super_admin', jerseyNumber: 33 });
```
3. Create `/users/<AK_UID>` in Firestore:
```json
{
  "uid": "<AK_UID>",
  "email": "ak@beyond11.com",
  "displayName": "AK",
  "role": "super_admin",
  "jerseyNumber": 33,
  "isActive": true
}
```
No other user can ever receive `super_admin` claims or write permissions.
