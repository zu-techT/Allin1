(function () {
  'use strict';

  const STRINGS = {
    en: {
      smart_dispatch: 'AUTOMATIC ACCEPT • SMART DISPATCH',
      acc_service: 'Accessibility Service',
      acc_active_sub: 'Background auto scanning active',
      acc_inactive_sub: 'Tap here to turn ON service',
      active_badge: 'ACTIVE',
      enable_badge: 'ENABLE',
      quick_open_apps: 'Direct Open Driver Apps',
      today_orders: 'Today Orders',
      min_fare: 'Min Fare',
      pickup_range: 'Pickup Range',
      drop_range: 'Drop Range',
      km: 'km',
      swipe_mode: 'Swipe Accept Mode',
      tap_mode: 'Tap Accept Mode',
      min_fare_title: 'Minimum Fare Filter (₹)',
      min_fare_auto_off: 'Auto-OFF because Drop Location is ON',
      drop_loc_title: 'Drop Location Area Filter',
      drop_loc_sub: 'Minimum Fare turns OFF automatically when ON',
      drop_loc_hint: 'Enter area (e.g. Hoodi, Whitefield)',
      nav_home: 'Home',
      nav_orders: 'Orders',
      nav_logs: 'Logs',
      nav_profile: 'Profile',
      open_btn: 'Open',
      allow_btn: 'Allow',
      change_btn: 'Change',
      reset_btn: 'Reset',
      clear_btn: 'Clear',
      google_signin: 'Sign in with Google',
      google_signed_in: 'Google Account Connected',
      signout: 'Sign Out',
      notifications: 'Push Alerts & Announcements',
      no_orders: 'No orders have been auto-accepted yet',
      no_logs: 'No activity logs yet. Turn ON Accessibility service and open driver app.',
      banner_scan: 'Auto Scan & Accept Orders',
      banner_bg: 'Runs in Background (24×7)',
      setup_title: 'Select Your Setup',
      setup_save: 'Save & Apply',
      choose_lang: 'Choose App Language',
      perm_title: 'Service & Background Permissions',
      perm_acc: 'Accessibility Permission',
      perm_bat: '24×7 Background Battery',
      plan_label: 'Plan',
      global_paused: 'Paused remotely by Admin',
    },
    hi: {
      smart_dispatch: 'ऑटोमैटिक एक्सेप्ट • स्मार्ट डिस्पैच',
      acc_service: 'एक्सेसिबिलिटी सर्विस',
      acc_active_sub: 'बैकग्राउंड ऑटो स्कैनिंग चालू है',
      acc_inactive_sub: 'सर्विस चालू करने के लिए यहाँ टैप करें',
      active_badge: 'चालू है',
      enable_badge: 'चालू करें',
      quick_open_apps: 'ड्राइवर ऐप सीधे खोलें',
      today_orders: 'आज के ऑर्डर',
      min_fare: 'न्यूनतम किराया',
      pickup_range: 'पिकअप दूरी',
      drop_range: 'ड्रॉप दूरी',
      km: 'किमी',
      swipe_mode: 'स्वाइप एक्सेप्ट मोड',
      tap_mode: 'टैप एक्सेप्ट मोड',
      min_fare_title: 'न्यूनतम किराया फ़िल्टर (₹)',
      min_fare_auto_off: 'ड्रॉप लोकेशन चालू होने से यह ऑटो-बंद है',
      drop_loc_title: 'ड्रॉप लोकेशन क्षेत्र फ़िल्टर',
      drop_loc_sub: 'चालू करते ही न्यूनतम किराया अपने आप बंद हो जाएगा',
      drop_loc_hint: 'क्षेत्र का नाम लिखें (जैसे: हुडी, व्हाइटफील्ड)',
      nav_home: 'होम',
      nav_orders: 'ऑर्डर',
      nav_logs: 'लॉग्स',
      nav_profile: 'प्रोफ़ाइल',
      open_btn: 'खोलें',
      allow_btn: 'अनुमति दें',
      change_btn: 'बदलें',
      reset_btn: 'रीसेट',
      clear_btn: 'साफ़ करें',
      google_signin: 'Google से लॉगिन करें',
      google_signed_in: 'Google अकाउंट जुड़ा हुआ है',
      signout: 'लॉग आउट',
      notifications: 'अलर्ट और नोटिफिकेशन',
      no_orders: 'अभी तक कोई ऑर्डर एक्सेप्ट नहीं हुआ है',
      no_logs: 'कोई एक्टिविटी लॉग नहीं है। एक्सेसिबिलिटी सर्विस चालू करें।',
      banner_scan: 'ऑटो स्कैन और ऑर्डर एक्सेप्ट',
      banner_bg: 'बैकग्राउंड में चलता है (24×7)',
      setup_title: 'अपना सेटअप चुनें',
      setup_save: 'सेव करें',
      choose_lang: 'ऐप की भाषा चुनें',
      perm_title: 'सर्विस और बैकग्राउंड अनुमतियाँ',
      perm_acc: 'एक्सेसिबिलिटी अनुमति',
      perm_bat: '24×7 बैकग्राउंड बैटरी',
      plan_label: 'प्लान',
      global_paused: 'एडमिन द्वारा अस्थायी रूप से बंद',
    },
    kn: {
      smart_dispatch: 'ಆಟೋಮ್ಯಾಟಿಕ್ ಅಕ್ಸೆಪ್ಟ್ • ಸ್ಮಾರ್ಟ್ ಡಿಸ್ಪ್ಯಾಚ್',
      acc_service: 'ಆಕ್ಸೆಸಿಬಿಲಿಟಿ ಸೇವೆ',
      acc_active_sub: 'ಹಿನ್ನೆಲೆ ಆಟೋ ಸ್ಕ್ಯಾನಿಂಗ್ ಸಕ್ರಿಯವಾಗಿದೆ',
      acc_inactive_sub: 'ಸೇವೆಯನ್ನು ಆನ್ ಮಾಡಲು ಇಲ್ಲಿ ಟ್ಯಾಪ್ ಮಾಡಿ',
      active_badge: 'ಸಕ್ರಿಯ',
      enable_badge: 'ಆನ್ ಮಾಡಿ',
      quick_open_apps: 'ಡ್ರೈವರ್ ಆ್ಯಪ್‌ಗಳನ್ನು ನೇರವಾಗಿ ತೆರೆಯಿರಿ',
      today_orders: 'ಇಂದಿನ ಆರ್ಡರ್',
      min_fare: 'ಕನಿಷ್ಠ ದರ',
      pickup_range: 'ಪಿಕಪ್ ದೂರ',
      drop_range: 'ಡ್ರಾಪ್ ದೂರ',
      km: 'ಕಿ.ಮೀ',
      swipe_mode: 'ಸ್ವೈಪ್ ಅಕ್ಸೆಪ್ಟ್ ಮೋಡ್',
      tap_mode: 'ಟ್ಯಾಪ್ ಅಕ್ಸೆಪ್ಟ್ ಮೋಡ್',
      min_fare_title: 'ಕನಿಷ್ಠ ದರ ಫಿಲ್ಟರ್ (₹)',
      min_fare_auto_off: 'ಡ್ರಾಪ್ ಸ್ಥಳ ಆನ್ ಆಗಿರುವುದರಿಂದ ಸ್ವಯಂ-ಆಫ್ ಆಗಿದೆ',
      drop_loc_title: 'ಡ್ರಾಪ್ ಸ್ಥಳ ಪ್ರದೇಶ ಫಿಲ್ಟರ್',
      drop_loc_sub: 'ಆನ್ ಮಾಡಿದ ತಕ್ಷಣ ಕನಿಷ್ಠ ದರ ಆಫ್ ಆಗುತ್ತದೆ',
      drop_loc_hint: 'ಪ್ರದೇಶ ನಮೂದಿಸಿ (ಉದಾ: ಹೂಡಿ)',
      nav_home: 'ಮುಖಪುಟ',
      nav_orders: 'ಆರ್ಡರ್‌ಗಳು',
      nav_logs: 'ಲಾಗ್‌ಗಳು',
      nav_profile: 'ಪ್ರೊಫೈಲ್',
      open_btn: 'ತೆರೆಯಿರಿ',
      allow_btn: 'ಅನುಮತಿಸಿ',
      change_btn: 'ಬದಲಾಯಿಸಿ',
      reset_btn: 'ಮರುಹೊಂದಿಸಿ',
      clear_btn: 'ಅಳಿಸಿ',
      google_signin: 'Google ಮೂಲಕ ಸೈನ್ ಇನ್ ಮಾಡಿ',
      google_signed_in: 'Google ಖಾತೆ ಸಂಪರ್ಕಿತವಾಗಿದೆ',
      signout: 'ಸೈನ್ ಔಟ್',
      notifications: 'ಅಧಿಸೂಚನೆಗಳು',
      no_orders: 'ಇದುವರೆಗೆ ಯಾವುದೇ ಆರ್ಡರ್ ಸ್ವೀಕರಿಸಲಾಗಿಲ್ಲ',
      no_logs: 'ಯಾವುದೇ ಲಾಗ್ ಇಲ್ಲ.',
      banner_scan: 'ಆಟೋ ಸ್ಕ್ಯಾನ್ ಮತ್ತು ಆರ್ಡರ್ ಸ್ವೀಕಾರ',
      banner_bg: 'ಹಿನ್ನೆಲೆಯಲ್ಲಿ ಕಾರ್ಯನಿರ್ವಹಿಸುತ್ತದೆ (24×7)',
      setup_title: 'ನಿಮ್ಮ ಸೆಟಪ್ ಆಯ್ಕೆಮಾಡಿ',
      setup_save: 'ಉಳಿಸಿ',
      choose_lang: 'ಆ್ಯಪ್ ಭಾಷೆ ಆಯ್ಕೆಮಾಡಿ',
      perm_title: 'ಸೇವೆ ಮತ್ತು ಹಿನ್ನೆಲೆ ಅನುಮತಿಗಳು',
      perm_acc: 'ಆಕ್ಸೆಸಿಬಿಲಿಟಿ ಅನುಮತಿ',
      perm_bat: '24×7 ಹಿನ್ನೆಲೆ ಬ್ಯಾಟರಿ',
      plan_label: 'ಪ್ಲಾನ್',
      global_paused: 'ನಿರ್ವಾಹಕರಿಂದ ತಾತ್ಕಾಲಿಕವಾಗಿ ನಿಲ್ಲಿಸಲಾಗಿದೆ',
    },
    te: {
      smart_dispatch: 'ఆటోమేటిక్ యాక్సెప్ట్ • స్మార్ట్ డిస్పాచ్',
      acc_service: 'యాక్సెసిబిలిటీ సేవ',
      acc_active_sub: 'బ్యాక్‌గ్రౌండ్ ఆటో స్కానింగ్ యాక్టివ్‌గా ఉంది',
      acc_inactive_sub: 'సేవను ఆన్ చేయడానికి ఇక్కడ నొక్కండి',
      active_badge: 'యాక్టివ్',
      enable_badge: 'ఆన్ చేయండి',
      quick_open_apps: 'డ్రైవర్ యాప్‌లను నేరుగా తెరవండి',
      today_orders: 'నేటి ఆర్డర్లు',
      min_fare: 'కనీస ధర',
      pickup_range: 'పికప్ దూరం',
      drop_range: 'డ్రాಪ್ దూరం',
      km: 'కి.మీ',
      swipe_mode: 'స్వైప్ యాక్సెప్ట్ మోడ్',
      tap_mode: 'ట్యాప్ యాక్సెప్ట్ మోడ్',
      min_fare_title: 'కనీస ఛార్జీ ఫిల్టర్ (₹)',
      min_fare_auto_off: 'డ్రాప్ లొకేషన్ ఆన్‌లో ఉన్నందున ఆటో-ఆఫ్ అయింది',
      drop_loc_title: 'డ్రాప్ లొకేషన్ ఏరియా ఫిల్టర్',
      drop_loc_sub: 'ఆన్ చేసిన వెంటనే కనీస ఛార్జీ ఆఫ్ అవుతుంది',
      drop_loc_hint: 'ప్రాంతం నమోదు చేయండి (ఉదా: హూడి)',
      nav_home: 'హోమ్',
      nav_orders: 'ఆర్డర్లు',
      nav_logs: 'లాగ్స్',
      nav_profile: 'ప్రొఫైల్',
      open_btn: 'తెరవండి',
      allow_btn: 'అనుమతించు',
      change_btn: 'మార్చండి',
      reset_btn: 'రీసెట్',
      clear_btn: 'క్లియర్',
      google_signin: 'Google తో సైన్ ఇన్ చేయండి',
      google_signed_in: 'Google ఖాతా కనెక్ట్ చేయబడింది',
      signout: 'సైన్ అవుట్',
      notifications: 'నోటిఫికేషన్లు',
      no_orders: 'ఇప్పటివరకు ఏ ఆర్డర్ అంగీకరించబడలేదు',
      no_logs: 'లాగ్స్ లేవు.',
      banner_scan: 'ఆటో స్కాన్ & ఆర్డర్ అంగీకారం',
      banner_bg: 'బ్యాక్‌గ్రౌండ్‌లో నడుస్తుంది (24×7)',
      setup_title: 'మీ సెటప్ ఎంచుకోండి',
      setup_save: 'సేవ్ చేయండి',
      choose_lang: 'యాప్ భాషను ఎంచుకోండి',
      perm_title: 'సేవ & బ్యాక్‌గ్రౌండ్ అనుమతులు',
      perm_acc: 'యాక్సెసిబిలిటీ అనుమతి',
      perm_bat: '24×7 బ్యాక్‌గ్రౌండ్ బ్యాటరీ',
      plan_label: 'ప్లాన్',
      global_paused: 'అడ్మిన్ ద్వారా తాత్కాలಿಕంగా నిలిపివేయబడింది',
    },
  };

  const LANGS = [
    { code: 'en', native: 'English', badge: 'EN' },
    { code: 'hi', native: 'हिंदी', badge: 'हिं' },
    { code: 'kn', native: 'ಕನ್ನಡ', badge: 'ಕ' },
    { code: 'te', native: 'తెలుగు', badge: 'తె' },
  ];

  const VEHICLES = [
    { id: '2w', label: '2 Wheeler (Bike / Scooter)' },
    { id: '3w', label: '3 Wheeler (Auto / Cargo)' },
    { id: 'cab_mini', label: 'Mini / Sedan Cab' },
    { id: 'cab_suv', label: 'SUV / XL Cab' },
    { id: 'truck_mini', label: 'Mini Truck / Tata Ace / 8ft' },
    { id: 'truck_heavy', label: 'Heavy Truck 14ft' },
  ];

  const DEFAULT_PLATFORMS = [
    { keyName: 'porter', name: 'Porter', pkg: 'com.theporter.android.driverapp', mode: 'swipe' },
    { keyName: 'rapido', name: 'Rapido', pkg: 'com.rapido.rider', mode: 'tap' },
    { keyName: 'ola', name: 'Ola', pkg: 'com.olacabs.oladriver', mode: 'tap' },
    { keyName: 'uber', name: 'Uber', pkg: 'com.ubercab.driver', mode: 'tap' },
  ];

  const state = {
    lang: localStorage.getItem('ridovexa_lang') || 'en',
    tab: 'home',
    activePlatform: 'porter',
    selectedApps: ['porter', 'rapido', 'ola', 'uber'],
    vehicleId: '2w',
    accessibilityEnabled: false,
    batteryIgnored: true,
    totalAccepted: 0,
    logs: [],
    installedApps: {},
    appVersionCode: 1,
    fcmToken: '',
    authToken: localStorage.getItem('ridovexa_jwt') || '',
    user: null,
    access: { hasAccess: true, reason: 'guest' },
    remoteConfig: null,
    platformRules: [],
    notifications: [],
    firebaseWebConfig: null,
    platforms: {
      porter: { enabled: false, minFareEnabled: true, minFare: '50', pickupEnabled: false, maxPickupKm: 3.0, dropRangeEnabled: false, maxDropKm: 15.0, dropLocEnabled: false, dropLocations: '', subs: [true, true] },
      rapido: { enabled: false, minFareEnabled: true, minFare: '50', pickupEnabled: false, maxPickupKm: 3.0, dropRangeEnabled: false, maxDropKm: 15.0, dropLocEnabled: false, dropLocations: '', subs: [true, true, true] },
      ola: { enabled: false, minFareEnabled: true, minFare: '50', pickupEnabled: false, maxPickupKm: 3.0, dropRangeEnabled: false, maxDropKm: 15.0, dropLocEnabled: false, dropLocations: '', subs: [true, true] },
      uber: { enabled: false, minFareEnabled: true, minFare: '50', pickupEnabled: false, maxPickupKm: 3.0, dropRangeEnabled: false, maxDropKm: 15.0, dropLocEnabled: false, dropLocations: '', subs: [true, true] },
    },
  };

  const pendingReqs = {};
  let reqSeq = 1;
  const hasNativeBridge = () => Boolean(window.RidovexaBridge && typeof window.RidovexaBridge.postMessage === 'function');

  function callNative(action, payload = {}) {
    return new Promise((resolve) => {
      if (!hasNativeBridge()) return resolve(null);
      const reqId = `req_${reqSeq++}`;
      const timer = setTimeout(() => {
        delete pendingReqs[reqId];
        resolve(null);
      }, 6000);
      pendingReqs[reqId] = (data) => {
        clearTimeout(timer);
        resolve(data);
      };
      window.RidovexaBridge.postMessage(JSON.stringify({ reqId, action, payload }));
    });
  }

  window.__ridovexaNativeCallback = function (reqId, data) {
    if (pendingReqs[reqId]) {
      const fn = pendingReqs[reqId];
      delete pendingReqs[reqId];
      fn(data);
    }
  };

  window.__ridovexaNativeState = function (snapshot) {
    if (!snapshot || typeof snapshot !== 'object') return;
    applyDeviceSnapshot(snapshot);
    render();
  };

  function tr(key) {
    return (STRINGS[state.lang] && STRINGS[state.lang][key]) || STRINGS.en[key] || key;
  }

  function applyDeviceSnapshot(snap) {
    if (typeof snap.accessibilityEnabled === 'boolean') state.accessibilityEnabled = snap.accessibilityEnabled;
    if (typeof snap.batteryIgnored === 'boolean') state.batteryIgnored = snap.batteryIgnored;
    if (typeof snap.totalAccepted === 'number') state.totalAccepted = snap.totalAccepted;
    if (Array.isArray(snap.logs)) state.logs = snap.logs;
    if (snap.installedApps) state.installedApps = snap.installedApps;
    if (snap.lang) state.lang = snap.lang;
    if (snap.vehicleId) state.vehicleId = snap.vehicleId;
    if (Array.isArray(snap.selectedApps) && snap.selectedApps.length) state.selectedApps = snap.selectedApps;
    if (snap.appVersionCode) state.appVersionCode = snap.appVersionCode;
    if (snap.fcmToken) state.fcmToken = snap.fcmToken;
    if (snap.platforms) {
      for (const k of Object.keys(snap.platforms)) {
        if (state.platforms[k]) Object.assign(state.platforms[k], snap.platforms[k]);
      }
    }
  }

  async function api(path, opts = {}) {
    const headers = { 'Content-Type': 'application/json', ...(opts.headers || {}) };
    if (state.authToken) headers.Authorization = `Bearer ${state.authToken}`;
    const res = await fetch(path, { ...opts, headers });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(data.message || data.error || 'Request failed');
    return data;
  }

  async function loadBootstrap() {
    try {
      const data = await api('/api/bootstrap');
      state.remoteConfig = data.remoteConfig;
      state.platformRules = data.platformRules || [];
      state.firebaseWebConfig = data.firebaseWebConfig;
      if (data.user) state.user = data.user;
      if (data.access) state.access = data.access;
      if (Array.isArray(data.notifications)) state.notifications = data.notifications;

      if (hasNativeBridge()) {
        await callNative('applyRemoteBundle', {
          remoteConfig: state.remoteConfig,
          platformRules: state.platformRules,
          subscriptionBlocked: state.access && state.access.hasAccess === false,
        });
      }
    } catch (_) {}
  }

  async function syncDriverToBackend() {
    if (!state.authToken) return;
    try {
      const orderEvents = state.logs
        .filter((l) => l.includes('ACCEPTED'))
        .slice(0, 15)
        .map((l) => {
          const lower = l.toLowerCase();
          const platform = ['porter', 'rapido', 'ola', 'uber'].find((p) => lower.includes(p)) || 'unknown';
          const fareMatch = l.match(/₹(\d+(?:\.\d+)?)/);
          const pickMatch = l.match(/Pick:\s*(\d+(?:\.\d+)?)km/i);
          return {
            platform,
            action: 'ACCEPTED',
            fare: fareMatch ? Number(fareMatch[1]) : null,
            pickupKm: pickMatch ? Number(pickMatch[1]) : null,
            logText: l,
          };
        });

      const data = await api('/api/driver/sync', {
        method: 'POST',
        body: JSON.stringify({
          vehicleId: state.vehicleId,
          selectedApps: state.selectedApps.join(','),
          lang: state.lang,
          appVersion: String(state.appVersionCode || '1.0.0'),
          totalAccepted: state.totalAccepted,
          orderEvents,
        }),
      });
      if (data.user) state.user = data.user;
      if (data.access) state.access = data.access;
      if (data.remoteConfig) state.remoteConfig = data.remoteConfig;
      if (data.platformRules) state.platformRules = data.platformRules;
    } catch (_) {}
  }

  async function signInWithGoogle() {
    try {
      let idToken = '';
      if (hasNativeBridge()) {
        const res = await callNative('signInWithGoogle');
        if (!res || !res.idToken) {
          alert((res && res.error) || 'Google Sign-In requires Firebase config (google-services.json).');
          return;
        }
        idToken = res.idToken;
      } else {
        if (!state.firebaseWebConfig) {
          alert('Firebase Web Config not set on Railway yet. Add FIREBASE_* env vars.');
          return;
        }
        const [{ initializeApp, getApps }, { getAuth, GoogleAuthProvider, signInWithPopup }] = await Promise.all([
          import('https://www.gstatic.com/firebasejs/11.0.2/firebase-app.js'),
          import('https://www.gstatic.com/firebasejs/11.0.2/firebase-auth.js'),
        ]);
        const app = getApps().length ? getApps()[0] : initializeApp(state.firebaseWebConfig);
        const auth = getAuth(app);
        const cred = await signInWithPopup(auth, new GoogleAuthProvider());
        idToken = await cred.user.getIdToken();
      }

      const data = await api('/api/auth/google', {
        method: 'POST',
        body: JSON.stringify({
          idToken,
          vehicleId: state.vehicleId,
          selectedApps: state.selectedApps.join(','),
          lang: state.lang,
          appVersion: String(state.appVersionCode),
          fcmToken: state.fcmToken,
        }),
      });

      state.authToken = data.token;
      localStorage.setItem('ridovexa_jwt', data.token);
      state.user = data.user;
      state.access = data.access || state.access;
      if (data.remoteConfig) state.remoteConfig = data.remoteConfig;
      if (data.platformRules) state.platformRules = data.platformRules;
      await syncDriverToBackend();
      render();
    } catch (err) {
      alert(`Google Login error: ${err.message}`);
    }
  }

  async function signOutUser() {
    state.authToken = '';
    state.user = null;
    localStorage.removeItem('ridovexa_jwt');
    if (hasNativeBridge()) await callNative('signOut');
    render();
  }

  async function savePlatformState(keyName) {
    const p = state.platforms[keyName];
    if (hasNativeBridge()) {
      await callNative('savePlatform', { keyName, config: p });
    } else {
      localStorage.setItem('ridovexa_platforms', JSON.stringify(state.platforms));
    }
    render();
  }

  async function launchApp(keyName) {
    const rule = state.platformRules.find((r) => r.key_name === keyName);
    const def = DEFAULT_PLATFORMS.find((d) => d.keyName === keyName);
    const pkg = (rule && rule.default_package) || (def && def.pkg) || '';
    if (!hasNativeBridge()) {
      alert(`Open ${def ? def.name : keyName} inside the RIDOVEXA Android APK.`);
      return;
    }
    const res = await callNative('launchApp', { keyName, packageName: pkg });
    if (res && res.launched === false) {
      if (confirm(`${def ? def.name : keyName} is not installed. Open Play Store?`)) {
        await callNative('openPlayStore', { packageName: pkg });
      }
    }
  }

  function renderOverlayIfNeeded() {
    const ov = document.getElementById('overlay-screen');
    const card = document.getElementById('overlay-card-content');
    const rc = state.remoteConfig;
    if (!rc) {
      ov.classList.add('hidden');
      return;
    }

    if (rc.maintenance_mode) {
      ov.classList.remove('hidden');
      card.innerHTML = `
        <div style="font-size:38px;margin-bottom:8px;">🛠️</div>
        <h2 style="margin:0 0 8px;">RIDOVEXA Maintenance</h2>
        <p style="font-size:13px;color:#cbd5e1;line-height:1.5;">${escapeHtml(rc.maintenance_message || 'Updating systems. Back shortly.')}</p>
      `;
      return;
    }

    const needsForceUpdate =
      hasNativeBridge() &&
      ((rc.force_update && state.appVersionCode < Number(rc.latest_app_version_code || 1)) ||
        state.appVersionCode < Number(rc.min_app_version_code || 1));

    if (needsForceUpdate) {
      ov.classList.remove('hidden');
      card.innerHTML = `
        <div style="font-size:38px;margin-bottom:8px;">🚀</div>
        <h2 style="margin:0 0 8px;">Update Required (${escapeHtml(rc.latest_app_version_name || 'New')})</h2>
        <p style="font-size:13px;color:#cbd5e1;line-height:1.5;">A new version of RIDOVEXA is required to continue.</p>
        ${
          rc.apk_download_url
            ? `<button class="btn-primary" style="width:100%;margin-top:12px;" onclick="window.__openUpdateUrl()">Download Update APK</button>`
            : ''
        }
      `;
      window.__openUpdateUrl = () => {
        if (hasNativeBridge()) callNative('openExternalUrl', { url: rc.apk_download_url });
        else window.open(rc.apk_download_url, '_blank');
      };
      return;
    }

    if (state.user && state.user.status === 'blocked') {
      ov.classList.remove('hidden');
      card.innerHTML = `
        <div style="font-size:38px;margin-bottom:8px;">⛔</div>
        <h2 style="margin:0 0 8px;">Account Suspended</h2>
        <p style="font-size:13px;color:#cbd5e1;">Please contact RIDOVEXA support.</p>
      `;
      return;
    }

    ov.classList.add('hidden');
  }

  function escapeHtml(s) {
    return String(s || '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function getSubOptions(appKey, vehicleId) {
    if (appKey === 'porter') {
      return vehicleId === '2w'
        ? [
            { t: '2W Express Delivery', s: '2-Wheeler local parcel & box orders' },
            { t: '2W Courier / Document', s: 'Document and small courier trips' },
          ]
        : [
            { t: 'Standard Load', s: 'Commercial booking orders accepted' },
            { t: 'Helper / Loading Orders', s: 'Orders requiring loading/unloading helper' },
          ];
    }
    if (appKey === 'rapido') {
      if (vehicleId === '2w') {
        return [
          { t: 'Bike / Direct Bike', s: 'Passenger bike taxi & direct rides' },
          { t: 'Parcel', s: 'Rapido Parcel pickup/drop orders' },
          { t: 'Delivery', s: 'Swiggy/Zomato/Food/Grocery delivery' },
        ];
      }
      if (vehicleId === '3w') {
        return [
          { t: 'Rapido Auto Ride', s: 'Passenger Auto trips accepted' },
          { t: 'Auto Parcel / Goods', s: '3W parcel & cargo delivery' },
        ];
      }
      return [
        { t: 'Rapido Cab Economy', s: 'Standard Cab passenger rides' },
        { t: 'Cab AC / Sedan / XL', s: 'AC Sedan and XL rides accepted' },
      ];
    }
    if (appKey === 'ola') {
      if (vehicleId === '2w') return [{ t: 'Ola Bike Ride', s: 'Passenger bike trips' }, { t: 'Ola Parcel', s: 'Bike parcel delivery' }];
      if (vehicleId === '3w') return [{ t: 'Ola Auto', s: '3-wheeler Auto rides' }];
      if (vehicleId === 'cab_mini') return [{ t: 'Ola Mini / Micro', s: 'Hatchback city rides' }, { t: 'Prime Sedan / Plus', s: 'Prime Sedan & Plus rides' }];
      return [{ t: 'Prime SUV / XL', s: 'SUV & XL trips' }, { t: 'Outstation / Rentals', s: 'Hourly & outstation trips' }];
    }
    if (vehicleId === '2w') return [{ t: 'Uber Moto', s: 'Moto bike passenger trips' }, { t: 'Uber Courier', s: 'Uber Connect parcel orders' }];
    if (vehicleId === '3w') return [{ t: 'Uber Auto', s: 'Auto 3-wheeler trips' }, { t: 'Auto Courier', s: 'Auto parcel trips' }];
    if (vehicleId === 'cab_mini') return [{ t: 'Uber Go / Sedan', s: 'UberGo & Go Sedan rides' }, { t: 'Uber Premier', s: 'Comfort trips' }];
    return [{ t: 'Uber XL (6-Seater)', s: 'SUV & 6-seater trips' }, { t: 'Intercity / Rentals', s: 'Intercity & hourly trips' }];
  }

  function render() {
    renderOverlayIfNeeded();

    document.getElementById('lang-badge').textContent = (LANGS.find((l) => l.code === state.lang) || LANGS[0]).badge;
    document.getElementById('nav-home-label').textContent = tr('nav_home');
    document.getElementById('nav-orders-label').textContent = tr('nav_orders');
    document.getElementById('nav-logs-label').textContent = tr('nav_logs');
    document.getElementById('nav-profile-label').textContent = tr('nav_profile');
    document.getElementById('notif-dot').classList.toggle('hidden', state.notifications.length === 0);

    document.querySelectorAll('.nav-item').forEach((btn) => {
      btn.classList.toggle('active', btn.dataset.tab === state.tab);
    });

    const visible = DEFAULT_PLATFORMS.filter((p) => state.selectedApps.includes(p.keyName));
    const list = visible.length ? visible : DEFAULT_PLATFORMS;
    if (!list.some((p) => p.keyName === state.activePlatform)) state.activePlatform = list[0].keyName;

    const vehObj = VEHICLES.find((v) => v.id === state.vehicleId) || VEHICLES[0];
    document.getElementById('header-sub').textContent = `${list.map((p) => p.name).join(' • ')} • ${vehObj.label.split('(')[0].trim()}`;

    const root = document.getElementById('main-content');
    if (state.tab === 'home') root.innerHTML = renderHomeTab(list);
    else if (state.tab === 'orders') root.innerHTML = renderOrdersTab();
    else if (state.tab === 'logs') root.innerHTML = renderLogsTab();
    else root.innerHTML = renderProfileTab();

    bindTabEvents();
  }

  function renderHomeTab(visibleList) {
    const rc = state.remoteConfig;
    const activePlatObj = DEFAULT_PLATFORMS.find((p) => p.keyName === state.activePlatform) || DEFAULT_PLATFORMS[0];
    const pState = state.platforms[activePlatObj.keyName];
    const rule = state.platformRules.find((r) => r.key_name === activePlatObj.keyName);
    const globallyDisabled = rule && rule.globally_enabled === false;
    const planText = state.user ? `${state.user.plan.toUpperCase()}` : 'LIVE CLOUD';

    return `
      <div class="hero-banner">
        <div>
          <div class="hero-title">RIDOVEXA <span class="orange">Auto Accept</span></div>
          <div class="hero-bullet"><span class="chk">✔</span><span>${escapeHtml(tr('banner_scan'))}</span></div>
          <div class="hero-bullet"><span class="chk">✔</span><span>${escapeHtml(tr('banner_bg'))}</span></div>
        </div>
        <div class="hero-pill">
          ${state.user ? escapeHtml(state.user.display_name || state.user.email.split('@')[0]) : 'Guest Mode'}
          <span class="plan-tag">⚡ ${escapeHtml(planText)}</span>
        </div>
      </div>

      ${
        rc && rc.announcement_enabled
          ? `<div class="announcement-banner ${escapeHtml(rc.announcement_type || 'info')}">
               <div>📢</div>
               <div><strong>${escapeHtml(rc.announcement_title)}</strong><br/>${escapeHtml(rc.announcement_body)}</div>
             </div>`
          : ''
      }

      ${
        rc && !rc.force_update && hasNativeBridge() && state.appVersionCode < Number(rc.latest_app_version_code || 1) && rc.apk_download_url
          ? `<div class="announcement-banner promo" style="justify-content:space-between;align-items:center;">
               <div><strong>Update ${escapeHtml(rc.latest_app_version_name)} available!</strong></div>
               <button class="btn-primary" style="padding:6px 10px;font-size:11px;" id="btn-opt-update">Update</button>
             </div>`
          : ''
      }

      <div class="navy-card" id="btn-acc-card">
        <div class="navy-icon">♿</div>
        <div style="flex:1;">
          <div style="font-size:13.5px;font-weight:800;">${escapeHtml(tr('acc_service'))}</div>
          <div style="font-size:10.5px;opacity:0.78;">${escapeHtml(state.accessibilityEnabled ? tr('acc_active_sub') : tr('acc_inactive_sub'))}</div>
        </div>
        <div class="status-pill ${state.accessibilityEnabled ? 'on' : 'off'}">
          ${escapeHtml(state.accessibilityEnabled ? tr('active_badge') : tr('enable_badge'))}
        </div>
      </div>

      <div class="card">
        <div style="font-size:11px;font-weight:800;">🚀 ${escapeHtml(tr('quick_open_apps'))}</div>
        <div class="launch-grid">
          ${DEFAULT_PLATFORMS.map((p) => {
            const inst = !!state.installedApps[p.keyName];
            return `<button class="launch-btn ${inst ? 'installed' : ''}" data-launch="${p.keyName}">
              ${inst ? '<span class="dot"></span>' : ''}
              <span>${p.name}</span>
              <span>↗</span>
            </button>`;
          }).join('')}
        </div>
      </div>

      <div class="tabs-grid">
        ${visibleList
          .map((p) => {
            const on = state.platforms[p.keyName].enabled;
            const act = state.activePlatform === p.keyName;
            return `<button class="plat-tab ${act ? 'active' : ''}" data-select-plat="${p.keyName}">
              ${on ? '<span class="on-dot"></span>' : ''}
              <span>${p.name}</span>
            </button>`;
          })
          .join('')}
      </div>

      <div class="card stats-strip">
        <div class="stat-cell"><div class="stat-label">${escapeHtml(tr('today_orders'))}</div><div class="stat-value">${state.totalAccepted}</div></div>
        <div class="stat-cell"><div class="stat-label">${escapeHtml(tr('min_fare'))}</div><div class="stat-value">₹${escapeHtml(pState.minFare || '50')}</div></div>
        <div class="stat-cell"><div class="stat-label">${escapeHtml(tr('pickup_range'))}</div><div class="stat-value">${Number(pState.maxPickupKm).toFixed(1)} ${escapeHtml(tr('km'))}</div></div>
        <div class="stat-cell"><div class="stat-label">${escapeHtml(tr('drop_range'))}</div><div class="stat-value">${Number(pState.maxDropKm).toFixed(1)} ${escapeHtml(tr('km'))}</div></div>
      </div>

      <div class="control-card">
        <div class="control-header">
          <div style="flex:1;">
            <div style="font-size:15px;font-weight:800;font-style:italic;">${activePlatObj.name} Auto Accept</div>
            <div class="control-badges">
              <span class="mini-badge white">${escapeHtml(activePlatObj.mode === 'swipe' ? tr('swipe_mode') : tr('tap_mode'))}</span>
              <button class="mini-badge green" data-launch="${activePlatObj.keyName}">↗ ${escapeHtml(tr('open_btn'))}</button>
            </div>
          </div>
          <button class="switch ${pState.enabled ? 'on' : ''}" id="toggle-plat-enabled"><span class="switch-knob"></span></button>
        </div>

        ${
          globallyDisabled
            ? `<div style="background:#fff3e0;color:#b45309;padding:8px 14px;font-size:11.5px;font-weight:700;">⚠️ ${escapeHtml(tr('global_paused'))}</div>`
            : ''
        }

        <div class="filter-row">
          <div class="filter-top">
            <div class="square-badge" style="background:#fdecd8;color:#0f233c;">₹</div>
            <div class="filter-text">
              <div class="filter-title">${escapeHtml(tr('min_fare_title'))}</div>
              <div class="filter-sub">${
                activePlatObj.keyName === 'porter' && pState.dropLocEnabled
                  ? escapeHtml(tr('min_fare_auto_off'))
                  : `Accepts ₹${escapeHtml(pState.minFare || '50')}+`
              }</div>
            </div>
            <button class="switch ${pState.minFareEnabled ? 'on' : ''}" id="toggle-min-fare"><span class="switch-knob"></span></button>
          </div>
          ${
            pState.minFareEnabled
              ? `<div class="fare-controls">
                   <input class="fare-input" type="number" id="input-min-fare" value="${escapeHtml(pState.minFare)}" />
                   ${['50', '80', '100', '150']
                     .map(
                       (amt) =>
                         `<button class="chip-btn ${pState.minFare === amt ? 'active' : ''}" data-fare-chip="${amt}">₹${amt}</button>`
                     )
                     .join('')}
                 </div>`
              : ''
          }
        </div>

        <div class="filter-row">
          <div class="filter-top">
            <div class="square-badge" style="background:#e3f0ff;color:#0f233c;">📍</div>
            <div class="filter-text">
              <div class="filter-title">${escapeHtml(tr('pickup_range'))} (${Number(pState.maxPickupKm).toFixed(1)} ${escapeHtml(tr('km'))})</div>
            </div>
            <button class="switch ${pState.pickupEnabled ? 'on' : ''}" id="toggle-pickup"><span class="switch-knob"></span></button>
          </div>
          ${
            pState.pickupEnabled
              ? `<div class="range-wrap">
                   <input type="range" id="range-pickup" min="0.5" max="10" step="0.5" value="${pState.maxPickupKm}" />
                   <div class="range-labels"><span>0.5 ${escapeHtml(tr('km'))}</span><span>10.0 ${escapeHtml(tr('km'))}</span></div>
                 </div>`
              : ''
          }
        </div>

        <div class="filter-row">
          <div class="filter-top">
            <div class="square-badge" style="background:#ede7f6;color:#5e35b1;">🛣</div>
            <div class="filter-text">
              <div class="filter-title">${escapeHtml(tr('drop_range'))} (${Number(pState.maxDropKm).toFixed(1)} ${escapeHtml(tr('km'))})</div>
            </div>
            <button class="switch ${pState.dropRangeEnabled ? 'on' : ''}" id="toggle-drop"><span class="switch-knob"></span></button>
          </div>
          ${
            pState.dropRangeEnabled
              ? `<div class="range-wrap">
                   <input type="range" id="range-drop" min="1" max="40" step="1" value="${pState.maxDropKm}" />
                   <div class="range-labels"><span>1.0 ${escapeHtml(tr('km'))}</span><span>40.0 ${escapeHtml(tr('km'))}</span></div>
                 </div>`
              : ''
          }
        </div>

        ${getSubOptions(activePlatObj.keyName, state.vehicleId)
          .map((sub, idx) => {
            const on = pState.subs[idx] !== false;
            return `<div class="filter-row">
              <div class="filter-top">
                <div class="square-badge" style="background:#e3f2fd;color:#1565c0;">⚡</div>
                <div class="filter-text">
                  <div class="filter-title">${escapeHtml(sub.t)}</div>
                  <div class="filter-sub">${escapeHtml(sub.s)}</div>
                </div>
                <button class="switch ${on ? 'on' : ''}" data-sub-idx="${idx}"><span class="switch-knob"></span></button>
              </div>
            </div>`;
          })
          .join('')}

        ${
          activePlatObj.keyName === 'porter'
            ? `<div class="filter-row">
                 <div class="filter-top">
                   <div class="square-badge" style="background:#e2f5e9;color:#2e7d32;">📌</div>
                   <div class="filter-text">
                     <div class="filter-title">${escapeHtml(tr('drop_loc_title'))}</div>
                     <div class="filter-sub">${escapeHtml(tr('drop_loc_sub'))}</div>
                   </div>
                   <button class="switch ${pState.dropLocEnabled ? 'on' : ''}" id="toggle-drop-loc"><span class="switch-knob"></span></button>
                 </div>
                 ${
                   pState.dropLocEnabled
                     ? `<input class="loc-input" id="input-drop-loc" placeholder="${escapeHtml(tr('drop_loc_hint'))}" value="${escapeHtml(pState.dropLocations)}" />`
                     : ''
                 }
               </div>`
            : ''
        }
      </div>
    `;
  }

  function renderOrdersTab() {
    const accepted = state.logs.filter((l) => l.includes('ACCEPTED'));
    return `
      <div class="navy-card" style="cursor:default;">
        <div style="font-size:28px;">✅</div>
        <div style="flex:1;">
          <div style="font-size:12px;opacity:0.8;">${escapeHtml(tr('today_orders'))}</div>
          <div style="font-size:22px;font-weight:900;">${state.totalAccepted}</div>
        </div>
        ${state.totalAccepted > 0 ? `<button class="btn-primary" id="btn-reset-count">${escapeHtml(tr('reset_btn'))}</button>` : ''}
      </div>
      <div class="card">
        ${
          accepted.length === 0
            ? `<div style="text-align:center;padding:24px;color:#5e6d82;font-weight:700;">${escapeHtml(tr('no_orders'))}</div>`
            : accepted.map((e) => `<div class="log-item accepted">${escapeHtml(e)}</div>`).join('')
        }
      </div>
    `;
  }

  function renderLogsTab() {
    return `
      <div class="card">
        <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:10px;">
          <div style="font-weight:800;font-size:14.5px;">Live Scanner Logs</div>
          ${state.logs.length > 0 ? `<button class="btn-navy" style="background:#d9383a;" id="btn-clear-logs">${escapeHtml(tr('clear_btn'))}</button>` : ''}
        </div>
        ${
          state.logs.length === 0
            ? `<div style="text-align:center;padding:24px;color:#5e6d82;">${escapeHtml(tr('no_logs'))}</div>`
            : state.logs.map((e) => `<div class="log-item ${e.includes('ACCEPTED') ? 'accepted' : ''}">${escapeHtml(e)}</div>`).join('')
        }
      </div>
    `;
  }

  function renderProfileTab() {
    return `
      <div class="navy-card" style="cursor:default;border:1px solid rgba(244,123,30,0.45);">
        <div class="logo-badge" style="width:52px;height:52px;"><img src="/assets/ridovexa_logo.jpg" alt="RIDOVEXA" /></div>
        <div style="flex:1;">
          <div class="wordmark" style="color:#fff;font-size:19px;">RIDOVE<span class="x">X</span>A</div>
          <div style="font-size:10.5px;opacity:0.78;">${escapeHtml(tr('smart_dispatch'))}</div>
        </div>
      </div>

      <div class="card">
        ${
          state.user
            ? `<div style="display:flex;align-items:center;gap:12px;">
                 ${
                   state.user.photo_url
                     ? `<img src="${escapeHtml(state.user.photo_url)}" style="width:44px;height:44px;border-radius:50%;" />`
                     : `<div class="navy-icon">👤</div>`
                 }
                 <div style="flex:1;min-width:0;">
                   <div style="font-weight:800;font-size:14px;">${escapeHtml(state.user.display_name || 'Driver')}</div>
                   <div style="font-size:11.5px;color:#5e6d82;overflow:hidden;text-overflow:ellipsis;">${escapeHtml(state.user.email)}</div>
                   <div style="font-size:11px;font-weight:800;color:#f47b1e;margin-top:2px;">${escapeHtml(tr('plan_label'))}: ${escapeHtml(state.user.plan.toUpperCase())}</div>
                 </div>
                 <button class="btn-navy" id="btn-google-signout">${escapeHtml(tr('signout'))}</button>
               </div>`
            : `<button class="google-btn" id="btn-google-signin">
                 <span style="color:#ea4335;font-weight:900;">G</span>
                 <span>${escapeHtml(tr('google_signin'))}</span>
               </button>`
        }
      </div>

      <div class="card">
        <div style="font-weight:800;font-size:14px;margin-bottom:10px;">${escapeHtml(tr('perm_title'))}</div>
        <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:10px;">
          <div>
            <div style="font-weight:700;font-size:13px;">${escapeHtml(tr('perm_acc'))}</div>
            <div style="font-size:11px;color:#5e6d82;">${state.accessibilityEnabled ? 'Active' : 'Tap to enable'}</div>
          </div>
          <button class="btn-navy" id="btn-prof-acc">${escapeHtml(tr('open_btn'))}</button>
        </div>
        <div style="display:flex;justify-content:space-between;align-items:center;">
          <div>
            <div style="font-weight:700;font-size:13px;">${escapeHtml(tr('perm_bat'))}</div>
            <div style="font-size:11px;color:#5e6d82;">${state.batteryIgnored ? 'Unrestricted Allowed' : 'Allow background run'}</div>
          </div>
          <button class="btn-primary" id="btn-prof-bat">${escapeHtml(tr('allow_btn'))}</button>
        </div>
      </div>

      <div class="card">
        <div style="font-weight:800;font-size:14px;margin-bottom:10px;">🚀 ${escapeHtml(tr('quick_open_apps'))}</div>
        ${DEFAULT_PLATFORMS.map(
          (p) => `<div style="display:flex;justify-content:space-between;align-items:center;padding:8px 10px;background:var(--cream);border-radius:11px;margin-bottom:7px;">
            <div style="font-weight:800;font-size:13px;">${p.name}</div>
            <button class="btn-navy" style="background:${state.installedApps[p.keyName] ? '#3fa438' : '#162b49'};" data-launch="${p.keyName}">↗ ${escapeHtml(tr('open_btn'))}</button>
          </div>`
        ).join('')}
      </div>
    `;
  }

  function bindTabEvents() {
    document.querySelectorAll('[data-launch]').forEach((el) => {
      el.onclick = () => launchApp(el.dataset.launch);
    });
    document.querySelectorAll('[data-select-plat]').forEach((el) => {
      el.onclick = () => {
        state.activePlatform = el.dataset.selectPlat;
        render();
      };
    });

    const accCard = document.getElementById('btn-acc-card');
    if (accCard) accCard.onclick = () => callNative('openAccessibilitySettings');

    const optBtn = document.getElementById('btn-opt-update');
    if (optBtn && state.remoteConfig?.apk_download_url) {
      optBtn.onclick = () => {
        if (hasNativeBridge()) callNative('openExternalUrl', { url: state.remoteConfig.apk_download_url });
        else window.open(state.remoteConfig.apk_download_url, '_blank');
      };
    }

    const pKey = state.activePlatform;
    const pObj = state.platforms[pKey];
    const tPlat = document.getElementById('toggle-plat-enabled');
    if (tPlat) tPlat.onclick = () => { pObj.enabled = !pObj.enabled; savePlatformState(pKey); };

    const tMinFare = document.getElementById('toggle-min-fare');
    if (tMinFare) {
      tMinFare.onclick = () => {
        pObj.minFareEnabled = !pObj.minFareEnabled;
        if (pObj.minFareEnabled && pKey === 'porter') pObj.dropLocEnabled = false;
        savePlatformState(pKey);
      };
    }

    const inpFare = document.getElementById('input-min-fare');
    if (inpFare) {
      inpFare.onchange = () => { pObj.minFare = inpFare.value || '50'; savePlatformState(pKey); };
    }

    document.querySelectorAll('[data-fare-chip]').forEach((c) => {
      c.onclick = () => { pObj.minFare = c.dataset.fareChip; savePlatformState(pKey); };
    });

    const tPick = document.getElementById('toggle-pickup');
    if (tPick) tPick.onclick = () => { pObj.pickupEnabled = !pObj.pickupEnabled; savePlatformState(pKey); };

    const rPick = document.getElementById('range-pickup');
    if (rPick) rPick.onchange = () => { pObj.maxPickupKm = Number(rPick.value); savePlatformState(pKey); };

    const tDrop = document.getElementById('toggle-drop');
    if (tDrop) tDrop.onclick = () => { pObj.dropRangeEnabled = !pObj.dropRangeEnabled; savePlatformState(pKey); };

    const rDrop = document.getElementById('range-drop');
    if (rDrop) rDrop.onchange = () => { pObj.maxDropKm = Number(rDrop.value); savePlatformState(pKey); };

    const tDropLoc = document.getElementById('toggle-drop-loc');
    if (tDropLoc) {
      tDropLoc.onclick = () => {
        pObj.dropLocEnabled = !pObj.dropLocEnabled;
        if (pObj.dropLocEnabled) pObj.minFareEnabled = false;
        savePlatformState(pKey);
      };
    }

    const inpLoc = document.getElementById('input-drop-loc');
    if (inpLoc) inpLoc.onchange = () => { pObj.dropLocations = inpLoc.value; savePlatformState(pKey); };

    document.querySelectorAll('[data-sub-idx]').forEach((btn) => {
      btn.onclick = () => {
        const idx = Number(btn.dataset.subIdx);
        while (pObj.subs.length <= idx) pObj.subs.push(true);
        pObj.subs[idx] = !pObj.subs[idx];
        savePlatformState(pKey);
      };
    });

    const btnReset = document.getElementById('btn-reset-count');
    if (btnReset) btnReset.onclick = async () => { await callNative('resetOrderCount'); state.totalAccepted = 0; render(); };

    const btnClear = document.getElementById('btn-clear-logs');
    if (btnClear) btnClear.onclick = async () => { await callNative('clearLogs'); state.logs = []; render(); };

    const btnSignin = document.getElementById('btn-google-signin');
    if (btnSignin) btnSignin.onclick = signInWithGoogle;

    const btnSignout = document.getElementById('btn-google-signout');
    if (btnSignout) btnSignout.onclick = signOutUser;

    const btnProfAcc = document.getElementById('btn-prof-acc');
    if (btnProfAcc) btnProfAcc.onclick = () => callNative('openAccessibilitySettings');

    const btnProfBat = document.getElementById('btn-prof-bat');
    if (btnProfBat) btnProfBat.onclick = () => callNative('requestIgnoreBatteryOptimization');
  }

  function openModal(html) {
    const root = document.getElementById('modal-root');
    root.innerHTML = `<div class="modal-sheet">${html}</div>`;
    root.classList.remove('hidden');
    root.onclick = (e) => {
      if (e.target === root) root.classList.add('hidden');
    };
  }

  function closeModal() {
    document.getElementById('modal-root').classList.add('hidden');
  }

  document.getElementById('btn-lang-picker').onclick = () => {
    openModal(`
      <h3 style="margin:0 0 12px;">${escapeHtml(tr('choose_lang'))}</h3>
      ${LANGS.map(
        (l) => `<button class="google-btn" style="margin-bottom:8px;justify-content:space-between;padding:0 14px;background:${state.lang === l.code ? '#0f233c' : '#fff'};color:${state.lang === l.code ? '#fff' : '#0f233c'};" data-pick-lang="${l.code}">
          <span>${l.native}</span><span>${l.badge}</span>
        </button>`
      ).join('')}
    `);
    document.querySelectorAll('[data-pick-lang]').forEach((b) => {
      b.onclick = async () => {
        state.lang = b.dataset.pickLang;
        localStorage.setItem('ridovexa_lang', state.lang);
        await callNative('setLanguage', { lang: state.lang });
        closeModal();
        render();
      };
    });
  };

  document.getElementById('btn-notifications').onclick = () => {
    openModal(`
      <h3 style="margin:0 0 12px;">🔔 ${escapeHtml(tr('notifications'))}</h3>
      ${
        state.notifications.length === 0
          ? '<p style="color:#5e6d82;font-size:13px;">No notifications yet.</p>'
          : state.notifications
              .map(
                (n) => `<div class="log-item">
                  <div style="font-weight:800;">${escapeHtml(n.title)}</div>
                  <div style="font-size:12px;margin-top:2px;">${escapeHtml(n.body)}</div>
                </div>`
              )
              .join('')
      }
    `);
  };

  function openSetupModal() {
    const tempApps = new Set(state.selectedApps);
    let tempVeh = state.vehicleId;
    openModal(`
      <h3 style="margin:0 0 12px;">${escapeHtml(tr('setup_title'))}</h3>
      <div style="margin-bottom:10px;">
        ${DEFAULT_PLATFORMS.map(
          (p) => `<label style="display:flex;justify-content:space-between;align-items:center;padding:8px 12px;background:var(--cream);border-radius:10px;margin-bottom:6px;font-weight:700;">
            <span>${p.name}</span>
            <input type="checkbox" value="${p.keyName}" ${tempApps.has(p.keyName) ? 'checked' : ''} />
          </label>`
        ).join('')}
      </div>
      <select id="setup-veh-select" style="width:100%;height:40px;border-radius:10px;border:1px solid #0f233c;padding:0 10px;font-weight:700;margin-bottom:14px;">
        ${VEHICLES.map((v) => `<option value="${v.id}" ${v.id === tempVeh ? 'selected' : ''}>${v.label}</option>`).join('')}
      </select>
      <button class="btn-primary" style="width:100%;" id="btn-save-setup">${escapeHtml(tr('setup_save'))}</button>
    `);
    document.getElementById('btn-save-setup').onclick = async () => {
      const checked = [...document.querySelectorAll('#modal-root input[type="checkbox"]:checked')].map((i) => i.value);
      state.selectedApps = checked.length ? checked : ['porter'];
      state.vehicleId = document.getElementById('setup-veh-select').value;
      await callNative('saveSetup', { selectedApps: state.selectedApps, vehicleId: state.vehicleId });
      await syncDriverToBackend();
      closeModal();
      render();
    };
  }

  document.getElementById('btn-setup').onclick = openSetupModal;

  function openQuickSheet() {
    openModal(`
      <h3 style="margin:0 0 12px;">⚡ Quick Control</h3>
      ${DEFAULT_PLATFORMS.map((p) => {
        const on = state.platforms[p.keyName].enabled;
        return `<div style="display:flex;align-items:center;gap:8px;padding:10px;background:var(--cream);border-radius:12px;margin-bottom:8px;">
          <div style="flex:1;font-weight:800;">${p.name}</div>
          <button class="switch ${on ? 'on' : ''}" data-q-toggle="${p.keyName}"><span class="switch-knob"></span></button>
          <button class="btn-navy" data-q-launch="${p.keyName}">↗ ${escapeHtml(tr('open_btn'))}</button>
        </div>`;
      }).join('')}
    `);
    document.querySelectorAll('[data-q-toggle]').forEach((b) => {
      b.onclick = () => {
        const k = b.dataset.qToggle;
        state.platforms[k].enabled = !state.platforms[k].enabled;
        b.classList.toggle('on', state.platforms[k].enabled);
        savePlatformState(k);
      };
    });
    document.querySelectorAll('[data-q-launch]').forEach((b) => {
      b.onclick = () => { closeModal(); launchApp(b.dataset.qLaunch); };
    });
  }

  document.getElementById('btn-quick-menu').onclick = openQuickSheet;
  document.getElementById('btn-fab-bolt').onclick = openQuickSheet;
  document.getElementById('btn-logo-sound').onclick = () => callNative('playStartupSound');

  document.querySelectorAll('.nav-item').forEach((btn) => {
    btn.onclick = () => { state.tab = btn.dataset.tab; render(); };
  });

  async function init() {
    try {
      const savedPlats = JSON.parse(localStorage.getItem('ridovexa_platforms') || 'null');
      if (savedPlats) Object.assign(state.platforms, savedPlats);
    } catch (_) {}

    if (hasNativeBridge()) {
      const snap = await callNative('getDeviceState');
      if (snap) applyDeviceSnapshot(snap);
    }
    await loadBootstrap();
    await syncDriverToBackend();
    render();

    setInterval(async () => {
      if (hasNativeBridge()) {
        const snap = await callNative('getDeviceState');
        if (snap) { applyDeviceSnapshot(snap); render(); }
      }
    }, 3000);

    setInterval(async () => {
      await loadBootstrap();
      await syncDriverToBackend();
      render();
    }, 25000);
  }

  init();
})();
