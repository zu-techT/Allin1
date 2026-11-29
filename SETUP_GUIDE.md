# RIDOVEXA Cloud Setup Guide (Railway + PostgreSQL + Firebase Auth & FCM)

## Architecture Overview
- **`server/`**: Node.js + Express + PostgreSQL backend, Live User Web App (`/app`), and Admin Panel (`/admin`) designed for Railway.
- **`custom_files/`**: Hybrid Flutter + Android APK (`OrderAccessibilityService.kt` + `WebView` Live Bridge + Native Offline Fallback + Google Sign-In + FCM Push Notifications).

---

## Step 1: Deploy Backend, PostgreSQL & Admin Panel on Railway
1. Go to [Railway](https://railway.app) and create a **New Project → Deploy from GitHub repo** (`zu-techT/Allin1`).
2. Open the service **Settings → Root Directory** and set it to:
   ```
   server
   ```
3. In the same Railway project, click **+ New → Database → Add PostgreSQL**. Railway automatically links `DATABASE_URL`.
4. Add these **Variables** to your Node service on Railway:
   - `JWT_SECRET`: Any long random string (e.g., 48+ random chars)
   - `ADMIN_EMAIL`: Your admin login email (e.g., `admin@ridovexa.com`)
   - `ADMIN_PASSWORD`: Strong admin password
   - `ADMIN_EMAILS`: Comma-separated Google emails allowed admin access
5. Deploy! Once live, note your public Railway URL (e.g., `https://ridovexa-production.up.railway.app`):
   - **Live User Web App**: `https://your-app.up.railway.app/app`
   - **Admin Panel**: `https://your-app.up.railway.app/admin`
   - **Health Check**: `https://your-app.up.railway.app/api/health`

---

## Step 2: Connect Firebase (Google Login + Push Notifications FCM)
1. Create a project in [Firebase Console](https://console.firebase.google.com).
2. Enable **Authentication → Sign-in method → Google**.
   - Add your Railway domain (`your-app.up.railway.app`) under **Authentication → Settings → Authorized domains**.
3. Enable **Cloud Messaging (FCM)**.
4. Add an **Android App** with package name:
   ```
   com.autoaccept.ride_auto_accept
   ```
   - Add your keystore SHA-1/SHA-256 fingerprints so Google Sign-In works in release APKs.
   - Fetch/download `google-services.json` (or run `npx -y firebase-tools@latest apps:sdkconfig ANDROID <APP_ID> --project <PROJECT_ID>`).
   - Either:
     - Place it at `custom_files/android/google-services.json`, OR
     - Paste its contents into GitHub Repo **Settings → Secrets → Actions → `GOOGLE_SERVICES_JSON`**.
5. Generate a **Firebase Service Account Key** (`Project Settings → Service accounts → Generate new private key`).
   - Paste the JSON content into Railway variable `FIREBASE_SERVICE_ACCOUNT_JSON`.
6. Register a **Web App** in Firebase Project Settings and set these Railway variables (for Google Sign-In in browsers):
   - `FIREBASE_API_KEY`
   - `FIREBASE_AUTH_DOMAIN`
   - `FIREBASE_PROJECT_ID`
   - `FIREBASE_STORAGE_BUCKET`
   - `FIREBASE_MESSAGING_SENDER_ID`
   - `FIREBASE_APP_ID`

---

## Step 3: Connect APK to Live Railway Web App
You have two ways to point the Android APK to your Railway URL:
- **Option A (Automatic in APK builds)**: Add GitHub Repo **Settings → Variables → Actions → `RIDOVEXA_SERVER_URL`** = `https://your-app.up.railway.app`.
- **Option B (Inside the App)**: Open **Profile → Google Account & Live Web Sync**, paste your Railway URL, and tap **Connect & Open Live Web App**.

Once connected, any changes you make in `server/public/app/` (UI/features) or in `/admin` (Maintenance, Force APK Update, Live Banners, Subscriptions, Driver App Keywords & Kill Switches, FCM Push Notifications) update inside the installed Android app **live without reinstalling the APK**.
