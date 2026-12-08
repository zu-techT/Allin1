import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_bridge.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const AutoOrderApp());
}

class AutoOrderApp extends StatelessWidget {
  const AutoOrderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RIDOVEXA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF6F5F0),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF162B49),
          primary: const Color(0xFF162B49),
          secondary: const Color(0xFFF47B1E),
          surface: Colors.white,
        ),
      ),
      home: const SplashIntroScreen(),
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: mq.textScaler.clamp(
              minScaleFactor: 0.90,
              maxScaleFactor: 1.12,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}

class AppLang {
  static const List<Map<String, String>> supportedLanguages = [
    {'code': 'en', 'native': 'English', 'english': 'English', 'badge': 'EN'},
    {'code': 'hi', 'native': 'हिंदी', 'english': 'Hindi', 'badge': 'हिं'},
    {'code': 'kn', 'native': 'ಕನ್ನಡ', 'english': 'Kannada', 'badge': 'ಕ'},
    {'code': 'te', 'native': 'తెలుగు', 'english': 'Telugu', 'badge': 'తె'},
  ];

  static String badgeFor(String lang) {
    switch (lang) {
      case 'hi':
        return 'हिं';
      case 'kn':
        return 'ಕ';
      case 'te':
        return 'తె';
      default:
        return 'EN';
    }
  }

  static const Map<String, Map<String, String>> _strings = {
    'en': {
      'app_title': 'RIDOVEXA',
      'smart_dispatch': 'AUTOMATIC ACCEPT • SMART DISPATCH',
      'getting_ready': 'Getting Everything Ready...',
      'step_init': 'Initialize',
      'step_check': 'Check Services',
      'step_prepare': 'Prepare',
      'smart_order': 'RIDOVEXA ',
      'automation': 'Auto Accept',
      'banner_scan': 'Auto Scan & Accept Orders',
      'banner_bg': 'Runs in Background (24×7)',
      'acc_service': 'Accessibility Service',
      'acc_active_sub': 'Background auto scanning active',
      'acc_inactive_sub': 'Tap here to turn ON service',
      'active_badge': 'ACTIVE',
      'enable_badge': 'ENABLE',
      'today_orders': 'Today\nOrders',
      'min_fare': 'Min Fare',
      'pickup_range': 'Pickup\nRange',
      'drop_range': 'Drop\nRange',
      'km': 'km',
      'swipe_mode': 'Swipe Accept Mode',
      'tap_mode': 'Tap Accept Mode',
      'min_fare_title': 'Minimum Fare Filter (₹)',
      'min_fare_auto_off': 'Auto-OFF because Zone Filter is ON',
      'pickup_loc_title': 'Pickup Location Area Filter',
      'pickup_loc_sub': 'Minimum Fare turns OFF automatically when ON',
      'pickup_loc_hint': 'Enter pickup areas (e.g. Koramangala, Hoodi)',
      'drop_loc_title': 'Drop Location Area Filter',
      'drop_loc_sub': 'Minimum Fare turns OFF automatically when ON',
      'drop_loc_hint': 'Enter drop areas (e.g. Hoodi, Whitefield)',
      'swipe_speed_title': 'Swipe Response Speed',
      'swipe_speed_sub': 'Adjust slider gesture timing for your device',
      'nav_home': 'Home',
      'nav_orders': 'Orders',
      'nav_logs': 'Logs',
      'nav_profile': 'Profile',
      'setup_title': 'Select Your Setup',
      'setup_sub': 'Pick your city, apps & vehicle type',
      'setup_city': 'Select Your City *',
      'select_city_hint': 'Choose your city',
      'setup_step1': '1. Which Apps do you want to run? (Multi-Tick)',
      'setup_step2': '2. Select Your Vehicle Type',
      'setup_save': 'Save & Open Dashboard',
      'change_btn': 'Change',
      'reset_btn': 'Reset',
      'clear_btn': 'Clear',
      'open_btn': 'Open',
      'allow_btn': 'Allow',
      'total_accepted': 'Total Auto-Accepted Orders',
      'orders_unit': 'Orders',
      'no_orders': 'No orders have been auto-accepted yet',
      'live_logs_title': 'Live Scanner Activity Logs',
      'no_logs': 'No activity logs yet.\nTurn ON Accessibility service and open driver app.',
      'profile_setup_title': 'Selected Apps & Vehicle Profile',
      'profile_lang_title': 'App Language (4 Languages)',
      'profile_perm_title': 'Service & Background Permissions',
      'perm_acc_title': 'Accessibility Permission',
      'perm_acc_on': 'Active & Running',
      'perm_acc_off': 'Tap to Enable',
      'perm_bat_title': '24×7 Background Battery',
      'perm_bat_on': 'Unrestricted Allowed',
      'perm_bat_off': 'Allow background run',
      'choose_lang_title': 'Choose App Language',
      'choose_lang_sub': 'Entire app will switch to your selected language',
      'quick_open_apps': 'Direct Open Driver Apps',
      'install_btn': 'Install',
    },
    'hi': {
      'app_title': 'RIDOVEXA',
      'smart_dispatch': 'ऑटोमैटिक एक्सेप्ट • स्मार्ट डिस्पैच',
      'getting_ready': 'सब कुछ तैयार हो रहा है...',
      'step_init': 'शुरू करें',
      'step_check': 'सर्विस जांच',
      'step_prepare': 'तैयार',
      'smart_order': 'RIDOVEXA ',
      'automation': 'ऑटो एक्सेप्ट',
      'banner_scan': 'ऑटो स्कैन और ऑर्डर एक्सेप्ट',
      'banner_bg': 'बैकग्राउंड में चलता है (24×7)',
      'acc_service': 'एक्सेसिबिलिटी सर्विस',
      'acc_active_sub': 'बैकग्राउंड ऑटो स्कैनिंग चालू है',
      'acc_inactive_sub': 'सर्विस चालू करने के लिए यहाँ टैप करें',
      'active_badge': 'चालू है',
      'enable_badge': 'चालू करें',
      'today_orders': 'आज के\nऑर्डर',
      'min_fare': 'न्यूनतम किराया',
      'pickup_range': 'पिकअप\nदूरी',
      'drop_range': 'ड्रॉप\nदूरी',
      'km': 'किमी',
      'swipe_mode': 'स्वाइप एक्सेप्ट मोड',
      'tap_mode': 'टैप एक्सेप्ट मोड',
      'min_fare_title': 'न्यूनतम किराया फ़िल्टर (₹)',
      'min_fare_auto_off': 'ज़ोन फ़िल्टर चालू होने से यह ऑटो-बंद है',
      'pickup_loc_title': 'पिकअप लोकेशन क्षेत्र फ़िल्टर',
      'pickup_loc_sub': 'चालू करते ही न्यूनतम किराया अपने आप बंद हो जाएगा',
      'pickup_loc_hint': 'पिकअप क्षेत्र लिखें (जैसे: कोरमंगला, हुडी)',
      'drop_loc_title': 'ड्रॉप लोकेशन क्षेत्र फ़िल्टर',
      'drop_loc_sub': 'चालू करते ही न्यूनतम किराया अपने आप बंद हो जाएगा',
      'drop_loc_hint': 'ड्रॉप क्षेत्र लिखें (जैसे: हुडी, व्हाइटफील्ड)',
      'swipe_speed_title': 'स्वाइप स्पीड चुनें',
      'swipe_speed_sub': 'अपने फोन के अनुसार स्वाइप की स्पीड सेट करें',
      'nav_home': 'होम',
      'nav_orders': 'ऑर्डर',
      'nav_logs': 'लॉग्स',
      'nav_profile': 'प्रोफ़ाइल',
      'setup_title': 'अपना सेटअप चुनें',
      'setup_sub': 'अपना शहर, ऐप्स और वाहन चुनें',
      'setup_city': 'अपना शहर चुनें *',
      'select_city_hint': 'शहर चुनें',
      'setup_step1': '1. कौन से ऐप्स चलाने हैं? (मल्टी-टिक)',
      'setup_step2': '2. अपना वाहन प्रकार चुनें',
      'setup_save': 'सेव करें और डैशबोर्ड खोलें',
      'change_btn': 'बदलें',
      'reset_btn': 'रीसेट',
      'clear_btn': 'साफ़ करें',
      'open_btn': 'खोलें',
      'allow_btn': 'अनुमति दें',
      'total_accepted': 'कुल ऑटो-एक्सेप्ट किए गए ऑर्डर',
      'orders_unit': 'ऑर्डर',
      'no_orders': 'अभी तक कोई ऑर्डर एक्सेप्ट नहीं हुआ है',
      'live_logs_title': 'लाइव स्कैनर एक्टिविटी लॉग्स',
      'no_logs': 'कोई एक्टिविटी लॉग नहीं है।\nएक्सेसिबिलिटी सर्विस चालू करके ड्राइवर ऐप खोलें।',
      'profile_setup_title': 'चयनित ऐप्स और वाहन प्रोफ़ाइल',
      'profile_lang_title': 'ऐप की भाषा (4 भाषाएं)',
      'profile_perm_title': 'सर्विस और बैकग्राउंड अनुमतियाँ',
      'perm_acc_title': 'एक्सेसिबिलिटी अनुमति',
      'perm_acc_on': 'चालू और सक्रिय है',
      'perm_acc_off': 'चालू करने के लिए टैप करें',
      'perm_bat_title': '24×7 बैकग्राउंड बैटरी',
      'perm_bat_on': 'बिना रुकावट अनुमति प्राप्त',
      'perm_bat_off': 'बैकग्राउंड में चलने की अनुमति दें',
      'choose_lang_title': 'ऐप की भाषा चुनें',
      'choose_lang_sub': 'पूरा एप्लीकेशन आपकी चुनी हुई भाषा में बदल जाएगा',
      'quick_open_apps': 'ड्राइवर ऐप सीधे खोलें',
      'install_btn': 'इंस्टॉल',
    },
    'kn': {
      'app_title': 'RIDOVEXA',
      'smart_dispatch': 'ಆಟೋಮ್ಯಾಟಿಕ್ ಅಕ್ಸೆಪ್ಟ್ • ಸ್ಮಾರ್ಟ್ ಡಿಸ್ಪ್ಯಾಚ್',
      'getting_ready': 'ಎಲ್ಲವನ್ನೂ ಸಿದ್ಧಪಡಿಸಲಾಗುತ್ತಿದೆ...',
      'step_init': 'ಪ್ರಾರಂಭಿಸಿ',
      'step_check': 'ಸೇವೆ ಪರಿಶೀಲನೆ',
      'step_prepare': 'ಸಿದ್ಧ',
      'smart_order': 'RIDOVEXA ',
      'automation': 'ಆಟೋ ಅಕ್ಸೆಪ್ಟ್',
      'banner_scan': 'ಆಟೋ ಸ್ಕ್ಯಾನ್ ಮತ್ತು ಆರ್ಡರ್ ಸ್ವೀಕಾರ',
      'banner_bg': 'ಹಿನ್ನೆಲೆಯಲ್ಲಿ ಕಾರ್ಯನಿರ್ವಹಿಸುತ್ತದೆ (24×7)',
      'acc_service': 'ಆಕ್ಸೆಸಿಬಿಲಿಟಿ ಸೇವೆ',
      'acc_active_sub': 'ಹಿನ್ನೆಲೆ ಆಟೋ ಸ್ಕ್ಯಾನಿಂಗ್ ಸಕ್ರಿಯವಾಗಿದೆ',
      'acc_inactive_sub': 'ಸೇವೆಯನ್ನು ಆನ್ ಮಾಡಲು ಇಲ್ಲಿ ಟ್ಯಾಪ್ ಮಾಡಿ',
      'active_badge': 'ಸಕ್ರಿಯ',
      'enable_badge': 'ಆನ್ ಮಾಡಿ',
      'today_orders': 'ಇಂದಿನ\nಆರ್ಡರ್',
      'min_fare': 'ಕನಿಷ್ಠ ದರ',
      'pickup_range': 'ಪಿಕಪ್\nದೂರ',
      'drop_range': 'ಡ್ರಾಪ್\nದೂರ',
      'km': 'ಕಿ.ಮೀ',
      'swipe_mode': 'ಸ್ವೈಪ್ ಅಕ್ಸೆಪ್ಟ್ ಮೋಡ್',
      'tap_mode': 'ಟ್ಯಾಪ್ ಅಕ್ಸೆಪ್ಟ್ ಮೋಡ್',
      'min_fare_title': 'ಕನಿಷ್ಠ ದರ ಫಿಲ್ಟರ್ (₹)',
      'min_fare_auto_off': 'ವಲಯ ಫಿಲ್ಟರ್ ಆನ್ ಆಗಿರುವುದರಿಂದ ಸ್ವಯಂ-ಆಫ್ ಆಗಿದೆ',
      'pickup_loc_title': 'ಪಿಕಪ್ ಸ್ಥಳ ಪ್ರದೇಶ ಫಿಲ್ಟರ್',
      'pickup_loc_sub': 'ಆನ್ ಮಾಡಿದ ತಕ್ಷಣ ಕನಿಷ್ಠ ದರ ಸ್ವಯಂಚಾಲಿತವಾಗಿ ಆಫ್ ಆಗುತ್ತದೆ',
      'pickup_loc_hint': 'ಪಿಕಪ್ ಪ್ರದೇಶ ನಮೂದಿಸಿ (ಉದಾ: ಕೋರಮಂಗಲ, ಹೂಡಿ)',
      'drop_loc_title': 'ಡ್ರಾಪ್ ಸ್ಥಳ ಪ್ರದೇಶ ಫಿಲ್ಟರ್',
      'drop_loc_sub': 'ಆನ್ ಮಾಡಿದ ತಕ್ಷಣ ಕನಿಷ್ಠ ದರ ಸ್ವಯಂಚಾಲಿತವಾಗಿ ಆಫ್ ಆಗುತ್ತದೆ',
      'drop_loc_hint': 'ಪ್ರದೇಶವನ್ನು ನಮೂದಿಸಿ (ಉದಾ: ಹೂಡಿ, ವೈಟ್‌ಫೀಲ್ಡ್)',
      'swipe_speed_title': 'ಸ್ವೈಪ್ ವೇಗ (Speed)',
      'swipe_speed_sub': 'ನಿಮ್ಮ ಫೋನ್‌ಗೆ ಅನುಗುಣವಾಗಿ ಸ್ವೈಪ್ ವೇಗ ಆಯ್ಕೆಮಾಡಿ',
      'nav_home': 'ಮುಖಪುಟ',
      'nav_orders': 'ಆರ್ಡರ್‌ಗಳು',
      'nav_logs': 'ಲಾಗ್‌ಗಳು',
      'nav_profile': 'ಪ್ರೊಫೈಲ್',
      'setup_title': 'ನಿಮ್ಮ ಸೆಟಪ್ ಆಯ್ಕೆಮಾಡಿ',
      'setup_sub': 'ನಿಮ್ಮ ನಗರ, ಆ್ಯಪ್‌ಗಳು ಮತ್ತು ವಾಹನ ಆಯ್ಕೆಮಾಡಿ',
      'setup_city': 'ನಿಮ್ಮ ನಗರವನ್ನು ಆಯ್ಕೆಮಾಡಿ *',
      'select_city_hint': 'ನಗರ ಆಯ್ಕೆಮಾಡಿ',
      'setup_step1': '1. ಯಾವ ಆ್ಯಪ್‌ಗಳನ್ನು ನಡೆಸಬೇಕು? (ಮಲ್ಟಿ-ಟಿಕ್)',
      'setup_step2': '2. ನಿಮ್ಮ ವಾಹನದ ಪ್ರಕಾರವನ್ನು ಆಯ್ಕೆಮಾಡಿ',
      'setup_save': 'ಉಳಿಸಿ ಮತ್ತು ಡ್ಯಾಶ್‌ಬೋರ್ಡ್ ತೆರೆಯಿರಿ',
      'change_btn': 'ಬದಲಾಯಿಸಿ',
      'reset_btn': 'ಮರುಹೊಂದಿಸಿ',
      'clear_btn': 'ಅಳಿಸಿ',
      'open_btn': 'ತೆರೆಯಿರಿ',
      'allow_btn': 'ಅನುಮತಿಸಿ',
      'total_accepted': 'ಒಟ್ಟು ಸ್ವಯಂ-ಸ್ವೀಕರಿಸಿದ ಆರ್ಡರ್‌ಗಳು',
      'orders_unit': 'ಆರ್ಡರ್‌ಗಳು',
      'no_orders': 'ಇದುವರೆಗೆ ಯಾವುದೇ ಆರ್ಡರ್ ಸ್ವೀಕರಿಸಲಾಗಿಲ್ಲ',
      'live_logs_title': 'ಲೈವ್ ಸ್ಕ್ಯಾನರ್ ಚಟುವಟಿಕೆ ಲಾಗ್‌ಗಳು',
      'no_logs': 'ಯಾವುದೇ ಚಟುವಟಿಕೆ ಲಾಗ್ ಇಲ್ಲ.\nಆಕ್ಸೆಸಿಬಿಲಿಟಿ ಸೇವೆಯನ್ನು ಆನ್ ಮಾಡಿ ಡ್ರೈವರ್ ಆ್ಯಪ್ ತೆರೆಯಿರಿ.',
      'profile_setup_title': 'ಆಯ್ಕೆಮಾಡಿದ ಆ್ಯಪ್‌ಗಳು ಮತ್ತು ವಾಹನ ಪ್ರೊಫೈಲ್',
      'profile_lang_title': 'ಆ್ಯಪ್ ಭಾಷೆ (4 ಭಾಷೆಗಳು)',
      'profile_perm_title': 'ಸೇವೆ ಮತ್ತು ಹಿನ್ನೆಲೆ ಅನುಮತಿಗಳು',
      'perm_acc_title': 'ಆಕ್ಸೆಸಿಬಿಲಿಟಿ ಅನುಮತಿ',
      'perm_acc_on': 'ಸಕ್ರಿಯವಾಗಿದೆ ಮತ್ತು ನಡೆಯುತ್ತಿದೆ',
      'perm_acc_off': 'ಸಕ್ರಿಯಗೊಳಿಸಲು ಟ್ಯಾಪ್ ಮಾಡಿ',
      'perm_bat_title': '24×7 ಹಿನ್ನೆಲೆ ಬ್ಯಾಟರಿ',
      'perm_bat_on': 'ನಿರ್ಬಂಧವಿಲ್ಲದೆ ಅನುಮತಿಸಲಾಗಿದೆ',
      'perm_bat_off': 'ಹಿನ್ನೆಲೆಯಲ್ಲಿ ನಡೆಯಲು ಅನುಮತಿಸಿ',
      'choose_lang_title': 'ಆ್ಯಪ್ ಭಾಷೆಯನ್ನು ಆಯ್ಕೆಮಾಡಿ',
      'choose_lang_sub': 'ಸಂಪೂರ್ಣ ಆ್ಯಪ್ ನಿಮ್ಮ ಆಯ್ಕೆಯ ಭಾಷೆಗೆ ಬದಲಾಗುತ್ತದೆ',
      'quick_open_apps': 'ಡ್ರೈವರ್ ಆ್ಯಪ್‌ಗಳನ್ನು ನೇರವಾಗಿ ತೆರೆಯಿರಿ',
      'install_btn': 'ಇನ್‌ಸ್ಟಾಲ್',
    },
    'te': {
      'app_title': 'RIDOVEXA',
      'smart_dispatch': 'ఆటోమేటిక్ యాక్సెప్ట్ • స్మార్ట్ డిస్పాచ్',
      'getting_ready': 'అన్నీ సిద్ధం అవుతున్నాయి...',
      'step_init': 'ప్రారంభించు',
      'step_check': 'సేవల తనిఖీ',
      'step_prepare': 'సిద్ధం',
      'smart_order': 'RIDOVEXA ',
      'automation': 'ఆటో యాక్సెప్ట్',
      'banner_scan': 'ఆటో స్కాన్ & ఆర్డర్ అంగీకారం',
      'banner_bg': 'బ్యాక్‌గ్రౌండ్‌లో నడుస్తుంది (24×7)',
      'acc_service': 'యాక్సెసిబిలిటీ సేవ',
      'acc_active_sub': 'బ్యాక్‌గ్రౌండ్ ఆటో స్కానింగ్ యాక్టివ్‌గా ఉంది',
      'acc_inactive_sub': 'సేవను ఆన్ చేయడానికి ఇక్కడ నొక్కండి',
      'active_badge': 'యాక్టివ్',
      'enable_badge': 'ఆన్ చేయండి',
      'today_orders': 'నేటి\nఆర్డర్లు',
      'min_fare': 'కనీస ధర',
      'pickup_range': 'పికప్\nదూరం',
      'drop_range': 'డ్రాప్\nదూరం',
      'km': 'కి.మీ',
      'swipe_mode': 'స్వైప్ యాక్సెప్ట్ మోడ్',
      'tap_mode': 'ట్యాప్ యాక్సెప్ట్ మోడ్',
      'min_fare_title': 'కనీస ఛార్జీ ఫిల్టర్ (₹)',
      'min_fare_auto_off': 'జోన్ ఫిల్టర్ ఆన్‌లో ఉన్నందున ఆటో-ఆఫ్ అయింది',
      'pickup_loc_title': 'పికప్ లొకేషన్ ఏరియా ఫిల్టర్',
      'pickup_loc_sub':
          'ఆన్ చేసిన వెంటనే కనీస ఛార్జీ ఆటోమేటిక్‌గా ఆఫ్ అవుతుంది',
      'pickup_loc_hint': 'పికప్ ప్రాంతం నమోదు చేయండి (ఉదా: కోరమంగళ, హూడి)',
      'drop_loc_title': 'డ్రాప్ లొకేషన్ ఏరియా ఫిల్టర్',
      'drop_loc_sub': 'ఆన్ చేసిన వెంటనే కనీస ఛార్జీ ఆటోమేటిక్‌గా ఆఫ్ అవుతుంది',
      'drop_loc_hint': 'ప్రాంతాన్ని నమోదు చేయండి (ఉదా: హూడి, వైట్‌ఫీల్డ్)',
      'swipe_speed_title': 'స్వైప్ స్పీడ్',
      'swipe_speed_sub': 'మీ ఫోన్ ప్రకారం స్వైప్ వేగాన్ని సెట్ చేయండి',
      'nav_home': 'హోమ్',
      'nav_orders': 'ఆర్డర్లు',
      'nav_logs': 'లాగ్స్',
      'nav_profile': 'ప్రొఫైల్',
      'setup_title': 'మీ సెటప్ ఎంచుకోండి',
      'setup_sub': 'మీ నగరం, యాప్‌లు & వాహనం ఎంచుకోండి',
      'setup_city': 'మీ నగరాన్ని ఎంచుకోండి *',
      'select_city_hint': 'నగరాన్ని ఎంచుకోండి',
      'setup_step1': '1. ఏ యాప్‌లను నడపాలి? (మల్టీ-టిక్)',
      'setup_step2': '2. మీ వాహన రకాన్ని ఎంచుకోండి',
      'setup_save': 'సేవ్ చేసి డ్యాష్‌బోర్డ్ తెరవండి',
      'change_btn': 'మార్చండి',
      'reset_btn': 'రీసెట్',
      'clear_btn': 'క్లియర్',
      'open_btn': 'తెరవండి',
      'allow_btn': 'అనుమతించు',
      'total_accepted': 'మొత్తం ఆటో-యాక్సెప్ట్ ఆర్డర్లు',
      'orders_unit': 'ఆర్డర్లు',
      'no_orders': 'ఇప్పటివరకు ఏ ఆర్డర్ అంగీకరించబడలేదు',
      'live_logs_title': 'లైవ్ స్కానర్ యాక్టివిటీ లాగ్స్',
      'no_logs': 'ఎటువంటి యాక్టివిటీ లాగ్ లేదు.\nయాక్సెసిబిలిటీ సేవను ఆన్ చేసి డ్రైవర్ యాప్ తెరవండి.',
      'profile_setup_title': 'ఎంచుకున్న యాప్‌లు & వాహన ప్రొఫైల్',
      'profile_lang_title': 'యాప్ భాష (4 భాషలు)',
      'profile_perm_title': 'సేవ & బ్యాక్‌గ్రౌండ్ అనుమతులు',
      'perm_acc_title': 'యాక్సెసిబిలిటీ అనుమతి',
      'perm_acc_on': 'యాక్టివ్‌గా నడుస్తోంది',
      'perm_acc_off': 'ఆన్ చేయడానికి నొక్కండి',
      'perm_bat_title': '24×7 బ్యాక్‌గ్రౌండ్ బ్యాటరీ',
      'perm_bat_on': 'అంతరాయం లేకుండా అనుమతించబడింది',
      'perm_bat_off': 'బ్యాక్‌గ్రౌండ్‌లో నడవడానికి అనుమతించండి',
      'choose_lang_title': 'యాప్ భాషను ఎంచుకోండి',
      'choose_lang_sub': 'మొత్తం యాప్ మీరు ఎంచుకున్న భాషలోకి మారుతుంది',
      'quick_open_apps': 'డ్రైవర్ యాప్‌లను నేరుగా తెరవండి',
      'install_btn': 'ఇన్‌స్టాల్',
    },
  };

  static String tr(String lang, String key) {
    return _strings[lang]?[key] ?? _strings['en']?[key] ?? key;
  }

  static String platformName(String lang, String keyName) {
    const map = {
      'en': {
        'porter': 'Porter',
        'rapido': 'Rapido',
        'ola': 'Ola',
        'uber': 'Uber',
      },
      'hi': {
        'porter': 'पोर्टर',
        'rapido': 'रैपिडो',
        'ola': 'ओला',
        'uber': 'उबर',
      },
      'kn': {
        'porter': 'ಪೋರ್ಟರ್',
        'rapido': 'ರಾಪಿಡೋ',
        'ola': 'ಓಲಾ',
        'uber': 'ಉಬರ್',
      },
      'te': {
        'porter': 'పోర్టర్',
        'rapido': 'ర్యాపిడో',
        'ola': 'ఓలా',
        'uber': 'ఉబర్',
      },
    };
    return map[lang]?[keyName] ?? map['en']![keyName]!;
  }

  static String platformSummary(String lang, String keyName) {
    const map = {
      'en': {
        'porter': '2W • 3W • Tata Ace • 8ft • 14ft Truck',
        'rapido': 'Bike • Parcel • Delivery • Auto • Cab',
        'ola': 'Bike • Auto • Mini • Prime Sedan/SUV',
        'uber': 'Moto • Auto • Uber Go • Premier • XL',
      },
      'hi': {
        'porter': '2W • 3W • टाटा एस • 8ft • 14ft ट्रक',
        'rapido': 'बाइक • पार्सल • डिलीवरी • ऑटो • कैब',
        'ola': 'बाइक • ऑटो • मिनी • प्राइम सेडान/SUV',
        'uber': 'मोटो • ऑटो • उबर गो • प्रीमियर • XL',
      },
      'kn': {
        'porter': '2W • 3W • ಟಾಟಾ ಏಸ್ • 8ft • 14ft ಟ್ರಕ್',
        'rapido': 'ಬೈಕ್ • ಪಾರ್ಸೆಲ್ • ಡೆಲಿವರಿ • ಆಟೋ • ಕ್ಯಾಬ್',
        'ola': 'ಬೈಕ್ • ಆಟೋ • ಮಿನಿ • ಪ್ರೈಮ್ ಸೆಡಾನ್/SUV',
        'uber': 'ಮೋಟೋ • ಆಟೋ • ಉಬರ್ ಗೋ • ಪ್ರೀಮಿಯರ್ • XL',
      },
      'te': {
        'porter': '2W • 3W • టాటా ఏస్ • 8ft • 14ft ట్రక్',
        'rapido': 'బైక్ • పార్సెల్ • డెలివరీ • ఆటో • క్యాబ్',
        'ola': 'బైక్ • ఆటో • మినీ • ప్రైమ్ సెడాన్/SUV',
        'uber': 'మోటో • ఆటో • ఉబర్ గో • ప్రీమియర్ • XL',
      },
    };
    return map[lang]?[keyName] ?? map['en']![keyName]!;
  }

  static String vehicleLabel(String lang, String id) {
    const map = {
      'en': {
        '2w': '2 Wheeler (Bike / Scooter)',
        '3w': '3 Wheeler (Auto / Ape / Cargo 3W)',
        'cab_mini': 'Mini / Sedan Cab (Go / Mini / Prime)',
        'cab_suv': 'SUV / XL Cab (6-7 Seater)',
        'truck_mini': 'Mini Truck / Pickup (Tata Ace / 8ft)',
        'truck_heavy': 'Heavy Truck (14ft / Canter)',
      },
      'hi': {
        '2w': '2 व्हीलर (बाइक / स्कूटर)',
        '3w': '3 व्हीलर (ऑटो / कार्गो 3W)',
        'cab_mini': 'मिनी / सेडान कैब (गो / मिनी / प्राइम)',
        'cab_suv': 'SUV / XL कैब (6-7 सीटर)',
        'truck_mini': 'मिनी ट्रक / पिकअप (टाटा एस / 8ft)',
        'truck_heavy': 'हैवी ट्रक (14ft / कैंटर)',
      },
      'kn': {
        '2w': '2 ವೀಲರ್ (ಬೈಕ್ / ಸ್ಕೂಟರ್)',
        '3w': '3 ವೀಲರ್ (ಆಟೋ / ಕಾರ್ಗೋ 3W)',
        'cab_mini': 'ಮಿನಿ / ಸೆಡಾನ್ ಕ್ಯಾಬ್ (ಗೋ / ಮಿನಿ / ಪ್ರೈಮ್)',
        'cab_suv': 'SUV / XL ಕ್ಯಾಬ್ (6-7 ಸೀಟರ್)',
        'truck_mini': 'ಮಿನಿ ಟ್ರಕ್ / ಪಿಕಪ್ (ಟಾಟಾ ಏಸ್ / 8ft)',
        'truck_heavy': 'ಹೆವಿ ಟ್ರಕ್ (14ft / ಕ್ಯಾಂಟರ್)',
      },
      'te': {
        '2w': '2 వీలర్ (బైక్ / స్కూటర్)',
        '3w': '3 వీలర్ (ఆటో / కార్గో 3W)',
        'cab_mini': 'మినీ / సెడాన్ క్యాబ్ (గో / మినీ / ప్రైమ్)',
        'cab_suv': 'SUV / XL క్యాబ్ (6-7 సీటర్)',
        'truck_mini': 'మినీ ట్రక్ / పికప్ (టాటా ఏస్ / 8ft)',
        'truck_heavy': 'హెవీ ట్రక్ (14ft / క్యాంటర్)',
      },
    };
    return map[lang]?[id] ?? map['en']![id]!;
  }

  static String vehicleShort(String lang, String id) {
    const map = {
      'en': {
        '2w': '2 Wheeler',
        '3w': '3 Wheeler',
        'cab_mini': 'Mini/Sedan Cab',
        'cab_suv': 'SUV / XL Cab',
        'truck_mini': 'Mini Truck / 8ft',
        'truck_heavy': 'Heavy Truck 14ft',
      },
      'hi': {
        '2w': '2 व्हीलर',
        '3w': '3 व्हीलर',
        'cab_mini': 'मिनी/सेडान कैब',
        'cab_suv': 'SUV / XL कैब',
        'truck_mini': 'मिनी ट्रक / 8ft',
        'truck_heavy': 'हैवी ट्रक 14ft',
      },
      'kn': {
        '2w': '2 ವೀಲರ್',
        '3w': '3 ವೀಲರ್',
        'cab_mini': 'ಮಿನಿ/ಸೆಡಾನ್ ಕ್ಯಾಬ್',
        'cab_suv': 'SUV / XL ಕ್ಯಾಬ್',
        'truck_mini': 'ಮಿನಿ ಟ್ರಕ್ / 8ft',
        'truck_heavy': 'ಹೆವಿ ಟ್ರಕ್ 14ft',
      },
      'te': {
        '2w': '2 వీలర్',
        '3w': '3 వీలర్',
        'cab_mini': 'మినీ/సెడాన్ క్యాబ్',
        'cab_suv': 'SUV / XL క్యాబ్',
        'truck_mini': 'మినీ ట్రక్ / 8ft',
        'truck_heavy': 'హెవీ ట్రక్ 14ft',
      },
    };
    return map[lang]?[id] ?? map['en']![id]!;
  }

  static String vehicleNotes(String lang, String id) {
    const map = {
      'en': {
        '2w': 'Porter • Rapido • Ola • Uber',
        '3w': 'Porter • Rapido • Ola • Uber',
        'cab_mini': 'Rapido • Ola • Uber',
        'cab_suv': 'Rapido • Ola • Uber',
        'truck_mini': 'Porter Commercial',
        'truck_heavy': 'Porter Heavy Commercial',
      },
      'hi': {
        '2w': 'पोर्टर • रैपिडो • ओला • उबर',
        '3w': 'पोर्टर • रैपिडो • ओला • उबर',
        'cab_mini': 'रैपिडो • ओला • उबर',
        'cab_suv': 'रैपिडो • ओला • उबर',
        'truck_mini': 'पोर्टर कमर्शियल',
        'truck_heavy': 'पोर्टर हैवी कमर्शियल',
      },
      'kn': {
        '2w': 'ಪೋರ್ಟರ್ • ರಾಪಿಡೋ • ಓಲಾ • ಉಬರ್',
        '3w': 'ಪೋರ್ಟರ್ • ರಾಪಿಡೋ • ಓಲಾ • ಉಬರ್',
        'cab_mini': 'ರಾಪಿಡೋ • ಓಲಾ • ಉಬರ್',
        'cab_suv': 'ರಾಪಿಡೋ • ಓಲಾ • ಉಬರ್',
        'truck_mini': 'ಪೋರ್ಟರ್ ಕಮರ್ಷಿಯಲ್',
        'truck_heavy': 'ಪೋರ್ಟರ್ ಹೆವಿ ಕಮರ್ಷಿಯಲ್',
      },
      'te': {
        '2w': 'పోర్టర్ • ర్యాపిడో • ఓలా • ఉబర్',
        '3w': 'పోర్టర్ • ర్యాపిడో • ఓలా • ఉబర్',
        'cab_mini': 'ర్యాపిడో • ఓలా • ఉబర్',
        'cab_suv': 'ర్యాపిడో • ఓలా • ఉబర్',
        'truck_mini': 'పోర్టర్ కమర్షియల్',
        'truck_heavy': 'పోర్టర్ హెవీ కమర్షియల్',
      },
    };
    return map[lang]?[id] ?? map['en']![id]!;
  }

  static String bannerVehicle(String lang, String veh) {
    switch (lang) {
      case 'hi':
        return 'वाहन: $veh';
      case 'kn':
        return 'ವಾಹನ: $veh';
      case 'te':
        return 'వాహనం: $veh';
      default:
        return 'Vehicle: $veh';
    }
  }

  static String autoAcceptTitle(String lang, String plat) {
    switch (lang) {
      case 'hi':
        return '$plat ऑटो एक्सेप्ट';
      case 'kn':
        return '$plat ಆಟೋ ಅಕ್ಸೆಪ್ಟ್';
      case 'te':
        return '$plat ఆటో యాక్సెప్ట్';
      default:
        return '$plat Auto Accept';
    }
  }

  static String notSupportedMsg(String lang, String veh, String plat) {
    switch (lang) {
      case 'hi':
        return '$veh, $plat पर नहीं चलता। वाहन बदलने के लिए टैप करें।';
      case 'kn':
        return '$veh, $plat ನಲ್ಲಿ ಲಭ್ಯವಿಲ್ಲ. ವಾಹನ ಬದಲಾಯಿಸಲು ಟ್ಯಾಪ್ ಮಾಡಿ.';
      case 'te':
        return '$veh, $plat లో అందుబాటులో లేదు. వాహనం మార్చడానికి నొక్కండి.';
      default:
        return '$veh is not supported on $plat. Tap to change vehicle.';
    }
  }

  static String minFareSub(String lang, String amt) {
    switch (lang) {
      case 'hi':
        return '₹$amt या उससे ऊपर का ऑर्डर स्वीकार होगा';
      case 'kn':
        return '₹$amt ಅಥವಾ ಅದಕ್ಕಿಂತ ಹೆಚ್ಚಿನ ಆರ್ಡರ್ ಸ್ವೀಕರಿಸಲಾಗುತ್ತದೆ';
      case 'te':
        return '₹$amt లేదా అంతకంటే ఎక్కువ ఆర్డర్ అంగీకరించబడుతుంది';
      default:
        return 'Accepts orders of ₹$amt or above';
    }
  }

  static String pickupTitle(String lang, String km) {
    switch (lang) {
      case 'hi':
        return 'पिकअप रेंज ($km किमी)';
      case 'kn':
        return 'ಪಿಕಪ್ ವ್ಯಾಪ್ತಿ ($km ಕಿ.ಮೀ)';
      case 'te':
        return 'పికప్ పరిధి ($km కి.మీ)';
      default:
        return 'Pickup Range ($km km)';
    }
  }

  static String pickupSub(String lang, String km) {
    switch (lang) {
      case 'hi':
        return 'अधिकतम $km किमी दूरी तक का पिकअप उठाएगा';
      case 'kn':
        return 'ಗರಿಷ್ಠ $km ಕಿ.ಮೀ ದೂರದವರೆಗಿನ ಪಿಕಪ್ ಸ್ವೀಕರಿಸುತ್ತದೆ';
      case 'te':
        return 'గరిష్టంగా $km కి.మీ దూరం వరకు పికప్ తీసుకుంటుంది';
      default:
        return 'Accepts pickup within max $km km distance';
    }
  }

  static String dropTitle(String lang, String km) {
    switch (lang) {
      case 'hi':
        return 'ड्रॉप रेंज ($km किमी)';
      case 'kn':
        return 'ಡ್ರಾಪ್ ವ್ಯಾಪ್ತಿ ($km ಕಿ.ಮೀ)';
      case 'te':
        return 'డ్రాప్ పరిధి ($km కి.మీ)';
      default:
        return 'Drop Range ($km km)';
    }
  }

  static String dropSub(String lang, String km) {
    switch (lang) {
      case 'hi':
        return 'चालू करने पर अधिकतम $km किमी ड्रॉप सीमा लगेगी';
      case 'kn':
        return 'ಆನ್ ಮಾಡಿದಾಗ ಗರಿಷ್ಠ $km ಕಿ.ಮೀ ಡ್ರಾಪ್ ಮಿತಿ ಇರುತ್ತದೆ';
      case 'te':
        return 'ఆన్ చేసినప్పుడు గరిష్టంగా $km కి.మీ డ్రాప్ పరిమితి ఉంటుంది';
      default:
        return 'Limits max drop distance to $km km when ON';
    }
  }

  static String dropSnack(String lang, String plat) {
    switch (lang) {
      case 'hi':
        return '$plat: ड्रॉप लोकेशन चालू -> न्यूनतम किराया ऑटो-बंद हो गया';
      case 'kn':
        return '$plat: ಡ್ರಾಪ್ ಸ್ಥಳ ಆನ್ -> ಕನಿಷ್ಠ ದರ ಸ್ವಯಂ-ಆಫ್ ಆಗಿದೆ';
      case 'te':
        return '$plat: డ్రాప్ లొకేషన్ ఆన్ -> కనీస ఛార్జీ ఆటో-ఆఫ్ అయింది';
      default:
        return '$plat: Drop Location ON -> Minimum Fare auto-OFF';
    }
  }

  static String quickControlTitle(String lang, String veh) {
    switch (lang) {
      case 'hi':
        return 'क्विक कंट्रोल ($veh)';
      case 'kn':
        return 'ತ್ವರಿತ ನಿಯಂತ್ರಣ ($veh)';
      case 'te':
        return 'క్విక్ కంట్రోల్ ($veh)';
      default:
        return 'Quick Control ($veh)';
    }
  }

  static String appsListLabel(String lang, String apps) {
    switch (lang) {
      case 'hi':
        return 'ऐप्स: $apps';
      case 'kn':
        return 'ಆ್ಯಪ್‌ಗಳು: $apps';
      case 'te':
        return 'యాప్‌లు: $apps';
      default:
        return 'Apps: $apps';
    }
  }

  static String appNotInstalledMsg(String lang, String plat) {
    switch (lang) {
      case 'hi':
        return '$plat ऐप इस फोन में इंस्टॉल नहीं है';
      case 'kn':
        return '$plat ಆ್ಯಪ್ ಈ ಫೋನ್‌ನಲ್ಲಿ ಇನ್‌ಸ್ಟಾಲ್ ಆಗಿಲ್ಲ';
      case 'te':
        return '$plat యాప్ ఈ ఫోన్‌లో ఇన్‌స్టాల్ కాలేదు';
      default:
        return '$plat app is not installed on this phone';
    }
  }

  static List<Map<String, String>> subOptions(
    String lang,
    String appKey,
    String vehicleId,
  ) {
    if (appKey == 'porter') {
      if (vehicleId == '2w') {
        if (lang == 'hi') {
          return [
            {
              't': '2W एक्सप्रेस डिलीवरी',
              's': '2-व्हीलर लोकल पार्सल और बॉक्स ऑर्डर स्वीकार होंगे',
            },
            {
              't': '2W कूरियर / डॉक्यूमेंट',
              's': 'डॉक्यूमेंट और छोटे कूरियर ट्रिप स्वीकार होंगे',
            },
          ];
        } else if (lang == 'kn') {
          return [
            {
              't': '2W ಎಕ್ಸ್‌ಪ್ರೆಸ್ ಡೆಲಿವರಿ',
              's': '2-ವೀಲರ್ ಸ್ಥಳೀಯ ಪಾರ್ಸೆಲ್ ಮತ್ತು ಬಾಕ್ಸ್ ಆರ್ಡರ್‌ಗಳು',
            },
            {
              't': '2W ಕೊರಿಯರ್ / ದಾಖಲೆ',
              's': 'ದಾಖಲೆ ಮತ್ತು ಸಣ್ಣ ಕೊರಿಯರ್ ಟ್ರಿಪ್‌ಗಳು',
            },
          ];
        } else if (lang == 'te') {
          return [
            {
              't': '2W ఎక్స్‌ప్రెస్ డెలివరీ',
              's': '2-వీలర్ లోకల్ పార్సెల్ & బాక్స్ ఆర్డర్లు అంగీకరించబడతాయి',
            },
            {
              't': '2W కొరియర్ / డాక్యుమెంట్',
              's': 'డాక్యుమెంట్ మరియు చిన్న కొరియర్ ట్రిప్స్',
            },
          ];
        }
        return [
          {
            't': '2W Express Delivery',
            's': '2-Wheeler local parcel & box orders accepted',
          },
          {
            't': '2W Courier / Document',
            's': 'Document and small courier trips accepted',
          },
        ];
      } else {
        final vName = vehicleShort(lang, vehicleId);
        if (lang == 'hi') {
          return [
            {
              't': '$vName स्टैंडर्ड लोड',
              's': '$vName कमर्शियल बुकिंग ऑर्डर स्वीकार होंगे',
            },
            {
              't': 'हेल्पर / लोडिंग ऑर्डर',
              's': 'ड्राइवर + हेल्पर लोडिंग/अनलोडिंग वाले ऑर्डर भी लें',
            },
          ];
        } else if (lang == 'kn') {
          return [
            {
              't': '$vName ಸ್ಟ್ಯಾಂಡರ್ಡ್ ಲೋಡ್',
              's': '$vName ಕಮರ್ಷಿಯಲ್ ಬುಕಿಂಗ್ ಆರ್ಡರ್‌ಗಳು',
            },
            {
              't': 'ಹೆಲ್ಪರ್ / ಲೋಡಿಂಗ್ ಆರ್ಡರ್',
              's': 'ಡ್ರೈವರ್ + ಹೆಲ್ಪರ್ ಲೋಡಿಂಗ್ ಆರ್ಡರ್‌ಗಳನ್ನು ಸ್ವೀಕರಿಸಿ',
            },
          ];
        } else if (lang == 'te') {
          return [
            {
              't': '$vName స్టాండర్డ్ లోడ్',
              's': '$vName కమర్షియల్ బుకింగ్ ఆర్డర్లు అంగీకరించబడతాయి',
            },
            {
              't': 'హెల్పర్ / లోడింగ్ ఆర్డర్లు',
              's': 'డ్రైవర్ + హెల్పర్ లోడింగ్/అన్‌లోడింగ్ ఆర్డర్లు కూడా తీసుకోండి',
            },
          ];
        }
        return [
          {
            't': '$vName Standard Load',
            's': '$vName commercial booking orders accepted',
          },
          {
            't': 'Helper / Loading Orders',
            's': 'Accept orders requiring loading/unloading helper',
          },
        ];
      }
    }

    if (appKey == 'rapido') {
      if (vehicleId == '2w') {
        if (lang == 'hi') {
          return [
            {
              't': 'बाइक / डायरेक्ट बाइक',
              's': 'सिर्फ पैसेंजर बाइक टैक्सी और डायरेक्ट बाइक राइड उठाएगा',
            },
            {
              't': 'पार्सल (Parcel)',
              's': 'सिर्फ रैपिडो पार्सल पिकअप/ड्रॉप ऑर्डर उठाएगा',
            },
            {
              't': 'डिलीवरी (Delivery)',
              's': 'सिर्फ फ़ूड, ग्रॉसरी और स्टोर डिलीवरी ऑर्डर उठाएगा',
            },
          ];
        } else if (lang == 'kn') {
          return [
            {
              't': 'ಬೈಕ್ / ಡೈರೆಕ್ಟ್ ಬೈಕ್',
              's': 'ಪ್ಯಾಸೆಂಜರ್ ಬೈಕ್ ಟ್ಯಾಕ್ಸಿ ಮತ್ತು ಡೈರೆಕ್ಟ್ ಬೈಕ್ ರೈಡ್‌ಗಳು',
            },
            {
              't': 'ಪಾರ್ಸೆಲ್ (Parcel)',
              's': 'ಕೇವಲ ರಾಪಿಡೋ ಪಾರ್ಸೆಲ್ ಪಿಕಪ್/ಡ್ರಾಪ್ ಆರ್ಡರ್‌ಗಳು',
            },
            {
              't': 'ಡೆಲಿವರಿ (Delivery)',
              's': 'ಕೇವಲ ಫುಡ್, ದಿನಸಿ ಮತ್ತು ಸ್ಟೋರ್ ಡೆಲಿವರಿ ಆರ್ಡರ್‌ಗಳು',
            },
          ];
        } else if (lang == 'te') {
          return [
            {
              't': 'బైక్ / డైరెక్ట్ బైక్',
              's': 'కేవలం ప్యాసింజర్ బైక్ టాక్సీ మరియు డైరెక్ట్ బైక్ రైడ్‌లు',
            },
            {
              't': 'పార్సెల్ (Parcel)',
              's': 'కేవలం ర్యాపిడో పార్సెల్ పికప్/డ్రాప్ ఆర్డర్లు',
            },
            {
              't': 'డెలివరీ (Delivery)',
              's': 'కేవలం ఫుడ్, గ్రోసరీ మరియు స్టోర్ డెలివరీ ఆర్డర్లు',
            },
          ];
        }
        return [
          {
            't': 'Bike / Direct Bike',
            's': 'Accepts passenger Bike Taxi and Direct Bike rides',
          },
          {'t': 'Parcel', 's': 'Accepts Rapido Parcel pickup/drop orders only'},
          {
            't': 'Delivery',
            's': 'Accepts Food, Grocery and Store delivery orders',
          },
        ];
      } else if (vehicleId == '3w') {
        if (lang == 'hi') {
          return [
            {'t': 'रैपिडो ऑटो राइड', 's': 'पैसेंजर ऑटो बुकिंग स्वीकार होंगी'},
            {
              't': 'ऑटो पार्सल / सामान',
              's': 'ऑटो पार्सल और लगेज बुकिंग स्वीकार होंगी',
            },
          ];
        } else if (lang == 'kn') {
          return [
            {'t': 'ರಾಪಿಡೋ ಆಟೋ ರೈಡ್', 's': 'ಪ್ಯಾಸೆಂಜರ್ ಆಟೋ ಬುಕಿಂಗ್‌ಗಳು'},
            {
              't': 'ಆಟೋ ಪಾರ್ಸೆಲ್ / ಸರಕು',
              's': 'ಆಟೋ ಪಾರ್ಸೆಲ್ ಮತ್ತು ಲಗೇಜ್ ಬುಕಿಂಗ್‌ಗಳು',
            },
          ];
        } else if (lang == 'te') {
          return [
            {
              't': 'ర్యాపిడో ఆటో రైడ్',
              's': 'ప్యాసింజర్ ఆటో బుకింగ్‌లు అంగీకరించబడతాయి',
            },
            {
              't': 'ఆటో పార్సెల్ / సరుకు',
              's': 'ఆటో పార్సెల్ మరియు లగేజ్ బుకింగ్‌లు',
            },
          ];
        }
        return [
          {'t': 'Rapido Auto Ride', 's': 'Passenger Auto bookings accepted'},
          {
            't': 'Auto Parcel / Goods',
            's': 'Auto parcel and luggage bookings accepted',
          },
        ];
      } else {
        if (lang == 'hi') {
          return [
            {
              't': 'रैपिडो कैब इकोनॉमी',
              's': 'नॉन-AC और मिनी कैब बुकिंग स्वीकार होंगी',
            },
            {
              't': 'कैब AC / सेडान / XL',
              's': 'AC सेडान और 6-सीटर कैब राइड स्वीकार होंगी',
            },
          ];
        } else if (lang == 'kn') {
          return [
            {
              't': 'ರಾಪಿಡೋ ಕ್ಯಾಬ್ ಎಕಾನಮಿ',
              's': 'ನಾನ್-AC ಮತ್ತು ಮಿನಿ ಕ್ಯಾಬ್ ಬುಕಿಂಗ್‌ಗಳು',
            },
            {
              't': 'ಕ್ಯಾಬ್ AC / ಸೆಡಾನ್ / XL',
              's': 'AC ಸೆಡಾನ್ ಮತ್ತು 6-ಸೀಟರ್ ಕ್ಯಾಬ್ ರೈಡ್‌ಗಳು',
            },
          ];
        } else if (lang == 'te') {
          return [
            {
              't': 'ర్యాపిడో క్యాబ్ ఎకానమీ',
              's': 'నాన్-AC మరియు మినీ క్యాబ్ బుకింగ్‌లు',
            },
            {
              't': 'క్యాబ్ AC / సెడాన్ / XL',
              's': 'AC సెడాన్ మరియు 6-సీటర్ క్యాబ్ రైడ్‌లు',
            },
          ];
        }
        return [
          {
            't': 'Rapido Cab Economy',
            's': 'Non-AC and Mini cab bookings accepted',
          },
          {
            't': 'Cab AC / Sedan / XL',
            's': 'AC Sedan and 6-seater cab rides accepted',
          },
        ];
      }
    }

    if (appKey == 'ola') {
      if (vehicleId == '2w') {
        if (lang == 'hi') {
          return [
            {'t': 'ओला बाइक राइड', 's': 'ओला बाइक पैसेंजर राइड स्वीकार होंगी'},
            {
              't': 'ओला पार्सल',
              's': 'ओला पार्सल पैकेज डिलीवरी ऑर्डर स्वीकार होंगे',
            },
          ];
        } else if (lang == 'kn') {
          return [
            {'t': 'ಓಲಾ ಬೈಕ್ ರೈಡ್', 's': 'ಓಲಾ ಬೈಕ್ ಪ್ಯಾಸೆಂಜರ್ ರೈಡ್‌ಗಳು'},
            {
              't': 'ಓಲಾ ಪಾರ್ಸೆಲ್',
              's': 'ಓಲಾ ಪಾರ್ಸೆಲ್ ಪ್ಯಾಕೇಜ್ ಡೆಲಿವರಿ ಆರ್ಡರ್‌ಗಳು',
            },
          ];
        } else if (lang == 'te') {
          return [
            {
              't': 'ఓలా బైక్ రైడ్',
              's': 'ఓలా బైక్ ప్యాసింజర్ రైడ్‌లు అంగీకరించబడతాయి',
            },
            {
              't': 'ఓలా పార్సెల్',
              's': 'ఓలా పార్సెల్ ప్యాకేజీ డెలివరీ ఆర్డర్లు',
            },
          ];
        }
        return [
          {'t': 'Ola Bike Ride', 's': 'Ola Bike passenger rides accepted'},
          {
            't': 'Ola Parcel',
            's': 'Ola Parcel package delivery orders accepted',
          },
        ];
      } else if (vehicleId == '3w') {
        if (lang == 'hi') {
          return [
            {'t': 'ओला ऑटो', 's': 'ओला ऑटो 3-व्हीलर राइड स्वीकार होंगी'},
          ];
        } else if (lang == 'kn') {
          return [
            {'t': 'ಓಲಾ ಆಟೋ', 's': 'ಓಲಾ ಆಟೋ 3-ವೀಲರ್ ರೈಡ್‌ಗಳು'},
          ];
        } else if (lang == 'te') {
          return [
            {'t': 'ఓలా ఆటో', 's': 'ఓలా ఆటో 3-వీలర్ రైడ్‌లు అంగీకరించబడతాయి'},
          ];
        }
        return [
          {'t': 'Ola Auto', 's': 'Ola Auto 3-wheeler rides accepted'},
        ];
      } else if (vehicleId == 'cab_mini') {
        if (lang == 'hi') {
          return [
            {
              't': 'ओला मिनी / माइक्रो',
              's': 'हैचबैक मिनी और माइक्रो राइड स्वीकार होंगी',
            },
            {
              't': 'प्राइम सेडान / प्लस',
              's': 'प्राइम सेडान और प्राइम प्लस बुकिंग स्वीकार होंगी',
            },
          ];
        } else if (lang == 'kn') {
          return [
            {
              't': 'ಓಲಾ ಮಿನಿ / ಮೈಕ್ರೋ',
              's': 'ಹ್ಯಾಚ್‌ಬ್ಯಾಕ್ ಮಿನಿ ಮತ್ತು ಮೈಕ್ರೋ ರೈಡ್‌ಗಳು',
            },
            {
              't': 'ಪ್ರೈಮ್ ಸೆಡಾನ್ / ಪ್ಲಸ್',
              's': 'ಪ್ರೈಮ್ ಸೆಡಾನ್ ಮತ್ತು ಪ್ರೈಮ್ ಪ್ಲಸ್ ಬುಕಿಂಗ್‌ಗಳು',
            },
          ];
        } else if (lang == 'te') {
          return [
            {
              't': 'ఓలా మినీ / మైక్రో',
              's': 'హ్యాచ్‌బ్యాక్ మినీ మరియు మైక్రో రైడ్‌లు',
            },
            {
              't': 'ప్రైమ్ సెడాన్ / ప్లస్',
              's': 'ప్రైమ్ సెడాన్ మరియు ప్రైమ్ ప్లస్ బుకింగ్‌లు',
            },
          ];
        }
        return [
          {
            't': 'Ola Mini / Micro',
            's': 'Hatchback Mini and Micro rides accepted',
          },
          {
            't': 'Prime Sedan / Plus',
            's': 'Prime Sedan and Prime Plus bookings accepted',
          },
        ];
      } else {
        if (lang == 'hi') {
          return [
            {'t': 'प्राइम SUV / XL', 's': '6-7 सीटर SUV बुकिंग स्वीकार होंगी'},
            {
              't': 'आउटस्टेशन / रेंटल',
              's': 'घंटे के रेंटल और आउटस्टेशन ट्रिप स्वीकार होंगे',
            },
          ];
        } else if (lang == 'kn') {
          return [
            {'t': 'ಪ್ರೈಮ್ SUV / XL', 's': '6-7 ಸೀಟರ್ SUV ಬುಕಿಂಗ್‌ಗಳು'},
            {
              't': 'ಔಟ್‌ಸ್ಟೇಷನ್ / ರೆಂಟಲ್',
              's': 'ಗಂಟೆಯ ಬಾಡಿಗೆ ಮತ್ತು ಔಟ್‌ಸ್ಟೇಷನ್ ಟ್ರಿಪ್‌ಗಳು',
            },
          ];
        } else if (lang == 'te') {
          return [
            {
              't': 'ప్రైమ్ SUV / XL',
              's': '6-7 సీటర్ SUV బుకింగ్‌లు అంగీకరించబడతాయి',
            },
            {
              't': 'అవుట్‌స్టేషన్ / రెంటల్స్',
              's': 'గంటల అద్దె మరియు అవుట్‌స్టేషన్ ట్రిప్స్',
            },
          ];
        }
        return [
          {'t': 'Prime SUV / XL', 's': '6-7 Seater SUV bookings accepted'},
          {
            't': 'Outstation / Rentals',
            's': 'Hourly rentals and outstation trips accepted',
          },
        ];
      }
    }

    // Uber
    if (vehicleId == '2w') {
      if (lang == 'hi') {
        return [
          {
            't': 'उबर मोटो (Moto)',
            's': 'उबर मोटो बाइक पैसेंजर ट्रिप स्वीकार होंगे',
          },
          {
            't': 'उबर कूरियर / पैकेज',
            's': 'उबर कनेक्ट पार्सल डिलीवरी ऑर्डर स्वीकार होंगे',
          },
        ];
      } else if (lang == 'kn') {
        return [
          {
            't': 'ಉಬರ್ ಮೋಟೋ (Moto)',
            's': 'ಉಬರ್ ಮೋಟೋ ಬೈಕ್ ಪ್ಯಾಸೆಂಜರ್ ಟ್ರಿಪ್‌ಗಳು',
          },
          {
            't': 'ಉಬರ್ ಕೊರಿಯರ್ / ಪ್ಯಾಕೇಜ್',
            's': 'ಉಬರ್ ಕನೆಕ್ಟ್ ಪಾರ್ಸೆಲ್ ಡೆಲಿವರಿ ಆರ್ಡರ್‌ಗಳು',
          },
        ];
      } else if (lang == 'te') {
        return [
          {
            't': 'ఉబర్ మోటో (Moto)',
            's': 'ఉబర్ మోటో బైక్ ప్యాసింజర్ ట్రిప్స్ అంగీకరించబడతాయి',
          },
          {
            't': 'ఉబర్ కొరియర్ / ప్యాకేజీ',
            's': 'ఉబర్ కనెక్ట్ పార్సెల్ డెలివరీ ఆర్డర్లు',
          },
        ];
      }
      return [
        {'t': 'Uber Moto', 's': 'Uber Moto bike passenger trips accepted'},
        {
          't': 'Uber Courier / Package',
          's': 'Uber Connect parcel delivery orders accepted',
        },
      ];
    } else if (vehicleId == '3w') {
      if (lang == 'hi') {
        return [
          {'t': 'उबर ऑटो', 's': 'उबर ऑटो 3-व्हीलर ट्रिप स्वीकार होंगे'},
          {'t': 'ऑटो कूरियर', 's': 'ऑटो पार्सल डिलीवरी ट्रिप स्वीकार होंगे'},
        ];
      } else if (lang == 'kn') {
        return [
          {'t': 'ಉಬರ್ ಆಟೋ', 's': 'ಉಬರ್ ಆಟೋ 3-ವೀಲರ್ ಟ್ರಿಪ್‌ಗಳು'},
          {'t': 'ಆಟೋ ಕೊರಿಯರ್', 's': 'ಆಟೋ ಪಾರ್ಸೆಲ್ ಡೆಲಿವರಿ ಟ್ರಿಪ್‌ಗಳು'},
        ];
      } else if (lang == 'te') {
        return [
          {'t': 'ఉబర్ ఆటో', 's': 'ఉబర్ ఆటో 3-వీలర్ ట్రిప్స్ అంగీకరించబడతాయి'},
          {'t': 'ఆటో కొరియర్', 's': 'ఆటో పార్సెల్ డెలివరీ ట్రిప్స్'},
        ];
      }
      return [
        {'t': 'Uber Auto', 's': 'Uber Auto 3-wheeler trips accepted'},
        {'t': 'Auto Courier', 's': 'Auto parcel delivery trips accepted'},
      ];
    } else if (vehicleId == 'cab_mini') {
      if (lang == 'hi') {
        return [
          {
            't': 'उबर गो / गो सेडान',
            's': 'उबर गो और गो सेडान राइड स्वीकार होंगे',
          },
          {
            't': 'उबर प्रीमियर',
            's': 'उबर प्रीमियर कम्फर्ट ट्रिप स्वीकार होंगे',
          },
        ];
      } else if (lang == 'kn') {
        return [
          {'t': 'ಉಬರ್ ಗೋ / ಗೋ ಸೆಡಾನ್', 's': 'ಉಬರ್ ಗೋ ಮತ್ತು ಗೋ ಸೆಡಾನ್ ರೈಡ್‌ಗಳು'},
          {'t': 'ಉಬರ್ ಪ್ರೀಮಿಯರ್', 's': 'ಉಬರ್ ಪ್ರೀಮಿಯರ್ ಕಂಫರ್ಟ್ ಟ್ರಿಪ್‌ಗಳು'},
        ];
      } else if (lang == 'te') {
        return [
          {'t': 'ఉబర్ గో / గో సెడాన్', 's': 'ఉబర్ గో మరియు గో సెడాన్ రైడ్‌లు'},
          {'t': 'ఉబర్ ప్రీమియర్', 's': 'ఉబర్ ప్రీమియర్ కంఫర్ట్ ట్రిప్స్'},
        ];
      }
      return [
        {'t': 'Uber Go / Go Sedan', 's': 'UberGo and Go Sedan rides accepted'},
        {'t': 'Uber Premier', 's': 'Uber Premier comfort trips accepted'},
      ];
    } else {
      if (lang == 'hi') {
        return [
          {
            't': 'उबर XL (6-सीटर)',
            's': 'SUV और 6-सीटर उबर XL ट्रिप स्वीकार होंगे',
          },
          {
            't': 'इंटरसिटी / रेंटल',
            's': 'आउटस्टेशन इंटरसिटी और रेंटल ट्रिप स्वीकार होंगे',
          },
        ];
      } else if (lang == 'kn') {
        return [
          {
            't': 'ಉಬರ್ XL (6-ಸೀಟರ್)',
            's': 'SUV ಮತ್ತು 6-ಸೀಟರ್ ಉಬರ್ XL ಟ್ರಿಪ್‌ಗಳು',
          },
          {
            't': 'ಇಂಟರ್‌ಸಿಟಿ / ರೆಂಟಲ್',
            's': 'ಔಟ್‌ಸ್ಟೇಷನ್ ಇಂಟರ್‌ಸಿಟಿ ಮತ್ತು ರೆಂಟಲ್ ಟ್ರಿಪ್‌ಗಳು',
          },
        ];
      } else if (lang == 'te') {
        return [
          {'t': 'ఉబర్ XL (6-సీటర్)', 's': 'SUV మరియు 6-సీటర్ ఉబర్ XL ట్రిప్స్'},
          {
            't': 'ఇంటర్‌సిటీ / రెంటల్స్',
            's': 'అవుట్‌స్టేషన్ ఇంటర్‌సిటీ మరియు రెంటల్ ట్రిప్స్',
          },
        ];
      }
      return [
        {
          't': 'Uber XL (6-Seater)',
          's': 'SUV and 6-seater UberXL trips accepted',
        },
        {
          't': 'Intercity / Rentals',
          's': 'Outstation Intercity and Hourly Rental trips',
        },
      ];
    }
  }
}

class SplashIntroScreen extends StatefulWidget {
  const SplashIntroScreen({super.key});

  @override
  State<SplashIntroScreen> createState() => _SplashIntroScreenState();
}

class _SplashIntroScreenState extends State<SplashIntroScreen>
    with TickerProviderStateMixin {
  static const _channel = MethodChannel(
    'com.autoaccept.ride_auto_accept/accessibility',
  );

  late AnimationController _masterController;
  late AnimationController _loopController;
  late Animation<double> _logoSlideIn;
  late Animation<double> _titleFade;
  late Animation<double> _progressAnim;
  String _lang = 'en';

  @override
  void initState() {
    super.initState();
    _loadSavedLanguage();

    _masterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2450),
    );

    _loopController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();

    _logoSlideIn = CurvedAnimation(
      parent: _masterController,
      curve: const Interval(0.0, 0.28, curve: Curves.easeOutBack),
    );

    _titleFade = CurvedAnimation(
      parent: _masterController,
      curve: const Interval(0.10, 0.38, curve: Curves.easeOut),
    );

    _progressAnim = CurvedAnimation(
      parent: _masterController,
      curve: const Interval(0.08, 0.96, curve: Curves.easeInOutCubic),
    );

    _runSplashSequence();
  }

  Future<void> _loadSavedLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('selected_lang') ?? 'en';
    if (mounted) {
      setState(() => _lang = saved);
    }
  }

  Future<void> _runSplashSequence() async {
    try {
      await _channel.invokeMethod('playStartupSound');
    } catch (_) {}

    await Future.wait([
      () async {
        try {
          await _masterController.forward();
        } catch (_) {}
      }(),
      RidovexaCloudService.instance.initialize().timeout(
        const Duration(seconds: 3),
        onTimeout: () {},
      ),
    ]);
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (_, __, ___) => const MainShellScreen(),
        transitionsBuilder: (_, anim, __, child) {
          return FadeTransition(opacity: anim, child: child);
        },
      ),
    );
  }

  @override
  void dispose() {
    _masterController.dispose();
    _loopController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const navyDark = Color(0xFF0F233C);
    const orangeAccent = Color(0xFFF47B1E);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      body: AnimatedBuilder(
        animation: Listenable.merge([_masterController, _loopController]),
        builder: (context, _) {
          final pct = (_progressAnim.value * 100).round().clamp(0, 100);
          final step1Done = pct >= 25;
          final step2Done = pct >= 55;
          final step3Done = pct >= 96;

          return CustomPaint(
            painter: _SplashCornerWavesPainter(),
            child: SafeArea(
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Transform.translate(
                    offset: Offset(
                      (1.0 - _logoSlideIn.value) * -65.0,
                      math.sin(_loopController.value * math.pi * 2) * 2.0,
                    ),
                    child: Transform.scale(
                      scale: 0.72 + 0.28 * _logoSlideIn.value,
                      child: SizedBox(
                        width: 124,
                        height: 118,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CustomPaint(
                              size: const Size(122, 118),
                              painter: _RidovexaAuraPainter(
                                progress: _loopController.value,
                              ),
                            ),
                            _RidovexaLogoBadge(
                              size: 104,
                              glowPulse: _loopController.value,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Opacity(
                    opacity: _titleFade.value,
                    child: Column(
                      children: [
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 16),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _RidovexaWordmark(
                              fontSize: 30,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppLang.tr(_lang, 'smart_dispatch'),
                          style: const TextStyle(
                            color: navyDark,
                            fontSize: 11.2,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.4,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 52),
                          child: Row(
                            children: [
                              Expanded(
                                child: Container(
                                  height: 1.2,
                                  color: navyDark.withOpacity(0.28),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: Transform.scale(
                                  scale:
                                      0.95 +
                                      0.16 *
                                          math.sin(
                                            _loopController.value * math.pi * 2,
                                          ),
                                  child: const Icon(
                                    Icons.bolt_rounded,
                                    color: orangeAccent,
                                    size: 22,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  height: 1.2,
                                  color: navyDark.withOpacity(0.28),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildSplashAppTile(
                            index: 0,
                            label: AppLang.platformName(_lang, 'porter'),
                            iconWidget: const Icon(
                              Icons.local_shipping_rounded,
                              color: navyDark,
                              size: 23,
                            ),
                          ),
                        ),
                        _verticalAppDivider(),
                        Expanded(
                          child: _buildSplashAppTile(
                            index: 1,
                            label: AppLang.platformName(_lang, 'rapido'),
                            iconWidget: const Icon(
                              Icons.moped_rounded,
                              color: orangeAccent,
                              size: 24,
                            ),
                          ),
                        ),
                        _verticalAppDivider(),
                        Expanded(
                          child: _buildSplashAppTile(
                            index: 2,
                            label: AppLang.platformName(_lang, 'ola'),
                            iconWidget: const Icon(
                              Icons.directions_car_rounded,
                              color: navyDark,
                              size: 23,
                            ),
                          ),
                        ),
                        _verticalAppDivider(),
                        Expanded(
                          child: _buildSplashAppTile(
                            index: 3,
                            label: AppLang.platformName(_lang, 'uber'),
                            iconWidget: const Text(
                              'U',
                              style: TextStyle(
                                fontSize: 22,
                                height: 1.0,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF111827),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: _CenterRiderPhoneScenePainter(
                          loopT: _loopController.value,
                          entryT: _masterController.value,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(26, 2, 26, 28),
                    child: Column(
                      children: [
                        Text(
                          AppLang.tr(_lang, 'getting_ready'),
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: navyDark,
                          ),
                        ),
                        const SizedBox(height: 11),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 10,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE2E8F0),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: (pct / 100.0).clamp(0.04, 1.0),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [
                                          Color(0xFFF47B1E),
                                          Color(0xFFFF9838),
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                      boxShadow: [
                                        BoxShadow(
                                          color: orangeAccent.withOpacity(0.35),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 40,
                              child: Text(
                                '$pct%',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: navyDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _buildStepNode(
                              label: AppLang.tr(_lang, 'step_init'),
                              isDone: step1Done,
                              spinAngle: _loopController.value * math.pi * 2,
                            ),
                            _buildDashedConnector(active: step1Done),
                            _buildStepNode(
                              label: AppLang.tr(_lang, 'step_check'),
                              isDone: step2Done,
                              spinAngle: _loopController.value * math.pi * 2,
                            ),
                            _buildDashedConnector(active: step2Done),
                            _buildStepNode(
                              label: AppLang.tr(_lang, 'step_prepare'),
                              isDone: step3Done,
                              spinAngle: _loopController.value * math.pi * 2,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _verticalAppDivider() {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 5),
      color: const Color(0xFFD5DEE8),
    );
  }

  Widget _buildSplashAppTile({
    required int index,
    required String label,
    required Widget iconWidget,
  }) {
    final start = 0.16 + index * 0.06;
    final end = (start + 0.22).clamp(0.0, 1.0);
    final raw = ((_masterController.value - start) / (end - start)).clamp(
      0.0,
      1.0,
    );
    final ease = Curves.easeOutBack.transform(raw);

    return Transform.translate(
      offset: Offset(0, (1.0 - ease) * 18.0),
      child: Opacity(
        opacity: raw,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFEAF0F6)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F233C).withOpacity(0.06),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 24, child: Center(child: iconWidget)),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F233C),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDashedConnector({required bool active}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16, left: 4, right: 4),
      child: Row(
        children: List.generate(
          5,
          (_) => Container(
            width: 4,
            height: 1.8,
            margin: const EdgeInsets.symmetric(horizontal: 1.5),
            decoration: BoxDecoration(
              color: active ? const Color(0xFFF47B1E) : const Color(0xFFCBD5E1),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepNode({
    required String label,
    required bool isDone,
    required double spinAngle,
  }) {
    const orangeAccent = Color(0xFFF47B1E);
    const navyDark = Color(0xFF0F233C);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        isDone
            ? Container(
                width: 24,
                height: 24,
                decoration: const BoxDecoration(
                  color: orangeAccent,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 15,
                ),
              )
            : SizedBox(
                width: 24,
                height: 24,
                child: CustomPaint(
                  painter: _DottedSpinnerPainter(angle: spinAngle),
                ),
              ),
        const SizedBox(height: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: navyDark,
          ),
        ),
      ],
    );
  }
}

class _DottedSpinnerPainter extends CustomPainter {
  final double angle;

  _DottedSpinnerPainter({required this.angle});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const radius = 9.0;
    const dotCount = 8;

    for (int i = 0; i < dotCount; i++) {
      final a = angle + (i * 2 * math.pi / dotCount);
      final opacity = ((i + 1) / dotCount).clamp(0.25, 1.0);
      final dx = center.dx + radius * math.cos(a);
      final dy = center.dy + radius * math.sin(a);
      canvas.drawCircle(
        Offset(dx, dy),
        1.8,
        Paint()..color = const Color(0xFFF47B1E).withOpacity(opacity),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DottedSpinnerPainter oldDelegate) => true;
}

class _SplashCornerWavesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final topLeftWave = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.42, 0)
      ..quadraticBezierTo(w * 0.25, h * 0.14, 0, h * 0.19)
      ..close();
    canvas.drawPath(topLeftWave, Paint()..color = const Color(0xFFEAF0F7));

    final topRightWave = Path()
      ..moveTo(w * 0.65, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h * 0.13)
      ..quadraticBezierTo(w * 0.82, h * 0.09, w * 0.65, 0)
      ..close();
    canvas.drawPath(
      topRightWave,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFB74D), Color(0xFFF47B1E)],
        ).createShader(Rect.fromLTWH(w * 0.65, 0, w * 0.35, h * 0.13)),
    );

    final bottomOrangeWave = Path()
      ..moveTo(0, h * 0.915)
      ..quadraticBezierTo(w * 0.45, h * 0.99, w, h * 0.875)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(bottomOrangeWave, Paint()..color = const Color(0xFFF59E2D));

    final bottomNavyWave = Path()
      ..moveTo(0, h * 0.95)
      ..quadraticBezierTo(w * 0.38, h * 0.995, w * 0.72, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(bottomNavyWave, Paint()..color = const Color(0xFF0F233C));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _RidovexaLogoBadge extends StatelessWidget {
  final double size;
  final double glowPulse;

  const _RidovexaLogoBadge({required this.size, this.glowPulse = 0.0});

  @override
  Widget build(BuildContext context) {
    final pulse = 0.5 + 0.5 * math.sin(glowPulse * math.pi * 2);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF0F233C),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF47B1E).withOpacity(0.16 + 0.16 * pulse),
            blurRadius: size * (0.14 + 0.08 * pulse),
            spreadRadius: size * 0.015,
          ),
          BoxShadow(
            color: const Color(0xFF0F233C).withOpacity(0.18),
            blurRadius: size * 0.12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipOval(
        child: Transform.scale(
          scale: 1.03,
          child: Image.asset(
            'assets/ridovexa_logo.jpg',
            width: size,
            height: size,
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }
}

class _RidovexaWordmark extends StatelessWidget {
  final double fontSize;
  final double letterSpacing;
  final bool onDark;

  const _RidovexaWordmark({
    required this.fontSize,
    this.letterSpacing = 0.8,
    this.onDark = false,
  });

  @override
  Widget build(BuildContext context) {
    final baseColor = onDark ? Colors.white : const Color(0xFF0F233C);
    const orangeAccent = Color(0xFFF47B1E);

    return RichText(
      text: TextSpan(
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          fontStyle: FontStyle.italic,
          letterSpacing: letterSpacing,
        ),
        children: [
          TextSpan(
            text: 'RIDOVE',
            style: TextStyle(color: baseColor),
          ),
          const TextSpan(
            text: 'X',
            style: TextStyle(color: orangeAccent),
          ),
          TextSpan(
            text: 'A',
            style: TextStyle(color: baseColor),
          ),
        ],
      ),
    );
  }
}

class _RidovexaAuraPainter extends CustomPainter {
  final double progress;

  _RidovexaAuraPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 2.0;
    final startAngle = progress * math.pi * 2;

    final rect = Rect.fromCircle(center: center, radius: radius);
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(
        colors: [
          Color(0x00F47B1E),
          Color(0xFFF47B1E),
          Color(0xFFFFB300),
          Color(0xFF0F233C),
          Color(0x00F47B1E),
        ],
        stops: [0.0, 0.25, 0.5, 0.78, 1.0],
      ).createShader(rect);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(startAngle);
    canvas.translate(-center.dx, -center.dy);
    canvas.drawArc(rect, 0, math.pi * 1.45, false, arcPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RidovexaAuraPainter oldDelegate) => true;
}

class _CenterRiderPhoneScenePainter extends CustomPainter {
  final double loopT;
  final double entryT;

  _CenterRiderPhoneScenePainter({required this.loopT, required this.entryT});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final twoPi = math.pi * 2;
    final bounce = math.sin(loopT * twoPi * 2.0) * 2.0;
    final wheelSpin = loopT * twoPi * 3.0;

    final skyPaint = Paint()..color = const Color(0xFFE3EBF4);
    final buildings = [
      [w * 0.08, h * 0.25, 26.0],
      [w * 0.16, h * 0.15, 32.0],
      [w * 0.26, h * 0.28, 22.0],
      [w * 0.34, h * 0.18, 28.0],
      [w * 0.44, h * 0.12, 34.0],
      [w * 0.78, h * 0.22, 26.0],
      [w * 0.86, h * 0.30, 22.0],
    ];
    for (final b in buildings) {
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(b[0], b[1], b[2], h * 0.72 - b[1]),
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        ),
        skyPaint,
      );
    }

    final leafPaint = Paint()
      ..color = const Color(0xFF7CA99D).withOpacity(0.75);
    final leafDark = Paint()..color = const Color(0xFF5D8D80).withOpacity(0.8);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.08, h * 0.62),
        width: 22,
        height: 56,
      ),
      leafPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.13, h * 0.65),
        width: 18,
        height: 44,
      ),
      leafDark,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.91, h * 0.64),
        width: 20,
        height: 48,
      ),
      leafPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.87, h * 0.67),
        width: 16,
        height: 36,
      ),
      leafDark,
    );

    _drawMapPin(
      canvas,
      Offset(w * 0.20, h * 0.14 + math.sin(loopT * twoPi) * 3.5),
      11.5,
    );
    _drawMapPin(
      canvas,
      Offset(w * 0.85, h * 0.54 - math.sin(loopT * twoPi) * 3.0),
      10.0,
    );

    final roadPath = Path()
      ..moveTo(0, h * 0.76)
      ..quadraticBezierTo(w * 0.42, h * 0.64, w * 0.96, h * 0.72)
      ..lineTo(w, h * 0.90)
      ..quadraticBezierTo(w * 0.46, h * 0.78, 0, h * 0.96)
      ..close();

    canvas.drawPath(
      roadPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF9EB0C4), Color(0xFF5E738B), Color(0xFF7D91A8)],
        ).createShader(Rect.fromLTWH(0, h * 0.62, w, h * 0.35)),
    );

    final dashPaint = Paint()
      ..color = const Color(0xFFFFB74D)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    final dashShift = (loopT * 28.0) % 28.0;
    for (double t = 0.05; t < 0.92; t += 0.11) {
      final adjT = (t + dashShift / 260.0).clamp(0.0, 0.95);
      final rx = w * adjT;
      final ry = h * (0.85 - 0.10 * math.sin(adjT * math.pi));
      canvas.drawLine(Offset(rx, ry), Offset(rx + 14, ry - 1.5), dashPaint);
    }

    final phoneCx = w * 0.68;
    final phoneCy = h * 0.44;
    canvas.save();
    canvas.translate(phoneCx, phoneCy);
    canvas.rotate(-0.10);

    final phoneW = w * 0.33;
    final phoneH = h * 0.54;
    final outerRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: phoneW, height: phoneH),
      const Radius.circular(18),
    );

    canvas.drawRRect(
      outerRect.shift(const Offset(5, 7)),
      Paint()..color = const Color(0xFF0F233C).withOpacity(0.16),
    );
    canvas.drawRRect(outerRect, Paint()..color = const Color(0xFF152942));

    final innerRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset.zero,
        width: phoneW - 9,
        height: phoneH - 12,
      ),
      const Radius.circular(14),
    );
    canvas.drawRRect(innerRect, Paint()..color = const Color(0xFFF3F7FC));

    canvas.save();
    canvas.clipRRect(innerRect);
    final gridPaint = Paint()
      ..color = const Color(0xFFDCE6F2)
      ..strokeWidth = 2.2;
    canvas.drawLine(
      Offset(-phoneW * 0.5, -phoneH * 0.18),
      Offset(phoneW * 0.5, -phoneH * 0.08),
      gridPaint,
    );
    canvas.drawLine(
      Offset(-phoneW * 0.5, phoneH * 0.16),
      Offset(phoneW * 0.5, phoneH * 0.25),
      gridPaint,
    );
    canvas.drawLine(
      Offset(-phoneW * 0.15, -phoneH * 0.5),
      Offset(-phoneW * 0.05, phoneH * 0.5),
      gridPaint,
    );
    canvas.drawLine(
      Offset(phoneW * 0.22, -phoneH * 0.5),
      Offset(phoneW * 0.15, phoneH * 0.5),
      gridPaint,
    );

    final routePath = Path()
      ..moveTo(-phoneW * 0.55, phoneH * 0.24)
      ..lineTo(-phoneW * 0.06, phoneH * 0.24)
      ..lineTo(-phoneW * 0.06, phoneH * 0.06)
      ..lineTo(phoneW * 0.06, phoneH * 0.06);
    canvas.drawPath(
      routePath,
      Paint()
        ..color = const Color(0xFFF47B1E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final pinBob = math.sin(loopT * twoPi * 2.0) * 3.0;
    final targetPinPos = Offset(phoneW * 0.06, -phoneH * 0.08 + pinBob);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(phoneW * 0.06, phoneH * 0.06),
        width: 20,
        height: 6,
      ),
      Paint()..color = const Color(0xFF0F233C).withOpacity(0.18),
    );
    _drawMapPin(canvas, targetPinPos, 17.5);
    canvas.restore();
    canvas.restore();

    final riderSlideX =
        (1.0 - Curves.easeOutCubic.transform(entryT.clamp(0.0, 0.45) / 0.45)) *
        -50.0;
    final scootX = w * 0.34 + riderSlideX;
    final scootY = h * 0.72 + bounce;

    canvas.save();
    canvas.translate(scootX, scootY);

    final windPaint = Paint()
      ..color = const Color(0xFFF47B1E).withOpacity(0.45)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    final wShift = (loopT * 22.0) % 22.0;
    canvas.drawLine(
      Offset(-72 - wShift, -46),
      Offset(-54 - wShift, -46),
      windPaint,
    );
    canvas.drawLine(
      Offset(-66 - wShift, -32),
      Offset(-48 - wShift, -32),
      windPaint,
    );

    _drawDetailedWheel(canvas, const Offset(-34, 8), 16, wheelSpin);
    _drawDetailedWheel(canvas, const Offset(34, 8), 16, wheelSpin);

    final scootBody = Path()
      ..moveTo(-48, 2)
      ..quadraticBezierTo(-42, -24, -18, -22)
      ..lineTo(8, -14)
      ..lineTo(18, -56)
      ..quadraticBezierTo(34, -52, 42, -16)
      ..lineTo(44, 6)
      ..lineTo(14, 10)
      ..lineTo(-42, 10)
      ..close();
    canvas.drawPath(
      scootBody,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFF9838), Color(0xFFF47B1E)],
        ).createShader(const Rect.fromLTWH(-48, -56, 94, 68)),
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-48, -16, 6, 8),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFFE53935),
    );

    canvas.drawLine(
      const Offset(24, -56),
      const Offset(32, -68),
      Paint()
        ..color = const Color(0xFF0F233C)
        ..strokeWidth = 2.5,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(34, -70), width: 12, height: 7),
      Paint()..color = const Color(0xFF0F233C),
    );

    final legPath = Path()
      ..moveTo(-6, -34)
      ..lineTo(12, -24)
      ..lineTo(10, 4)
      ..lineTo(-4, 4)
      ..close();
    canvas.drawPath(legPath, Paint()..color = const Color(0xFF132944));

    final jacket = Path()
      ..moveTo(-14, -74)
      ..quadraticBezierTo(8, -76, 12, -32)
      ..lineTo(-16, -30)
      ..close();
    canvas.drawPath(jacket, Paint()..color = const Color(0xFF1B385C));

    canvas.drawLine(
      const Offset(2, -64),
      const Offset(24, -54),
      Paint()
        ..color = const Color(0xFF234773)
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round,
    );

    canvas.drawCircle(
      const Offset(2, -88),
      12.5,
      Paint()..color = const Color(0xFFF2C49D),
    );
    final helmPath = Path()
      ..addArc(
        Rect.fromCircle(center: const Offset(0, -90), radius: 14.5),
        math.pi * 0.82,
        math.pi * 1.25,
      );
    canvas.drawPath(helmPath, Paint()..color = const Color(0xFFFF9800));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(4, -93, 11, 6),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFF0F233C),
    );

    final bagRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-46, -78, 38, 44),
      const Radius.circular(7),
    );
    canvas.drawRRect(
      bagRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFCA28), Color(0xFFF47B1E)],
        ).createShader(const Rect.fromLTWH(-46, -78, 38, 44)),
    );
    canvas.drawLine(
      const Offset(-46, -66),
      const Offset(-8, -66),
      Paint()
        ..color = const Color(0xFFD9650B)
        ..strokeWidth = 2,
    );
    final bolt = Path()
      ..moveTo(-25, -62)
      ..lineTo(-33, -50)
      ..lineTo(-27, -50)
      ..lineTo(-30, -39)
      ..lineTo(-20, -52)
      ..lineTo(-26, -52)
      ..close();
    canvas.drawPath(bolt, Paint()..color = const Color(0xFF0F233C));

    canvas.restore();
  }

  void _drawDetailedWheel(Canvas canvas, Offset center, double r, double spin) {
    canvas.drawCircle(center, r, Paint()..color = const Color(0xFF0F233C));
    canvas.drawCircle(
      center,
      r * 0.56,
      Paint()..color = const Color(0xFFE2E8F0),
    );
    final spoke = Paint()
      ..color = const Color(0xFF0F233C)
      ..strokeWidth = 1.8;
    for (int i = 0; i < 4; i++) {
      final a = spin + i * (math.pi / 4);
      canvas.drawLine(
        Offset(
          center.dx + math.cos(a) * r * 0.5,
          center.dy + math.sin(a) * r * 0.5,
        ),
        Offset(
          center.dx - math.cos(a) * r * 0.5,
          center.dy - math.sin(a) * r * 0.5,
        ),
        spoke,
      );
    }
    canvas.drawCircle(
      center,
      r * 0.22,
      Paint()..color = const Color(0xFFF47B1E),
    );
  }

  void _drawMapPin(Canvas canvas, Offset center, double r) {
    final pinPaint = Paint()..color = const Color(0xFFF47B1E);
    canvas.drawCircle(center, r, pinPaint);
    final tip = Path()
      ..moveTo(center.dx - r * 0.88, center.dy + r * 0.35)
      ..lineTo(center.dx, center.dy + r * 1.75)
      ..lineTo(center.dx + r * 0.88, center.dy + r * 0.35)
      ..close();
    canvas.drawPath(tip, pinPaint);
    canvas.drawCircle(center, r * 0.42, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _CenterRiderPhoneScenePainter oldDelegate) =>
      true;
}

class VehicleCategoryInfo {
  final String id;
  final IconData icon;
  final List<String> supportedApps;

  const VehicleCategoryInfo({
    required this.id,
    required this.icon,
    required this.supportedApps,
  });
}

class SubFilterOption {
  final IconData icon;
  final Color badgeBg;
  final Color iconColor;
  bool enabled;

  SubFilterOption({
    required this.icon,
    required this.badgeBg,
    required this.iconColor,
    this.enabled = true,
  });
}

class PlatformConfig {
  final String keyName;
  final IconData modeIcon;
  final String defaultPkg;
  final Color iconColor;
  final IconData icon;

  bool enabled;
  bool minFareEnabled;
  String minFare;
  bool pickupEnabled;
  double maxPickupKm;
  bool dropRangeEnabled;
  double maxDropKm;
  bool pickupLocEnabled;
  String pickupLocations;
  bool dropLocEnabled;
  String dropLocations;
  String swipeSpeed;
  String packageName;
  List<SubFilterOption> subFilters;

  PlatformConfig({
    required this.keyName,
    required this.modeIcon,
    required this.defaultPkg,
    required this.iconColor,
    required this.icon,
    this.enabled = false,
    this.minFareEnabled = true,
    this.minFare = '50',
    this.pickupEnabled = false,
    this.maxPickupKm = 3.0,
    this.dropRangeEnabled = false,
    this.maxDropKm = 15.0,
    this.pickupLocEnabled = false,
    this.pickupLocations = '',
    this.dropLocEnabled = false,
    this.dropLocations = '',
    this.swipeSpeed = 'QUICK',
    String? packageName,
    this.subFilters = const [],
  }) : packageName = packageName ?? defaultPkg;
}

class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel(
    'com.autoaccept.ride_auto_accept/accessibility',
  );

  static const Color navyDark = Color(0xFF162B49);
  static const Color orangeAccent = Color(0xFFF47B1E);
  static const Color bgCream = Color(0xFFF6F5F0);
  static const Color greenActive = Color(0xFF3FA438);

  static const List<VehicleCategoryInfo> allVehicleCategories = [
    VehicleCategoryInfo(
      id: '2w',
      icon: Icons.two_wheeler_rounded,
      supportedApps: ['porter', 'rapido', 'ola', 'uber'],
    ),
    VehicleCategoryInfo(
      id: '3w',
      icon: Icons.electric_rickshaw_rounded,
      supportedApps: ['porter', 'rapido', 'ola', 'uber'],
    ),
    VehicleCategoryInfo(
      id: 'cab_mini',
      icon: Icons.directions_car_rounded,
      supportedApps: ['rapido', 'ola', 'uber'],
    ),
    VehicleCategoryInfo(
      id: 'cab_suv',
      icon: Icons.airport_shuttle_rounded,
      supportedApps: ['rapido', 'ola', 'uber'],
    ),
    VehicleCategoryInfo(
      id: 'truck_mini',
      icon: Icons.local_shipping_rounded,
      supportedApps: ['porter'],
    ),
    VehicleCategoryInfo(
      id: 'truck_heavy',
      icon: Icons.fire_truck_rounded,
      supportedApps: ['porter'],
    ),
  ];

  String _lang = 'en';
  bool _accessibilityEnabled = false;
  bool _accessibilitySettingEnabled = false;
  bool _accessibilityConnected = false;
  bool _batteryIgnored = true;
  bool _overlayGranted = false;
  bool _hudRunning = false;
  bool _hudPaused = false;
  bool _debugWindowEnabled = false;
  int _selectedPlatformIdx = 0;
  int _bottomNavIdx = 0;
  int _totalAccepted = 0;
  List<String> _logs = [];
  List<Map<String, dynamic>> _localOrders = [];
  Timer? _pollTimer;

  Set<String> _selectedAppKeys = {'porter', 'rapido', 'ola', 'uber'};
  String _selectedVehicleId = '2w';
  String _selectedCity = '';
  Map<String, bool> _installedApps = {};
  int _pollTick = 0;

  late List<PlatformConfig> _allPlatforms;
  final Map<String, TextEditingController> _fareControllers = {};
  final Map<String, TextEditingController> _pickupLocControllers = {};
  final Map<String, TextEditingController> _locControllers = {};
  final Map<String, List<String>> _extraTokenCache = {};
  final Set<String> _expandedFarePlatforms = {};
  bool _goHomeModeActive = false;
  String _homeAreaName = '';
  double? _homeAreaLat;
  double? _homeAreaLng;
  double _homeRadiusKm = 5.0;
  List<String> _homeExpandedAreas = [];
  List<String> _homeExtraTokens = [];
  bool _updateDialogShown = false;
  bool _updateDialogOpen = false;
  bool _nearExpiryPromptShown = false;

  List<PlatformConfig> get _globallyEnabledPlatforms {
    final cloud = RidovexaCloudService.instance;
    final enabled = _allPlatforms
        .where((p) => cloud.isPlatformGloballyEnabled(p.keyName))
        .toList();
    return enabled.isEmpty ? _allPlatforms : enabled;
  }

  List<PlatformConfig> get _visiblePlatforms {
    final base = _globallyEnabledPlatforms;
    final filtered = base
        .where((p) => _selectedAppKeys.contains(p.keyName))
        .toList();
    return filtered.isEmpty ? base : filtered;
  }

  VehicleCategoryInfo get _currentVehicleInfo {
    return allVehicleCategories.firstWhere(
      (v) => v.id == _selectedVehicleId,
      orElse: () => allVehicleCategories.first,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _allPlatforms = [
      PlatformConfig(
        keyName: 'porter',
        modeIcon: Icons.swipe_right_rounded,
        defaultPkg: 'com.theporter.android.driverapp',
        iconColor: const Color(0xFF2979FF),
        icon: Icons.local_shipping_rounded,
      ),
      PlatformConfig(
        keyName: 'rapido',
        modeIcon: Icons.touch_app_rounded,
        defaultPkg: 'com.rapido.rider',
        iconColor: const Color(0xFFF47B1E),
        icon: Icons.two_wheeler_rounded,
      ),
      PlatformConfig(
        keyName: 'ola',
        modeIcon: Icons.touch_app_rounded,
        defaultPkg: 'com.olacabs.oladriver',
        iconColor: const Color(0xFF4CAF50),
        icon: Icons.directions_car_rounded,
      ),
      PlatformConfig(
        keyName: 'uber',
        modeIcon: Icons.touch_app_rounded,
        defaultPkg: 'com.ubercab.driver',
        iconColor: const Color(0xFF111827),
        icon: Icons.local_taxi_rounded,
      ),
    ];

    for (final p in _allPlatforms) {
      _fareControllers[p.keyName] = TextEditingController(text: p.minFare);
      _pickupLocControllers[p.keyName] = TextEditingController(
        text: p.pickupLocations,
      );
      _locControllers[p.keyName] = TextEditingController(text: p.dropLocations);
    }

    RidovexaCloudService.instance.onStateChanged = () {
      if (!mounted) return;
      _enforceSubscriptionGate();
      setState(() {});
      _maybeShowUpdateDialog();
      _maybePromptNearExpiryPlans();
    };
    RidovexaCloudService.instance.onForegroundPush =
        (title, body, actionType, payload) {
          if (!mounted) return;
          final canAct =
              actionType.isNotEmpty &&
              actionType != 'none' &&
              actionType != 'admin_broadcast';
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                backgroundColor: navyDark,
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 5),
                content: Text('$title${body.isNotEmpty ? ': $body' : ''}'),
                action: canAct
                    ? SnackBarAction(
                        label: _notificationActionLabel(actionType)
                            .replaceAll(' →', ''),
                        textColor: orangeAccent,
                        onPressed: () => _handleNotificationAction({
                          'action_type': actionType,
                          'action_payload': payload,
                        }),
                      )
                    : null,
              ),
            );
        };
    RidovexaCloudService.instance.onNotificationAction = (actionType, payload) {
      if (!mounted) return;
      _handleNotificationAction({
        'action_type': actionType,
        'action_payload': payload,
      });
    };

    _initializeApp();
    _checkSystemPermissions();
    _pollTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _pollTick++;
      final cloud = RidovexaCloudService.instance;
      if (_pollTick % 2 == 0) {
        _refreshLiveStats();
        _checkSystemPermissions();
      }
      _enforceSubscriptionGate();
      if (mounted && cloud.canUseAutoAccept && cloud.planExpiresAt != null) {
        setState(() {});
      }
      if (_pollTick % 20 == 0) {
        cloud.syncStatsToBackend();
      }
      if (_pollTick % 30 == 0) {
        cloud.refreshBootstrap();
      }
    });
  }

  void _maybePromptNearExpiryPlans() {
    final cloud = RidovexaCloudService.instance;
    if (_nearExpiryPromptShown || _updateDialogOpen || cloud.hasUpdateAvailable)
      return;
    if (cloud.isNearExpiry &&
        !cloud.isMaintenanceMode &&
        !cloud.isUserBlocked) {
      _nearExpiryPromptShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showSubscriptionPlansSheet();
        }
      });
    }
  }

  void _enforceSubscriptionGate() {
    final cloud = RidovexaCloudService.instance;
    final globalAllowed = cloud.canUseAutoAccept;
    bool changed = false;
    for (final p in _allPlatforms) {
      final platAllowed = globalAllowed && cloud.isPlatformGloballyEnabled(p.keyName);
      if (!platAllowed && p.enabled) {
        p.enabled = false;
        _savePlatform(p);
        changed = true;
      }
    }
    if (!globalAllowed || changed) {
      cloud.enforceSubscriptionPrefs();
    }
    if (changed && mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    RidovexaCloudService.instance.onStateChanged = null;
    RidovexaCloudService.instance.onForegroundPush = null;
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    for (final c in _fareControllers.values) {
      c.dispose();
    }
    for (final c in _pickupLocControllers.values) {
      c.dispose();
    }
    for (final c in _locControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkSystemPermissions();
      _refreshLiveStats();
      _refreshInstalledApps();
      RidovexaCloudService.instance.refreshBootstrap();
    }
  }

  Future<void> _initializeApp() async {
    await _loadAllSettings();
    await _refreshInstalledApps();
    final prefs = await SharedPreferences.getInstance();
    final onboardingDone = prefs.getBool('onboarding_done') ?? false;
    if (!onboardingDone && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showOnboardingSetupPopup(isFirstTime: true);
      });
    } else if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _maybeShowUpdateDialog();
        final pending = RidovexaCloudService.instance.pendingLaunchNotifAction;
        if (pending != null) {
          RidovexaCloudService.instance.pendingLaunchNotifAction = null;
          _handleNotificationAction({
            'action_type': pending['actionType'] ?? 'none',
            'action_payload': pending['payload'] ?? {},
          });
        }
      });
    }
  }

  Future<void> _maybeShowUpdateDialog({bool manual = false}) async {
    if (!mounted || _updateDialogOpen) return;
    final cloud = RidovexaCloudService.instance;
    if (cloud.isMaintenanceMode || cloud.isUserBlocked) return;
    if (!cloud.hasUpdateAvailable) {
      if (manual && mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              backgroundColor: greenActive,
              behavior: SnackBarBehavior.floating,
              content: Text(
                'RIDOVEXA v${cloud.appVersionName} is already up to date.',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          );
      }
      return;
    }

    if (!manual && _updateDialogShown && !cloud.isForceUpdate) return;
    _updateDialogShown = true;
    _updateDialogOpen = true;

    bool isDownloading = false;
    int progress = 0;
    String? errorMsg;
    bool needsPermission = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: !cloud.isForceUpdate,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final note = cloud.announcement?['body']?.toString().trim() ?? '';
            return PopScope(
              canPop: !cloud.isForceUpdate && !isDownloading,
              child: AlertDialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                backgroundColor: Colors.white,
                titlePadding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
                contentPadding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                actionsPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                title: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF3E0),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.system_update_rounded,
                        color: orangeAccent,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cloud.isForceUpdate
                                ? 'Required App Update'
                                : 'New Update Available',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: navyDark,
                            ),
                          ),
                          Text(
                            'v${cloud.appVersionName}  →  v${cloud.latestVersionName}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: orangeAccent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        note.isNotEmpty ? note : 'A newer version of RIDOVEXA is ready. Download and install it directly inside the app.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF374151),
                          height: 1.4,
                        ),
                      ),
                      if (isDownloading) ...[
                        const SizedBox(height: 14),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: progress >= 0
                                ? (progress / 100.0).clamp(0.0, 1.0).toDouble()
                                : null,
                            minHeight: 8,
                            backgroundColor: const Color(0xFFE5E7EB),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              orangeAccent,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          progress >= 0
                              ? 'Downloading update... $progress%'
                              : 'Downloading update package...',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: navyDark,
                          ),
                        ),
                      ],
                      if (needsPermission) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF3E0),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            'Please enable "Allow from this source" in Android Settings, then tap Install Now again.',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFE65100),
                            ),
                          ),
                        ),
                      ],
                      if (errorMsg != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          errorMsg!,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFC62828),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                actions: [
                  if (!cloud.isForceUpdate && !isDownloading)
                    TextButton(
                      onPressed: () => Navigator.of(dialogCtx).pop(),
                      child: const Text(
                        'Later',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF6B7280),
                        ),
                      ),
                    ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: orangeAccent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    onPressed: isDownloading
                        ? null
                        : () async {
                            setDialogState(() {
                              isDownloading = true;
                              progress = 0;
                              errorMsg = null;
                              needsPermission = false;
                            });
                            final res = await cloud.downloadAndInstallApk((
                              pct,
                            ) {
                              if (dialogCtx.mounted) {
                                setDialogState(() => progress = pct);
                              }
                            });
                            if (!dialogCtx.mounted) return;
                            if (res == 'started') {
                              setDialogState(() => isDownloading = false);
                              if (!cloud.isForceUpdate) {
                                Navigator.of(dialogCtx).pop();
                              }
                            } else if (res == 'needs_permission') {
                              setDialogState(() {
                                isDownloading = false;
                                needsPermission = true;
                              });
                            } else {
                              setDialogState(() {
                                isDownloading = false;
                                errorMsg = res.replaceFirst('error:', '');
                              });
                            }
                          },
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: Text(
                      isDownloading
                          ? 'Downloading...'
                          : (needsPermission
                                ? 'Retry Install'
                                : 'Update & Install'),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    _updateDialogOpen = false;
  }

  Future<void> _refreshInstalledApps() async {
    try {
      final pkgs = <String, String>{};
      for (final p in _allPlatforms) {
        pkgs[p.keyName] = p.packageName.trim().isEmpty
            ? p.defaultPkg
            : p.packageName.trim();
      }
      final res = await _channel.invokeMapMethod<String, bool>(
        'getInstalledApps',
        {'packages': pkgs},
      );
      if (res != null && mounted) {
        setState(() => _installedApps = res);
      }
    } catch (_) {}
  }

  Future<void> _launchDriverApp(PlatformConfig p) async {
    final pkg = p.packageName.trim().isEmpty
        ? p.defaultPkg
        : p.packageName.trim();
    bool launched = false;
    try {
      launched =
          await _channel.invokeMethod<bool>('launchApp', {
            'packageName': pkg,
          }) ??
          false;
    } catch (_) {}

    if (!launched && mounted) {
      final platName = AppLang.platformName(_lang, p.keyName);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: navyDark,
            behavior: SnackBarBehavior.floating,
            content: Text(AppLang.appNotInstalledMsg(_lang, platName)),
            action: SnackBarAction(
              label: AppLang.tr(_lang, 'install_btn'),
              textColor: orangeAccent,
              onPressed: () {
                _channel.invokeMethod('openPlayStore', {'packageName': pkg});
              },
            ),
          ),
        );
    }
  }

  Future<void> _setLanguage(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('selected_lang', code);
    if (mounted) {
      setState(() => _lang = code);
    }
  }

  List<SubFilterOption> _buildSubFilterMeta(String appKey, String vehicleId) {
    switch (appKey) {
      case 'porter':
        if (vehicleId == '2w') {
          return [
            SubFilterOption(
              icon: Icons.two_wheeler_rounded,
              badgeBg: const Color(0xFFE3F2FD),
              iconColor: const Color(0xFF1565C0),
            ),
            SubFilterOption(
              icon: Icons.mark_email_unread_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
          ];
        }
        return [
          SubFilterOption(
            icon: Icons.local_shipping_rounded,
            badgeBg: const Color(0xFFE3F2FD),
            iconColor: const Color(0xFF1565C0),
          ),
          SubFilterOption(
            icon: Icons.people_alt_rounded,
            badgeBg: const Color(0xFFFFF3E0),
            iconColor: const Color(0xFFE65100),
          ),
        ];

      case 'rapido':
        if (vehicleId == '2w') {
          return [
            SubFilterOption(
              icon: Icons.two_wheeler_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
            SubFilterOption(
              icon: Icons.inventory_2_rounded,
              badgeBg: const Color(0xFFE3F2FD),
              iconColor: const Color(0xFF1565C0),
            ),
            SubFilterOption(
              icon: Icons.shopping_bag_rounded,
              badgeBg: const Color(0xFFE8F5E9),
              iconColor: const Color(0xFF2E7D32),
            ),
          ];
        } else if (vehicleId == '3w') {
          return [
            SubFilterOption(
              icon: Icons.electric_rickshaw_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
            SubFilterOption(
              icon: Icons.inventory_2_rounded,
              badgeBg: const Color(0xFFE3F2FD),
              iconColor: const Color(0xFF1565C0),
            ),
          ];
        }
        return [
          SubFilterOption(
            icon: Icons.directions_car_rounded,
            badgeBg: const Color(0xFFFFF3E0),
            iconColor: const Color(0xFFE65100),
          ),
          SubFilterOption(
            icon: Icons.local_taxi_rounded,
            badgeBg: const Color(0xFFE3F2FD),
            iconColor: const Color(0xFF1565C0),
          ),
        ];

      case 'ola':
        if (vehicleId == '2w') {
          return [
            SubFilterOption(
              icon: Icons.two_wheeler_rounded,
              badgeBg: const Color(0xFFE8F5E9),
              iconColor: const Color(0xFF2E7D32),
            ),
            SubFilterOption(
              icon: Icons.inventory_2_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
          ];
        } else if (vehicleId == '3w') {
          return [
            SubFilterOption(
              icon: Icons.electric_rickshaw_rounded,
              badgeBg: const Color(0xFFE8F5E9),
              iconColor: const Color(0xFF2E7D32),
            ),
          ];
        } else if (vehicleId == 'cab_mini') {
          return [
            SubFilterOption(
              icon: Icons.directions_car_rounded,
              badgeBg: const Color(0xFFE8F5E9),
              iconColor: const Color(0xFF2E7D32),
            ),
            SubFilterOption(
              icon: Icons.local_taxi_rounded,
              badgeBg: const Color(0xFFE3F2FD),
              iconColor: const Color(0xFF1565C0),
            ),
          ];
        }
        return [
          SubFilterOption(
            icon: Icons.airport_shuttle_rounded,
            badgeBg: const Color(0xFFE8F5E9),
            iconColor: const Color(0xFF2E7D32),
          ),
          SubFilterOption(
            icon: Icons.map_rounded,
            badgeBg: const Color(0xFFFFF3E0),
            iconColor: const Color(0xFFE65100),
          ),
        ];

      case 'uber':
        if (vehicleId == '2w') {
          return [
            SubFilterOption(
              icon: Icons.two_wheeler_rounded,
              badgeBg: const Color(0xFFECEFF1),
              iconColor: const Color(0xFF111827),
            ),
            SubFilterOption(
              icon: Icons.inventory_2_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
          ];
        } else if (vehicleId == '3w') {
          return [
            SubFilterOption(
              icon: Icons.electric_rickshaw_rounded,
              badgeBg: const Color(0xFFECEFF1),
              iconColor: const Color(0xFF111827),
            ),
            SubFilterOption(
              icon: Icons.inventory_2_rounded,
              badgeBg: const Color(0xFFFFF3E0),
              iconColor: const Color(0xFFE65100),
            ),
          ];
        } else if (vehicleId == 'cab_mini') {
          return [
            SubFilterOption(
              icon: Icons.local_taxi_rounded,
              badgeBg: const Color(0xFFECEFF1),
              iconColor: const Color(0xFF111827),
            ),
            SubFilterOption(
              icon: Icons.directions_car_filled_rounded,
              badgeBg: const Color(0xFFE3F2FD),
              iconColor: const Color(0xFF1565C0),
            ),
          ];
        }
        return [
          SubFilterOption(
            icon: Icons.airport_shuttle_rounded,
            badgeBg: const Color(0xFFECEFF1),
            iconColor: const Color(0xFF111827),
          ),
          SubFilterOption(
            icon: Icons.map_rounded,
            badgeBg: const Color(0xFFFFF3E0),
            iconColor: const Color(0xFFE65100),
          ),
        ];

      default:
        return [];
    }
  }

  Future<void> _checkSystemPermissions() async {
    try {
      final cloud = RidovexaCloudService.instance;
      bool accSetting = false;
      bool accConnected = false;
      try {
        final statusRaw = await _channel.invokeMethod<dynamic>(
          'getAccessibilityStatus',
        );
        if (statusRaw is Map) {
          accSetting = statusRaw['settingEnabled'] == true;
          accConnected = statusRaw['serviceConnected'] == true;
        } else {
          final fallback =
              await _channel.invokeMethod<bool>('isAccessibilityEnabled') ??
              false;
          accSetting = fallback;
          accConnected = fallback;
        }
      } catch (_) {
        final fallback =
            await _channel.invokeMethod<bool>('isAccessibilityEnabled') ?? false;
        accSetting = fallback;
        accConnected = fallback;
      }
      final acc = accSetting && accConnected;
      final bat =
          await _channel.invokeMethod<bool>('isBatteryOptimizationIgnored') ??
          true;
      final ovl = await cloud.canDrawOverlays();
      final hud = await cloud.isFloatingHudRunning();
      final paused = await cloud.isHudPaused();
      final dbg = await cloud.isDebugWindowEnabled();
      if (mounted) {
        setState(() {
          _accessibilitySettingEnabled = accSetting;
          _accessibilityConnected = accConnected;
          _accessibilityEnabled = acc;
          _batteryIgnored = bat;
          _overlayGranted = ovl;
          _hudRunning = hud;
          _hudPaused = paused;
          _debugWindowEnabled = dbg;
        });
      }
    } catch (_) {}
  }

  Future<bool> _ensureOverlayPermission() async {
    final cloud = RidovexaCloudService.instance;
    final canOverlay = await cloud.canDrawOverlays();
    if (canOverlay) return true;
    if (!mounted) return false;
    final goSettings = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        title: const Row(
          children: [
            Icon(Icons.layers_rounded, color: orangeAccent),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Allow Overlay Permission',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        content: const Text(
          'Enable "Display over other apps" for RIDOVEXA so the Floating HUD and Live Debug Window can stay pinned above Porter / Rapido / Ola / Uber.',
          style: TextStyle(fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: navyDark,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
    if (goSettings == true) {
      await cloud.requestOverlayPermission();
    }
    return false;
  }

  Future<void> _toggleDebugWindow(bool enable) async {
    final cloud = RidovexaCloudService.instance;
    if (enable && !(await _ensureOverlayPermission())) {
      return;
    }
    final ok = await cloud.setDebugWindowEnabled(enable);
    await _checkSystemPermissions();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: enable && ok ? navyDark : null,
          behavior: SnackBarBehavior.floating,
          content: Text(
            enable
                ? (ok
                      ? '🐛 Live Debug Window launched! Open Porter to see live logs.'
                      : 'Unable to open Live Debug Window.')
                : 'Live Debug Window closed.',
          ),
        ),
      );
    }
  }

  Future<void> _toggleFloatingHud(bool enable) async {
    final cloud = RidovexaCloudService.instance;
    if (!cloud.floatingHudEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Floating HUD is currently disabled by Admin.'),
        ),
      );
      return;
    }
    if (enable && !cloud.canUseAutoAccept) {
      _promptPlanRequired(
        'Activate a plan first to launch the Floating Control HUD.',
      );
      return;
    }
    if (!enable) {
      await cloud.stopFloatingHud();
      await _checkSystemPermissions();
      return;
    }
    if (!(await _ensureOverlayPermission())) {
      return;
    }
    final vis = _visiblePlatforms;
    final active = vis[_selectedPlatformIdx.clamp(0, vis.length - 1)];
    final started = await cloud.startFloatingHud(targetPkg: active.defaultPkg);
    await _checkSystemPermissions();
    if (started && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: greenActive,
          behavior: SnackBarBehavior.floating,
          content: Text('⚡ Floating HUD launched! Drag anywhere on screen.'),
        ),
      );
    }
  }

  Map<String, String> _oemGuideForBrand(String brandRaw) {
    final b = brandRaw.toLowerCase();
    if (b.contains('xiaomi') || b.contains('redmi') || b.contains('poco')) {
      return {
        'label': 'Xiaomi / Redmi / POCO (MIUI / HyperOS)',
        'steps': '1. Tap "Open Autostart / Power Settings" and enable Autostart for RIDOVEXA.\n2. Under Battery Saver choose "No restrictions".\n3. Open Recent Apps and lock RIDOVEXA so MIUI never kills Accessibility.',
      };
    }
    if (b.contains('vivo') || b.contains('iqoo')) {
      return {
        'label': 'Vivo / iQOO (FuntouchOS)',
        'steps': '1. Enable Autostart / Background Start in OEM Settings.\n2. Under App Info → Battery choose "High background power consumption" / "Unrestricted".\n3. Lock RIDOVEXA in Recent Apps.',
      };
    }
    if (b.contains('oppo') || b.contains('realme')) {
      return {
        'label': 'Oppo / Realme (ColorOS / Realme UI)',
        'steps': '1. Tap OEM Settings → Battery Usage and allow "Auto Launch" + "Foreground & Background Activity".\n2. Lock RIDOVEXA in Recent Apps.',
      };
    }
    if (b.contains('oneplus')) {
      return {
        'label': 'OnePlus (OxygenOS)',
        'steps': '1. Set Battery Optimization for RIDOVEXA to "Don\'t optimize" / "Allow background activity".\n2. Enable Auto Launch if available and lock RIDOVEXA in Recents.',
      };
    }
    if (b.contains('samsung')) {
      return {
        'label': 'Samsung (One UI)',
        'steps': '1. Open App Battery Settings → select "Unrestricted".\n2. Ensure RIDOVEXA is NOT in Sleeping / Deep Sleeping apps under Device Care.',
      };
    }
    return {
      'label': brandRaw.trim().isNotEmpty
          ? '${brandRaw.trim()} Android Device'
          : 'Android Device',
      'steps': '1. Set Battery Optimization for RIDOVEXA to "Unrestricted".\n2. Keep Accessibility and Display Over Other Apps enabled for 24×7 background order accept.',
    };
  }

  Future<void> _showPhoneHealthSheet() async {
    final cloud = RidovexaCloudService.instance;
    await _checkSystemPermissions();
    await cloud.fetchDeviceHealthInfo();
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final guide = _oemGuideForBrand(cloud.deviceBrand);
            final mq = MediaQuery.of(ctx);
            final allOk =
                _accessibilityEnabled &&
                _batteryIgnored &&
                (!cloud.floatingHudEnabled || _overlayGranted);
            return Container(
              constraints: BoxConstraints(maxHeight: mq.size.height * 0.85),
              padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + mq.padding.bottom),
              decoration: const BoxDecoration(
                color: bgCream,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4.5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD1D5DB),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: allOk ? greenActive : orangeAccent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.health_and_safety_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Phone Health & 24×7 Setup',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: navyDark,
                                ),
                              ),
                              Text(
                                '${cloud.deviceName} • ${cloud.androidVersion}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF6B7280),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.refresh_rounded,
                            color: navyDark,
                          ),
                          onPressed: () async {
                            await _checkSystemPermissions();
                            await cloud.syncStatsToBackend();
                            if (sheetCtx.mounted) setSheetState(() {});
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildHealthRow(
                      icon: Icons.accessibility_new_rounded,
                      title: 'Accessibility Auto-Accept Service',
                      subtitle: _accessibilityEnabled
                          ? 'Running smoothly'
                          : 'Required to detect & accept orders',
                      ok: _accessibilityEnabled,
                      actionLabel: _accessibilityEnabled ? 'Check' : 'Enable',
                      onTap: () async {
                        await _channel.invokeMethod(
                          'openAccessibilitySettings',
                        );
                        await _checkSystemPermissions();
                        if (sheetCtx.mounted) setSheetState(() {});
                      },
                    ),
                    const SizedBox(height: 8),
                    _buildHealthRow(
                      icon: Icons.battery_charging_full_rounded,
                      title: 'Unrestricted Background Battery',
                      subtitle: _batteryIgnored
                          ? 'Battery optimization disabled ✓'
                          : 'OS may kill app in background!',
                      ok: _batteryIgnored,
                      actionLabel: _batteryIgnored ? 'OK' : 'Allow',
                      onTap: () async {
                        await _channel.invokeMethod(
                          'requestIgnoreBatteryOptimization',
                        );
                        await _checkSystemPermissions();
                        await cloud.syncStatsToBackend();
                        if (sheetCtx.mounted) setSheetState(() {});
                      },
                    ),
                    if (cloud.floatingHudEnabled) ...[
                      const SizedBox(height: 8),
                      _buildHealthRow(
                        icon: Icons.layers_rounded,
                        title: 'Display Over Other Apps (Floating HUD)',
                        subtitle: _overlayGranted
                            ? 'Overlay permission granted ✓'
                            : 'Needed to pin Floating Control Bar',
                        ok: _overlayGranted,
                        actionLabel: _overlayGranted ? 'Allowed' : 'Allow',
                        onTap: () async {
                          await cloud.requestOverlayPermission();
                          await _checkSystemPermissions();
                          await cloud.syncStatsToBackend();
                          if (sheetCtx.mounted) setSheetState(() {});
                        },
                      ),
                    ],
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE5E7EB)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '📱 ${guide['label']}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: navyDark,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            guide['steps'] ?? '',
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.45,
                              color: Color(0xFF374151),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: navyDark,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                  ),
                                  onPressed: () =>
                                      cloud.openOemAutostartSettings(),
                                  icon: const Icon(
                                    Icons.bolt_rounded,
                                    size: 17,
                                  ),
                                  label: const Text(
                                    'Autostart / Power',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: navyDark,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                    horizontal: 12,
                                  ),
                                ),
                                onPressed: () => cloud.openAppDetailsSettings(),
                                icon: const Icon(
                                  Icons.settings_applications_rounded,
                                  size: 17,
                                ),
                                label: const Text(
                                  'App Info',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildHealthRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool ok,
    required String actionLabel,
    required VoidCallback onTap,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: ok
              ? greenActive.withOpacity(0.4)
              : orangeAccent.withOpacity(0.55),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: ok
                ? const Color(0xFFECFDF5)
                : const Color(0xFFFFF3E0),
            child: Icon(icon, size: 18, color: ok ? greenActive : orangeAccent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: navyDark,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: ok ? const Color(0xFFECFDF5) : navyDark,
              foregroundColor: ok ? greenActive : Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              minimumSize: Size.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            onPressed: onTap,
            child: Text(
              actionLabel,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHudQuickBar(PlatformConfig activePlatform) {
    final cloud = RidovexaCloudService.instance;
    if (!cloud.floatingHudEnabled) return const SizedBox.shrink();
    final needsHealth =
        cloud.oemGuideEnabled && (!_batteryIgnored || !_accessibilityEnabled);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _hudRunning
              ? greenActive.withOpacity(0.55)
              : const Color(0xFFE7E5DF),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.layers_rounded,
            size: 18,
            color: _hudRunning
                ? (_hudPaused ? orangeAccent : greenActive)
                : navyDark,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _hudRunning
                      ? (_hudPaused
                            ? 'Floating HUD Paused'
                            : 'Floating HUD Live')
                      : 'Floating Control Bar',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.3,
                    fontWeight: FontWeight.w900,
                    color: navyDark,
                  ),
                ),
                Text(
                  _hudRunning
                      ? 'Tap HUD pill to pause/resume over driver app'
                      : 'Quick pause/launch overlay over ${activePlatform.keyName.toUpperCase()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 9.8,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ],
            ),
          ),
          if (needsHealth) ...[
            IconButton(
              tooltip: 'Phone Health Check',
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              padding: EdgeInsets.zero,
              onPressed: _showPhoneHealthSheet,
              icon: const Icon(
                Icons.health_and_safety_rounded,
                color: orangeAccent,
                size: 19,
              ),
            ),
            const SizedBox(width: 2),
          ],
          if (_hudRunning) ...[
            GestureDetector(
              onTap: () async {
                final next = !_hudPaused;
                await cloud.setHudPaused(next);
                await _checkSystemPermissions();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: _hudPaused ? greenActive : orangeAccent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  _hudPaused ? '▶ Resume' : '⏸ Pause',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 5),
            GestureDetector(
              onTap: () => _toggleFloatingHud(false),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Text(
                  'Hide',
                  style: TextStyle(
                    color: navyDark,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ] else
            GestureDetector(
              onTap: () => _toggleFloatingHud(true),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5.5,
                ),
                decoration: BoxDecoration(
                  color: navyDark,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Text(
                  '⚡ Open HUD',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _loadAllSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final savedLang = prefs.getString('selected_lang') ?? 'en';
    final appsRaw =
        prefs.getString('selected_apps') ?? 'porter,rapido,ola,uber';
    final loadedApps = appsRaw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    final loadedVehicle = prefs.getString('selected_vehicle') ?? '2w';
    final loadedCity = (prefs.getString('selected_city') ?? '').trim();
    final remoteCity = RidovexaCloudService.instance.driverCity;
    final goHomeOn = prefs.getBool('go_home_mode_active') ?? false;
    final homeName = (prefs.getString('home_area_name') ?? '').trim();
    final homeLat = double.tryParse(prefs.getString('home_area_lat') ?? '');
    final homeLng = double.tryParse(prefs.getString('home_area_lng') ?? '');
    final homeRad =
        double.tryParse(prefs.getString('home_radius_km') ?? '5.0') ?? 5.0;
    final homeExp = (prefs.getString('home_expanded_areas') ?? '')
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final homeExt = (prefs.getString('home_extra_tokens') ?? '')
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    setState(() {
      _lang = savedLang;
      _selectedAppKeys = loadedApps.isEmpty
          ? {'porter', 'rapido', 'ola', 'uber'}
          : loadedApps;
      _selectedVehicleId = loadedVehicle;
      _selectedCity = loadedCity.isNotEmpty ? loadedCity : remoteCity;
      _goHomeModeActive = goHomeOn;
      _homeAreaName = homeName;
      _homeAreaLat = homeLat;
      _homeAreaLng = homeLng;
      _homeRadiusKm = homeRad;
      _homeExpandedAreas = homeExp;
      _homeExtraTokens = homeExt;

      for (final p in _allPlatforms) {
        _extraTokenCache['${p.keyName}_pickup_extra_tokens'] =
            (prefs.getString('${p.keyName}_pickup_extra_tokens') ?? '')
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();
        _extraTokenCache['${p.keyName}_drop_extra_tokens'] =
            (prefs.getString('${p.keyName}_drop_extra_tokens') ?? '')
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();
        p.enabled = prefs.getBool('${p.keyName}_enabled') ?? false;
        p.minFareEnabled =
            prefs.getBool('${p.keyName}_min_fare_enabled') ?? true;
        p.minFare = prefs.getString('${p.keyName}_min_fare') ?? '50';
        p.pickupEnabled = prefs.getBool('${p.keyName}_pickup_enabled') ?? false;
        p.maxPickupKm =
            double.tryParse(
              prefs.getString('${p.keyName}_max_pickup') ?? '3.0',
            ) ??
            3.0;
        p.dropRangeEnabled =
            prefs.getBool('${p.keyName}_drop_range_enabled') ?? false;
        p.maxDropKm =
            double.tryParse(
              prefs.getString('${p.keyName}_max_drop') ?? '15.0',
            ) ??
            15.0;
        p.pickupLocEnabled =
            prefs.getBool('${p.keyName}_pickup_loc_enabled') ?? false;
        p.pickupLocations =
            prefs.getString('${p.keyName}_pickup_locations') ?? '';
        p.dropLocEnabled =
            prefs.getBool('${p.keyName}_drop_loc_enabled') ?? false;
        p.dropLocations = prefs.getString('${p.keyName}_drop_locations') ?? '';
        p.swipeSpeed = prefs.getString('${p.keyName}_swipe_speed') ?? 'QUICK';
        p.packageName = prefs.getString('${p.keyName}_pkg') ?? p.defaultPkg;

        p.subFilters = _buildSubFilterMeta(p.keyName, _selectedVehicleId);
        for (int i = 0; i < p.subFilters.length; i++) {
          p.subFilters[i].enabled =
              prefs.getBool('${p.keyName}_sub_$i') ?? true;
        }

        if ((p.pickupLocEnabled || p.dropLocEnabled) && p.minFareEnabled) {
          p.minFareEnabled = false;
          prefs.setBool('${p.keyName}_min_fare_enabled', false);
        }

        _fareControllers[p.keyName]?.text = p.minFare;
        _pickupLocControllers[p.keyName]?.text = p.pickupLocations;
        _locControllers[p.keyName]?.text = p.dropLocations;
      }

      if (_selectedPlatformIdx >= _visiblePlatforms.length) {
        _selectedPlatformIdx = 0;
      }
    });

    await _syncSubCounts(prefs);
    await _refreshLiveStats();
    _enforceSubscriptionGate();
  }

  Future<void> _syncSubCounts(SharedPreferences prefs) async {
    for (final p in _allPlatforms) {
      await prefs.setString(
        '${p.keyName}_sub_count',
        p.subFilters.length.toString(),
      );
      for (int i = 0; i < p.subFilters.length; i++) {
        await prefs.setBool('${p.keyName}_sub_$i', p.subFilters[i].enabled);
      }
    }
  }

  Future<void> _refreshLiveStats() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final accepted =
        int.tryParse(prefs.getString('total_accepted') ?? '0') ?? 0;
    final rawLogs = prefs.getString('activity_logs') ?? '[]';
    final rawOrders = prefs.getString('accepted_orders') ?? '[]';
    List<String> parsedLogs = [];
    List<Map<String, dynamic>> parsedOrders = [];
    try {
      parsedLogs = List<String>.from(jsonDecode(rawLogs));
    } catch (_) {}
    try {
      final dec = jsonDecode(rawOrders);
      if (dec is List) {
        parsedOrders = dec
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where(RidovexaCloudService.isAcceptedOrderMap)
            .toList();
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _totalAccepted = accepted;
        _logs = parsedLogs;
        _localOrders = parsedOrders;
      });
    }
  }

  Future<void> _savePlatform(PlatformConfig p) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('${p.keyName}_enabled', p.enabled);
    await prefs.setBool('${p.keyName}_min_fare_enabled', p.minFareEnabled);
    await prefs.setString(
      '${p.keyName}_min_fare',
      p.minFare.trim().isEmpty ? '50' : p.minFare.trim(),
    );
    await prefs.setBool('${p.keyName}_pickup_enabled', p.pickupEnabled);
    await prefs.setString(
      '${p.keyName}_max_pickup',
      p.maxPickupKm.toStringAsFixed(1),
    );
    await prefs.setBool('${p.keyName}_drop_range_enabled', p.dropRangeEnabled);
    await prefs.setString(
      '${p.keyName}_max_drop',
      p.maxDropKm.toStringAsFixed(1),
    );
    await prefs.setBool('${p.keyName}_pickup_loc_enabled', p.pickupLocEnabled);
    await prefs.setString(
      '${p.keyName}_pickup_locations',
      p.pickupLocations.trim(),
    );
    if (p.pickupLocations.trim().isEmpty) {
      await prefs.remove('${p.keyName}_pickup_extra_tokens');
      _extraTokenCache['${p.keyName}_pickup_extra_tokens'] = [];
    }
    await prefs.setBool('${p.keyName}_drop_loc_enabled', p.dropLocEnabled);
    await prefs.setString(
      '${p.keyName}_drop_locations',
      p.dropLocations.trim(),
    );
    if (p.dropLocations.trim().isEmpty) {
      await prefs.remove('${p.keyName}_drop_extra_tokens');
      _extraTokenCache['${p.keyName}_drop_extra_tokens'] = [];
    }
    await prefs.setString('${p.keyName}_swipe_speed', p.swipeSpeed);
    await prefs.setString(
      '${p.keyName}_pkg',
      p.packageName.trim().isEmpty ? p.defaultPkg : p.packageName.trim(),
    );
    await prefs.setString(
      '${p.keyName}_sub_count',
      p.subFilters.length.toString(),
    );

    for (int i = 0; i < p.subFilters.length; i++) {
      await prefs.setBool('${p.keyName}_sub_$i', p.subFilters[i].enabled);
    }
  }

  Future<void> _applyOnboardingSelection(
    Set<String> chosenApps,
    String chosenVehicle, {
    String? chosenCity,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final finalApps = chosenApps.isEmpty ? {'porter'} : chosenApps;
    final cleanCity = (chosenCity ?? '').trim();

    await prefs.setBool('onboarding_done', true);
    await prefs.setString('selected_apps', finalApps.join(','));
    await prefs.setString('selected_vehicle', chosenVehicle);
    if (cleanCity.isNotEmpty) {
      await prefs.setString('selected_city', cleanCity);
    }

    setState(() {
      _selectedAppKeys = finalApps;
      _selectedVehicleId = chosenVehicle;
      if (cleanCity.isNotEmpty) {
        _selectedCity = cleanCity;
      }
      _selectedPlatformIdx = 0;

      for (final p in _allPlatforms) {
        p.subFilters = _buildSubFilterMeta(p.keyName, chosenVehicle);
      }
    });

    await _syncSubCounts(prefs);
    if (cleanCity.isNotEmpty) {
      await RidovexaCloudService.instance.setSelectedCity(cleanCity);
    }
  }

  Future<void> _clearLogs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('activity_logs', '[]');
    setState(() => _logs = []);
  }

  Future<void> _resetOrderCount() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('total_accepted', '0');
    setState(() => _totalAccepted = 0);
  }

  void _showLanguagePickerSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final bottomPad = MediaQuery.of(ctx).padding.bottom;
        final maxH = MediaQuery.of(ctx).size.height * 0.85;
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxH),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                14,
                20,
                20 + (bottomPad > 0 ? 4 : 0),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: navyDark,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(
                          Icons.translate_rounded,
                          color: orangeAccent,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppLang.tr(_lang, 'choose_lang_title'),
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w900,
                                color: navyDark,
                              ),
                            ),
                            Text(
                              AppLang.tr(_lang, 'choose_lang_sub'),
                              style: const TextStyle(
                                fontSize: 11.2,
                                color: Color(0xFF5E6D82),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ...AppLang.supportedLanguages.map((item) {
                    final code = item['code']!;
                    final isSelected = _lang == code;
                    return GestureDetector(
                      onTap: () async {
                        await _setLanguage(code);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        margin: const EdgeInsets.only(bottom: 9),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected ? navyDark : bgCream,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSelected
                                ? orangeAccent
                                : const Color(0xFFE2DFD7),
                            width: isSelected ? 1.6 : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: isSelected ? orangeAccent : Colors.white,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                item['badge']!,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: isSelected ? Colors.white : navyDark,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item['native']!,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: isSelected
                                          ? Colors.white
                                          : navyDark,
                                    ),
                                  ),
                                  Text(
                                    item['english']!,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isSelected
                                          ? Colors.white70
                                          : const Color(0xFF5E6D82),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isSelected)
                              const Icon(
                                Icons.check_circle_rounded,
                                color: orangeAccent,
                                size: 24,
                              )
                            else
                              Icon(
                                Icons.radio_button_unchecked_rounded,
                                color: Colors.grey.shade400,
                                size: 22,
                              ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showOnboardingSetupPopup({bool isFirstTime = false}) {
    final cloud = RidovexaCloudService.instance;
    final tempApps = Set<String>.from(_selectedAppKeys);
    String tempVehicle = _selectedVehicleId;
    final existingCity = cloud.driverCity.isNotEmpty
        ? cloud.driverCity
        : _selectedCity;
    final cityOptions = List<String>.from(cloud.cities);
    if (existingCity.isNotEmpty && !cityOptions.contains(existingCity)) {
      cityOptions.insert(0, existingCity);
    }
    String? tempCity = existingCity.isNotEmpty ? existingCity : null;
    String? cityError;

    showDialog(
      context: context,
      barrierDismissible: !isFirstTime,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return Dialog(
              backgroundColor: Colors.white,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 20,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const _RidovexaLogoBadge(size: 42),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppLang.tr(_lang, 'setup_title'),
                                style: const TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w900,
                                  color: navyDark,
                                ),
                              ),
                              Text(
                                AppLang.tr(_lang, 'setup_sub'),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF5E6D82),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      AppLang.tr(_lang, 'setup_city'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: navyDark,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: bgCream,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: cityError != null ? Colors.red : navyDark,
                          width: 1.3,
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value:
                              (tempCity != null &&
                                  cityOptions.contains(tempCity))
                              ? tempCity
                              : null,
                          isExpanded: true,
                          hint: Row(
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                color: orangeAccent,
                                size: 19,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                AppLang.tr(_lang, 'select_city_hint'),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF6B7280),
                                ),
                              ),
                            ],
                          ),
                          icon: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: orangeAccent,
                            size: 26,
                          ),
                          dropdownColor: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          items: cityOptions.map((city) {
                            return DropdownMenuItem<String>(
                              value: city,
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.location_city_rounded,
                                    color: navyDark,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      city,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: navyDark,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            setDialogState(() {
                              tempCity = val;
                              cityError = null;
                            });
                          },
                        ),
                      ),
                    ),
                    if (cityError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 5, left: 4),
                        child: Text(
                          cityError!,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    Text(
                      AppLang.tr(_lang, 'setup_step1'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: navyDark,
                      ),
                    ),
                    const SizedBox(height: 7),
                    ..._globallyEnabledPlatforms.map((p) {
                      final isChecked = tempApps.contains(p.keyName);
                      return GestureDetector(
                        onTap: () {
                          setDialogState(() {
                            if (isChecked && tempApps.length > 1) {
                              tempApps.remove(p.keyName);
                            } else {
                              tempApps.add(p.keyName);
                            }
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          margin: const EdgeInsets.only(bottom: 7),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isChecked
                                ? navyDark.withOpacity(0.06)
                                : bgCream,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: isChecked
                                  ? orangeAccent
                                  : const Color(0xFFE2DFD7),
                              width: isChecked ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              _buildPlatformGlyph(
                                p,
                                isSelected: false,
                                size: 22,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      AppLang.platformName(_lang, p.keyName),
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: navyDark,
                                      ),
                                    ),
                                    Text(
                                      AppLang.platformSummary(_lang, p.keyName),
                                      style: const TextStyle(
                                        fontSize: 10.2,
                                        color: Color(0xFF5E6D82),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 23,
                                height: 23,
                                decoration: BoxDecoration(
                                  color: isChecked
                                      ? orangeAccent
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(
                                    color: isChecked
                                        ? orangeAccent
                                        : Colors.grey.shade400,
                                    width: 1.5,
                                  ),
                                ),
                                child: isChecked
                                    ? const Icon(
                                        Icons.check_rounded,
                                        color: Colors.white,
                                        size: 16,
                                      )
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                    Text(
                      AppLang.tr(_lang, 'setup_step2'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: navyDark,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: bgCream,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: navyDark, width: 1.3),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: tempVehicle,
                          isExpanded: true,
                          icon: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: orangeAccent,
                            size: 26,
                          ),
                          dropdownColor: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          items: allVehicleCategories.map((v) {
                            return DropdownMenuItem<String>(
                              value: v.id,
                              child: Row(
                                children: [
                                  Icon(v.icon, color: navyDark, size: 20),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          AppLang.vehicleLabel(_lang, v.id),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: navyDark,
                                          ),
                                        ),
                                        Text(
                                          AppLang.vehicleNotes(_lang, v.id),
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: Color(0xFF6B7280),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() => tempVehicle = val);
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 45,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: orangeAccent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 2,
                        ),
                        onPressed: () async {
                          if (cityOptions.isNotEmpty &&
                              (tempCity == null || tempCity!.trim().isEmpty)) {
                            setDialogState(() {
                              cityError = AppLang.tr(_lang, 'select_city_hint');
                            });
                            return;
                          }
                          await _applyOnboardingSelection(
                            tempApps,
                            tempVehicle,
                            chosenCity: tempCity,
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        },
                        icon: const Icon(Icons.check_circle_rounded, size: 20),
                        label: Text(
                          AppLang.tr(_lang, 'setup_save'),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openQuickMasterSheet() {
    final visible = _visiblePlatforms;
    final cloud = RidovexaCloudService.instance;
    final hasPlan = cloud.canUseAutoAccept;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final maxH = MediaQuery.of(ctx).size.height * 0.85;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxH),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(
                            Icons.bolt_rounded,
                            color: orangeAccent,
                            size: 24,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Response Speed & Permissions',
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w900,
                                color: navyDark,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _showOnboardingSetupPopup(isFirstTime: false);
                            },
                            icon: const Icon(
                              Icons.edit_rounded,
                              size: 15,
                              color: orangeAccent,
                            ),
                            label: Text(
                              '${AppLang.vehicleShort(_lang, _selectedVehicleId)} • ${AppLang.tr(_lang, 'change_btn')}',
                              style: const TextStyle(
                                color: orangeAccent,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Action Response Speed (All Apps)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF4B5563),
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...visible.map((p) {
                        final isSwipe = p.keyName == 'porter';
                        final opts = isSwipe
                            ? const [
                                {'k': 'QUICK', 'l': '⚡ Turbo', 's': '165ms'},
                                {'k': 'NORMAL', 'l': '⚖️ Balanced', 's': '260ms'},
                                {'k': 'NATURAL', 'l': '🍃 Natural', 's': '420ms'},
                              ]
                            : const [
                                {'k': 'QUICK', 'l': '⚡ Turbo', 's': 'Instant'},
                                {'k': 'NORMAL', 'l': '⚖️ Balanced', 's': 'Smooth'},
                                {'k': 'NATURAL', 'l': '🍃 Natural', 's': 'Safe'},
                              ];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                          decoration: BoxDecoration(
                            color: bgCream,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFFE7E5DF),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  _buildPlatformGlyph(
                                    p,
                                    isSelected: false,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    AppLang.platformName(_lang, p.keyName),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13.5,
                                      color: navyDark,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    isSwipe ? '• Swipe Speed' : '• Tap Speed',
                                    style: TextStyle(
                                      fontSize: 10.8,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: opts.map((opt) {
                                  final selected = p.swipeSpeed == opt['k'];
                                  return Expanded(
                                    child: Padding(
                                      padding: EdgeInsets.only(
                                        right: opt['k'] == 'NATURAL' ? 0 : 6,
                                      ),
                                      child: GestureDetector(
                                        onTap: () => _handleGuardedSwitch(true, () {
                                          p.swipeSpeed = opt['k']!;
                                          _savePlatform(p);
                                          setModalState(() {});
                                          if (mounted) setState(() {});
                                        }),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 6.5,
                                            horizontal: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: selected
                                                ? navyDark
                                                : Colors.white,
                                            borderRadius: BorderRadius.circular(
                                              9,
                                            ),
                                            border: Border.all(
                                              color: selected
                                                  ? orangeAccent
                                                  : const Color(0xFFE2DFD7),
                                              width: selected ? 1.5 : 1,
                                            ),
                                          ),
                                          child: Column(
                                            children: [
                                              Text(
                                                opt['l']!,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 10.8,
                                                  fontWeight: FontWeight.w800,
                                                  color: selected
                                                      ? Colors.white
                                                      : navyDark,
                                                ),
                                              ),
                                              Text(
                                                opt['s']!,
                                                style: TextStyle(
                                                  fontSize: 9.3,
                                                  fontWeight: FontWeight.w700,
                                                  color: selected
                                                      ? orangeAccent
                                                      : const Color(0xFF6B7280),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 6),
                      const Text(
                        'Permissions & Quick Controls',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF4B5563),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: bgCream,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE7E5DF)),
                        ),
                        child: Column(
                          children: [
                            ListTile(
                              dense: true,
                              leading: const Icon(
                                Icons.accessibility_new_rounded,
                                color: navyDark,
                              ),
                              title: Text(
                                AppLang.tr(_lang, 'perm_acc_title'),
                                style: const TextStyle(
                                  fontSize: 12.6,
                                  fontWeight: FontWeight.w800,
                                  color: navyDark,
                                ),
                              ),
                              subtitle: Text(
                                !hasPlan
                                    ? 'Plan required'
                                    : (_accessibilityEnabled
                                          ? AppLang.tr(_lang, 'perm_acc_on')
                                          : (_accessibilitySettingEnabled &&
                                                  !_accessibilityConnected)
                                          ? 'Disconnected by system — toggle OFF & ON once'
                                          : AppLang.tr(_lang, 'perm_acc_off')),
                                style: TextStyle(
                                  fontSize: 10.8,
                                  color: (_accessibilitySettingEnabled &&
                                          !_accessibilityConnected)
                                      ? const Color(0xFFB45309)
                                      : null,
                                  fontWeight: (_accessibilitySettingEnabled &&
                                          !_accessibilityConnected)
                                      ? FontWeight.w700
                                      : FontWeight.normal,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (hasPlan && _accessibilityEnabled)
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        backgroundColor: const Color(0xFF1E3A8A),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        minimumSize: Size.zero,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      onPressed: () async {
                                        await _pauseAccessibilityForPayment();
                                        if (ctx.mounted) setModalState(() {});
                                      },
                                      child: const Text(
                                        'UPI Off',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  if (hasPlan && _accessibilityEnabled)
                                    const SizedBox(width: 6),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _accessibilityEnabled
                                          ? greenActive
                                          : orangeAccent,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      minimumSize: Size.zero,
                                    ),
                                    onPressed: () async {
                                      await _channel.invokeMethod(
                                        'openAccessibilitySettings',
                                      );
                                      await Future<void>.delayed(
                                        const Duration(milliseconds: 350),
                                      );
                                      await _checkSystemPermissions();
                                      if (ctx.mounted) setModalState(() {});
                                    },
                                    child: Text(
                                      _accessibilityEnabled
                                          ? 'ON'
                                          : (_accessibilitySettingEnabled &&
                                                  !_accessibilityConnected)
                                          ? 'Restart'
                                          : 'Enable',
                                      style: const TextStyle(
                                        fontSize: 10.8,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Divider(height: 1, indent: 50),
                            ListTile(
                              dense: true,
                              leading: const Icon(
                                Icons.battery_saver_rounded,
                                color: orangeAccent,
                              ),
                              title: Text(
                                AppLang.tr(_lang, 'perm_bat_title'),
                                style: const TextStyle(
                                  fontSize: 12.6,
                                  fontWeight: FontWeight.w800,
                                  color: navyDark,
                                ),
                              ),
                              subtitle: Text(
                                _batteryIgnored
                                    ? AppLang.tr(_lang, 'perm_bat_on')
                                    : AppLang.tr(_lang, 'perm_bat_off'),
                                style: const TextStyle(fontSize: 10.8),
                              ),
                              trailing: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _batteryIgnored
                                      ? greenActive
                                      : orangeAccent,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  minimumSize: Size.zero,
                                ),
                                onPressed: () async {
                                  await _channel.invokeMethod(
                                    'requestIgnoreBatteryOptimization',
                                  );
                                  await Future<void>.delayed(
                                    const Duration(milliseconds: 350),
                                  );
                                  await _checkSystemPermissions();
                                  if (ctx.mounted) setModalState(() {});
                                },
                                child: Text(
                                  _batteryIgnored ? 'Allowed' : 'Allow',
                                  style: const TextStyle(
                                    fontSize: 10.8,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                            const Divider(height: 1, indent: 50),
                            ListTile(
                              dense: true,
                              leading: const Icon(
                                Icons.layers_rounded,
                                color: Color(0xFF1D4ED8),
                              ),
                              title: const Text(
                                'Floating Overlay Permission',
                                style: TextStyle(
                                  fontSize: 12.6,
                                  fontWeight: FontWeight.w800,
                                  color: navyDark,
                                ),
                              ),
                              subtitle: Text(
                                _overlayGranted
                                    ? 'Overlay display allowed'
                                    : 'Required for Floating Control Bar',
                                style: const TextStyle(fontSize: 10.8),
                              ),
                              trailing: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _overlayGranted
                                      ? greenActive
                                      : orangeAccent,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  minimumSize: Size.zero,
                                ),
                                onPressed: () async {
                                  await cloud.requestOverlayPermission();
                                  await Future<void>.delayed(
                                    const Duration(milliseconds: 350),
                                  );
                                  await _checkSystemPermissions();
                                  if (ctx.mounted) setModalState(() {});
                                },
                                child: Text(
                                  _overlayGranted ? 'Allowed' : 'Allow',
                                  style: const TextStyle(
                                    fontSize: 10.8,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                            const Divider(height: 1, indent: 50),
                            _buildDebugWindowToggleTile(
                              onToggled: () {
                                if (ctx.mounted) setModalState(() {});
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildCloudLockScreen({
    required IconData icon,
    required Color accentColor,
    required String title,
    required String message,
    required List<Widget> actions,
  }) {
    return Scaffold(
      backgroundColor: bgCream,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFE7E5DF)),
                boxShadow: [
                  BoxShadow(
                    color: navyDark.withOpacity(0.08),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _RidovexaLogoBadge(size: 72),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, color: accentColor, size: 17),
                        const SizedBox(width: 6),
                        Text(
                          title,
                          style: TextStyle(
                            color: accentColor,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.45,
                      color: navyDark,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: actions,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatAlertTime(dynamic raw) {
    final parsed = DateTime.tryParse((raw ?? '').toString())?.toLocal();
    if (parsed == null) return '';
    final diff = DateTime.now().difference(parsed);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${parsed.day}/${parsed.month}';
  }

  String _notificationActionLabel(String actionType) {
    switch (actionType) {
      case 'open_ticket':
      case 'support_reply':
        return 'Open Support Ticket →';
      case 'open_plans':
      case 'plan_updated':
      case 'promo_plans':
        return 'View Plans & Validity →';
      case 'photo_rejected':
        return 'Upload Selfie Photo →';
      case 'open_profile':
        return 'View Profile →';
      case 'app_update':
        return 'Check App Update →';
      case 'open_url':
        return 'Open Link →';
      case 'account_unblocked':
        return 'Open Dashboard →';
      default:
        return '';
    }
  }

  Future<void> _handleNotificationAction(Map<String, dynamic> notif) async {
    final actionType = (notif['action_type'] ?? 'none').toString().trim();
    final rawPayload = notif['action_payload'];
    final payload = rawPayload is Map
        ? Map<String, dynamic>.from(rawPayload)
        : <String, dynamic>{};

    switch (actionType) {
      case 'open_ticket':
      case 'support_reply':
        final ticketId = int.tryParse((payload['ticketId'] ?? '').toString());
        await _openSupportTicketsSheet(highlightTicketId: ticketId);
        break;
      case 'open_plans':
      case 'plan_updated':
      case 'promo_plans':
        await RidovexaCloudService.instance.refreshBootstrap();
        if (mounted) await _showSubscriptionPlansSheet();
        break;
      case 'photo_rejected':
        await RidovexaCloudService.instance.refreshBootstrap();
        if (mounted) setState(() => _bottomNavIdx = 3);
        break;
      case 'open_profile':
        await RidovexaCloudService.instance.refreshBootstrap();
        if (mounted) setState(() => _bottomNavIdx = 3);
        break;
      case 'app_update':
        await RidovexaCloudService.instance.refreshBootstrap();
        if (mounted) await _maybeShowUpdateDialog(manual: true);
        break;
      case 'open_url':
        final url = (payload['url'] ?? '').toString().trim();
        if (url.isNotEmpty) {
          await _channel.invokeMethod('openExternalUrl', {'url': url});
        }
        break;
      case 'account_unblocked':
        await RidovexaCloudService.instance.refreshBootstrap();
        if (mounted) setState(() => _bottomNavIdx = 0);
        break;
      default:
        break;
    }
  }

  void _showNotificationsSheet() {
    final cloud = RidovexaCloudService.instance;
    cloud.fetchNotifications().then((_) => cloud.markNotificationsRead());
    cloud.markNotificationsRead();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final items = cloud.notifications;
            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.72,
              ),
              padding: EdgeInsets.fromLTRB(
                16,
                10,
                16,
                MediaQuery.of(ctx).padding.bottom + 14,
              ),
              decoration: const BoxDecoration(
                color: bgCream,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD1D5DB),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: navyDark,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.notifications_active_rounded,
                          color: orangeAccent,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Cloud Alerts & Updates',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: navyDark,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh alerts',
                        onPressed: () async {
                          await cloud.fetchNotifications();
                          if (ctx.mounted) setSheetState(() {});
                        },
                        icon: const Icon(
                          Icons.refresh_rounded,
                          color: navyDark,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          Navigator.of(sheetCtx).pop();
                          if (mounted) setState(() => _bottomNavIdx = 2);
                        },
                        icon: const Icon(
                          Icons.receipt_long_rounded,
                          size: 16,
                          color: orangeAccent,
                        ),
                        label: const Text(
                          'Logs',
                          style: TextStyle(
                            color: navyDark,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: items.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 28,
                              horizontal: 16,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Icon(
                                  Icons.notifications_none_rounded,
                                  size: 42,
                                  color: Color(0xFF9CA3AF),
                                ),
                                SizedBox(height: 8),
                                Text(
                                  'No alerts or broadcasts yet',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: navyDark,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Admin notices and version alerts will appear here automatically.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF6B7280),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: items.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, idx) {
                              final n = items[idx];
                              final timeLabel = _formatAlertTime(
                                n['created_at'],
                              );
                              final actionType = (n['action_type'] ?? 'none')
                                  .toString()
                                  .trim();
                              final actionLabel = _notificationActionLabel(
                                actionType,
                              );
                              return GestureDetector(
                                onTap: actionLabel.isEmpty
                                    ? null
                                    : () {
                                        Navigator.of(sheetCtx).pop();
                                        _handleNotificationAction(n);
                                      },
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: actionLabel.isNotEmpty
                                          ? orangeAccent.withOpacity(0.45)
                                          : const Color(0xFFE7E5DF),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              (n['title'] ?? 'RIDOVEXA Alert')
                                                  .toString(),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13.5,
                                                color: navyDark,
                                              ),
                                            ),
                                          ),
                                          if (timeLabel.isNotEmpty)
                                            Text(
                                              timeLabel,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF6B7280),
                                              ),
                                            ),
                                        ],
                                      ),
                                      if ((n['body'] ?? '')
                                          .toString()
                                          .trim()
                                          .isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          n['body'].toString(),
                                          style: const TextStyle(
                                            fontSize: 12.2,
                                            color: Color(0xFF374151),
                                            height: 1.35,
                                          ),
                                        ),
                                      ],
                                      if (actionLabel.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: orangeAccent.withOpacity(
                                              0.12,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Text(
                                            actionLabel,
                                            style: const TextStyle(
                                              color: orangeAccent,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cloud = RidovexaCloudService.instance;
    if (cloud.isMaintenanceMode) {
      return _buildCloudLockScreen(
        icon: Icons.engineering_rounded,
        accentColor: orangeAccent,
        title: 'Scheduled Maintenance',
        message: cloud.maintenanceMessage,
        actions: [
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: navyDark,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => cloud.refreshBootstrap(),
            icon: const Icon(
              Icons.refresh_rounded,
              color: orangeAccent,
              size: 18,
            ),
            label: const Text(
              'Retry Connection',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      );
    }

    if (cloud.isUserBlocked) {
      return _buildCloudLockScreen(
        icon: Icons.block_rounded,
        accentColor: const Color(0xFFC62828),
        title: 'Account Suspended',
        message: cloud.blockedReason,
        actions: [
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: navyDark,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => cloud.refreshBootstrap(),
            icon: const Icon(
              Icons.refresh_rounded,
              color: orangeAccent,
              size: 18,
            ),
            label: const Text(
              'Refresh Status',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          OutlinedButton.icon(
            onPressed: _showSupportTicketsSheet,
            icon: const Icon(Icons.support_agent_rounded, size: 18),
            label: const Text('Contact Support'),
          ),
          OutlinedButton.icon(
            onPressed: _showNotificationsSheet,
            icon: const Icon(Icons.notifications_active_rounded, size: 18),
            label: Text(
              cloud.unreadNotifCount > 0
                  ? 'Alerts (${cloud.unreadNotifCount} New)'
                  : 'View Alerts',
            ),
          ),
          OutlinedButton(
            onPressed: () => cloud.signOut(),
            child: const Text('Sign Out'),
          ),
        ],
      );
    }

    if (cloud.isPhotoRejected) {
      return _PhotoRejectedScreen(
        reason: cloud.photoRejectReason,
        onSupport: _showSupportTicketsSheet,
        onUploaded: () => setState(() {}),
      );
    }

    if (cloud.needsOnboarding) {
      return _OnboardingKycScreen(
        initialName: (cloud.remoteUser?['display_name'] ?? '').toString(),
        onCompleted: () => setState(() {}),
      );
    }

    return Scaffold(
      backgroundColor: bgCream,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildTopHeader(),
            Expanded(
              child: IndexedStack(
                index: _bottomNavIdx,
                children: [
                  _buildHomeTab(),
                  _buildOrdersTab(),
                  _buildLogsTab(),
                  _buildProfileTab(),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNavBar(),
    );
  }

  Widget _buildTopHeader() {
    final selectedNames = _visiblePlatforms
        .map((e) => AppLang.platformName(_lang, e.keyName))
        .join(' • ');
    final cloud = RidovexaCloudService.instance;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Row(
        children: [
          _HeaderIconButton(
            icon: Icons.menu_rounded,
            onTap: _openQuickMasterSheet,
          ),
          const SizedBox(width: 7),
          GestureDetector(
            onTap: () => _channel.invokeMethod('playStartupSound'),
            child: const _RidovexaLogoBadge(size: 40),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: _RidovexaWordmark(fontSize: 17.5, letterSpacing: 0.6),
                ),
                Text(
                  '$selectedNames (${AppLang.vehicleShort(_lang, _selectedVehicleId)})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF5E6D82),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          // Multi-Language Selector Button in Top Header
          _LanguageHeaderButton(
            langCode: _lang,
            onTap: _showLanguagePickerSheet,
          ),
          const SizedBox(width: 5),
          _HeaderIconButton(
            icon: Icons.tune_rounded,
            onTap: () => _showOnboardingSetupPopup(isFirstTime: false),
          ),
          const SizedBox(width: 5),
          _HeaderIconButton(
            icon: Icons.notifications_rounded,
            showBadgeDot:
                cloud.unreadNotifCount > 0 || cloud.notifications.isNotEmpty,
            onTap: _showNotificationsSheet,
          ),
        ],
      ),
    );
  }

  Widget _buildHomeTab() {
    final visible = _visiblePlatforms;
    final safeIdx = _selectedPlatformIdx.clamp(0, visible.length - 1);
    final activePlatform = visible[safeIdx];
    final cloud = RidovexaCloudService.instance;
    final announcement = cloud.announcement;

    return ListView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 22),
      children: [
        _LiveAutomationHeroBanner(
          vehicleInfo: _currentVehicleInfo,
          lang: _lang,
        ),
        if ((cloud.sessionReplacedNotice ?? '').isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFFFEE2E2),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF87171)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.phonelink_lock_rounded,
                  color: Color(0xFFB91C1C),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Single-Device Lock Alert',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF991B1B),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        cloud.sessionReplacedNotice!,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF7F1D1D),
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: EdgeInsets.zero,
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 17,
                    color: Color(0xFF991B1B),
                  ),
                  onPressed: () {
                    cloud.sessionReplacedNotice = null;
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        _buildAccessibilityNavyCard(),
        if (_hudPaused && cloud.canUseAutoAccept) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF59E0B)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.pause_circle_filled_rounded,
                  color: Color(0xFFB45309),
                  size: 20,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Auto-Accept is PAUSED from Floating HUD. Tap Resume to accept orders.',
                    style: TextStyle(
                      fontSize: 11.2,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFB45309),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    minimumSize: Size.zero,
                  ),
                  onPressed: () async {
                    await cloud.setHudPaused(false);
                    await _checkSystemPermissions();
                  },
                  child: const Text(
                    'Resume',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (cloud.hasUpdateAvailable) ...[
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => _maybeShowUpdateDialog(manual: true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3E0),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: orangeAccent.withOpacity(0.55)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.system_update_rounded,
                    color: orangeAccent,
                    size: 20,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'RIDOVEXA v${cloud.latestVersionName} update is ready — Tap to install in app',
                      style: const TextStyle(
                        fontSize: 11.8,
                        fontWeight: FontWeight.w800,
                        color: navyDark,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: orangeAccent),
                ],
              ),
            ),
          ),
        ],
        if (announcement != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: announcement['type'] == 'warning'
                  ? const Color(0xFFFFF8E1)
                  : const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: announcement['type'] == 'warning'
                    ? const Color(0xFFF59E0B).withOpacity(0.45)
                    : const Color(0xFF93C5FD),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  announcement['type'] == 'warning'
                      ? Icons.campaign_rounded
                      : Icons.info_rounded,
                  color: announcement['type'] == 'warning'
                      ? const Color(0xFFD97706)
                      : navyDark,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        announcement['title'].toString(),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: navyDark,
                        ),
                      ),
                      if ((announcement['body'] ?? '').toString().isNotEmpty)
                        Text(
                          announcement['body'].toString(),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF374151),
                            height: 1.3,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        if (!cloud.canUseAutoAccept) ...[
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () {
              if (!cloud.isSignedIn) {
                setState(() => _bottomNavIdx = 3);
              } else {
                _showSubscriptionPlansSheet();
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3E0),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: orangeAccent.withOpacity(0.7)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.lock_rounded, color: orangeAccent, size: 21),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      !cloud.isSignedIn
                          ? 'Sign in with Google & activate a plan to unlock toggles'
                          : 'No active plan or plan expired — All toggles locked. Activate Plan or Key',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: navyDark,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: orangeAccent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      !cloud.isSignedIn ? 'Sign In' : 'Activate',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (cloud.isSignedIn && cloud.subscriptionPlans.isNotEmpty) ...[
            const SizedBox(height: 6),
            _buildInlinePlansQuickStrip(cloud),
          ],
        ] else if (cloud.planExpiresAt != null) ...[
          const SizedBox(height: 8),
          GestureDetector(
            onTap: _showSubscriptionPlansSheet,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: cloud.isNearExpiry
                    ? const Color(0xFFFFF8E1)
                    : const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: cloud.isNearExpiry
                      ? orangeAccent.withOpacity(0.7)
                      : greenActive.withOpacity(0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        cloud.isNearExpiry
                            ? Icons.warning_amber_rounded
                            : Icons.timer_rounded,
                        color: cloud.isNearExpiry ? orangeAccent : greenActive,
                        size: 18,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          cloud.isNearExpiry
                              ? 'Expiring Soon • ${cloud.formattedRemainingClock} left'
                              : '${cloud.userPlan.toUpperCase()} Active • ${cloud.formattedRemainingClock} left',
                          style: TextStyle(
                            fontSize: 11.8,
                            fontWeight: FontWeight.w900,
                            color: cloud.isNearExpiry
                                ? const Color(0xFFB45309)
                                : navyDark,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: cloud.isNearExpiry ? orangeAccent : navyDark,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          cloud.isNearExpiry ? 'Renew Plans' : 'Details',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.2,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${cloud.planDisplayOrigin} • Expires: ${cloud.formattedExpiryDateTime}',
                    style: const TextStyle(
                      fontSize: 10.4,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF4B5563),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (cloud.isNearExpiry && cloud.subscriptionPlans.isNotEmpty) ...[
            const SizedBox(height: 6),
            _buildInlinePlansQuickStrip(cloud),
          ],
        ],
        const SizedBox(height: 8),
        _buildHudQuickBar(activePlatform),
        if (cloud.floatingHudEnabled) const SizedBox(height: 8),
        _buildSmartMobilityToolsBar(cloud),
        if (cloud.goHomeEnabled) const SizedBox(height: 8),
        _buildQuickLaunchAppsCard(),
        const SizedBox(height: 8),
        _buildPlatformTabsRow(visible, safeIdx),
        const SizedBox(height: 8),
        _buildStatsStripCard(activePlatform),
        const SizedBox(height: 8),
        _buildMainPlatformControlCard(activePlatform),
      ],
    );
  }

  Widget _buildAccessibilityNavyCard() {
    final cloud = RidovexaCloudService.instance;
    final hasPlan = cloud.canUseAutoAccept;
    final needsRestart =
        hasPlan && _accessibilitySettingEnabled && !_accessibilityConnected;
    final badgeColor = !hasPlan
        ? orangeAccent
        : (_accessibilityEnabled
              ? greenActive
              : needsRestart
              ? const Color(0xFFD97706)
              : const Color(0xFFD9383A));
    final badgeBorder = !hasPlan
        ? const Color(0xFFFFD180)
        : (_accessibilityEnabled
              ? const Color(0xFF81E07A)
              : needsRestart
              ? const Color(0xFFFCD34D)
              : const Color(0xFFFF8A80));
    final badgeText = !hasPlan
        ? 'LOCKED'
        : (_accessibilityEnabled
              ? AppLang.tr(_lang, 'active_badge')
              : needsRestart
              ? 'RESTART'
              : AppLang.tr(_lang, 'enable_badge'));

    return GestureDetector(
      onTap: () {
        if (!hasPlan) {
          _promptPlanRequired(
            'Activate a plan first to use Auto Accept Accessibility Service.',
          );
          return;
        }
        _channel.invokeMethod('openAccessibilitySettings');
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: navyDark,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: navyDark.withOpacity(0.16),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.accessibility_new_rounded,
                color: navyDark,
                size: 24,
              ),
            ),
            Container(
              height: 30,
              width: 1,
              margin: const EdgeInsets.symmetric(horizontal: 10),
              color: Colors.white24,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppLang.tr(_lang, 'acc_service'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    !hasPlan
                        ? 'Plan inactive/expired — Auto Accept service paused'
                        : (_accessibilityEnabled
                              ? AppLang.tr(_lang, 'acc_active_sub')
                              : needsRestart
                              ? 'Paused by system after update — Tap & toggle OFF then ON'
                              : AppLang.tr(_lang, 'acc_inactive_sub')),
                    style: TextStyle(
                      color: needsRestart
                          ? const Color(0xFFFDE68A)
                          : Colors.white70,
                      fontSize: 10.5,
                      fontWeight: needsRestart
                          ? FontWeight.w700
                          : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 5.5,
              ),
              decoration: BoxDecoration(
                color: badgeColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: badgeBorder, width: 1.2),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    !hasPlan
                        ? Icons.lock_rounded
                        : (_accessibilityEnabled
                              ? Icons.check_circle
                              : needsRestart
                              ? Icons.refresh_rounded
                              : Icons.error_outline),
                    color: Colors.white,
                    size: 14,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    badgeText,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 10.8,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
            if (hasPlan && _accessibilityEnabled) ...[
              const SizedBox(width: 6),
              GestureDetector(
                onTap: () => _pauseAccessibilityForPayment(),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5.5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E3A8A),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFF93C5FD),
                      width: 1.1,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.shield_rounded,
                        color: Color(0xFFBFDBFE),
                        size: 13,
                      ),
                      SizedBox(width: 3),
                      Text(
                        'UPI Off',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 10.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<bool> _pauseAccessibilityForPayment() async {
    try {
      final disabled =
          await _channel.invokeMethod<bool>('disableAccessibilityForPayment') ??
          false;
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await _checkSystemPermissions();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFF1E3A8A),
              behavior: SnackBarBehavior.floating,
              content: Text(
                disabled
                    ? '🛡️ Accessibility OFF (UPI Safe Mode) — complete Paytm/GPay/PhonePe payment, then turn it back ON.'
                    : 'Temporarily turn OFF RIDOVEXA Accessibility in Settings before paying.',
              ),
              duration: const Duration(seconds: 4),
            ),
          );
      }
      return disabled;
    } catch (_) {
      return false;
    }
  }

  Future<void> _setGoHomeActive(bool nextVal) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('go_home_mode_active', nextVal);
    if (mounted) {
      setState(() => _goHomeModeActive = nextVal);
    }
  }

  Widget _buildSmartMobilityToolsBar(RidovexaCloudService cloud) {
    final showHome = cloud.goHomeEnabled;
    if (!showHome) return const SizedBox.shrink();

    final homeActive = showHome && cloud.canUseAutoAccept && _goHomeModeActive;
    final hasHome = _homeAreaName.isNotEmpty || _homeExpandedAreas.isNotEmpty;
    final radStr = _homeRadiusKm % 1 == 0
        ? '${_homeRadiusKm.toInt()}km'
        : '${_homeRadiusKm.toStringAsFixed(1)}km';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHome)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: homeActive ? const Color(0xFFECFDF5) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: homeActive
                    ? const Color(0xFF10B981)
                    : const Color(0xFFE7E5DF),
                width: homeActive ? 1.4 : 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: homeActive
                            ? const Color(0xFF059669)
                            : const Color(0xFFEF4444),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.home_rounded,
                        size: 20,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            homeActive
                                ? 'Go-Home Mode Active'
                                : 'Go-Home Mode',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: homeActive
                                  ? const Color(0xFF065F46)
                                  : navyDark,
                            ),
                          ),
                          Text(
                            hasHome
                                ? 'Home: ${_homeAreaName.isNotEmpty ? _homeAreaName : _homeExpandedAreas.first} (${_homeExpandedAreas.length} areas • $radStr)'
                                : 'Tap Set Home to pick your home area & radius',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.6,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF4B5563),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => _showPorterAreaPickerDialog(
                        platform: _allPlatforms.first,
                        title: 'Set Home Area & Radius',
                        controller: null,
                        onChanged: (_) {},
                        isHomeMode: true,
                      ),
                      child: Text(
                        hasHome ? 'Edit' : 'Set Home',
                        style: const TextStyle(
                          fontSize: 11.2,
                          fontWeight: FontWeight.w900,
                          color: orangeAccent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    _CustomPillSwitch(
                      value: homeActive,
                      onChanged: (val) => _handleGuardedSwitch(val, () async {
                        if (val && !hasHome) {
                          await _showPorterAreaPickerDialog(
                            platform: _allPlatforms.first,
                            title: 'Set Home Area & Radius',
                            controller: null,
                            onChanged: (_) {},
                            isHomeMode: true,
                          );
                          return;
                        }
                        await _setGoHomeActive(val);
                      }),
                    ),
                  ],
                ),
                if (homeActive) ...[
                  const SizedBox(height: 5),
                  Text(
                    'Only orders dropping within $radStr of your Home area will be accepted (all apps).',
                    style: const TextStyle(
                      fontSize: 10.2,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF047857),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Future<Map<String, dynamic>> _detectGpsPinWithLabel() async {
    final cloud = RidovexaCloudService.instance;
    final gps = await cloud.getCurrentGpsLocation();
    if (gps['ok'] != true) {
      return gps;
    }
    final lat = num.tryParse('${gps['lat']}')?.toDouble();
    final lng = num.tryParse('${gps['lng']}')?.toDouble();
    if (lat == null || lng == null) {
      return {'ok': false, 'error': 'invalid_coords'};
    }
    final rev = await cloud.reverseGeocode(lat, lng);
    final name = (rev?['name'] ?? '').toString().trim();
    return {
      'ok': true,
      'lat': lat,
      'lng': lng,
      'name': name.isNotEmpty ? name : 'Current GPS',
      'displayName': (rev?['displayName'] ?? '').toString().trim(),
    };
  }

  Future<void> _showDemandHotspotsSheet() async {
    final cloud = RidovexaCloudService.instance;
    final searchCtrl = TextEditingController();
    Timer? debounce;
    bool loading = true;
    bool detectingGps = false;
    bool searching = false;
    String? errMsg;
    String? gpsIssueCode;
    List<Map<String, dynamic>> hotspots = [];
    List<Map<String, dynamic>> suggestions = [];
    String activeCenterLabel = _homeAreaName.isNotEmpty
        ? _homeAreaName
        : (_selectedCity.isNotEmpty ? _selectedCity : 'Bengaluru');
    bool usingLiveGps = false;
    double? activeLat = _homeAreaLat;
    double? activeLng = _homeAreaLng;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sCtx) {
        bool didInit = false;
        return StatefulBuilder(
          builder: (ctx, setS) {
            Future<void> loadHotspots({
              double? lat,
              double? lng,
              String? label,
              bool isGps = false,
            }) async {
              setS(() {
                loading = true;
                errMsg = null;
                suggestions = [];
                usingLiveGps = isGps;
                if (label != null && label.isNotEmpty) {
                  activeCenterLabel = label;
                }
              });
              final res = await cloud.fetchDemandHotspots(
                lat: lat,
                lng: lng,
                label: isGps ? '' : label,
                radiusKm: 8,
              );
              if (!sCtx.mounted) return;
              if (res['ok'] == true && res['hotspots'] is List) {
                final list = (res['hotspots'] as List)
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList();
                final resolvedCenter = (res['center'] is Map)
                    ? (res['center']['label'] ?? '').toString().trim()
                    : '';
                setS(() {
                  loading = false;
                  hotspots = list;
                  if (resolvedCenter.isNotEmpty && isGps) {
                    activeCenterLabel = resolvedCenter;
                  }
                });
              } else {
                setS(() {
                  loading = false;
                  errMsg = (res['error'] ?? 'Could not load demand hotspots')
                      .toString();
                });
              }
            }

            Future<void> detectCurrentGps({
              bool fallbackToDefault = false,
            }) async {
              setS(() {
                detectingGps = true;
                loading = true;
                gpsIssueCode = null;
                errMsg = null;
              });
              final gps = await _detectGpsPinWithLabel();
              if (!sCtx.mounted) return;
              if (gps['ok'] == true) {
                activeLat = (gps['lat'] as num).toDouble();
                activeLng = (gps['lng'] as num).toDouble();
                final lbl = (gps['name'] ?? 'Current GPS').toString();
                setS(() {
                  detectingGps = false;
                  gpsIssueCode = null;
                });
                await loadHotspots(
                  lat: activeLat,
                  lng: activeLng,
                  label: lbl,
                  isGps: true,
                );
              } else {
                final code = (gps['error'] ?? 'unavailable').toString();
                setS(() {
                  detectingGps = false;
                  gpsIssueCode = code;
                });
                if (fallbackToDefault || hotspots.isEmpty) {
                  await loadHotspots(
                    lat: activeLat,
                    lng: activeLng,
                    label: activeCenterLabel,
                    isGps: false,
                  );
                } else {
                  setS(() => loading = false);
                }
              }
            }

            if (!didInit) {
              didInit = true;
              Future.microtask(() => detectCurrentGps(fallbackToDefault: true));
            }

            final mq = MediaQuery.of(ctx);
            return Container(
              constraints: BoxConstraints(maxHeight: mq.size.height * 0.90),
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                14 + math.max(mq.viewInsets.bottom, mq.padding.bottom),
              ),
              decoration: const BoxDecoration(
                color: bgCream,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD1D5DB),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        Icons.local_fire_department_rounded,
                        color: orangeAccent,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Demand Hotspots Near You',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w900,
                                color: navyDark,
                              ),
                            ),
                            Text(
                              usingLiveGps
                                  ? '📍 Live GPS: $activeCenterLabel • Nearby IT Parks, Malls & Metro'
                                  : 'Center: $activeCenterLabel • High-demand IT Parks, Malls & Metro',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.6,
                                fontWeight: FontWeight.w700,
                                color: usingLiveGps
                                    ? const Color(0xFF047857)
                                    : const Color(0xFF4B5563),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: searchCtrl,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: Colors.white,
                            isDense: true,
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              color: orangeAccent,
                              size: 20,
                            ),
                            suffixIcon: searching
                                ? const Padding(
                                    padding: EdgeInsets.all(10),
                                    child: SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                : (searchCtrl.text.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(
                                            Icons.clear_rounded,
                                            size: 18,
                                          ),
                                          onPressed: () {
                                            searchCtrl.clear();
                                            setS(() => suggestions = []);
                                          },
                                        )
                                      : null),
                            hintText: 'Enter your current area (e.g. Hoodi)',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onChanged: (val) {
                            debounce?.cancel();
                            final q = val.trim();
                            if (q.length < 2) {
                              setS(() => suggestions = []);
                              return;
                            }
                            setS(() => searching = true);
                            debounce = Timer(
                              const Duration(milliseconds: 350),
                              () async {
                                final res = await cloud.suggestLocations(q);
                                if (sCtx.mounted) {
                                  setS(() {
                                    searching = false;
                                    suggestions = res;
                                  });
                                }
                              },
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 7),
                      SizedBox(
                        height: 44,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: usingLiveGps
                                ? const Color(0xFF047857)
                                : orangeAccent,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: detectingGps
                              ? null
                              : () => detectCurrentGps(),
                          icon: detectingGps
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.my_location_rounded, size: 16),
                          label: Text(
                            detectingGps ? 'GPS...' : 'My GPS',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (gpsIssueCode != null && !usingLiveGps) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF7ED),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: orangeAccent.withOpacity(0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.gps_off_rounded,
                            size: 16,
                            color: orangeAccent,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              gpsIssueCode == 'location_disabled'
                                  ? 'Phone GPS is turned off. Turn it on or search your area above.'
                                  : 'Allow location permission or type your current area above.',
                              style: const TextStyle(
                                fontSize: 10.6,
                                fontWeight: FontWeight.w700,
                                color: navyDark,
                              ),
                            ),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () async {
                              if (gpsIssueCode == 'location_disabled') {
                                await cloud.openLocationSettings();
                              } else {
                                await detectCurrentGps();
                              }
                            },
                            child: Text(
                              gpsIssueCode == 'location_disabled'
                                  ? 'Turn On GPS'
                                  : 'Retry GPS',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: orangeAccent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (suggestions.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 150),
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        elevation: 2,
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: suggestions.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, idx) {
                            final s = suggestions[idx];
                            return ListTile(
                              dense: true,
                              leading: const Icon(
                                Icons.place_rounded,
                                color: orangeAccent,
                                size: 18,
                              ),
                              title: Text(
                                (s['name'] ?? '').toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                ),
                              ),
                              subtitle: Text(
                                (s['displayName'] ?? '').toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 10.5),
                              ),
                              onTap: () {
                                activeLat = num.tryParse('${s['lat']}')
                                    ?.toDouble();
                                activeLng = num.tryParse('${s['lng']}')
                                    ?.toDouble();
                                searchCtrl.clear();
                                loadHotspots(
                                  lat: activeLat,
                                  lng: activeLng,
                                  label: (s['name'] ?? '').toString(),
                                  isGps: false,
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (loading)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Column(
                        children: [
                          const CircularProgressIndicator(color: orangeAccent),
                          const SizedBox(height: 8),
                          Text(
                            detectingGps
                                ? 'Detecting your current GPS location...'
                                : 'Loading nearby hotspots...',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF4B5563),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if ((errMsg ?? '').isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        errMsg!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  else if (hotspots.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'No hotspots found for this area.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: hotspots.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 7),
                        itemBuilder: (_, idx) {
                          final h = hotspots[idx];
                          final dist = num.tryParse('${h['distanceKm']}');
                          final mapsUrl = (h['mapsUrl'] ?? '').toString();
                          final rawBadge = (h['badge'] ?? '📍').toString();
                          final iconGlyph = rawBadge.split(' ').first;
                          final catTag = (h['categoryTag'] ?? '').toString();
                          return Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFFE7E5DF),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '$iconGlyph ${h['name'] ?? ''}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w900,
                                          color: navyDark,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${catTag.isNotEmpty ? '$catTag • ' : ''}${h['demandTag'] ?? 'Order Hub'}${dist != null ? ' • ${dist.toStringAsFixed(1)} km' : ''}${(h['postcode'] ?? '').toString().isNotEmpty ? ' • ${h['postcode']}' : ''}',
                                        style: const TextStyle(
                                          fontSize: 10.6,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF4B5563),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: navyDark,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onPressed: mapsUrl.isEmpty
                                      ? null
                                      : () => cloud.openExternalUrl(mapsUrl),
                                  icon: const Icon(
                                    Icons.directions_rounded,
                                    size: 16,
                                    color: orangeAccent,
                                  ),
                                  label: const Text(
                                    'Go',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
    debounce?.cancel();
    searchCtrl.dispose();
  }

  Widget _buildQuickLaunchAppsCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE7E5DF)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.025),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.rocket_launch_rounded,
                color: orangeAccent,
                size: 14,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  AppLang.tr(_lang, 'quick_open_apps'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.8,
                    fontWeight: FontWeight.w800,
                    color: navyDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Builder(
            builder: (context) {
              final quickApps = _globallyEnabledPlatforms;
              return Row(
                children: List.generate(quickApps.length, (idx) {
                  final p = quickApps[idx];
                  final installed = _installedApps[p.keyName] ?? false;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: idx < quickApps.length - 1 ? 6 : 0,
                      ),
                      child: GestureDetector(
                        onTap: () => _launchDriverApp(p),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 36),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: bgCream,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: installed
                                  ? greenActive.withOpacity(0.45)
                                  : const Color(0xFFE2DFD7),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _buildPlatformGlyph(
                                p,
                                isSelected: false,
                                size: 13.5,
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    AppLang.platformName(_lang, p.keyName),
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: navyDark,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                Icons.open_in_new_rounded,
                                size: 10.5,
                                color: installed ? greenActive : orangeAccent,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPlatformTabsRow(List<PlatformConfig> visible, int safeIdx) {
    return Row(
      children: List.generate(visible.length, (index) {
        final p = visible[index];
        final isSelected = safeIdx == index;

        return Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _selectedPlatformIdx = index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              margin: EdgeInsets.only(
                right: index < visible.length - 1 ? 7 : 0,
              ),
              height: 58,
              decoration: BoxDecoration(
                color: isSelected ? navyDark : Colors.white,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: isSelected ? navyDark : const Color(0xFFE7E5DF),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.03),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: Stack(
                  children: [
                    if (RidovexaCloudService.instance.canUseAutoAccept &&
                        p.enabled)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          width: 6.5,
                          height: 6.5,
                          decoration: const BoxDecoration(
                            color: Color(0xFF00E676),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    Center(
                      heightFactor: 1.0,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _buildPlatformGlyph(
                              p,
                              isSelected: isSelected,
                              size: 20,
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                AppLang.platformName(_lang, p.keyName),
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: isSelected ? Colors.white : navyDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (isSelected)
                      Positioned(
                        bottom: 0,
                        left: 12,
                        right: 12,
                        child: Container(
                          height: 3,
                          decoration: const BoxDecoration(
                            color: orangeAccent,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildPlatformGlyph(
    PlatformConfig p, {
    required bool isSelected,
    double size = 20,
  }) {
    if (p.keyName == 'uber') {
      return Text(
        'U',
        style: TextStyle(
          fontSize: size,
          height: 1.0,
          fontWeight: FontWeight.w900,
          color: isSelected ? Colors.white : const Color(0xFF111827),
        ),
      );
    }
    return Icon(
      p.icon,
      size: size,
      color: isSelected ? Colors.white : p.iconColor,
    );
  }

  Widget _buildStatsStripCard(PlatformConfig p) {
    final kmUnit = AppLang.tr(_lang, 'km');

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE7E5DF)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.025),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildStatItem(
              icon: Icons.assignment_turned_in_rounded,
              iconColor: const Color(0xFF3B82F6),
              label: AppLang.tr(_lang, 'today_orders'),
              value: '$_totalAccepted',
            ),
          ),
          _verticalThinDivider(),
          Expanded(
            child: _buildStatItem(
              icon: Icons.monetization_on_rounded,
              iconColor: orangeAccent,
              label: AppLang.tr(_lang, 'min_fare'),
              value: '₹${p.minFare.isEmpty ? "50" : p.minFare}',
            ),
          ),
          _verticalThinDivider(),
          Expanded(
            child: _buildStatItem(
              icon: Icons.location_on_rounded,
              iconColor: const Color(0xFF3B82F6),
              label: AppLang.tr(_lang, 'pickup_range'),
              value: '${p.maxPickupKm.toStringAsFixed(1)} $kmUnit',
            ),
          ),
          _verticalThinDivider(),
          Expanded(
            child: _buildStatItem(
              icon: Icons.route_rounded,
              iconColor: orangeAccent,
              label: AppLang.tr(_lang, 'drop_range'),
              value: '${p.maxDropKm.toStringAsFixed(1)} $kmUnit',
            ),
          ),
        ],
      ),
    );
  }

  Widget _verticalThinDivider() {
    return Container(height: 28, width: 1, color: const Color(0xFFECEAE4));
  }

  Widget _buildStatItem({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, color: iconColor, size: 17),
        const SizedBox(width: 4),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 9.2,
                  height: 1.12,
                  color: Color(0xFF6B7280),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 1),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 11.8,
                    fontWeight: FontWeight.w800,
                    color: navyDark,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMainPlatformControlCard(PlatformConfig p) {
    final isVehicleSupported = _currentVehicleInfo.supportedApps.contains(
      p.keyName,
    );
    final localizedPlat = AppLang.platformName(_lang, p.keyName);
    final localizedVeh = AppLang.vehicleShort(_lang, _selectedVehicleId);
    final modeText = p.keyName == 'porter'
        ? AppLang.tr(_lang, 'swipe_mode')
        : AppLang.tr(_lang, 'tap_mode');
    final kmUnit = AppLang.tr(_lang, 'km');
    final localizedSubs = AppLang.subOptions(
      _lang,
      p.keyName,
      _selectedVehicleId,
    );

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE7E5DF)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.035),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: navyDark,
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: p.keyName == 'uber'
                          ? const Text(
                              'U',
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w900,
                                color: navyDark,
                              ),
                            )
                          : Icon(
                              _currentVehicleInfo.icon,
                              color: navyDark,
                              size: 22,
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppLang.autoAcceptTitle(_lang, localizedPlat),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(p.modeIcon, size: 12.5, color: navyDark),
                                  const SizedBox(width: 4),
                                  Text(
                                    modeText,
                                    style: const TextStyle(
                                      color: navyDark,
                                      fontSize: 10.2,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            GestureDetector(
                              onTap: () =>
                                  _showOnboardingSetupPopup(isFirstTime: false),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: orangeAccent,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text(
                                  '$localizedVeh ▾',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.2,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: () => _launchDriverApp(p),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: greenActive,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.open_in_new_rounded,
                                      size: 11.5,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      AppLang.tr(_lang, 'open_btn'),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.2,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _CustomPillSwitch(
                    value:
                        RidovexaCloudService.instance.canUseAutoAccept &&
                        RidovexaCloudService.instance.isPlatformGloballyEnabled(
                          p.keyName,
                        ) &&
                        p.enabled,
                    onChanged: (val) => _handlePlatformToggle(p, val),
                  ),
                ],
              ),
            ),

            if (!isVehicleSupported)
              GestureDetector(
                onTap: () => _showOnboardingSetupPopup(isFirstTime: false),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  color: const Color(0xFFFFF3E0),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        color: Color(0xFFE65100),
                        size: 17,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          AppLang.notSupportedMsg(
                            _lang,
                            localizedVeh,
                            localizedPlat,
                          ),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFE65100),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            if (!RidovexaCloudService.instance.isPlatformGloballyEnabled(
              p.keyName,
            ))
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                color: const Color(0xFFFFEBEE),
                child: Row(
                  children: [
                    const Icon(
                      Icons.pause_circle_filled_rounded,
                      color: Color(0xFFC62828),
                      size: 17,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$localizedPlat auto-accept is temporarily paused by RIDOVEXA admin.',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFC62828),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            if (p.enabled &&
                p.subFilters.isNotEmpty &&
                p.subFilters.any((s) => !s.enabled))
              Builder(
                builder: (context) {
                  final offNames = <String>[];
                  for (
                    int i = 0;
                    i < p.subFilters.length && i < localizedSubs.length;
                    i++
                  ) {
                    if (!p.subFilters[i].enabled) {
                      offNames.add(localizedSubs[i]['t'] ?? '');
                    }
                  }
                  final label = offNames.where((e) => e.isNotEmpty).join(', ');
                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    color: const Color(0xFFFEF3C7),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: Color(0xFFB45309),
                          size: 17,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$label is OFF — those $localizedPlat orders will be skipped.',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF92400E),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        TextButton(
                          style: TextButton.styleFrom(
                            backgroundColor: const Color(0xFFB45309),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () {
                            setState(() {
                              for (final sf in p.subFilters) {
                                sf.enabled = true;
                              }
                            });
                            _savePlatform(p);
                          },
                          child: const Text(
                            'Turn ON',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),

            // 1. Minimum Fare Filter (₹) — Auto-collapses after setting amount; tap row to edit
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
              child: Column(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: (!RidovexaCloudService.instance.canUseAutoAccept ||
                            !p.minFareEnabled)
                        ? null
                        : () {
                            setState(() {
                              if (_expandedFarePlatforms.contains(p.keyName)) {
                                _expandedFarePlatforms.remove(p.keyName);
                              } else {
                                _expandedFarePlatforms.add(p.keyName);
                              }
                            });
                          },
                    child: Row(
                      children: [
                        _FilterSquareBadge(
                          bgColor: const Color(0xFFFDECD8),
                          child: const Text(
                            '₹',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: navyDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppLang.tr(_lang, 'min_fare_title'),
                                style: const TextStyle(
                                  fontSize: 13.2,
                                  fontWeight: FontWeight.w800,
                                  color: navyDark,
                                ),
                              ),
                              Text(
                                (p.pickupLocEnabled || p.dropLocEnabled)
                                    ? AppLang.tr(_lang, 'min_fare_auto_off')
                                    : AppLang.minFareSub(
                                        _lang,
                                        p.minFare.isEmpty ? '50' : p.minFare,
                                      ),
                                style: const TextStyle(
                                  fontSize: 10.6,
                                  color: Color(0xFF4B5563),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (RidovexaCloudService.instance.canUseAutoAccept &&
                            p.minFareEnabled &&
                            !_expandedFarePlatforms.contains(p.keyName)) ...[
                          Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF7ED),
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(
                                color: orangeAccent.withOpacity(0.45),
                              ),
                            ),
                            child: Text(
                              '₹${p.minFare.isEmpty ? '50' : p.minFare} ▾',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: orangeAccent,
                              ),
                            ),
                          ),
                        ],
                        _CustomPillSwitch(
                          value:
                              RidovexaCloudService.instance.canUseAutoAccept &&
                              p.minFareEnabled,
                          onChanged: (val) => _handleGuardedSwitch(val, () {
                            setState(() {
                              p.minFareEnabled = val;
                              if (val) {
                                p.pickupLocEnabled = false;
                                p.dropLocEnabled = false;
                                _expandedFarePlatforms.add(p.keyName);
                              } else {
                                _expandedFarePlatforms.remove(p.keyName);
                              }
                            });
                            _savePlatform(p);
                          }),
                        ),
                      ],
                    ),
                  ),
                  if (RidovexaCloudService.instance.canUseAutoAccept &&
                      p.minFareEnabled &&
                      _expandedFarePlatforms.contains(p.keyName)) ...[
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        SizedBox(
                          width: 82,
                          height: 32,
                          child: TextField(
                            controller: _fareControllers[p.keyName],
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.done,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: navyDark,
                              fontSize: 13,
                            ),
                            decoration: InputDecoration(
                              prefixText: '₹ ',
                              prefixStyle: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: orangeAccent,
                                fontSize: 13,
                              ),
                              filled: true,
                              fillColor: bgCream,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 0,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(
                                  color: Color(0xFFE2DFD7),
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(
                                  color: Color(0xFFE2DFD7),
                                ),
                              ),
                            ),
                            onChanged: (val) {
                              p.minFare = val;
                              _savePlatform(p);
                              setState(() {});
                            },
                            onSubmitted: (_) {
                              FocusScope.of(context).unfocus();
                              setState(() {
                                _expandedFarePlatforms.remove(p.keyName);
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: ['50', '100', '150', '200', '300'].map((amt) {
                                final active = p.minFare == amt;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 5),
                                  child: GestureDetector(
                                    onTap: () {
                                      FocusScope.of(context).unfocus();
                                      setState(() {
                                        p.minFare = amt;
                                        _fareControllers[p.keyName]?.text = amt;
                                        _expandedFarePlatforms.remove(p.keyName);
                                      });
                                      _savePlatform(p);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: active ? orangeAccent : bgCream,
                                        borderRadius: BorderRadius.circular(7),
                                        border: Border.all(
                                          color: active
                                              ? orangeAccent
                                              : const Color(0xFFE2DFD7),
                                        ),
                                      ),
                                      child: Text(
                                        '₹$amt',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: active
                                              ? Colors.white
                                              : navyDark,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        GestureDetector(
                          onTap: () {
                            FocusScope.of(context).unfocus();
                            setState(() {
                              _expandedFarePlatforms.remove(p.keyName);
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5.5,
                            ),
                            decoration: BoxDecoration(
                              color: navyDark,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: const Text(
                              'OK',
                              style: TextStyle(
                                fontSize: 10.8,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const Divider(height: 1, color: Color(0xFFECEAE4)),

            // 2. Pickup Range
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
              child: Column(
                children: [
                  Row(
                    children: [
                      _FilterSquareBadge(
                        bgColor: const Color(0xFFE3F0FF),
                        child: const Icon(
                          Icons.my_location_rounded,
                          color: navyDark,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppLang.pickupTitle(
                                _lang,
                                p.maxPickupKm.toStringAsFixed(1),
                              ),
                              style: const TextStyle(
                                fontSize: 13.2,
                                fontWeight: FontWeight.w800,
                                color: navyDark,
                              ),
                            ),
                            Text(
                              AppLang.pickupSub(
                                _lang,
                                p.maxPickupKm.toStringAsFixed(1),
                              ),
                              style: const TextStyle(
                                fontSize: 10.6,
                                color: Color(0xFF4B5563),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _CustomPillSwitch(
                        value:
                            RidovexaCloudService.instance.canUseAutoAccept &&
                            p.pickupEnabled,
                        onChanged: (val) => _handleGuardedSwitch(val, () {
                          setState(() => p.pickupEnabled = val);
                          _savePlatform(p);
                        }),
                      ),
                    ],
                  ),
                  if (RidovexaCloudService.instance.canUseAutoAccept &&
                      p.pickupEnabled) ...[
                    const SizedBox(height: 6),
                    _RangeSliderWithBubble(
                      value: p.maxPickupKm,
                      min: 0.5,
                      max: 10.0,
                      step: 0.5,
                      unitLabel: kmUnit,
                      onChanged: (val) {
                        setState(() => p.maxPickupKm = val);
                        _savePlatform(p);
                      },
                    ),
                  ],
                ],
              ),
            ),

            const Divider(height: 1, color: Color(0xFFECEAE4)),

            // 3. Drop Range
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
              child: Column(
                children: [
                  Row(
                    children: [
                      _FilterSquareBadge(
                        bgColor: const Color(0xFFEDE7F6),
                        child: const Icon(
                          Icons.route_rounded,
                          color: Color(0xFF5E35B1),
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppLang.dropTitle(
                                _lang,
                                p.maxDropKm.toStringAsFixed(1),
                              ),
                              style: const TextStyle(
                                fontSize: 13.2,
                                fontWeight: FontWeight.w800,
                                color: navyDark,
                              ),
                            ),
                            Text(
                              AppLang.dropSub(
                                _lang,
                                p.maxDropKm.toStringAsFixed(1),
                              ),
                              style: const TextStyle(
                                fontSize: 10.6,
                                color: Color(0xFF4B5563),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _CustomPillSwitch(
                        value:
                            RidovexaCloudService.instance.canUseAutoAccept &&
                            p.dropRangeEnabled,
                        onChanged: (val) => _handleGuardedSwitch(val, () {
                          setState(() => p.dropRangeEnabled = val);
                          _savePlatform(p);
                        }),
                      ),
                    ],
                  ),
                  if (RidovexaCloudService.instance.canUseAutoAccept &&
                      p.dropRangeEnabled) ...[
                    const SizedBox(height: 6),
                    _RangeSliderWithBubble(
                      value: p.maxDropKm,
                      min: 1.0,
                      max: 40.0,
                      step: 1.0,
                      unitLabel: kmUnit,
                      onChanged: (val) {
                        setState(() => p.maxDropKm = val);
                        _savePlatform(p);
                      },
                    ),
                  ],
                ],
              ),
            ),

            // 4. Vehicle-Specific Sub-Toggles
            for (
              int i = 0;
              i < p.subFilters.length && i < localizedSubs.length;
              i++
            ) ...[
              const Divider(height: 1, color: Color(0xFFECEAE4)),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
                child: Row(
                  children: [
                    _FilterSquareBadge(
                      bgColor: p.subFilters[i].badgeBg,
                      child: Icon(
                        p.subFilters[i].icon,
                        color: p.subFilters[i].iconColor,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            localizedSubs[i]['t']!,
                            style: const TextStyle(
                              fontSize: 13.2,
                              fontWeight: FontWeight.w800,
                              color: navyDark,
                            ),
                          ),
                          Text(
                            localizedSubs[i]['s']!,
                            style: const TextStyle(
                              fontSize: 10.4,
                              color: Color(0xFF4B5563),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _CustomPillSwitch(
                      value:
                          RidovexaCloudService.instance.canUseAutoAccept &&
                          p.subFilters[i].enabled,
                      onChanged: (val) => _handleGuardedSwitch(val, () {
                        setState(() => p.subFilters[i].enabled = val);
                        _savePlatform(p);
                      }),
                    ),
                  ],
                ),
              ),
            ],

            // 5. Location Area Filters (Pickup + Drop: Smart Map + Radius for enabled apps) & Porter Swipe Speed
            if (p.keyName == 'porter' ||
                RidovexaCloudService.instance.isSmartLocationEnabledForPlatform(
                  p.keyName,
                )) ...[
              _buildPorterAreaFilterRow(
                p: p,
                isPickup: true,
                localizedPlat: localizedPlat,
                enabled: p.pickupLocEnabled,
                controller: _pickupLocControllers[p.keyName],
                badgeBg: const Color(0xFFE0F2FE),
                badgeIcon: Icons.trip_origin_rounded,
                iconColor: const Color(0xFF0284C7),
                title: AppLang.tr(_lang, 'pickup_loc_title'),
                subtitle: AppLang.tr(_lang, 'pickup_loc_sub'),
                hint: AppLang.tr(_lang, 'pickup_loc_hint'),
                onToggle: (val) {
                  setState(() {
                    p.pickupLocEnabled = val;
                    if (val) p.minFareEnabled = false;
                  });
                  _savePlatform(p);
                },
                onTextChanged: (val) {
                  setState(() => p.pickupLocations = val);
                  _savePlatform(p);
                },
              ),
              _buildPorterAreaFilterRow(
                p: p,
                isPickup: false,
                localizedPlat: localizedPlat,
                enabled: p.dropLocEnabled,
                controller: _locControllers[p.keyName],
                badgeBg: const Color(0xFFE2F5E9),
                badgeIcon: Icons.pin_drop_rounded,
                iconColor: const Color(0xFF2E7D32),
                title: AppLang.tr(_lang, 'drop_loc_title'),
                subtitle: AppLang.tr(_lang, 'drop_loc_sub'),
                hint: AppLang.tr(_lang, 'drop_loc_hint'),
                onToggle: (val) {
                  setState(() {
                    p.dropLocEnabled = val;
                    if (val) p.minFareEnabled = false;
                  });
                  _savePlatform(p);
                  if (val && mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: navyDark,
                        content: Text(AppLang.dropSnack(_lang, localizedPlat)),
                        duration: const Duration(seconds: 2),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
                onTextChanged: (val) {
                  setState(() => p.dropLocations = val);
                  _savePlatform(p);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  static const Map<String, List<String>> _cityAreasCatalog = {
    'bengaluru': [
      'Krishnarajapuram',
      'Hoodi',
      'Yelahanka',
      'Hebbal',
      'Electronic City',
      'Whitefield',
      'Koramangala',
      'Indiranagar',
      'Marathahalli',
      'HSR Layout',
      'BTM Layout',
      'Jayanagar',
      'JP Nagar',
      'Peenya',
      'Yeshwanthpur',
      'Bommasandra',
      'Sarjapur',
      'Banashankari',
      'Rajajinagar',
      'Bellandur',
      'Devanahalli',
      'Hoskote',
      'Kengeri',
      'Mahadevapura',
    ],
    'mumbai': [
      'Andheri',
      'Bandra',
      'Borivali',
      'Bhiwandi',
      'Goregaon',
      'Malad',
      'Kandivali',
      'Powai',
      'Kurla',
      'Ghatkopar',
      'Mulund',
      'Thane',
      'Airoli',
      'Vashi',
      'Turbhe',
      'Panvel',
      'Kalyan',
      'Dadar',
      'Worli',
    ],
    'delhi': [
      'Okhla',
      'Bawana',
      'Narela',
      'Mayapuri',
      'Naraina',
      'Dwarka',
      'Rohini',
      'Janakpuri',
      'Karol Bagh',
      'Noida',
      'Greater Noida',
      'Gurugram',
      'Manesar',
      'Faridabad',
      'Ghaziabad',
    ],
    'hyderabad': [
      'Gachibowli',
      'Madhapur',
      'HITEC City',
      'Kukatpally',
      'Balanagar',
      'Jeedimetla',
      'Uppal',
      'LB Nagar',
      'Secunderabad',
      'Banjara Hills',
      'Miyapur',
      'Patancheru',
      'Shamshabad',
    ],
    'chennai': [
      'Guindy',
      'Ambattur',
      'Sriperumbudur',
      'Oragadam',
      'Anna Nagar',
      'T Nagar',
      'Velachery',
      'Tambaram',
      'Porur',
      'OMR',
      'Perungudi',
      'Poonamallee',
      'Madhavaram',
      'Adyar',
    ],
    'pune': [
      'Chakan',
      'Pimpri',
      'Chinchwad',
      'Bhosari',
      'Hinjewadi',
      'Hadapsar',
      'Kharadi',
      'Wagholi',
      'Wakad',
      'Baner',
      'Kothrud',
      'Viman Nagar',
    ],
  };

  List<String> _areasForCurrentCity() {
    final cityLower = _selectedCity.trim().toLowerCase();
    for (final entry in _cityAreasCatalog.entries) {
      if (cityLower.contains(entry.key)) return entry.value;
    }
    return _cityAreasCatalog['bengaluru']!;
  }

  Future<void> _showPorterAreaPickerDialog({
    required PlatformConfig platform,
    required String title,
    required TextEditingController? controller,
    required ValueChanged<String> onChanged,
    bool isHomeMode = false,
    String? extraTokensPrefKey,
  }) async {
    final cloud = RidovexaCloudService.instance;
    final smartEnabled = isHomeMode
        ? true
        : cloud.isSmartLocationEnabledForPlatform(platform.keyName);
    if (!smartEnabled) {
      await _showOfflineAreaPickerDialog(
        title: title,
        controller: controller,
        onChanged: onChanged,
      );
      return;
    }

    final presetsKm = cloud.locationRadiusPresets;
    final defaultKm = isHomeMode
        ? _homeRadiusKm
        : cloud.locationDefaultRadiusKm;
    double selectedKm = presetsKm.contains(defaultKm)
        ? defaultKm
        : (presetsKm.isNotEmpty ? presetsKm.first : defaultKm);
    final allowDriverRadius = cloud.locationAllowDriverRadius;
    if (!allowDriverRadius) selectedKm = cloud.locationDefaultRadiusKm;

    final existing = isHomeMode
        ? _homeExpandedAreas
        : (controller?.text ?? '')
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();
    final selectedAreas = <String>{...existing};
    final extraTokens = <String>{
      ...(isHomeMode
          ? _homeExtraTokens
          : (_extraTokenCache[extraTokensPrefKey ?? ''] ?? const <String>[])),
    };

    final searchCtrl = TextEditingController();
    Timer? debounce;
    bool searching = false;
    bool expanding = false;
    bool packsLoaded = false;
    String? infoMsg;
    String? errMsg;
    String activeCenterName = isHomeMode ? _homeAreaName : '';
    List<Map<String, dynamic>> suggestions = [];
    Map<String, dynamic>? activePin;
    List<Map<String, dynamic>> nearbyItems = [];
    List<Map<String, dynamic>> cityPacks = [];
    List<String> latestPincodes = [];
    List<String> latestAliases = [];

    String fmtKm(double km) =>
        km % 1 == 0 ? '${km.toInt()} km' : '${km.toStringAsFixed(1)} km';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sCtx) {
        return StatefulBuilder(
          builder: (ctx, setS) {
            if (!packsLoaded) {
              packsLoaded = true;
              if (!isHomeMode && cloud.cityPacksEnabled) {
                Future.microtask(() async {
                  final list = await cloud.fetchCityPresetPacks(
                    platform: platform.keyName,
                  );
                  if (sCtx.mounted && list.isNotEmpty) {
                    setS(() => cityPacks = list);
                  }
                });
              }
            }

            Future<void> runExpand(
              Map<String, dynamic> pin,
              double radiusKm,
            ) async {
              final lat = num.tryParse('${pin['lat']}')?.toDouble();
              final lng = num.tryParse('${pin['lng']}')?.toDouble();
              if (lat == null || lng == null) return;
              final pinTitle = (pin['name'] ?? '').toString().trim();
              setS(() {
                expanding = true;
                errMsg = null;
                activePin = pin;
                if (pinTitle.isNotEmpty) activeCenterName = pinTitle;
                suggestions = [];
              });
              final res = await cloud.expandNearbyLocations(
                lat: lat,
                lng: lng,
                radiusKm: radiusKm,
                name: pinTitle,
                platform: isHomeMode ? 'home' : platform.keyName,
              );
              if (!sCtx.mounted) return;
              if (res['ok'] == true && res['areas'] is List) {
                final list = (res['areas'] as List)
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList();
                final pins = (res['pincodes'] is List)
                    ? (res['pincodes'] as List)
                          .map((e) => e.toString().trim())
                          .where((e) => e.isNotEmpty)
                          .toList()
                    : <String>[];
                final als = (res['aliases'] is List)
                    ? (res['aliases'] as List)
                          .map((e) => e.toString().trim())
                          .where((e) => e.isNotEmpty)
                          .toList()
                    : <String>[];
                final effectiveKm =
                    num.tryParse('${res['radiusKm']}')?.toDouble() ?? radiusKm;
                setS(() {
                  expanding = false;
                  selectedKm = effectiveKm;
                  nearbyItems = list;
                  latestPincodes = pins;
                  latestAliases = als;
                  for (final a in list) {
                    final nm = (a['name'] ?? '').toString().trim();
                    if (nm.isNotEmpty) selectedAreas.add(nm);
                  }
                  if (cloud.pincodeAliasEnabled) {
                    extraTokens.addAll(pins);
                    extraTokens.addAll(als);
                  }
                  final pinNote = (pins.isNotEmpty || als.isNotEmpty)
                      ? ' + ${pins.length} pincodes & ${als.length} aliases synced'
                      : '';
                  infoMsg =
                      '✓ Selected ${list.length} areas within ${fmtKm(effectiveKm)} of $pinTitle$pinNote';
                });
              } else {
                setS(() {
                  expanding = false;
                  if (pinTitle.isNotEmpty) selectedAreas.add(pinTitle);
                  errMsg = (res['error'] ?? 'Could not expand nearby areas')
                      .toString();
                });
              }
            }

            Future<void> runHubPreset(String catKey, String catLabel) async {
              setS(() {
                expanding = true;
                errMsg = null;
                suggestions = [];
              });
              final res = await cloud.fetchOsmHubs(
                category: catKey,
                lat: num.tryParse('${activePin?['lat']}')?.toDouble(),
                lng: num.tryParse('${activePin?['lng']}')?.toDouble(),
                radiusKm: math.max(selectedKm, 10),
                platform: isHomeMode ? 'home' : platform.keyName,
              );
              if (!sCtx.mounted) return;
              if (res['ok'] == true && res['hubs'] is List) {
                final list = (res['hubs'] as List)
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList();
                final pins = <String>[];
                for (final h in list) {
                  final p = (h['postcode'] ?? '').toString().trim();
                  if (p.isNotEmpty) pins.add(p);
                }
                setS(() {
                  expanding = false;
                  nearbyItems = list;
                  for (final h in list) {
                    final nm = (h['name'] ?? '').toString().trim();
                    if (nm.isNotEmpty) selectedAreas.add(nm);
                  }
                  if (cloud.pincodeAliasEnabled) {
                    extraTokens.addAll(pins);
                    latestPincodes = <String>{
                      ...latestPincodes,
                      ...pins,
                    }.toList();
                  }
                  infoMsg =
                      '🏢 Loaded ${list.length} $catLabel (${pins.length} pincodes)';
                });
              } else {
                setS(() {
                  expanding = false;
                  errMsg = (res['error'] ?? 'Could not load $catLabel')
                      .toString();
                });
              }
            }

            final mq = MediaQuery.of(ctx);
            final allChips = <String>{
              ...nearbyItems
                  .map((e) => (e['name'] ?? '').toString().trim())
                  .where((e) => e.isNotEmpty),
              ...selectedAreas,
            }.toList();

            return Container(
              constraints: BoxConstraints(maxHeight: mq.size.height * 0.91),
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                14 + math.max(mq.viewInsets.bottom, mq.padding.bottom),
              ),
              decoration: const BoxDecoration(
                color: bgCream,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD1D5DB),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        isHomeMode
                            ? Icons.home_work_rounded
                            : Icons.travel_explore_rounded,
                        color: orangeAccent,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: navyDark,
                              ),
                            ),
                            Text(
                              'Free OpenStreetMap • Auto-select nearby within ${fmtKm(selectedKm)}${cloud.pincodeAliasEnabled ? ' + Pincodes' : ''}',
                              style: const TextStyle(
                                fontSize: 10.4,
                                color: Color(0xFF6B7280),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!isHomeMode)
                        TextButton(
                          onPressed: () {
                            Navigator.pop(sCtx);
                            _showOfflineAreaPickerDialog(
                              title: title,
                              controller: controller,
                              onChanged: onChanged,
                            );
                          },
                          child: const Text(
                            'Presets',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Radius Control Row
                  if (allowDriverRadius)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          const Text(
                            'Radius:',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: navyDark,
                            ),
                          ),
                          const SizedBox(width: 6),
                          ...presetsKm.map((km) {
                            final isSel = (selectedKm - km).abs() < 0.05;
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  fmtKm(km),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: isSel ? Colors.white : navyDark,
                                  ),
                                ),
                                selected: isSel,
                                selectedColor: orangeAccent,
                                backgroundColor: Colors.white,
                                onSelected: (_) async {
                                  setS(() => selectedKm = km);
                                  if (activePin != null) {
                                    await runExpand(activePin!, km);
                                  }
                                },
                              ),
                            );
                          }),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.lock_clock_rounded,
                            size: 15,
                            color: navyDark,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Admin Fixed Radius: ${fmtKm(selectedKm)} around selected area',
                            style: const TextStyle(
                              fontSize: 11.2,
                              fontWeight: FontWeight.w800,
                              color: navyDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  // Real-Time OSM Search Input
                  TextField(
                    controller: searchCtrl,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.white,
                      isDense: true,
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: orangeAccent,
                        size: 20,
                      ),
                      suffixIcon: searching
                          ? const Padding(
                              padding: EdgeInsets.all(10),
                              child: SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : (searchCtrl.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(
                                      Icons.clear_rounded,
                                      size: 18,
                                    ),
                                    onPressed: () {
                                      searchCtrl.clear();
                                      setS(() => suggestions = []);
                                    },
                                  )
                                : IconButton(
                                    tooltip: 'Use Current GPS Location',
                                    icon: const Icon(
                                      Icons.my_location_rounded,
                                      color: orangeAccent,
                                      size: 19,
                                    ),
                                    onPressed: expanding
                                        ? null
                                        : () async {
                                            setS(() {
                                              expanding = true;
                                              errMsg = null;
                                            });
                                            final gps =
                                                await _detectGpsPinWithLabel();
                                            if (!sCtx.mounted) return;
                                            if (gps['ok'] == true) {
                                              await runExpand(gps, selectedKm);
                                            } else {
                                              final code =
                                                  (gps['error'] ??
                                                          'unavailable')
                                                      .toString();
                                              setS(() {
                                                expanding = false;
                                                errMsg =
                                                    code == 'location_disabled'
                                                    ? 'Phone GPS is turned off. Turn it on or type an area.'
                                                    : 'Unable to detect GPS — type an area to select.';
                                              });
                                            }
                                          },
                                  )),
                      hintText: isHomeMode
                          ? 'Type home area e.g. Yelahanka, Hoodi'
                          : 'Type area e.g. Indiranagar, Hoodi${cloud.driverCity.isNotEmpty ? ' (${cloud.driverCity})' : ''}',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onChanged: (val) {
                      debounce?.cancel();
                      final q = val.trim();
                      if (q.length < 2) {
                        setS(() {
                          suggestions = [];
                          searching = false;
                        });
                        return;
                      }
                      setS(() => searching = true);
                      debounce = Timer(
                        const Duration(milliseconds: 350),
                        () async {
                          final res = await cloud.suggestLocations(
                            q,
                            platform: isHomeMode ? '' : platform.keyName,
                          );
                          if (sCtx.mounted) {
                            setS(() {
                              searching = false;
                              suggestions = res;
                            });
                          }
                        },
                      );
                    },
                  ),
                  // Feature 4: 1-Tap OSM Hub Presets
                  if (!isHomeMode && cloud.hubPresetsEnabled) ...[
                    const SizedBox(height: 7),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final h in const [
                            {'k': 'tech_parks', 'l': '🏢 Tech Parks'},
                            {'k': 'metro', 'l': '🚇 Metro'},
                            {'k': 'railway', 'l': '🚆 Railway'},
                            {'k': 'malls', 'l': '🛍️ Malls'},
                            {'k': 'hospitals', 'l': '🏥 Hospitals'},
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ActionChip(
                                visualDensity: VisualDensity.compact,
                                backgroundColor: Colors.white,
                                side: BorderSide(
                                  color: navyDark.withOpacity(0.18),
                                ),
                                label: Text(
                                  h['l']!,
                                  style: const TextStyle(
                                    fontSize: 10.8,
                                    fontWeight: FontWeight.w800,
                                    color: navyDark,
                                  ),
                                ),
                                onPressed: expanding
                                    ? null
                                    : () => runHubPreset(h['k']!, h['l']!),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  // Feature 8: Admin City Preset Packs
                  if (!isHomeMode &&
                      cloud.cityPacksEnabled &&
                      cityPacks.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: cityPacks.map((pk) {
                          final pkName = (pk['pack_name'] ?? '').toString();
                          final badge = (pk['badge'] ?? '⭐').toString();
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ActionChip(
                              visualDensity: VisualDensity.compact,
                              backgroundColor: const Color(0xFFFFF7ED),
                              side: BorderSide(
                                color: orangeAccent.withOpacity(0.5),
                              ),
                              label: Text(
                                '$badge $pkName',
                                style: const TextStyle(
                                  fontSize: 10.6,
                                  fontWeight: FontWeight.w800,
                                  color: navyDark,
                                ),
                              ),
                              onPressed: () {
                                final pAreas = (pk['areas'] is List)
                                    ? (pk['areas'] as List)
                                          .map((e) => e.toString().trim())
                                          .where((e) => e.isNotEmpty)
                                          .toList()
                                    : <String>[];
                                final pPins = (pk['pincodes'] is List)
                                    ? (pk['pincodes'] as List)
                                          .map((e) => e.toString().trim())
                                          .where((e) => e.isNotEmpty)
                                          .toList()
                                    : <String>[];
                                setS(() {
                                  selectedAreas.addAll(pAreas);
                                  if (cloud.pincodeAliasEnabled) {
                                    extraTokens.addAll(pPins);
                                    latestPincodes = <String>{
                                      ...latestPincodes,
                                      ...pPins,
                                    }.toList();
                                  }
                                  infoMsg =
                                      '⭐ Applied pack "$pkName" (${pAreas.length} areas + ${pPins.length} pincodes)';
                                });
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                  if (suggestions.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 160),
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        elevation: 2,
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: suggestions.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, idx) {
                            final s = suggestions[idx];
                            return ListTile(
                              dense: true,
                              leading: const Icon(
                                Icons.location_on_rounded,
                                color: orangeAccent,
                                size: 20,
                              ),
                              title: Text(
                                (s['name'] ?? '').toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                              subtitle: Text(
                                (s['displayName'] ?? '').toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11),
                              ),
                              trailing: Text(
                                '+ ${fmtKm(selectedKm)}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: greenActive,
                                ),
                              ),
                              onTap: () => runExpand(s, selectedKm),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                  if (expanding) ...[
                    const SizedBox(height: 8),
                    const LinearProgressIndicator(color: orangeAccent),
                    const SizedBox(height: 4),
                    const Text(
                      'Fetching from OpenStreetMap...',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  if ((infoMsg ?? '').isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      infoMsg!,
                      style: const TextStyle(
                        fontSize: 11.2,
                        fontWeight: FontWeight.w800,
                        color: greenActive,
                      ),
                    ),
                  ],
                  if ((errMsg ?? '').isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      errMsg!,
                      style: const TextStyle(
                        fontSize: 11.2,
                        fontWeight: FontWeight.w700,
                        color: Colors.red,
                      ),
                    ),
                  ],
                  if (extraTokens.isNotEmpty && cloud.pincodeAliasEnabled) ...[
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: const Color(0xFF10B981).withOpacity(0.4),
                        ),
                      ),
                      child: Text(
                        '📮 Synced ${extraTokens.length} Pincodes & Aliases: ${extraTokens.take(5).join(', ')}${extraTokens.length > 5 ? '...' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.3,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF065F46),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Selected Areas (${selectedAreas.length})',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          color: navyDark,
                        ),
                      ),
                      Row(
                        children: [
                          if (nearbyItems.isNotEmpty)
                            TextButton(
                              onPressed: () {
                                setS(() {
                                  for (final a in nearbyItems) {
                                    final nm = (a['name'] ?? '')
                                        .toString()
                                        .trim();
                                    if (nm.isNotEmpty) selectedAreas.add(nm);
                                  }
                                });
                              },
                              child: const Text(
                                'Select All',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          TextButton(
                            onPressed: () => setS(() {
                              selectedAreas.clear();
                              extraTokens.clear();
                            }),
                            child: const Text(
                              'Clear',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.red,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Flexible(
                    child: allChips.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 18),
                            child: Center(
                              child: Text(
                                'Search any area above or tap a 1-Tap Hub / City Pack',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF6B7280),
                                ),
                              ),
                            ),
                          )
                        : SingleChildScrollView(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: allChips.map((area) {
                                final isChecked = selectedAreas.contains(area);
                                final meta = nearbyItems.firstWhere(
                                  (m) =>
                                      (m['name'] ?? '')
                                          .toString()
                                          .trim()
                                          .toLowerCase() ==
                                      area.toLowerCase(),
                                  orElse: () => <String, dynamic>{},
                                );
                                final dist = num.tryParse(
                                  '${meta['distanceKm']}',
                                );
                                final label = dist != null && dist > 0
                                    ? '$area (${dist.toStringAsFixed(1)}km)'
                                    : area;
                                return FilterChip(
                                  selected: isChecked,
                                  selectedColor: orangeAccent.withOpacity(0.16),
                                  checkmarkColor: orangeAccent,
                                  backgroundColor: Colors.white,
                                  side: BorderSide(
                                    color: isChecked
                                        ? orangeAccent
                                        : const Color(0xFFD1D5DB),
                                  ),
                                  label: Text(
                                    label,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: isChecked
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: navyDark,
                                    ),
                                  ),
                                  onSelected: (v) => setS(() {
                                    if (v) {
                                      selectedAreas.add(area);
                                    } else {
                                      selectedAreas.remove(area);
                                    }
                                  }),
                                );
                              }).toList(),
                            ),
                          ),
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: navyDark,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () async {
                      final prefs = await SharedPreferences.getInstance();
                      if (isHomeMode) {
                        final areasList = selectedAreas.toList();
                        final tokensList = extraTokens.toList();
                        final homeTitle = activeCenterName.isNotEmpty
                            ? activeCenterName
                            : (areasList.isNotEmpty ? areasList.first : 'Home');
                        final hLat =
                            num.tryParse('${activePin?['lat']}')?.toDouble() ??
                            _homeAreaLat;
                        final hLng =
                            num.tryParse('${activePin?['lng']}')?.toDouble() ??
                            _homeAreaLng;
                        await prefs.setString('home_area_name', homeTitle);
                        if (hLat != null)
                          await prefs.setString(
                            'home_area_lat',
                            hLat.toString(),
                          );
                        if (hLng != null)
                          await prefs.setString(
                            'home_area_lng',
                            hLng.toString(),
                          );
                        await prefs.setString(
                          'home_radius_km',
                          selectedKm.toString(),
                        );
                        await prefs.setString(
                          'home_expanded_areas',
                          areasList.join(','),
                        );
                        await prefs.setString(
                          'home_extra_tokens',
                          tokensList.join(','),
                        );
                        await prefs.setBool(
                          'go_home_mode_active',
                          areasList.isNotEmpty,
                        );
                        if (mounted) {
                          setState(() {
                            _homeAreaName = homeTitle;
                            _homeAreaLat = hLat;
                            _homeAreaLng = hLng;
                            _homeRadiusKm = selectedKm;
                            _homeExpandedAreas = areasList;
                            _homeExtraTokens = tokensList;
                            _goHomeModeActive = areasList.isNotEmpty;
                          });
                        }
                        if (sCtx.mounted) Navigator.pop(sCtx);
                        return;
                      }

                      if (extraTokensPrefKey != null &&
                          extraTokensPrefKey.isNotEmpty) {
                        final tokensList = selectedAreas.isEmpty
                            ? <String>[]
                            : extraTokens.toList();
                        await prefs.setString(
                          extraTokensPrefKey,
                          tokensList.join(','),
                        );
                        _extraTokenCache[extraTokensPrefKey] = tokensList;
                      }
                      final joined = selectedAreas.join(', ');
                      controller?.text = joined;
                      onChanged(joined);
                      if (sCtx.mounted) Navigator.pop(sCtx);
                      if (mounted) setState(() {});
                    },
                    icon: const Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: orangeAccent,
                    ),
                    label: Text(
                      isHomeMode
                          ? 'Save Home & Activate Go-Home (${selectedAreas.length} areas)'
                          : 'Apply ${selectedAreas.length} Areas',
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    debounce?.cancel();
    searchCtrl.dispose();
  }

  Future<void> _showOfflineAreaPickerDialog({
    required String title,
    required TextEditingController? controller,
    required ValueChanged<String> onChanged,
  }) async {
    final presets = _areasForCurrentCity();
    final existing = (controller?.text ?? '')
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final selected = existing.toSet();
    final combined = <String>{...presets, ...existing}.toList();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: navyDark,
            ),
          ),
          content: SizedBox(
            width: double.maxFinite,
            height: 320,
            child: ListView.builder(
              itemCount: combined.length,
              itemBuilder: (_, idx) {
                final area = combined[idx];
                final isChecked = selected.contains(area);
                return CheckboxListTile(
                  dense: true,
                  activeColor: orangeAccent,
                  title: Text(
                    area,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  value: isChecked,
                  onChanged: (v) => setDlgState(() {
                    if (v == true) {
                      selected.add(area);
                    } else {
                      selected.remove(area);
                    }
                  }),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => setDlgState(() => selected.clear()),
              child: const Text('Clear'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: navyDark,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                final joined = selected.join(', ');
                controller?.text = joined;
                onChanged(joined);
                Navigator.pop(ctx);
                setState(() {});
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPorterAreaFilterRow({
    required PlatformConfig p,
    required bool isPickup,
    required String localizedPlat,
    required bool enabled,
    required TextEditingController? controller,
    required Color badgeBg,
    required IconData badgeIcon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String hint,
    required ValueChanged<bool> onToggle,
    required ValueChanged<String> onTextChanged,
  }) {
    final active = RidovexaCloudService.instance.canUseAutoAccept && enabled;
    final extraKey =
        '${p.keyName}_${isPickup ? 'pickup' : 'drop'}_extra_tokens';
    final extraList = _extraTokenCache[extraKey] ?? const <String>[];
    return Column(
      children: [
        const Divider(height: 1, color: Color(0xFFECEAE4)),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 9, 10, 10),
          child: Column(
            children: [
              Row(
                children: [
                  _FilterSquareBadge(
                    bgColor: badgeBg,
                    child: Icon(badgeIcon, color: iconColor, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 13.2,
                            fontWeight: FontWeight.w800,
                            color: navyDark,
                          ),
                        ),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            fontSize: 10.4,
                            color: Color(0xFF4B5563),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _CustomPillSwitch(
                    value: active,
                    onChanged: (val) =>
                        _handleGuardedSwitch(val, () => onToggle(val)),
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Color(0xFF6B7280),
                    size: 19,
                  ),
                ],
              ),
              if (active) ...[
                _InlineSmartAreaSelector(
                  key: ValueKey('inline_area_${p.keyName}_$isPickup'),
                  platformKey: p.keyName,
                  isPickup: isPickup,
                  accentColor: iconColor,
                  hintText: hint,
                  selectedRaw: controller?.text ?? '',
                  extraTokensPrefKey: extraKey,
                  extraTokens: extraList,
                  syncController: controller,
                  onOpenMapSheet: () => _showPorterAreaPickerDialog(
                    platform: p,
                    title: title,
                    controller: controller,
                    onChanged: onTextChanged,
                    extraTokensPrefKey: extraKey,
                  ),
                  onAreasChanged: (joined, tokens) {
                    setState(() {
                      _extraTokenCache[extraKey] = tokens;
                    });
                    onTextChanged(joined);
                  },
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _formatOrderTime(dynamic raw) {
    if (raw == null) return '—';
    final dt = raw is int
        ? DateTime.fromMillisecondsSinceEpoch(raw).toLocal()
        : DateTime.tryParse(raw.toString())?.toLocal();
    if (dt == null) return raw.toString();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hr12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final ap = dt.hour >= 12 ? 'PM' : 'AM';
    final min = dt.minute.toString().padLeft(2, '0');
    final sec = dt.second.toString().padLeft(2, '0');
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}, $hr12:$min:$sec $ap';
  }

  List<Map<String, dynamic>> _mergedDriverOrders() {
    final cloud = RidovexaCloudService.instance;
    final out = <Map<String, dynamic>>[];
    final seen = <String>{};

    void addItem(Map<String, dynamic> m) {
      if (!RidovexaCloudService.isAcceptedOrderMap(m)) return;
      final cid = (m['clientEventId'] ?? m['client_event_id'] ?? '')
          .toString()
          .trim();
      final lt = (m['logText'] ?? m['log_text'] ?? '').toString().trim();
      final key = cid.isNotEmpty ? cid : lt;
      if (key.isNotEmpty && !seen.add(key)) return;
      out.add(m);
    }

    for (final o in _localOrders) {
      addItem(o);
    }
    for (final o in cloud.driverOrders) {
      addItem(o);
    }
    return out;
  }

  void _showOrderDetailDialog(Map<String, dynamic> o) {
    final plat = (o['platform'] ?? 'ORDER').toString().toUpperCase();
    final subType = (o['subType'] ?? o['sub_type'] ?? '').toString().trim();
    final fareRaw = o['fare'];
    final fareTxt = fareRaw != null && fareRaw.toString().isNotEmpty
        ? '₹${num.tryParse(fareRaw.toString())?.toStringAsFixed(0) ?? fareRaw}'
        : 'Any';
    final pickAddr = RidovexaCloudService.sanitizeOrderAddress(
      (o['pickupAddress'] ?? o['pickup_address'] ?? '').toString(),
    );
    final dropAddr = RidovexaCloudService.sanitizeOrderAddress(
      (o['dropAddress'] ?? o['drop_address'] ?? '').toString(),
    );
    final pickKm = (o['pickupKm'] ?? o['pickup_km'])?.toString() ?? '';
    final dropKm = (o['dropKm'] ?? o['drop_km'])?.toString() ?? '';
    final timeRaw =
        o['acceptedAt'] ??
        o['accepted_at'] ??
        o['acceptedAtMs'] ??
        o['created_at'];
    final timeStr = _formatOrderTime(timeRaw);
    final logText = (o['logText'] ?? o['log_text'] ?? '').toString().trim();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.receipt_long_rounded, color: orangeAccent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$plat Order Details',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  color: navyDark,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _orderDetailRow('💰 Fare', fareTxt),
              if (subType.isNotEmpty) _orderDetailRow('🛵 Mode', subType),
              _orderDetailRow('🕒 Accepted Time', timeStr),
              _orderDetailRow(
                '📍 Pickup Address',
                pickAddr.isNotEmpty ? pickAddr : 'Not captured',
              ),
              if (pickKm.isNotEmpty)
                _orderDetailRow('📏 Pickup Distance', '$pickKm km'),
              _orderDetailRow(
                '🏁 Drop Address',
                dropAddr.isNotEmpty ? dropAddr : 'Not captured',
              ),
              if (dropKm.isNotEmpty)
                _orderDetailRow('📏 Drop Distance', '$dropKm km'),
              if (logText.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: bgCream,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    logText,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF4B5563),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: navyDark,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _orderDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: Color(0xFF6B7280),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: navyDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrdersTab() {
    final structuredOrders = _mergedDriverOrders();
    final acceptedLogs = _logs.where((e) => e.contains('ACCEPTED')).toList();
    final totalShown = _totalAccepted > structuredOrders.length
        ? _totalAccepted
        : structuredOrders.length;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: navyDark,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: orangeAccent,
                size: 34,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLang.tr(_lang, 'total_accepted'),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12.2,
                      ),
                    ),
                    Text(
                      '$totalShown ${AppLang.tr(_lang, 'orders_unit')}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Sync Orders',
                onPressed: () async {
                  await _refreshLiveStats();
                  await RidovexaCloudService.instance.fetchMyOrders();
                },
                icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
              ),
              if (_totalAccepted > 0)
                TextButton(
                  onPressed: _resetOrderCount,
                  child: Text(
                    AppLang.tr(_lang, 'reset_btn'),
                    style: const TextStyle(color: orangeAccent),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (structuredOrders.isEmpty && acceptedLogs.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                const Icon(Icons.inbox_rounded, size: 40, color: Colors.grey),
                const SizedBox(height: 8),
                Text(
                  AppLang.tr(_lang, 'no_orders'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: navyDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          )
        else if (structuredOrders.isNotEmpty)
          ...structuredOrders.map((o) {
            final plat = (o['platform'] ?? 'ORDER').toString().toUpperCase();
            final subType = (o['subType'] ?? o['sub_type'] ?? '')
                .toString()
                .trim();
            final fareRaw = o['fare'];
            final fareTxt = fareRaw != null && fareRaw.toString().isNotEmpty
                ? '₹${num.tryParse(fareRaw.toString())?.toStringAsFixed(0) ?? fareRaw}'
                : 'Any';
            final pickAddr = RidovexaCloudService.sanitizeOrderAddress(
              (o['pickupAddress'] ?? o['pickup_address'] ?? '').toString(),
            );
            final dropAddr = RidovexaCloudService.sanitizeOrderAddress(
              (o['dropAddress'] ?? o['drop_address'] ?? '').toString(),
            );
            final pickKm = (o['pickupKm'] ?? o['pickup_km'])?.toString() ?? '';
            final dropKm = (o['dropKm'] ?? o['drop_km'])?.toString() ?? '';
            final timeStr = _formatOrderTime(
              o['acceptedAt'] ??
                  o['accepted_at'] ??
                  o['acceptedAtMs'] ??
                  o['created_at'],
            );

            return GestureDetector(
              onTap: () => _showOrderDetailDialog(o),
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE7E5DF)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: navyDark,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            plat,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        if (subType.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Text(
                            subType,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF4B5563),
                            ),
                          ),
                        ],
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8F5E9),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            fareTxt,
                            style: const TextStyle(
                              color: greenActive,
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '🕒 $timeStr',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF6B7280),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '📍 Pickup: ${pickAddr.isNotEmpty ? pickAddr : "Detected at accept"}${pickKm.isNotEmpty ? " ($pickKm km)" : ""}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: navyDark,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '🏁 Drop: ${dropAddr.isNotEmpty ? dropAddr : ((o['logText'] ?? o['log_text'] ?? 'Not specified').toString())}${dropKm.isNotEmpty ? " ($dropKm km)" : ""}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF374151),
                      ),
                    ),
                  ],
                ),
              ),
            );
          })
        else
          ...acceptedLogs.map(
            (item) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE7E5DF)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_rounded,
                    color: greenActive,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: navyDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDebugWindowToggleTile({VoidCallback? onToggled}) {
    return ListTile(
      dense: true,
      leading: Icon(
        Icons.bug_report_rounded,
        color: _debugWindowEnabled ? greenActive : const Color(0xFF7C3AED),
      ),
      title: const Text(
        'Live Debug Window',
        style: TextStyle(
          fontSize: 12.6,
          fontWeight: FontWeight.w800,
          color: navyDark,
        ),
      ),
      subtitle: Text(
        _debugWindowEnabled
            ? 'Floating debug log active over Porter / Rapido / Ola / Uber'
            : 'Turn ON to see real-time scan, OCR & skip reasons on screen',
        style: const TextStyle(fontSize: 10.8),
      ),
      trailing: _CustomPillSwitch(
        value: _debugWindowEnabled,
        onChanged: (val) async {
          await _toggleDebugWindow(val);
          onToggled?.call();
        },
      ),
    );
  }

  Widget _buildLogsTab() {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _debugWindowEnabled
                    ? greenActive.withOpacity(0.45)
                    : const Color(0xFFE7E5DF),
              ),
            ),
            child: _buildDebugWindowToggleTile(),
          ),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE7E5DF)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.bar_chart_rounded, color: orangeAccent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          AppLang.tr(_lang, 'live_logs_title'),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: navyDark,
                          ),
                        ),
                      ),
                      if (_logs.isNotEmpty)
                        TextButton(
                          onPressed: _clearLogs,
                          child: Text(
                            AppLang.tr(_lang, 'clear_btn'),
                            style: const TextStyle(color: Colors.red),
                          ),
                        ),
                    ],
                  ),
                  const Divider(),
                  Expanded(
                    child: _logs.isEmpty
                        ? Center(
                            child: Text(
                              AppLang.tr(_lang, 'no_logs'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.grey),
                            ),
                          )
                        : ListView.builder(
                            itemCount: _logs.length,
                            itemBuilder: (_, idx) {
                              final entry = _logs[idx];
                              final accepted = entry.contains('ACCEPTED');
                              return Container(
                                margin: const EdgeInsets.only(bottom: 7),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: accepted
                                      ? const Color(0xFFE8F5E9)
                                      : const Color(0xFFF6F5F0),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  entry,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: accepted
                                        ? const Color(0xFF1B5E20)
                                        : navyDark,
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInlinePlansQuickStrip(RidovexaCloudService cloud) {
    final plans = cloud.subscriptionPlans;
    if (plans.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: plans.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, idx) {
          final p = plans[idx];
          final name = (p['name'] ?? p['code'] ?? 'Plan').toString();
          final badge = (p['badge'] ?? '').toString();
          final priceNum =
              num.tryParse((p['price_inr'] ?? '0').toString()) ?? 0;
          final priceLabel = priceNum % 1 == 0
              ? priceNum.toInt().toString()
              : priceNum.toStringAsFixed(0);
          final days =
              int.tryParse((p['duration_days'] ?? '30').toString()) ?? 30;
          final isVip = (p['grant_plan'] ?? '') == 'vip';
          return GestureDetector(
            onTap: _showSubscriptionPlansSheet,
            child: Container(
              width: 148,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: isVip ? navyDark : Colors.white,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: isVip ? orangeAccent : const Color(0xFFE5E7EB),
                  width: isVip ? 1.4 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: isVip ? Colors.white : navyDark,
                          ),
                        ),
                      ),
                      if (badge.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: orangeAccent.withOpacity(0.18),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            badge.toUpperCase(),
                            style: const TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              color: orangeAccent,
                            ),
                          ),
                        ),
                    ],
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '₹$priceLabel',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: isVip ? orangeAccent : navyDark,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          '/ ${days}d',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: isVip
                                ? Colors.white70
                                : const Color(0xFF6B7280),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Unlimited • Tap to Buy',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: isVip ? const Color(0xFF93C5FD) : greenActive,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildProfileTab() {
    final cloud = RidovexaCloudService.instance;
    final user = cloud.remoteUser;
    final hasPlan = cloud.canUseAutoAccept;
    final isFreeOrExpired =
        !hasPlan || cloud.userPlan == 'free' || cloud.isPlanExpiredLocally;
    final effectivePlan = isFreeOrExpired
        ? 'FREE'
        : cloud.userPlan.toUpperCase();
    final photoStatus = (user?['photo_status'] ?? 'pending')
        .toString()
        .toUpperCase();
    final effectiveCity = cloud.driverCity.isNotEmpty
        ? cloud.driverCity
        : _selectedCity;
    final localizedApps = _visiblePlatforms
        .map((e) => AppLang.platformName(_lang, e.keyName))
        .join(', ');
    final showInlinePlans = !hasPlan || cloud.isNearExpiry;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
      children: [
        // 1. Driver Profile Identity Hero Card
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [navyDark, Color(0xFF1F3B61)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: orangeAccent.withOpacity(0.45),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: navyDark.withOpacity(0.18),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: user == null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const _RidovexaLogoBadge(size: 48),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Welcome to RIDOVEXA',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Sign in with Google to activate plan & auto accept',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: orangeAccent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                      ),
                      onPressed: () async {
                        final res = await cloud.signInWithGoogle();
                        if (!mounted) return;
                        setState(() {});
                        if (res['ok'] != true) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              backgroundColor: navyDark,
                              behavior: SnackBarBehavior.floating,
                              content: Text(
                                (res['error'] ?? 'Google login failed')
                                    .toString(),
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.login_rounded, size: 20),
                      label: const Text(
                        'Sign in with Google',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: photoStatus == 'APPROVED'
                                  ? greenActive
                                  : orangeAccent,
                              width: 2,
                            ),
                          ),
                          child: CircleAvatar(
                            radius: 28,
                            backgroundColor: Colors.white12,
                            backgroundImage:
                                (user['photo_url'] ?? '').toString().isNotEmpty
                                ? NetworkImage(user['photo_url'].toString())
                                : null,
                            child: (user['photo_url'] ?? '').toString().isEmpty
                                ? const Icon(
                                    Icons.person_rounded,
                                    color: Colors.white,
                                    size: 28,
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      (user['display_name'] ?? 'Driver')
                                          .toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: photoStatus == 'APPROVED'
                                          ? greenActive.withOpacity(0.22)
                                          : orangeAccent.withOpacity(0.22),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: photoStatus == 'APPROVED'
                                            ? greenActive
                                            : orangeAccent,
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Text(
                                      photoStatus == 'APPROVED'
                                          ? '✓ Verified'
                                          : photoStatus,
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w900,
                                        color: photoStatus == 'APPROVED'
                                            ? const Color(0xFF86EFAC)
                                            : const Color(0xFFFDBA74),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                (user['email'] ?? '').toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11.5,
                                ),
                              ),
                              if ((user['mobile'] ?? '').toString().isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    '📱 ${user['mobile']}',
                                    style: const TextStyle(
                                      color: Color(0xFF93C5FD),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Sign Out',
                          onPressed: () async {
                            await cloud.signOut();
                            if (mounted) setState(() {});
                          },
                          icon: const Icon(
                            Icons.logout_rounded,
                            color: Color(0xFFFCA5A5),
                            size: 21,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 11),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 210),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.location_on_rounded,
                                  color: orangeAccent,
                                  size: 14,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    effectiveCity.isNotEmpty
                                        ? effectiveCity
                                        : AppLang.tr(_lang, 'select_city_hint'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _currentVehicleInfo.icon,
                                color: orangeAccent,
                                size: 14,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                AppLang.vehicleLabel(_lang, _selectedVehicleId),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (cloud.referralCode.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              Clipboard.setData(
                                ClipboardData(text: cloud.referralCode),
                              );
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  SnackBar(
                                    backgroundColor: greenActive,
                                    behavior: SnackBarBehavior.floating,
                                    content: Text(
                                      'Referral Code ${cloud.referralCode} copied! (${cloud.referralCount} joined)',
                                    ),
                                  ),
                                );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: orangeAccent.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: orangeAccent.withOpacity(0.45),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.card_giftcard_rounded,
                                    color: orangeAccent,
                                    size: 14,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    'Ref: ${cloud.referralCode} 📋',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 12),

        // 2. Real-Time Plan & Key Expiry Countdown Card
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isFreeOrExpired
                  ? Colors.red.withOpacity(0.35)
                  : cloud.isNearExpiry
                  ? orangeAccent
                  : greenActive.withOpacity(0.45),
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.035),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isFreeOrExpired
                          ? const Color(0xFFFEE2E2)
                          : cloud.isNearExpiry
                          ? const Color(0xFFFFF3E0)
                          : const Color(0xFFE8F5E9),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      isFreeOrExpired
                          ? Icons.lock_clock_rounded
                          : cloud.isNearExpiry
                          ? Icons.warning_amber_rounded
                          : Icons.verified_rounded,
                      color: isFreeOrExpired
                          ? Colors.red
                          : cloud.isNearExpiry
                          ? orangeAccent
                          : greenActive,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isFreeOrExpired
                              ? 'NO ACTIVE PLAN • LOCKED'
                              : '$effectivePlan PLAN • UNLIMITED ORDERS',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: navyDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isFreeOrExpired
                              ? 'Activate a plan or key to unlock all toggles'
                              : 'Source: ${cloud.planDisplayOrigin}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isFreeOrExpired
                                ? const Color(0xFFB91C1C)
                                : const Color(0xFF4B5563),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: isFreeOrExpired
                          ? Colors.red
                          : cloud.isNearExpiry
                          ? orangeAccent
                          : greenActive,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      isFreeOrExpired
                          ? 'INACTIVE'
                          : cloud.isNearExpiry
                          ? 'EXPIRING'
                          : 'ACTIVE',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              if (!isFreeOrExpired && cloud.planExpiresAt != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cloud.isNearExpiry
                        ? const Color(0xFFFFF8E1)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: cloud.isNearExpiry
                          ? orangeAccent.withOpacity(0.4)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'REAL-TIME TIME LEFT',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF64748B),
                              letterSpacing: 0.5,
                            ),
                          ),
                          Text(
                            '∞ Unlimited Orders',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: greenActive,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '⏳ ${cloud.formattedRemainingClock}',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: cloud.isNearExpiry
                              ? const Color(0xFFD97706)
                              : navyDark,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: cloud.planProgressFraction,
                          minHeight: 6,
                          backgroundColor: const Color(0xFFE2E8F0),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            cloud.isNearExpiry ? orangeAccent : greenActive,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Valid Till: ${cloud.formattedExpiryDateTime}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 11),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: orangeAccent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 11,
                        ),
                      ),
                      onPressed: _showSubscriptionPlansSheet,
                      icon: const Icon(
                        Icons.workspace_premium_rounded,
                        size: 18,
                      ),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          isFreeOrExpired
                              ? 'View All Plans ⚡'
                              : (cloud.isNearExpiry
                                    ? 'Renew Plan Now ⚡'
                                    : 'Extend / Plans'),
                          maxLines: 1,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: navyDark,
                      side: const BorderSide(color: navyDark),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                    ),
                    onPressed: _showSubscriptionPlansSheet,
                    icon: const Icon(
                      Icons.vpn_key_rounded,
                      color: orangeAccent,
                      size: 17,
                    ),
                    label: const Text(
                      'Use Key',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              if (showInlinePlans && cloud.subscriptionPlans.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 10),
                Text(
                  cloud.isNearExpiry
                      ? '⚠️ Plan Expiring Soon — All Plans Ready to Renew:'
                      : '⚡ Available Unlimited Plans:',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: navyDark,
                  ),
                ),
                const SizedBox(height: 8),
                _buildInlinePlansQuickStrip(cloud),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Account & Services Menu (Clean List Rows)
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE7E5DF)),
          ),
          child: Column(
            children: [
              _buildProfileMenuTile(
                icon: _currentVehicleInfo.icon,
                iconBg: const Color(0xFFFDECD8),
                iconColor: orangeAccent,
                title: 'City, Vehicle & Driver Apps',
                subtitle:
                    '${effectiveCity.isNotEmpty ? effectiveCity : AppLang.tr(_lang, 'select_city_hint')} • ${AppLang.vehicleLabel(_lang, _selectedVehicleId)} • $localizedApps',
                trailingText: AppLang.tr(_lang, 'change_btn'),
                onTap: () => _showOnboardingSetupPopup(isFirstTime: false),
              ),
              const Divider(height: 1, indent: 56),
              _buildProfileMenuTile(
                icon: Icons.support_agent_rounded,
                iconBg: const Color(0xFFE3F0FF),
                iconColor: navyDark,
                title: 'Help & Support Center',
                subtitle: 'Create support ticket or check admin reply',
                onTap: _showSupportTicketsSheet,
              ),
              if (cloud.isSignedIn && cloud.referralCode.isNotEmpty) ...[
                const Divider(height: 1, indent: 56),
                _buildProfileMenuTile(
                  icon: Icons.share_rounded,
                  iconBg: const Color(0xFFE8F5E9),
                  iconColor: greenActive,
                  title: 'Refer Drivers & Earn Free Days',
                  subtitle:
                      'Your Code: ${cloud.referralCode} • ${cloud.referralCount} friends joined',
                  trailingText: 'Copy',
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: cloud.referralCode));
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          backgroundColor: greenActive,
                          behavior: SnackBarBehavior.floating,
                          content: Text(
                            'Referral Code ${cloud.referralCode} copied!',
                          ),
                        ),
                      );
                  },
                ),
              ],
              const Divider(height: 1, indent: 56),
              _buildProfileMenuTile(
                icon: Icons.accessibility_new_rounded,
                iconBg: const Color(0xFFEFF6FF),
                iconColor: navyDark,
                title: AppLang.tr(_lang, 'perm_acc_title'),
                subtitle: !hasPlan
                    ? 'Paused (Plan required)'
                    : (_accessibilityEnabled
                          ? AppLang.tr(_lang, 'perm_acc_on')
                          : AppLang.tr(_lang, 'perm_acc_off')),
                trailingText: !hasPlan
                    ? 'Locked'
                    : (_accessibilityEnabled ? 'ON' : 'Enable'),
                onTap: () {
                  if (!hasPlan) {
                    _promptPlanRequired(
                      'Activate a plan first to use Auto Accept Service.',
                    );
                    return;
                  }
                  _channel.invokeMethod('openAccessibilitySettings');
                },
              ),
              const Divider(height: 1, indent: 56),
              _buildProfileMenuTile(
                icon: Icons.battery_saver_rounded,
                iconBg: const Color(0xFFFFF3E0),
                iconColor: orangeAccent,
                title: AppLang.tr(_lang, 'perm_bat_title'),
                subtitle: _batteryIgnored
                    ? AppLang.tr(_lang, 'perm_bat_on')
                    : AppLang.tr(_lang, 'perm_bat_off'),
                trailingText: _batteryIgnored
                    ? 'OK'
                    : AppLang.tr(_lang, 'allow_btn'),
                onTap: () =>
                    _channel.invokeMethod('requestIgnoreBatteryOptimization'),
              ),
              if (cloud.floatingHudEnabled) ...[
                const Divider(height: 1, indent: 56),
                _buildProfileMenuTile(
                  icon: Icons.layers_rounded,
                  iconBg: const Color(0xFFECFDF5),
                  iconColor: greenActive,
                  title: 'Floating Control HUD',
                  subtitle: _hudRunning
                      ? (_hudPaused
                            ? 'Overlay running (Paused)'
                            : 'Overlay pill active over apps')
                      : 'Pin draggable pause/launch pill on screen',
                  trailingText: _hudRunning ? 'Hide' : 'Launch',
                  onTap: () => _toggleFloatingHud(!_hudRunning),
                ),
              ],
              if (cloud.oemGuideEnabled) ...[
                const Divider(height: 1, indent: 56),
                _buildProfileMenuTile(
                  icon: Icons.health_and_safety_rounded,
                  iconBg: const Color(0xFFEEF2FF),
                  iconColor: navyDark,
                  title: 'Phone Health & Autostart Guide',
                  subtitle:
                      '${cloud.deviceName.isNotEmpty ? cloud.deviceName : 'Device'} • ${_batteryIgnored && _accessibilityEnabled ? 'Healthy ✓' : 'Check Settings'}',
                  trailingText: 'Check',
                  onTap: _showPhoneHealthSheet,
                ),
              ],
              if (cloud.isSignedIn &&
                  cloud.singleDeviceLockEnabled &&
                  cloud.deviceName.isNotEmpty) ...[
                const Divider(height: 1, indent: 56),
                _buildProfileMenuTile(
                  icon: Icons.phonelink_lock_rounded,
                  iconBg: const Color(0xFFF3F4F6),
                  iconColor: navyDark,
                  title: 'Device Binding Security',
                  subtitle: (cloud.remoteUser?['device_lock_exempt'] == true)
                      ? 'Multi-device unlocked by Admin'
                      : 'Bound to ${cloud.deviceName}',
                  trailingText:
                      (cloud.remoteUser?['device_lock_exempt'] == true)
                      ? 'EXEMPT'
                      : 'LOCKED',
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        behavior: SnackBarBehavior.floating,
                        content: Text('Device ID: ${cloud.deviceId}'),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 4. Quick Launch Driver Apps (Compact Row)
        _buildQuickLaunchAppsCard(),
        const SizedBox(height: 12),

        // 6. Cloud Sync & App Updates Footer
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE7E5DF)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'RIDOVEXA v${cloud.appVersionName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        color: navyDark,
                      ),
                    ),
                    Text(
                      cloud.lastBootstrapOk
                          ? 'Cloud Sync: Connected Live'
                          : 'Cloud Sync: Offline Cache',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: cloud.lastBootstrapOk
                            ? greenActive
                            : const Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: navyDark,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
                onPressed: () async {
                  final ok = await cloud.refreshBootstrap();
                  if (!mounted) return;
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        backgroundColor: ok ? greenActive : navyDark,
                        behavior: SnackBarBehavior.floating,
                        content: Text(
                          ok
                              ? 'Synced live with RIDOVEXA cloud'
                              : 'Server unreachable — using local settings',
                        ),
                      ),
                    );
                },
                child: const Text(
                  'Sync',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5),
                ),
              ),
              const SizedBox(width: 6),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: cloud.hasUpdateAvailable
                      ? orangeAccent
                      : navyDark,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
                onPressed: () async {
                  await cloud.refreshBootstrap();
                  if (mounted) _maybeShowUpdateDialog(manual: true);
                },
                child: Text(
                  cloud.hasUpdateAvailable ? 'Update!' : 'Check Update',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProfileMenuTile({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    String? trailingText,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: iconBg,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 13.5,
          color: navyDark,
        ),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
      ),
      trailing: trailingText != null
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: bgCream,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE2DFD7)),
              ),
              child: Text(
                trailingText,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: navyDark,
                ),
              ),
            )
          : const Icon(Icons.chevron_right_rounded, color: Color(0xFF9CA3AF)),
    );
  }

  bool _promptPlanRequired([String? customMsg]) {
    final cloud = RidovexaCloudService.instance;
    if (cloud.canUseAutoAccept) return false;
    if (!cloud.isSignedIn) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            backgroundColor: navyDark,
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Please sign in with Google & activate a plan to use services.',
            ),
          ),
        );
      setState(() => _bottomNavIdx = 3);
      return true;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: navyDark,
          behavior: SnackBarBehavior.floating,
          content: Text(
            customMsg ?? 'Active subscription plan or activation key required to turn ON services.',
          ),
        ),
      );
    _showSubscriptionPlansSheet();
    return true;
  }

  void _handleGuardedSwitch(bool val, VoidCallback onAllowed) {
    if (val && _promptPlanRequired()) return;
    onAllowed();
  }

  void _handlePlatformToggle(
    PlatformConfig p,
    bool val, {
    VoidCallback? onModalRefresh,
  }) {
    if (val &&
        !RidovexaCloudService.instance.isPlatformGloballyEnabled(p.keyName)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFC62828),
            behavior: SnackBarBehavior.floating,
            content: Text(
              '${AppLang.platformName(_lang, p.keyName)} is disabled for your account by RIDOVEXA admin.',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        );
      return;
    }
    if (val && _promptPlanRequired()) return;
    setState(() => p.enabled = val);
    onModalRefresh?.call();
    _savePlatform(p);
  }

  Future<void> _showSupportTicketsSheet() => _openSupportTicketsSheet();

  Future<void> _openSupportTicketsSheet({int? highlightTicketId}) async {
    final cloud = RidovexaCloudService.instance;
    if (!cloud.isSignedIn &&
        !cloud.callSupportEnabled &&
        !cloud.whatsappSupportEnabled) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            backgroundColor: navyDark,
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Please sign in with Google first to open a support ticket.',
            ),
          ),
        );
      return;
    }

    final subjectCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    String category = 'payment';
    List<Map<String, dynamic>> tickets = [];
    bool loaded = false;
    bool submitting = false;
    String? inlineError;
    String? inlineSuccess;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setS) {
          if (!loaded && cloud.isSignedIn && cloud.ticketSupportEnabled) {
            loaded = true;
            cloud.fetchMyTickets().then((list) {
              if (sheetCtx.mounted) setS(() => tickets = list);
            });
          }
          final mq = MediaQuery.of(ctx);
          final bottomSafe = math.max(mq.viewInsets.bottom, mq.padding.bottom);
          return Container(
            height: mq.size.height * 0.85,
            padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + bottomSafe),
            decoration: const BoxDecoration(
              color: bgCream,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.support_agent_rounded,
                      color: orangeAccent,
                      size: 24,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Help & Support Center',
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w900,
                          color: navyDark,
                        ),
                      ),
                    ),
                    if (cloud.isSignedIn && cloud.ticketSupportEnabled)
                      IconButton(
                        icon: const Icon(
                          Icons.refresh_rounded,
                          color: navyDark,
                        ),
                        onPressed: () async {
                          final list = await cloud.fetchMyTickets();
                          if (sheetCtx.mounted) setS(() => tickets = list);
                        },
                      ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(sheetCtx),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    children: [
                      if (cloud.callSupportEnabled ||
                          cloud.whatsappSupportEnabled) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE5E7EB)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Instant Support',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                  color: navyDark,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  if (cloud.callSupportEnabled)
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: navyDark,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 11,
                                          ),
                                        ),
                                        onPressed: () async {
                                          final clean = cloud.supportPhone
                                              .replaceAll(
                                                RegExp(r'[^0-9+]'),
                                                '',
                                              );
                                          await _channel.invokeMethod(
                                            'openExternalUrl',
                                            {'url': 'tel:$clean'},
                                          );
                                        },
                                        icon: const Icon(
                                          Icons.call_rounded,
                                          size: 18,
                                          color: orangeAccent,
                                        ),
                                        label: const FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            'Call Me',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (cloud.callSupportEnabled &&
                                      cloud.whatsappSupportEnabled)
                                    const SizedBox(width: 8),
                                  if (cloud.whatsappSupportEnabled)
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: greenActive,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 11,
                                            horizontal: 8,
                                          ),
                                        ),
                                        onPressed: () async {
                                          final digits = cloud.supportWhatsapp
                                              .replaceAll(
                                                RegExp(r'[^0-9]'),
                                                '',
                                              );
                                          final email =
                                              (cloud.remoteUser?['email'] ?? '')
                                                  .toString();
                                          final baseMsg = cloud.whatsappPrefill;
                                          final fullMsg = email.isNotEmpty
                                              ? '$baseMsg ($email)'
                                              : baseMsg;
                                          final url =
                                              'https://wa.me/$digits?text=${Uri.encodeComponent(fullMsg)}';
                                          await _channel.invokeMethod(
                                            'openExternalUrl',
                                            {'url': url},
                                          );
                                        },
                                        icon: const Icon(
                                          Icons.chat_rounded,
                                          size: 18,
                                        ),
                                        label: const FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            'WhatsApp',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (!cloud.ticketSupportEnabled &&
                          !cloud.callSupportEnabled &&
                          !cloud.whatsappSupportEnabled)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(
                            child: Text(
                              'Support channels are currently disabled by admin.',
                              style: TextStyle(color: Color(0xFF6B7280)),
                            ),
                          ),
                        ),
                      if (cloud.ticketSupportEnabled && !cloud.isSignedIn)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE5E7EB)),
                          ),
                          child: const Text(
                            'Sign in with Google from Profile tab to submit & track support tickets.',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: navyDark,
                            ),
                          ),
                        ),
                      if (cloud.ticketSupportEnabled && cloud.isSignedIn) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE5E7EB)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Create New Ticket',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                  color: navyDark,
                                ),
                              ),
                              const SizedBox(height: 8),
                              DropdownButtonFormField<String>(
                                value: category,
                                decoration: const InputDecoration(
                                  labelText: 'Category',
                                  border: OutlineInputBorder(),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'payment',
                                    child: Text('Payment / Plan'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'photo',
                                    child: Text('Photo Verification'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'app',
                                    child: Text('App / Auto-Accept'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'general',
                                    child: Text('Other'),
                                  ),
                                ],
                                onChanged: (v) =>
                                    setS(() => category = v ?? 'payment'),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: subjectCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Subject',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: msgCtrl,
                                maxLines: 3,
                                decoration: const InputDecoration(
                                  labelText: 'Describe your issue',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              if (inlineError != null) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEE2E2),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    inlineError!,
                                    style: const TextStyle(
                                      color: Color(0xFFB91C1C),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                              if (inlineSuccess != null) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFDCFCE7),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    inlineSuccess!,
                                    style: const TextStyle(
                                      color: Color(0xFF15803D),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 10),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: orangeAccent,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: submitting
                                    ? null
                                    : () async {
                                        final sub = subjectCtrl.text.trim();
                                        final msg = msgCtrl.text.trim();
                                        if (sub.isEmpty || msg.isEmpty) {
                                          setS(() {
                                            inlineError = 'Please enter both Subject and issue details.';
                                            inlineSuccess = null;
                                          });
                                          return;
                                        }
                                        setS(() {
                                          submitting = true;
                                          inlineError = null;
                                          inlineSuccess = null;
                                        });
                                        final res = await cloud
                                            .createSupportTicket(
                                              category: category,
                                              subject: sub,
                                              message: msg,
                                            );
                                        if (!sheetCtx.mounted) return;
                                        if (res['ok'] == true) {
                                          subjectCtrl.clear();
                                          msgCtrl.clear();
                                          final updated = await cloud
                                              .fetchMyTickets();
                                          if (sheetCtx.mounted) {
                                            setS(() {
                                              tickets = updated;
                                              submitting = false;
                                              inlineError = null;
                                              inlineSuccess =
                                                  'Ticket #${res['ticket']?['id'] ?? ''} submitted! Admin will reply soon.';
                                            });
                                          }
                                        } else {
                                          setS(() {
                                            submitting = false;
                                            inlineSuccess = null;
                                            inlineError =
                                                (res['error'] ??
                                                        'Could not submit ticket. Try again.')
                                                    .toString();
                                          });
                                        }
                                      },
                                child: Text(
                                  submitting
                                      ? 'Submitting...'
                                      : 'Submit Support Ticket',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'My Tickets',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                            color: navyDark,
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (tickets.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: Center(
                              child: Text(
                                'No support tickets yet.',
                                style: TextStyle(color: Color(0xFF6B7280)),
                              ),
                            ),
                          )
                        else
                          ...tickets.map((t) {
                            final tid =
                                int.tryParse((t['id'] ?? '0').toString()) ?? 0;
                            final msgs = (t['messages'] is List)
                                ? t['messages'] as List
                                : [];
                            final st = (t['status'] ?? 'open')
                                .toString()
                                .toUpperCase();
                            final isHighlighted =
                                highlightTicketId != null &&
                                highlightTicketId == tid;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isHighlighted
                                      ? orangeAccent
                                      : const Color(0xFFE5E7EB),
                                  width: isHighlighted ? 1.8 : 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '#$tid • ${t['subject']}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 13.5,
                                            color: navyDark,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        st,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w900,
                                          color: st == 'REPLIED'
                                              ? greenActive
                                              : st == 'CLOSED'
                                              ? const Color(0xFF6B7280)
                                              : orangeAccent,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  ...msgs.map(
                                    (m) => Container(
                                      width: double.infinity,
                                      margin: const EdgeInsets.only(bottom: 4),
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: m['sender_role'] == 'admin'
                                            ? const Color(0xFFFFF3E0)
                                            : bgCream,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        '${m['sender_role'] == 'admin' ? 'Admin' : 'You'}: ${m['message']}',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: OutlinedButton.icon(
                                      onPressed: () async {
                                        final replyCtrl =
                                            TextEditingController();
                                        String? replyErr;
                                        final sent = await showDialog<bool>(
                                          context: ctx,
                                          builder: (dCtx) => StatefulBuilder(
                                            builder: (dCtx, setD) => AlertDialog(
                                              title: Text(
                                                'Reply to Ticket #$tid',
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w900,
                                                  color: navyDark,
                                                ),
                                              ),
                                              content: SingleChildScrollView(
                                                child: Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    TextField(
                                                      controller: replyCtrl,
                                                      maxLines: 3,
                                                      decoration:
                                                          const InputDecoration(
                                                            labelText: 'Your reply message',
                                                            border:
                                                                OutlineInputBorder(),
                                                          ),
                                                    ),
                                                    if (replyErr != null)
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets.only(
                                                              top: 8,
                                                            ),
                                                        child: Text(
                                                          replyErr!,
                                                          style:
                                                              const TextStyle(
                                                                color:
                                                                    Colors.red,
                                                                fontSize: 12,
                                                              ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(
                                                        dCtx,
                                                        false,
                                                      ),
                                                  child: const Text('Cancel'),
                                                ),
                                                ElevatedButton(
                                                  style:
                                                      ElevatedButton.styleFrom(
                                                        backgroundColor:
                                                            orangeAccent,
                                                        foregroundColor:
                                                            Colors.white,
                                                      ),
                                                  onPressed: () async {
                                                    final txt = replyCtrl.text
                                                        .trim();
                                                    if (txt.isEmpty) {
                                                      setD(
                                                        () => replyErr = 'Write a message first.',
                                                      );
                                                      return;
                                                    }
                                                    final r = await cloud
                                                        .replySupportTicket(
                                                          tid,
                                                          txt,
                                                        );
                                                    if (!dCtx.mounted) return;
                                                    if (r['ok'] == true) {
                                                      Navigator.pop(dCtx, true);
                                                    } else {
                                                      setD(
                                                        () => replyErr =
                                                            (r['error'] ??
                                                                    'Failed to reply')
                                                                .toString(),
                                                      );
                                                    }
                                                  },
                                                  child: const Text(
                                                    'Send Reply',
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                        replyCtrl.dispose();
                                        if (sent == true && sheetCtx.mounted) {
                                          final updated = await cloud
                                              .fetchMyTickets();
                                          if (sheetCtx.mounted) {
                                            setS(() {
                                              tickets = updated;
                                              inlineSuccess =
                                                  'Reply sent on Ticket #$tid!';
                                            });
                                          }
                                        }
                                      },
                                      icon: const Icon(
                                        Icons.reply_rounded,
                                        size: 15,
                                      ),
                                      label: const Text(
                                        'Reply',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    subjectCtrl.dispose();
    msgCtrl.dispose();
  }

  Future<void> _showSubscriptionPlansSheet() async {
    final cloud = RidovexaCloudService.instance;
    final prefs = await SharedPreferences.getInstance();
    final mobileController = TextEditingController(
      text: prefs.getString('payment_mobile') ?? '',
    );
    final keyController = TextEditingController();
    final couponController = TextEditingController();
    bool redeemingKey = false;
    bool checkingCoupon = false;
    String? appliedCouponCode;
    String? couponStatusText;
    bool couponIsError = false;
    Map<String, Map<String, dynamic>> couponByPlan = {};

    if (cloud.subscriptionPlans.isEmpty) {
      await cloud.fetchSubscriptionPlans();
    } else {
      cloud.fetchSubscriptionPlans();
    }

    List<Map<String, dynamic>> history = [];
    bool historyLoaded = false;
    String? creatingPlanCode;
    String? inlineError;
    Timer? sheetTicker;

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            sheetTicker ??= Timer.periodic(const Duration(seconds: 1), (_) {
              if (sheetCtx.mounted &&
                  cloud.canUseAutoAccept &&
                  cloud.planExpiresAt != null) {
                setSheetState(() {});
              }
            });
            if (!historyLoaded && cloud.isSignedIn) {
              historyLoaded = true;
              cloud.fetchMyPayments().then((list) {
                if (sheetCtx.mounted) {
                  setSheetState(() => history = list);
                }
              });
            }

            final plans = cloud.subscriptionPlans.isNotEmpty
                ? cloud.subscriptionPlans
                : <Map<String, dynamic>>[
                    {
                      'code': 'trial',
                      'name': 'Trial Pass',
                      'grant_plan': 'trial',
                      'price_inr': 99,
                      'duration_days': 30,
                      'badge': 'STARTER',
                      'description': 'Start automatic order accept on all apps',
                      'features': [
                        'All 4 apps auto accept',
                        'Fare & range filters',
                      ],
                    },
                    {
                      'code': 'vip',
                      'name': 'VIP Pro',
                      'grant_plan': 'vip',
                      'price_inr': 199,
                      'duration_days': 90,
                      'badge': 'POPULAR',
                      'description': '3 months unlimited auto accept',
                      'features': [
                        'Unlimited daily orders',
                        'Priority cloud updates',
                      ],
                    },
                    {
                      'code': 'vip_yearly',
                      'name': 'VIP Annual',
                      'grant_plan': 'vip',
                      'price_inr': 599,
                      'duration_days': 365,
                      'badge': 'BEST VALUE',
                      'description': 'Full 1 year VIP pass',
                      'features': [
                        '365 days VIP access',
                        'All upcoming updates',
                      ],
                    },
                  ];

            final currentPlan =
                (cloud.isPlanExpiredLocally || cloud.userPlan == 'free')
                ? 'FREE'
                : cloud.userPlan.toUpperCase();
            final exp = cloud.isPlanExpiredLocally ? null : cloud.planExpiresAt;

            Future<void> startCheckout(Map<String, dynamic> planObj) async {
              final planCode = (planObj['code'] ?? '').toString();
              setSheetState(() {
                inlineError = null;
                creatingPlanCode = planCode;
              });

              if (!cloud.isSignedIn) {
                final signRes = await cloud.signInWithGoogle();
                if (!sheetCtx.mounted) return;
                if (signRes['ok'] != true) {
                  setSheetState(() {
                    creatingPlanCode = null;
                    inlineError =
                        (signRes['error'] ??
                                'Please sign in with Google first.')
                            .toString();
                  });
                  return;
                }
                if (mounted) setState(() {});
              }

              final mobileText = mobileController.text.replaceAll(
                RegExp(r'\D'),
                '',
              );
              if (mobileText.length >= 10) {
                await prefs.setString(
                  'payment_mobile',
                  mobileText.substring(mobileText.length - 10),
                );
              }

              final activeCouponForPlan =
                  (appliedCouponCode != null &&
                      couponByPlan.containsKey(planCode))
                  ? appliedCouponCode
                  : null;
              final res = await cloud.createPaymentOrder(
                planCode: planCode,
                customerMobile: mobileText,
                couponCode: activeCouponForPlan,
              );

              if (!sheetCtx.mounted) return;
              setSheetState(() => creatingPlanCode = null);

              if (res['ok'] != true) {
                setSheetState(() {
                  inlineError = (res['error'] ?? 'Payment creation failed.')
                      .toString();
                });
                return;
              }

              await _showUpiCheckoutDialog(res, planObj);
              if (cloud.isSignedIn) {
                final refreshed = await cloud.fetchMyPayments();
                if (sheetCtx.mounted) setSheetState(() => history = refreshed);
              }
              if (mounted) setState(() {});
            }

            final mq = MediaQuery.of(ctx);
            final bottomSafe = math.max(
              mq.viewInsets.bottom,
              mq.padding.bottom,
            );
            return Container(
              height: mq.size.height * 0.88,
              padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomSafe),
              decoration: const BoxDecoration(
                color: bgCream,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD1D5DB),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: navyDark,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.workspace_premium_rounded,
                          color: orangeAccent,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'RIDOVEXA Plans & UPI Pay',
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w900,
                                color: navyDark,
                              ),
                            ),
                            Text(
                              'Instant activation via GPay, PhonePe, Paytm or UPI QR',
                              style: TextStyle(
                                fontSize: 11,
                                color: Color(0xFF5E6D82),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: navyDark),
                        onPressed: () => Navigator.pop(sheetCtx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView(
                      children: [
                        // Current Account & Plan Banner
                        Container(
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: navyDark,
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(
                              color: orangeAccent.withOpacity(0.45),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      exp != null && currentPlan != 'FREE'
                                          ? 'CURRENT PLAN: $currentPlan • ⏳ ${cloud.formattedRemainingClock}'
                                          : 'CURRENT PLAN: $currentPlan',
                                      style: const TextStyle(
                                        color: orangeAccent,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.4,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      !cloud.isSignedIn
                                          ? 'Sign in with Google to link your subscription'
                                          : exp != null && currentPlan != 'FREE'
                                          ? '${cloud.planDisplayOrigin}\nValid till: ${cloud.formattedExpiryDateTime} • Unlimited Orders'
                                          : cloud.requireSubscription
                                          ? 'Plan inactive / expired — Activate an Unlimited plan or key below'
                                          : 'Unlimited orders active on ${cloud.remoteUser?['email'] ?? 'Account'}',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11.3,
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!cloud.isSignedIn)
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: orangeAccent,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onPressed: () async {
                                    final r = await cloud.signInWithGoogle();
                                    if (!sheetCtx.mounted) return;
                                    setSheetState(() {
                                      if (r['ok'] != true) {
                                        inlineError =
                                            (r['error'] ?? 'Login failed')
                                                .toString();
                                      }
                                    });
                                    if (mounted) setState(() {});
                                  },
                                  child: const Text(
                                    'Sign In',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE5E7EB)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: keyController,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    prefixIcon: Icon(
                                      Icons.vpn_key_rounded,
                                      color: orangeAccent,
                                      size: 19,
                                    ),
                                    hintText:
                                        'Activation Key (e.g. RDX-XXXX-XXXX)',
                                    border: InputBorder.none,
                                  ),
                                ),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: navyDark,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: redeemingKey
                                    ? null
                                    : () async {
                                        final code = keyController.text.trim();
                                        if (code.isEmpty) return;
                                        setSheetState(() {
                                          inlineError = null;
                                          redeemingKey = true;
                                        });
                                        final r = await cloud
                                            .redeemActivationKey(code);
                                        if (!sheetCtx.mounted) return;
                                        setSheetState(
                                          () => redeemingKey = false,
                                        );
                                        if (r['ok'] == true) {
                                          keyController.clear();
                                          if (mounted) setState(() {});
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                                SnackBar(
                                                  backgroundColor: greenActive,
                                                  behavior:
                                                      SnackBarBehavior.floating,
                                                  content: Text(
                                                    (r['message'] ??
                                                            'Key activated!')
                                                        .toString(),
                                                  ),
                                                ),
                                              );
                                          Navigator.pop(sheetCtx);
                                        } else {
                                          setSheetState(() {
                                            inlineError =
                                                (r['error'] ?? 'Invalid key')
                                                    .toString();
                                          });
                                        }
                                      },
                                child: Text(
                                  redeemingKey ? '...' : 'Redeem',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: mobileController,
                          keyboardType: TextInputType.phone,
                          maxLength: 10,
                          decoration: InputDecoration(
                            counterText: '',
                            filled: true,
                            fillColor: Colors.white,
                            prefixIcon: const Icon(
                              Icons.phone_android_rounded,
                              color: orangeAccent,
                              size: 19,
                            ),
                            labelText:
                                'Mobile Number for UPI Receipt (Optional)',
                            hintText: '10-digit mobile number',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Color(0xFFE5E7EB),
                              ),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: appliedCouponCode != null
                                  ? greenActive
                                  : couponIsError
                                  ? Colors.redAccent
                                  : const Color(0xFFE5E7EB),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: couponController,
                                      textCapitalization:
                                          TextCapitalization.characters,
                                      readOnly: appliedCouponCode != null,
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        prefixIcon: Icon(
                                          Icons.local_offer_rounded,
                                          color: orangeAccent,
                                          size: 18,
                                        ),
                                        hintText:
                                            'Promo / Coupon Code (Optional)',
                                        border: InputBorder.none,
                                      ),
                                    ),
                                  ),
                                  if (appliedCouponCode != null)
                                    TextButton(
                                      onPressed: () {
                                        couponController.clear();
                                        setSheetState(() {
                                          appliedCouponCode = null;
                                          couponByPlan = {};
                                          couponStatusText = null;
                                          couponIsError = false;
                                        });
                                      },
                                      child: const Text(
                                        'Remove',
                                        style: TextStyle(
                                          color: Colors.red,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12,
                                        ),
                                      ),
                                    )
                                  else
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: orangeAccent,
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                      ),
                                      onPressed: checkingCoupon
                                          ? null
                                          : () async {
                                              final raw = couponController.text
                                                  .trim()
                                                  .toUpperCase();
                                              if (raw.isEmpty) return;
                                              if (!cloud.isSignedIn) {
                                                final s = await cloud
                                                    .signInWithGoogle();
                                                if (!sheetCtx.mounted) return;
                                                if (s['ok'] != true) {
                                                  setSheetState(() {
                                                    couponIsError = true;
                                                    couponStatusText =
                                                        (s['error'] ??
                                                                'Sign in first to apply coupon.')
                                                            .toString();
                                                  });
                                                  return;
                                                }
                                              }
                                              setSheetState(() {
                                                checkingCoupon = true;
                                                couponStatusText = null;
                                                couponIsError = false;
                                              });
                                              final checks = await Future.wait(
                                                plans.map((pl) async {
                                                  final pc = (pl['code'] ?? '')
                                                      .toString();
                                                  final r = await cloud
                                                      .validateCoupon(
                                                        code: raw,
                                                        planCode: pc,
                                                      );
                                                  return MapEntry(pc, r);
                                                }),
                                              );
                                              if (!sheetCtx.mounted) return;
                                              final validMap =
                                                  <
                                                    String,
                                                    Map<String, dynamic>
                                                  >{};
                                              String? firstError;
                                              for (final e in checks) {
                                                if (e.value['ok'] == true) {
                                                  validMap[e.key] = e.value;
                                                } else {
                                                  firstError ??=
                                                      (e.value['error'] ?? '')
                                                          .toString();
                                                }
                                              }
                                              setSheetState(() {
                                                checkingCoupon = false;
                                                if (validMap.isNotEmpty) {
                                                  appliedCouponCode = raw;
                                                  couponByPlan = validMap;
                                                  couponIsError = false;
                                                  couponStatusText =
                                                      '✓ Coupon "$raw" applied to eligible plans!';
                                                } else {
                                                  appliedCouponCode = null;
                                                  couponByPlan = {};
                                                  couponIsError = true;
                                                  couponStatusText =
                                                      (firstError ??
                                                              'Coupon not valid')
                                                          .isEmpty
                                                      ? 'Invalid coupon'
                                                      : firstError;
                                                }
                                              });
                                            },
                                      child: Text(
                                        checkingCoupon ? '...' : 'Apply',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              if ((couponStatusText ?? '').isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  couponStatusText!,
                                  style: TextStyle(
                                    fontSize: 11.2,
                                    fontWeight: FontWeight.w800,
                                    color: couponIsError
                                        ? const Color(0xFFB91C1C)
                                        : greenActive,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (inlineError != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEE2E2),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFFFCA5A5),
                              ),
                            ),
                            child: Text(
                              inlineError!,
                              style: const TextStyle(
                                color: Color(0xFFB91C1C),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        ...plans.map((p) {
                          final code = (p['code'] ?? '').toString();
                          final name = (p['name'] ?? code).toString();
                          final badge = (p['badge'] ?? '').toString().trim();
                          final desc = (p['description'] ?? '')
                              .toString()
                              .trim();
                          final priceNum =
                              num.tryParse(
                                (p['price_inr'] ?? '0').toString(),
                              ) ??
                              0;
                          final priceLabel = priceNum % 1 == 0
                              ? priceNum.toInt().toString()
                              : priceNum.toStringAsFixed(2);
                          final cCalc = appliedCouponCode != null
                              ? couponByPlan[code]
                              : null;
                          final finalPriceNum = cCalc != null
                              ? (num.tryParse(
                                      (cCalc['finalPrice'] ?? priceNum)
                                          .toString(),
                                    ) ??
                                    priceNum)
                              : priceNum;
                          final finalPriceLabel = finalPriceNum % 1 == 0
                              ? finalPriceNum.toInt().toString()
                              : finalPriceNum.toStringAsFixed(2);
                          final couponDiscountNum = cCalc != null
                              ? (num.tryParse(
                                      (cCalc['discountInr'] ?? '0').toString(),
                                    ) ??
                                    0)
                              : 0;
                          final bonusDays = cCalc != null
                              ? (int.tryParse(
                                      (cCalc['bonusDays'] ?? '0').toString(),
                                    ) ??
                                    0)
                              : 0;
                          final days =
                              int.tryParse(
                                (p['duration_days'] ?? '30').toString(),
                              ) ??
                              30;
                          final features = (p['features'] is List)
                              ? (p['features'] as List)
                                    .map((e) => e.toString())
                                    .toList()
                              : <String>[];
                          final isBusy = creatingPlanCode == code;
                          final isPopular =
                              badge.toUpperCase().contains('POPULAR') ||
                              badge.toUpperCase().contains('BEST') ||
                              (p['grant_plan'] ?? '') == 'vip';

                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isPopular
                                    ? orangeAccent
                                    : const Color(0xFFE5E7EB),
                                width: isPopular ? 1.6 : 1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.04),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        name,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w900,
                                          color: navyDark,
                                        ),
                                      ),
                                    ),
                                    if (badge.isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isPopular
                                              ? orangeAccent.withOpacity(0.15)
                                              : const Color(0xFFEFF6FF),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Text(
                                          badge.toUpperCase(),
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                            color: isPopular
                                                ? orangeAccent
                                                : navyDark,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    if (couponDiscountNum > 0) ...[
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 4,
                                          right: 6,
                                        ),
                                        child: Text(
                                          '₹$priceLabel',
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF9CA3AF),
                                            decoration:
                                                TextDecoration.lineThrough,
                                          ),
                                        ),
                                      ),
                                    ],
                                    Text(
                                      '₹$finalPriceLabel',
                                      style: TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w900,
                                        color: couponDiscountNum > 0
                                            ? greenActive
                                            : orangeAccent,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 3),
                                      child: Text(
                                        bonusDays > 0
                                            ? '/ $days + ${bonusDays}d Bonus'
                                            : '/ $days Days',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: bonusDays > 0
                                              ? greenActive
                                              : const Color(0xFF6B7280),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (desc.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    desc,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF4B5563),
                                    ),
                                  ),
                                ],
                                if (features.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  ...features.map(
                                    (f) => Padding(
                                      padding: const EdgeInsets.only(bottom: 3),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.check_circle_rounded,
                                            color: greenActive,
                                            size: 15,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              f,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: navyDark,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: isPopular
                                          ? orangeAccent
                                          : navyDark,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 11,
                                      ),
                                    ),
                                    onPressed: creatingPlanCode != null
                                        ? null
                                        : () => startCheckout(p),
                                    icon: isBusy
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.bolt_rounded,
                                            size: 18,
                                          ),
                                    label: Text(
                                      isBusy
                                          ? 'Creating UPI Order...'
                                          : 'Pay ₹$finalPriceLabel with UPI',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        if (history.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          const Text(
                            'Recent Transactions',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: navyDark,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ...history.take(5).map((h) {
                            final st = (h['status'] ?? 'pending').toString();
                            final stColor =
                                st == 'success' || st == 'admin_grant'
                                ? greenActive
                                : st == 'pending'
                                ? orangeAccent
                                : Colors.red;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFE5E7EB),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${(h['plan_code'] ?? h['plan'] ?? '').toString().toUpperCase()} • ₹${h['amount'] ?? 0}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12.5,
                                            color: navyDark,
                                          ),
                                        ),
                                        Text(
                                          (h['client_txn_id'] ?? '').toString(),
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            color: Color(0xFF6B7280),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: stColor.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      st.toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w900,
                                        color: stColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    sheetTicker?.cancel();
    mobileController.dispose();
    keyController.dispose();
    couponController.dispose();
  }

  Future<void> _showUpiCheckoutDialog(
    Map<String, dynamic> order,
    Map<String, dynamic> planObj,
  ) async {
    final cloud = RidovexaCloudService.instance;
    final clientTxnId = (order['client_txn_id'] ?? '').toString();
    final paymentUrl = (order['payment_url'] ?? '').toString().trim();
    final upiIntent = (order['upi_intent'] ?? '').toString().trim();
    final amountStr = (order['amount'] ?? planObj['price_inr'] ?? '')
        .toString();
    final planName = (planObj['name'] ?? 'Plan').toString();

    String status = 'pending';
    bool checking = false;
    bool launchedOnce = false;
    Timer? pollTimer;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dlgCtx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            Future<void> pollNow() async {
              if (checking || status != 'pending' || clientTxnId.isEmpty)
                return;
              if (dlgCtx.mounted) setDlgState(() => checking = true);
              final res = await cloud.checkPaymentStatus(clientTxnId);
              if (!dlgCtx.mounted) return;
              final nextStatus = (res['status'] ?? 'pending')
                  .toString()
                  .toLowerCase();
              setDlgState(() {
                checking = false;
                if (nextStatus == 'success' || nextStatus == 'failed') {
                  status = nextStatus;
                  pollTimer?.cancel();
                }
              });
              if (nextStatus == 'success' && mounted) {
                setState(() {});
              }
            }

            if (!launchedOnce) {
              launchedOnce = true;
              pollTimer = Timer.periodic(
                const Duration(seconds: 4),
                (_) => pollNow(),
              );
              Future.microtask(() async {
                if (upiIntent.isNotEmpty) {
                  final ok = await cloud.openExternalUrl(upiIntent);
                  if (!ok && paymentUrl.isNotEmpty) {
                    await cloud.openExternalUrl(paymentUrl);
                  }
                } else if (paymentUrl.isNotEmpty) {
                  await cloud.openExternalUrl(paymentUrl);
                }
              });
            }

            final isSuccess = status == 'success';
            final isFailed = status == 'failed';

            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Row(
                children: [
                  Icon(
                    isSuccess
                        ? Icons.verified_rounded
                        : isFailed
                        ? Icons.error_outline_rounded
                        : Icons.qr_code_2_rounded,
                    color: isSuccess
                        ? greenActive
                        : isFailed
                        ? Colors.red
                        : orangeAccent,
                    size: 26,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isSuccess
                          ? 'Plan Activated!'
                          : isFailed
                          ? 'Payment Failed'
                          : 'Complete UPI Payment',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                        color: navyDark,
                      ),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSuccess
                          ? 'Thank you! Your $planName (₹$amountStr) is now active.'
                          : isFailed
                          ? 'Payment did not go through. Please try again.'
                          : 'Complete ₹$amountStr payment for $planName in your UPI app, then return here. Status verifies automatically every 4s.',
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: Color(0xFF374151),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F4F6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Order ID: $clientTxnId',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: navyDark,
                        ),
                      ),
                    ),
                    if (!isSuccess && !isFailed) ...[
                      const SizedBox(height: 10),
                      if (_accessibilityEnabled)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFF93C5FD),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '🛡️ Paytm / GPay showing "Suspicious App"? Turn OFF Accessibility in 1 tap before paying:',
                                style: TextStyle(
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF1E3A8A),
                                ),
                              ),
                              const SizedBox(height: 6),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF1D4ED8),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                  onPressed: () async {
                                    await _pauseAccessibilityForPayment();
                                    if (ctx.mounted) setDlgState(() {});
                                  },
                                  icon: const Icon(
                                    Icons.shield_rounded,
                                    size: 16,
                                  ),
                                  label: const Text(
                                    '1-Tap Turn OFF Accessibility for UPI Pay',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: greenActive.withOpacity(0.4),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.verified_user_rounded,
                                size: 16,
                                color: greenActive,
                              ),
                              const SizedBox(width: 6),
                              const Expanded(
                                child: Text(
                                  'Accessibility is OFF — Paytm/GPay payments will proceed without block.',
                                  style: TextStyle(
                                    fontSize: 10.8,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF065F46),
                                  ),
                                ),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  minimumSize: Size.zero,
                                ),
                                onPressed: () => _channel.invokeMethod(
                                  'openAccessibilitySettings',
                                ),
                                child: const Text(
                                  'Turn ON',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (upiIntent.isNotEmpty)
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: orangeAccent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: () => cloud.openExternalUrl(upiIntent),
                            icon: const Icon(
                              Icons.account_balance_wallet_rounded,
                              size: 18,
                            ),
                            label: const Text(
                              'Open UPI App (GPay / PhonePe)',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ),
                      if (paymentUrl.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: navyDark,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: () => cloud.openExternalUrl(paymentUrl),
                            icon: const Icon(
                              Icons.open_in_browser_rounded,
                              size: 18,
                            ),
                            label: const Text(
                              'Open EkQR / QR Checkout Page',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              actions: [
                if (!isSuccess && !isFailed)
                  TextButton.icon(
                    onPressed: checking ? null : pollNow,
                    icon: checking
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(checking ? 'Checking...' : 'Verify Status'),
                  ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isSuccess ? greenActive : navyDark,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () {
                    pollTimer?.cancel();
                    Navigator.pop(dlgCtx);
                  },
                  child: Text(isSuccess ? 'Awesome!' : 'Close'),
                ),
              ],
            );
          },
        );
      },
    );
    pollTimer?.cancel();
  }

  Widget _buildBottomNavBar() {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      height: 68 + bottomInset,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.07),
            blurRadius: 14,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Row(
            children: [
              Expanded(
                child: Center(
                  heightFactor: 1.0,
                  child: _buildNavItem(
                    0,
                    Icons.home_rounded,
                    AppLang.tr(_lang, 'nav_home'),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  heightFactor: 1.0,
                  child: _buildNavItem(
                    1,
                    Icons.assignment_outlined,
                    AppLang.tr(_lang, 'nav_orders'),
                  ),
                ),
              ),
              const SizedBox(width: 62),
              Expanded(
                child: Center(
                  heightFactor: 1.0,
                  child: _buildNavItem(
                    2,
                    Icons.bar_chart_rounded,
                    AppLang.tr(_lang, 'nav_logs'),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  heightFactor: 1.0,
                  child: _buildNavItem(
                    3,
                    Icons.person_outline_rounded,
                    AppLang.tr(_lang, 'nav_profile'),
                  ),
                ),
              ),
            ],
          ),
          Positioned(
            top: -15,
            child: GestureDetector(
              onTap: _openQuickMasterSheet,
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: orangeAccent,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3.5),
                  boxShadow: [
                    BoxShadow(
                      color: orangeAccent.withOpacity(0.38),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.bolt_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem(int idx, IconData icon, String label) {
    final active = _bottomNavIdx == idx;
    if (active) {
      return GestureDetector(
        onTap: () => setState(() => _bottomNavIdx = idx),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: navyDark,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: orangeAccent, size: 20),
              const SizedBox(height: 1.5),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    color: orangeAccent,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return GestureDetector(
      onTap: () => setState(() => _bottomNavIdx = idx),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: navyDark, size: 20),
            const SizedBox(height: 1.5),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: const TextStyle(
                  color: navyDark,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LanguageHeaderButton extends StatelessWidget {
  final String langCode;
  final VoidCallback onTap;

  const _LanguageHeaderButton({required this.langCode, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF162B49),
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 5,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.translate_rounded,
              color: Color(0xFFF47B1E),
              size: 15,
            ),
            const SizedBox(width: 3.5),
            Text(
              AppLang.badgeFor(langCode),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveAutomationHeroBanner extends StatefulWidget {
  final VehicleCategoryInfo vehicleInfo;
  final String lang;

  const _LiveAutomationHeroBanner({
    required this.vehicleInfo,
    required this.lang,
  });

  @override
  State<_LiveAutomationHeroBanner> createState() =>
      _LiveAutomationHeroBannerState();
}

class _LiveAutomationHeroBannerState extends State<_LiveAutomationHeroBanner>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const navyDark = Color(0xFF162B49);
    const orangeAccent = Color(0xFFF47B1E);
    final vehLabel = AppLang.vehicleShort(widget.lang, widget.vehicleInfo.id);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 340.0;
        final sceneWidth = (w * 0.44).clamp(118.0, 175.0);
        final rightTextPad = (w * 0.37).clamp(106.0, 148.0);
        return Container(
          constraints: const BoxConstraints(minHeight: 112),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xFFFFFDF9), Color(0xFFFBE9D4)],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFEDE4D7)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              children: [
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: sceneWidth,
                  child: AnimatedBuilder(
                    animation: _animController,
                    builder: (_, __) {
                      return CustomPaint(
                        painter: _AdvancedVehicleScenePainter(
                          t: _animController.value,
                          vehicleId: widget.vehicleInfo.id,
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(13, 10, rightTextPad, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: RichText(
                          text: TextSpan(
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w900,
                              fontStyle: FontStyle.italic,
                            ),
                            children: [
                              TextSpan(
                                text: AppLang.tr(widget.lang, 'smart_order'),
                                style: const TextStyle(color: navyDark),
                              ),
                              TextSpan(
                                text: AppLang.tr(widget.lang, 'automation'),
                                style: const TextStyle(color: orangeAccent),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      _bullet(AppLang.tr(widget.lang, 'banner_scan')),
                      const SizedBox(height: 3),
                      _bullet(AppLang.bannerVehicle(widget.lang, vehLabel)),
                      const SizedBox(height: 3),
                      _bullet(AppLang.tr(widget.lang, 'banner_bg')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _bullet(String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(
            Icons.check_circle_rounded,
            color: Color(0xFFF47B1E),
            size: 14,
          ),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.6,
              fontWeight: FontWeight.w600,
              color: Color(0xFF263548),
            ),
          ),
        ),
      ],
    );
  }
}

class _AdvancedVehicleScenePainter extends CustomPainter {
  final double t;
  final String vehicleId;

  _AdvancedVehicleScenePainter({required this.t, required this.vehicleId});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final twoPi = math.pi * 2;
    final wheelAngle = -t * twoPi * 3.0;
    final bounce = math.sin(t * twoPi * 4.0) * 1.4;

    final skylinePaint = Paint()
      ..color = const Color(0xFFE7DEC9).withOpacity(0.75);
    final shift = (t * 48.0) % 48.0;
    final buildings = [
      [10.0, 32.0, 20.0],
      [34.0, 16.0, 26.0],
      [64.0, 38.0, 18.0],
      [86.0, 20.0, 28.0],
      [118.0, 30.0, 22.0],
      [144.0, 18.0, 26.0],
      [174.0, 34.0, 20.0],
    ];
    for (final b in buildings) {
      final bx = b[0] - shift;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(bx, b[1], b[2], h - b[1] - 12),
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        ),
        skylinePaint,
      );
    }

    final roadY = h - 13.0;
    canvas.drawRect(
      Rect.fromLTWH(0, roadY, w, 13),
      Paint()..color = const Color(0xFF23354D).withOpacity(0.14),
    );
    final dashPaint = Paint()
      ..color = const Color(0xFFF47B1E).withOpacity(0.55)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    final dashShift = (t * 60.0) % 24.0;
    for (double dx = -24.0 + dashShift; dx < w; dx += 24.0) {
      canvas.drawLine(
        Offset(dx, roadY + 6.5),
        Offset(dx + 11.0, roadY + 6.5),
        dashPaint,
      );
    }

    final pinBob = math.sin(t * twoPi * 2.0) * 3.0;
    final pinCenter = Offset(34, 34 + pinBob);
    final radarP = (t * 2.0) % 1.0;
    canvas.drawCircle(
      pinCenter,
      8 + radarP * 16,
      Paint()
        ..color = const Color(0xFFE53935).withOpacity((1.0 - radarP) * 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    final pinPaint = Paint()..color = const Color(0xFFE53935);
    canvas.drawCircle(pinCenter, 8.5, pinPaint);
    final pinTip = Path()
      ..moveTo(pinCenter.dx - 7.5, pinCenter.dy + 3)
      ..lineTo(pinCenter.dx, pinCenter.dy + 15)
      ..lineTo(pinCenter.dx + 7.5, pinCenter.dy + 3)
      ..close();
    canvas.drawPath(pinTip, pinPaint);
    canvas.drawCircle(pinCenter, 3.3, Paint()..color = Colors.white);

    final windPaint = Paint()
      ..color = const Color(0xFFF47B1E).withOpacity(0.4)
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    final windOffset = (t * 45.0) % 30.0;
    canvas.drawLine(
      Offset(135 + windOffset, 46),
      Offset(154 + windOffset, 46),
      windPaint,
    );
    canvas.drawLine(
      Offset(142 + windOffset, 60),
      Offset(164 + windOffset, 60),
      windPaint,
    );

    canvas.save();
    canvas.translate(0, bounce);

    if (vehicleId == 'cab_mini' || vehicleId == 'cab_suv') {
      _drawAnimatedCab(
        canvas,
        roadY,
        wheelAngle,
        isSuv: vehicleId == 'cab_suv',
      );
    } else if (vehicleId == '3w') {
      _drawAnimatedAutoRickshaw(canvas, roadY, wheelAngle);
    } else if (vehicleId == 'truck_mini' || vehicleId == 'truck_heavy') {
      _drawAnimatedTruck(
        canvas,
        roadY,
        wheelAngle,
        isHeavy: vehicleId == 'truck_heavy',
      );
    } else {
      _drawAnimatedTwoWheeler(canvas, roadY, wheelAngle);
    }

    canvas.restore();

    final scanX = 48.0 + ((math.sin(t * twoPi) + 1.0) / 2.0) * 108.0;
    final scanShader = LinearGradient(
      colors: [
        const Color(0xFFF47B1E).withOpacity(0.0),
        const Color(0xFFF47B1E).withOpacity(0.32),
        const Color(0xFFFFD54F).withOpacity(0.55),
        const Color(0xFFF47B1E).withOpacity(0.0),
      ],
    ).createShader(Rect.fromLTWH(scanX - 14, 14, 28, h - 24));

    canvas.drawRect(
      Rect.fromLTWH(scanX - 14, 14, 28, h - 24),
      Paint()..shader = scanShader,
    );
  }

  void _drawSpinningWheel(
    Canvas canvas,
    Offset center,
    double radius,
    double angle,
  ) {
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF162B49));
    canvas.drawCircle(
      center,
      radius * 0.54,
      Paint()..color = const Color(0xFFE2E8F0),
    );
    final spokePaint = Paint()
      ..color = const Color(0xFF162B49)
      ..strokeWidth = 1.6;
    for (int i = 0; i < 4; i++) {
      final a = angle + i * (math.pi / 4);
      canvas.drawLine(
        Offset(
          center.dx + math.cos(a) * radius * 0.5,
          center.dy + math.sin(a) * radius * 0.5,
        ),
        Offset(
          center.dx - math.cos(a) * radius * 0.5,
          center.dy - math.sin(a) * radius * 0.5,
        ),
        spokePaint,
      );
    }
    canvas.drawCircle(
      center,
      radius * 0.22,
      Paint()..color = const Color(0xFFF47B1E),
    );
  }

  void _drawHeadlightCone(Canvas canvas, Offset origin) {
    final cone = Path()
      ..moveTo(origin.dx, origin.dy - 3)
      ..lineTo(origin.dx - 34, origin.dy - 12)
      ..lineTo(origin.dx - 34, origin.dy + 12)
      ..lineTo(origin.dx, origin.dy + 3)
      ..close();
    final beamPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerRight,
        end: Alignment.centerLeft,
        colors: [
          const Color(0xFFFFD54F).withOpacity(0.65),
          const Color(0xFFFFD54F).withOpacity(0.0),
        ],
      ).createShader(Rect.fromLTWH(origin.dx - 34, origin.dy - 12, 34, 24));
    canvas.drawPath(cone, beamPaint);
  }

  void _drawAnimatedTwoWheeler(Canvas canvas, double roadY, double wheelAngle) {
    final orangePaint = Paint()..color = const Color(0xFFF47B1E);
    final navyPaint = Paint()..color = const Color(0xFF162B49);

    _drawHeadlightCone(canvas, const Offset(56, 62));

    final scoot = Path()
      ..moveTo(56, 68)
      ..quadraticBezierTo(62, 54, 74, 56)
      ..lineTo(78, 82)
      ..lineTo(106, 82)
      ..lineTo(114, 68)
      ..lineTo(144, 70)
      ..quadraticBezierTo(150, 82, 140, 88)
      ..lineTo(66, 88)
      ..close();
    canvas.drawPath(scoot, orangePaint);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(64, 49, 14, 5),
        const Radius.circular(2.5),
      ),
      navyPaint,
    );

    final jacket = Path()
      ..moveTo(82, 36)
      ..quadraticBezierTo(98, 35, 102, 64)
      ..lineTo(80, 66)
      ..close();
    canvas.drawPath(jacket, navyPaint);

    canvas.drawLine(
      const Offset(88, 43),
      const Offset(70, 52),
      Paint()
        ..color = const Color(0xFF234069)
        ..strokeWidth = 6.5
        ..strokeCap = StrokeCap.round,
    );

    canvas.drawCircle(
      const Offset(87, 25),
      9.5,
      Paint()..color = const Color(0xFFF1C29B),
    );
    final helm = Path()
      ..addArc(
        Rect.fromCircle(center: const Offset(88, 24), radius: 10.5),
        2.8,
        3.6,
      );
    canvas.drawPath(helm, Paint()..color = const Color(0xFFFFB300));

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(102, 31, 32, 37),
        const Radius.circular(6),
      ),
      orangePaint,
    );
    canvas.drawCircle(
      const Offset(118, 49),
      5.5,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(const Offset(118, 49), 2.5, orangePaint);

    _drawSpinningWheel(canvas, Offset(64, roadY - 11), 11, wheelAngle);
    _drawSpinningWheel(canvas, Offset(132, roadY - 11), 11, wheelAngle);
  }

  void _drawAnimatedAutoRickshaw(
    Canvas canvas,
    double roadY,
    double wheelAngle,
  ) {
    _drawHeadlightCone(canvas, const Offset(54, 68));

    final roof = Path()
      ..moveTo(68, 30)
      ..quadraticBezierTo(106, 26, 142, 32)
      ..lineTo(146, 56)
      ..lineTo(64, 56)
      ..close();
    canvas.drawPath(roof, Paint()..color = const Color(0xFFFFB300));

    final body = Path()
      ..moveTo(54, 62)
      ..lineTo(66, 54)
      ..lineTo(146, 54)
      ..lineTo(148, 86)
      ..lineTo(54, 86)
      ..close();
    canvas.drawPath(body, Paint()..color = const Color(0xFF162B49));

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(96, 36, 36, 18),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFFFFF8E7),
    );
    canvas.drawLine(
      const Offset(66, 32),
      const Offset(58, 56),
      Paint()
        ..color = const Color(0xFF162B49)
        ..strokeWidth = 3,
    );

    _drawSpinningWheel(canvas, Offset(64, roadY - 10), 10, wheelAngle);
    _drawSpinningWheel(canvas, Offset(134, roadY - 10), 10, wheelAngle);
  }

  void _drawAnimatedCab(
    Canvas canvas,
    double roadY,
    double wheelAngle, {
    required bool isSuv,
  }) {
    _drawHeadlightCone(canvas, const Offset(46, 68));

    final bodyPaint = Paint()..color = const Color(0xFF162B49);
    final glassPaint = Paint()..color = const Color(0xFF93C5FD);
    final roofTop = isSuv ? 34.0 : 38.0;
    final rearX = isSuv ? 156.0 : 152.0;

    final car = Path()
      ..moveTo(46, 72)
      ..quadraticBezierTo(48, 58, 66, 56)
      ..lineTo(84, roofTop)
      ..lineTo(isSuv ? 148.0 : 134.0, roofTop)
      ..lineTo(rearX, 56)
      ..lineTo(rearX, 84)
      ..lineTo(46, 84)
      ..close();
    canvas.drawPath(car, bodyPaint);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(52, 65, rearX - 58, 5),
        const Radius.circular(2.5),
      ),
      Paint()..color = const Color(0xFFF47B1E),
    );

    final win = Path()
      ..moveTo(72, 54)
      ..lineTo(87, roofTop + 4)
      ..lineTo(isSuv ? 143.0 : 130.0, roofTop + 4)
      ..lineTo(144, 54)
      ..close();
    canvas.drawPath(win, glassPaint);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(102, roofTop - 6, 20, 6),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFFFFC107),
    );

    _drawSpinningWheel(canvas, Offset(68, roadY - 11.5), 11.5, wheelAngle);
    _drawSpinningWheel(canvas, Offset(134, roadY - 11.5), 11.5, wheelAngle);
  }

  void _drawAnimatedTruck(
    Canvas canvas,
    double roadY,
    double wheelAngle, {
    required bool isHeavy,
  }) {
    _drawHeadlightCone(canvas, const Offset(46, 68));

    final boxLeft = isHeavy ? 80.0 : 84.0;
    final boxWidth = isHeavy ? 76.0 : 68.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(boxLeft, 28, boxWidth, 50),
        const Radius.circular(5),
      ),
      Paint()..color = const Color(0xFFF47B1E),
    );

    final badgeCenter = Offset(boxLeft + boxWidth / 2, 52);
    canvas.drawCircle(badgeCenter, 9, Paint()..color = Colors.white);
    canvas.drawCircle(badgeCenter, 4, Paint()..color = const Color(0xFFF47B1E));

    final cab = Path()
      ..moveTo(46, 60)
      ..lineTo(56, 38)
      ..lineTo(boxLeft - 2, 38)
      ..lineTo(boxLeft - 2, 78)
      ..lineTo(46, 78)
      ..close();
    canvas.drawPath(cab, Paint()..color = const Color(0xFF162B49));

    final wind = Path()
      ..moveTo(50, 56)
      ..lineTo(58, 42)
      ..lineTo(72, 42)
      ..lineTo(72, 56)
      ..close();
    canvas.drawPath(wind, Paint()..color = const Color(0xFF93C5FD));

    canvas.drawRect(
      Rect.fromLTWH(46, 78, (boxLeft + boxWidth) - 46, 6),
      Paint()..color = const Color(0xFF0F172A),
    );

    _drawSpinningWheel(canvas, Offset(62, roadY - 11), 11, wheelAngle);
    _drawSpinningWheel(canvas, Offset(132, roadY - 11), 11, wheelAngle);
    if (isHeavy) {
      _drawSpinningWheel(canvas, Offset(110, roadY - 11), 11, wheelAngle);
    }
  }

  @override
  bool shouldRepaint(covariant _AdvancedVehicleScenePainter oldDelegate) =>
      true;
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool showBadgeDot;

  const _HeaderIconButton({
    required this.icon,
    required this.onTap,
    this.showBadgeDot = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE7E5DF)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 5,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(icon, color: const Color(0xFF162B49), size: 18),
            if (showBadgeDot)
              Positioned(
                top: 7,
                right: 8,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE53935),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FilterSquareBadge extends StatelessWidget {
  final Color bgColor;
  final Widget child;

  const _FilterSquareBadge({required this.bgColor, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Center(child: child),
    );
  }
}

class _CustomPillSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _CustomPillSwitch({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 48,
        height: 27,
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          color: value ? const Color(0xFFF47B1E) : const Color(0xFFCBD2D9),
          borderRadius: BorderRadius.circular(20),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.16),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RangeSliderWithBubble extends StatelessWidget {
  final double value;
  final double min;
  final double max;
  final double step;
  final String unitLabel;
  final ValueChanged<double> onChanged;

  const _RangeSliderWithBubble({
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.unitLabel,
    required this.onChanged,
  });

  void _updateFromLocalX(double dx, double width) {
    const horizontalPad = 14.0;
    final usable = (width - horizontalPad * 2).clamp(1.0, double.infinity);
    final ratio = ((dx - horizontalPad) / usable).clamp(0.0, 1.0);
    final raw = min + ratio * (max - min);
    final snapped = ((raw / step).round() * step).clamp(min, max);
    onChanged(double.parse(snapped.toStringAsFixed(1)));
  }

  @override
  Widget build(BuildContext context) {
    final ratio = ((value - min) / (max - min)).clamp(0.0, 1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const pad = 14.0;
        final usable = width - pad * 2;
        final thumbX = pad + usable * ratio;
        const bubbleW = 62.0;
        final bubbleLeft = (thumbX - bubbleW / 2).clamp(0.0, width - bubbleW);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _updateFromLocalX(d.localPosition.dx, width),
          onHorizontalDragUpdate: (d) =>
              _updateFromLocalX(d.localPosition.dx, width),
          child: Column(
            children: [
              SizedBox(
                height: 46,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: bubbleLeft,
                      top: 0,
                      child: Container(
                        width: bubbleW,
                        padding: const EdgeInsets.symmetric(vertical: 2.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF47B1E),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${value.toStringAsFixed(1)} $unitLabel',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: pad,
                      right: pad,
                      top: 30,
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD5D9DF),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Positioned(
                      left: pad,
                      right: pad,
                      top: 29.2,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(
                          10,
                          (_) => Container(
                            width: 5.5,
                            height: 5.5,
                            decoration: const BoxDecoration(
                              color: Color(0xFFBFC5CE),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: pad,
                      width: (thumbX - pad).clamp(0.0, usable),
                      top: 29.5,
                      child: Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF47B1E),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Positioned(
                      left: thumbX - 10,
                      top: 22,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF47B1E),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.22),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${min.toStringAsFixed(1)} $unitLabel',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF162B49),
                    ),
                  ),
                  Text(
                    '${max.toStringAsFixed(1)} $unitLabel',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF162B49),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _OnboardingKycScreen extends StatefulWidget {
  final String initialName;
  final VoidCallback onCompleted;

  const _OnboardingKycScreen({
    required this.initialName,
    required this.onCompleted,
  });

  @override
  State<_OnboardingKycScreen> createState() => _OnboardingKycScreenState();
}

class _OnboardingKycScreenState extends State<_OnboardingKycScreen> {
  late TextEditingController _nameCtrl;
  final _mobileCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  String? _selectedCity;
  Uint8List? _photoBytes;
  String _photoBase64 = '';
  bool _livenessVerified = false;
  String _livenessMethod = '';
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
    final existing = RidovexaCloudService.instance.driverCity;
    if (existing.isNotEmpty) {
      _selectedCity = existing;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _refCtrl.dispose();
    super.dispose();
  }

  Future<void> _captureSelfie() async {
    try {
      final cloud = RidovexaCloudService.instance;
      if (cloud.faceLivenessEnabled) {
        final res = await cloud.captureLivenessSelfie();
        if (!mounted) return;
        if (res['ok'] == true) {
          final b64 = (res['photoBase64'] ?? '').toString().trim();
          if (b64.isEmpty) {
            setState(() => _error = 'Captured photo was empty. Please retry.');
            return;
          }
          final bytes = base64Decode(b64);
          setState(() {
            _photoBytes = bytes;
            _photoBase64 = b64;
            _livenessVerified = res['livenessVerified'] == true;
            _livenessMethod = (res['livenessMethod'] ?? 'blink_oval').toString();
            _error = null;
          });
        } else if (res['cancelled'] != true) {
          setState(
            () => _error =
                (res['error'] ?? 'Live face check failed. Please try again.')
                    .toString(),
          );
        }
        return;
      }

      final picked = await ImagePicker().pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 720,
        imageQuality: 78,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      setState(() {
        _photoBytes = bytes;
        _photoBase64 = base64Encode(bytes);
        _livenessVerified = false;
        _livenessMethod = 'manual_camera';
        _error = null;
      });
    } catch (e) {
      setState(() => _error = 'Camera error: $e');
    }
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final mobile = _mobileCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (name.length < 2) {
      setState(() => _error = 'Please enter your full name.');
      return;
    }
    if (mobile.length != 10) {
      setState(() => _error = 'Please enter a valid 10-digit mobile number.');
      return;
    }
    if ((_selectedCity ?? '').trim().isEmpty) {
      setState(() => _error = 'Please select your city.');
      return;
    }
    if (_photoBase64.isEmpty) {
      setState(
        () => _error = 'Please capture a real-time human selfie using camera.',
      );
      return;
    }
    if (RidovexaCloudService.instance.faceLivenessEnabled && !_livenessVerified) {
      setState(
        () => _error = 'Please complete Oval Live Face verification first.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final res = await RidovexaCloudService.instance.submitOnboarding(
      displayName: name,
      mobile: mobile,
      photoBase64: _photoBase64,
      referralCode: _refCtrl.text.trim(),
      city: _selectedCity!.trim(),
      livenessVerified: _livenessVerified,
      livenessMethod: _livenessMethod,
    );

    if (!mounted) return;
    setState(() => _submitting = false);
    if (res['ok'] == true) {
      widget.onCompleted();
    } else {
      setState(
        () => _error = (res['error'] ?? 'Could not save profile').toString(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF162B49),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Complete Driver Profile',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF162B49),
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Enter your real name, mobile number, and capture a live human selfie photo.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF5E6D82)),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: GestureDetector(
                      onTap: _captureSelfie,
                      child: Container(
                        width: 112,
                        height: 112,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFFF6F5F0),
                          border: Border.all(
                            color: _livenessVerified
                                ? const Color(0xFF16A34A)
                                : const Color(0xFFF47B1E),
                            width: 3,
                          ),
                        ),
                        child: _photoBytes != null
                            ? ClipOval(
                                child: Image.memory(
                                  _photoBytes!,
                                  fit: BoxFit.cover,
                                ),
                              )
                            : const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.camera_alt_rounded,
                                    color: Color(0xFFF47B1E),
                                    size: 32,
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'Take Selfie',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF162B49),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton.icon(
                      onPressed: _captureSelfie,
                      icon: Icon(
                        _livenessVerified
                            ? Icons.verified_user_rounded
                            : Icons.face_retouching_natural_rounded,
                        size: 18,
                        color: _livenessVerified
                            ? const Color(0xFF16A34A)
                            : const Color(0xFFF47B1E),
                      ),
                      label: Text(
                        _photoBytes == null
                            ? (RidovexaCloudService.instance.faceLivenessEnabled
                                  ? 'Open Oval Live Face Check'
                                  : 'Open Front Camera (Human Photo Only)')
                            : (_livenessVerified
                                  ? 'Live Human Verified ✓ (Retake)'
                                  : 'Retake Live Selfie'),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          color: _livenessVerified
                              ? const Color(0xFF16A34A)
                              : const Color(0xFF162B49),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Full Name *',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _mobileCtrl,
                    keyboardType: TextInputType.phone,
                    maxLength: 10,
                    decoration: const InputDecoration(
                      counterText: '',
                      labelText: '10-Digit Mobile Number *',
                      prefixIcon: Icon(Icons.phone_android_rounded),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Builder(
                    builder: (_) {
                      final cities = List<String>.from(
                        RidovexaCloudService.instance.cities,
                      );
                      if (_selectedCity != null &&
                          _selectedCity!.isNotEmpty &&
                          !cities.contains(_selectedCity)) {
                        cities.insert(0, _selectedCity!);
                      }
                      final safeVal =
                          (_selectedCity != null &&
                              cities.contains(_selectedCity))
                          ? _selectedCity
                          : null;
                      return DropdownButtonFormField<String>(
                        value: safeVal,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Select Your City *',
                          prefixIcon: Icon(Icons.location_city_rounded),
                          border: OutlineInputBorder(),
                        ),
                        items: cities
                            .map(
                              (c) => DropdownMenuItem<String>(
                                value: c,
                                child: Text(c),
                              ),
                            )
                            .toList(),
                        onChanged: (val) => setState(() => _selectedCity = val),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _refCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Referral Code (Optional)',
                      prefixIcon: Icon(Icons.card_giftcard_rounded),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: const TextStyle(
                        color: Colors.red,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF47B1E),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _submitting ? null : _submit,
                    child: Text(
                      _submitting ? 'Saving Profile...' : 'Save & Continue',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await RidovexaCloudService.instance.signOut();
                      widget.onCompleted();
                    },
                    child: const Text(
                      'Sign Out',
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoRejectedScreen extends StatefulWidget {
  final String reason;
  final VoidCallback onSupport;
  final VoidCallback onUploaded;

  const _PhotoRejectedScreen({
    required this.reason,
    required this.onSupport,
    required this.onUploaded,
  });

  @override
  State<_PhotoRejectedScreen> createState() => _PhotoRejectedScreenState();
}

class _PhotoRejectedScreenState extends State<_PhotoRejectedScreen> {
  bool _uploading = false;
  String? _error;

  Future<void> _captureAndUpload() async {
    try {
      final cloud = RidovexaCloudService.instance;
      String b64 = '';
      bool verified = false;
      String method = 'manual_camera';

      if (cloud.faceLivenessEnabled) {
        final livenessRes = await cloud.captureLivenessSelfie();
        if (!mounted) return;
        if (livenessRes['ok'] != true) {
          if (livenessRes['cancelled'] != true) {
            setState(
              () => _error =
                  (livenessRes['error'] ??
                          'Live face verification failed. Please retry.')
                      .toString(),
            );
          }
          return;
        }
        b64 = (livenessRes['photoBase64'] ?? '').toString().trim();
        verified = livenessRes['livenessVerified'] == true;
        method = (livenessRes['livenessMethod'] ?? 'blink_oval').toString();
        if (b64.isEmpty) {
          setState(() => _error = 'Captured photo was empty. Please retry.');
          return;
        }
      } else {
        final picked = await ImagePicker().pickImage(
          source: ImageSource.camera,
          preferredCameraDevice: CameraDevice.front,
          maxWidth: 720,
          imageQuality: 78,
        );
        if (picked == null) return;
        final bytes = await picked.readAsBytes();
        b64 = base64Encode(bytes);
      }

      setState(() {
        _uploading = true;
        _error = null;
      });
      final res = await cloud.reuploadSelfiePhoto(
        b64,
        livenessVerified: verified,
        livenessMethod: method,
      );
      if (!mounted) return;
      setState(() => _uploading = false);
      if (res['ok'] == true) {
        widget.onUploaded();
      } else {
        setState(() => _error = (res['error'] ?? 'Upload failed').toString());
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _uploading = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF162B49),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 400),
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.no_photography_rounded,
                    color: Colors.red,
                    size: 52,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Real Human Photo Required',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF162B49),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.reason,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF4B5563),
                      height: 1.4,
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: const TextStyle(
                        color: Colors.red,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF47B1E),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _uploading ? null : _captureAndUpload,
                      icon: const Icon(Icons.camera_front_rounded),
                      label: Text(
                        _uploading
                            ? 'Uploading...'
                            : 'Capture Real Human Selfie 📸',
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton(
                        onPressed: widget.onSupport,
                        child: const Text('Contact Support'),
                      ),
                      TextButton(
                        onPressed: () async {
                          await RidovexaCloudService.instance.signOut();
                          widget.onUploaded();
                        },
                        child: const Text(
                          'Sign Out',
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineSmartAreaSelector extends StatefulWidget {
  final String platformKey;
  final bool isPickup;
  final Color accentColor;
  final String hintText;
  final String selectedRaw;
  final String extraTokensPrefKey;
  final List<String> extraTokens;
  final TextEditingController? syncController;
  final VoidCallback onOpenMapSheet;
  final void Function(String joinedAreas, List<String> newExtraTokens)
      onAreasChanged;

  const _InlineSmartAreaSelector({
    super.key,
    required this.platformKey,
    required this.isPickup,
    required this.accentColor,
    required this.hintText,
    required this.selectedRaw,
    required this.extraTokensPrefKey,
    required this.extraTokens,
    required this.syncController,
    required this.onOpenMapSheet,
    required this.onAreasChanged,
  });

  @override
  State<_InlineSmartAreaSelector> createState() =>
      _InlineSmartAreaSelectorState();
}

class _InlineSmartAreaSelectorState extends State<_InlineSmartAreaSelector> {
  static const Color _navy = Color(0xFF162B49);
  static const Color _orange = Color(0xFFF47B1E);
  static const Color _green = Color(0xFF16A34A);

  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;
  bool _searching = false;
  bool _expanding = false;
  bool _expanded = false;
  late double _selectedKm;
  List<Map<String, dynamic>> _suggestions = [];
  String? _statusMsg;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _selectedKm = RidovexaCloudService.instance.locationDefaultRadiusKm;
    _expanded = _selectedAreas.isEmpty;
  }

  @override
  void didUpdateWidget(covariant _InlineSmartAreaSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.platformKey != widget.platformKey ||
        oldWidget.isPickup != widget.isPickup) {
      _debounce?.cancel();
      _searchCtrl.clear();
      _suggestions = [];
      _searching = false;
      _expanding = false;
      _expanded = _selectedAreas.isEmpty;
      _statusMsg = null;
      _errorMsg = null;
      _selectedKm = RidovexaCloudService.instance.locationDefaultRadiusKm;
    } else if (oldWidget.selectedRaw.trim().isEmpty &&
        widget.selectedRaw.trim().isNotEmpty) {
      _expanded = false;
    } else if (widget.selectedRaw.trim().isEmpty && !_expanded) {
      _expanded = true;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  List<String> get _selectedAreas {
    final out = <String>[];
    final seen = <String>{};
    for (final part in widget.selectedRaw.split(',')) {
      final t = part.trim();
      if (t.isNotEmpty && seen.add(t.toLowerCase())) {
        out.add(t);
      }
    }
    return out;
  }

  String _fmtKm(double v) =>
      v == v.roundToDouble() ? '${v.toInt()}km' : '${v.toStringAsFixed(1)}km';

  void _onSearchChanged(String raw) {
    _debounce?.cancel();
    final q = raw.trim();
    if (q.length < 2) {
      setState(() {
        _suggestions = [];
        _searching = false;
        _errorMsg = null;
      });
      return;
    }
    setState(() {
      _searching = true;
      _errorMsg = null;
      _statusMsg = null;
    });
    _debounce = Timer(const Duration(milliseconds: 200), () async {
      final res = await RidovexaCloudService.instance.suggestLocations(
        q,
        platform: widget.platformKey,
      );
      if (!mounted || _searchCtrl.text.trim() != q) return;
      setState(() {
        _searching = false;
        _suggestions = res;
      });
    });
  }

  Future<void> _persistTokens(List<String> tokens) async {
    if (widget.extraTokensPrefKey.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(widget.extraTokensPrefKey, tokens.join(','));
  }

  void _commit(List<String> areas, List<String> tokens) {
    final joined = areas.join(', ');
    if (widget.syncController != null && widget.syncController!.text != joined) {
      widget.syncController!.text = joined;
    }
    widget.onAreasChanged(joined, tokens);
  }

  Future<void> _selectSuggestionAndExpand(Map<String, dynamic> s) async {
    final cloud = RidovexaCloudService.instance;
    final name = (s['name'] ?? '').toString().trim();
    if (name.isEmpty || _expanding) return;
    final lat = num.tryParse('${s['lat']}')?.toDouble();
    final lng = num.tryParse('${s['lng']}')?.toDouble();

    setState(() {
      _expanding = true;
      _errorMsg = null;
      _statusMsg = null;
    });

    final mergedAreas = <String>[];
    final seenAreas = <String>{};
    void addArea(String a) {
      final clean = a.trim();
      if (clean.length >= 2 && seenAreas.add(clean.toLowerCase())) {
        mergedAreas.add(clean);
      }
    }

    for (final existing in _selectedAreas) {
      addArea(existing);
    }
    addArea(name);

    final mergedTokens = <String>{...widget.extraTokens};
    var addedCount = 1;

    if (cloud.smartLocationEnabled && lat != null && lng != null) {
      final res = await cloud.expandNearbyLocations(
        lat: lat,
        lng: lng,
        radiusKm: _selectedKm,
        name: name,
        platform: widget.platformKey,
      );
      if (!mounted) return;
      if (res['ok'] == true) {
        final rawAreas = (res['areas'] is List)
            ? (res['areas'] as List)
                .map((e) => e is Map ? (e['name'] ?? '').toString() : '$e')
                .toList()
            : <String>[];
        final cap = cloud.locationMaxAreas;
        for (final a in rawAreas.take(cap)) {
          final before = mergedAreas.length;
          addArea(a);
          if (mergedAreas.length > before) addedCount++;
        }
        if (cloud.pincodeAliasEnabled) {
          for (final k in const ['pincodes', 'aliases']) {
            if (res[k] is List) {
              for (final item in (res[k] as List)) {
                final v = item.toString().trim();
                if (v.isNotEmpty) mergedTokens.add(v);
              }
            }
          }
        }
      } else {
        setState(() {
          _errorMsg = (res['error'] ??
                  'Could not load nearby areas; added "$name" only')
              .toString();
        });
      }
    }

    final finalTokens = mergedTokens.toList();
    await _persistTokens(finalTokens);
    if (!mounted) return;

    _searchCtrl.clear();
    setState(() {
      _expanding = false;
      _searching = false;
      _expanded = false;
      _suggestions = [];
      _statusMsg =
          '✓ $name (+${addedCount > 1 ? "${addedCount - 1} nearby, ${_fmtKm(_selectedKm)}" : "added"})';
    });
    _commit(mergedAreas, finalTokens);
  }

  Future<void> _addManualInput() async {
    final raw = _searchCtrl.text.trim();
    if (raw.isEmpty) return;
    final current = _selectedAreas;
    final seen = current.map((e) => e.toLowerCase()).toSet();
    final updated = <String>[...current];
    var added = 0;
    for (final part in raw.split(',')) {
      final clean = part.trim();
      if (clean.length >= 2 && seen.add(clean.toLowerCase())) {
        updated.add(clean);
        added++;
      }
    }
    _searchCtrl.clear();
    setState(() {
      _suggestions = [];
      _searching = false;
      if (updated.isNotEmpty) _expanded = false;
      if (added > 0) _statusMsg = '✓ $added area added';
    });
    _commit(updated, widget.extraTokens);
  }

  Future<void> _removeArea(String target) async {
    final remaining = _selectedAreas
        .where((a) => a.toLowerCase() != target.toLowerCase())
        .toList();
    final nextTokens = remaining.isEmpty ? <String>[] : widget.extraTokens;
    if (remaining.isEmpty) {
      await _persistTokens(const []);
    }
    if (!mounted) return;
    setState(() {
      _statusMsg = null;
      if (remaining.isEmpty) _expanded = true;
    });
    _commit(remaining, nextTokens);
  }

  Future<void> _clearAll() async {
    _debounce?.cancel();
    _searchCtrl.clear();
    await _persistTokens(const []);
    if (!mounted) return;
    setState(() {
      _suggestions = [];
      _searching = false;
      _expanded = true;
      _statusMsg = null;
      _errorMsg = null;
    });
    _commit(const [], const []);
  }

  void _showPincodesDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text(
          '📮 Synced Pincodes & OSM Aliases',
          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900),
        ),
        content: SingleChildScrollView(
          child: Text(
            widget.extraTokens.join(', '),
            style: const TextStyle(fontSize: 12.5, height: 1.45),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cloud = RidovexaCloudService.instance;
    final areas = _selectedAreas;
    final presets = cloud.locationRadiusPresets;
    final activeKm = cloud.locationAllowDriverRadius
        ? _selectedKm
        : cloud.locationDefaultRadiusKm;
    final typedQ = _searchCtrl.text.trim();
    final showBody = _expanded || areas.isEmpty;

    if (!showBody) {
      final leadLabel = areas.length == 1
          ? areas.first
          : '${areas.first} +${areas.length - 1}';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 7),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: _green.withOpacity(0.35)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: _green,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '$leadLabel (${areas.length} areas • ${_fmtKm(activeKm)})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.4,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF065F46),
                    ),
                  ),
                ),
                if (widget.extraTokens.isNotEmpty && cloud.pincodeAliasEnabled) ...[
                  const SizedBox(width: 4),
                  GestureDetector(
                    onTap: () => _showPincodesDialog(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: _green.withOpacity(0.3)),
                      ),
                      child: Text(
                        '${widget.extraTokens.length}p',
                        style: const TextStyle(
                          fontSize: 9.8,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF065F46),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 6),
                InkWell(
                  onTap: () => setState(() => _expanded = true),
                  borderRadius: BorderRadius.circular(7),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _navy,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.visibility_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Show',
                          style: TextStyle(
                            fontSize: 10.8,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                InkWell(
                  onTap: _clearAll,
                  borderRadius: BorderRadius.circular(7),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: Color(0xFFDC2626),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                onChanged: _onSearchChanged,
                onSubmitted: (_) => _addManualInput(),
                textInputAction: TextInputAction.search,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                  hintText: 'Type 3-4 letters (hood, yesh, maha)...',
                  hintStyle: const TextStyle(
                    fontSize: 11.8,
                    color: Color(0xFF9CA3AF),
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: widget.accentColor,
                  ),
                  suffixIcon: typedQ.isEmpty
                      ? null
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (typedQ.length >= 2)
                              IconButton(
                                tooltip: 'Add manually',
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 28,
                                  minHeight: 28,
                                ),
                                icon: const Icon(
                                  Icons.add_circle_rounded,
                                  size: 18,
                                  color: _green,
                                ),
                                onPressed: _addManualInput,
                              ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                              icon: const Icon(Icons.close_rounded, size: 17),
                              onPressed: () => setState(() {
                                _searchCtrl.clear();
                                _suggestions = [];
                                _searching = false;
                                _errorMsg = null;
                              }),
                            ),
                          ],
                        ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: const BorderSide(color: _navy, width: 1.5),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 7),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _orange,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              onPressed: widget.onOpenMapSheet,
              icon: const Icon(Icons.hub_rounded, size: 15),
              label: const Text(
                'Hubs',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        if (cloud.smartLocationEnabled) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      const Text(
                        'Radius:',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: _navy,
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (cloud.locationAllowDriverRadius)
                        for (final km in presets)
                          Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => setState(() => _selectedKm = km),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: activeKm == km ? _navy : Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: activeKm == km
                                        ? _navy
                                        : const Color(0xFFD1D5DB),
                                  ),
                                ),
                                child: Text(
                                  _fmtKm(km),
                                  style: TextStyle(
                                    fontSize: 10.8,
                                    fontWeight: FontWeight.w800,
                                    color: activeKm == km ? Colors.white : _navy,
                                  ),
                                ),
                              ),
                            ),
                          )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3F4F6),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Fixed ${_fmtKm(activeKm)} • Auto-Expand',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: _navy,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (areas.isNotEmpty) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: () => setState(() => _expanded = false),
                  borderRadius: BorderRadius.circular(7),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: _navy.withOpacity(0.2)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.visibility_off_rounded,
                          size: 13,
                          color: _navy,
                        ),
                        SizedBox(width: 3),
                        Text(
                          'Hide',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: _navy,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
        if (_searching || _expanding) ...[
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: const LinearProgressIndicator(
              minHeight: 2.5,
              color: _orange,
              backgroundColor: Color(0xFFFED7AA),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            _expanding
                ? 'Adding nearby areas within ${_fmtKm(activeKm)}...'
                : 'Searching OpenStreetMap areas...',
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF6B7280),
            ),
          ),
        ],
        if (_suggestions.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            constraints: const BoxConstraints(maxHeight: 205),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: _navy.withOpacity(0.18)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 8,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: _suggestions.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, idx) {
                final s = _suggestions[idx];
                return InkWell(
                  onTap: _expanding ? null : () => _selectSuggestionAndExpand(s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.location_on_rounded,
                          color: _orange,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (s['name'] ?? '').toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.6,
                                  fontWeight: FontWeight.w800,
                                  color: _navy,
                                ),
                              ),
                              if ((s['displayName'] ?? '').toString().isNotEmpty)
                                Text(
                                  (s['displayName'] ?? '').toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: Color(0xFF6B7280),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(
                              color: _green.withOpacity(0.35),
                            ),
                          ),
                          child: Text(
                            '+ ${_fmtKm(activeKm)}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              color: _green,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ] else if (!_searching && !_expanding && typedQ.length >= 3) ...[
          const SizedBox(height: 5),
          InkWell(
            onTap: _addManualInput,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.add_location_alt_rounded,
                      size: 16, color: _navy),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'No map area match — tap to add "$typedQ" manually',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _navy,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if ((_statusMsg ?? '').isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(
            _statusMsg!,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: _green,
            ),
          ),
        ],
        if ((_errorMsg ?? '').isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(
            _errorMsg!,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Colors.red,
            ),
          ),
        ],
        if (areas.isNotEmpty || widget.extraTokens.isNotEmpty) ...[
          const SizedBox(height: 7),
          Row(
            children: [
              Text(
                'Selected Areas (${areas.length})',
                style: const TextStyle(
                  fontSize: 11.2,
                  fontWeight: FontWeight.w900,
                  color: _navy,
                ),
              ),
              if (widget.extraTokens.isNotEmpty &&
                  cloud.pincodeAliasEnabled) ...[
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () {
                    showDialog<void>(
                      context: context,
                      builder: (dCtx) => AlertDialog(
                        title: const Text(
                          '📮 Synced Pincodes & OSM Aliases',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        content: SingleChildScrollView(
                          child: Text(
                            widget.extraTokens.join(', '),
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.45,
                            ),
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dCtx),
                            child: const Text('OK'),
                          ),
                        ],
                      ),
                    );
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: const Color(0xFF10B981).withOpacity(0.35),
                      ),
                    ),
                    child: Text(
                      '📮 ${widget.extraTokens.length} pins',
                      style: const TextStyle(
                        fontSize: 9.8,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF065F46),
                      ),
                    ),
                  ),
                ),
              ],
              const Spacer(),
              InkWell(
                onTap: _clearAll,
                borderRadius: BorderRadius.circular(6),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text(
                    'Clear All',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Colors.red,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: areas.map((area) {
              return InputChip(
                label: Text(
                  area,
                  style: const TextStyle(
                    fontSize: 11.2,
                    fontWeight: FontWeight.w700,
                    color: _navy,
                  ),
                ),
                deleteIcon: const Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: Color(0xFFDC2626),
                ),
                onDeleted: () => _removeArea(area),
                onPressed: () => _removeArea(area),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor: const Color(0xFFFFF7ED),
                side: BorderSide(color: _orange.withOpacity(0.45)),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}
