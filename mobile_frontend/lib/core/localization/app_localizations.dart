import 'package:flutter/material.dart';

class AppLocalizations {
  final Locale locale;

  AppLocalizations(this.locale);

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizations(const Locale('en'));
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static final Map<String, Map<String, String>> _localizedValues = {
    'en': {
      'app_title': 'SnapOrder Tiffin',
      'login': 'Sign In',
      'register': 'Create Account',
      'phone': 'Phone Number',
      'password': 'Password',
      'name': 'Full Name',
      'role': 'Role',
      'customer': 'Customer',
      'owner': 'Restaurant Owner',
      'admin': 'Platform Admin',
      'switch_language': 'Change Language',
      'english': 'English',
      'hindi': 'हिन्दी',
      'gujarati': 'ગુજરાતી',
      'today_menu': "Today's Published Menu",
      'order_now': 'Order Now',
      'no_menu_published': "Today's menu has not been published yet.",
      'choose_restaurant': 'Select your Tiffin Service',
      'linked_restaurant': 'Linked Tiffin Service',
      'customize_thali': 'Customize Thali',
      'add_ons': 'Extra Add-ons',
      'cart': 'My Order Cart',
      'delivery_address': 'Delivery Address',
      'add_address': 'Add New Address',
      'cash_on_delivery': 'Cash on Delivery (COD)',
      'online_upi': 'Online UPI Payment',
      'place_order': 'Confirm Order',
      'order_placed_success': 'Your order has been placed successfully!',
      'my_orders': 'Order History',
      'status_pending': 'Pending',
      'status_delivered': 'Delivered',
      'status_cancelled': 'Cancelled',
      'payment_pending': 'Payment Pending',
      'payment_paid': 'Payment Paid',
      'payment_verification_pending': 'Payment Verification Pending',
      'cancel_order_info': 'To cancel this order, please call the restaurant directly:',
      'call_restaurant': 'Call Restaurant',
      'delivered_and_payment_received': 'Delivered & Payment Received',
      'mark_as_delivered': 'Mark as Delivered',
      'verify_upi': 'Verify UPI Payment',
      'cancel_order': 'Cancel Order',
      'daily_reports': 'Daily Sales Reports',
      'gross_value': 'Gross Order Value',
      'collected_sales': 'Collected Sales',
      'publish_menu': 'Publish Today’s Menu',
      'create_draft': 'Create Draft Menu',
      'copy_previous_day': 'Copy Previous Day',
      'thali_templates': 'Thali Templates',
      'catalogue_items': 'Catalogue Items',
      'pending_restaurants': 'Pending Restaurant Approvals',
      'approve_restaurant': 'Approve Restaurant',
      'verify_restaurant_upi': 'Verify UPI ID',
      'platform_stats': 'Platform Statistics',
      'logout': 'Sign Out',
    },
    'hi': {
      'app_title': 'स्नैपऑर्डर टिफिन',
      'login': 'साइन इन करें',
      'register': 'नया खाता बनाएं',
      'phone': 'फ़ोन नंबर',
      'password': 'पासवर्ड',
      'name': 'पूरा नाम',
      'role': 'भूमिका',
      'customer': 'ग्राहक',
      'owner': 'रेस्टोरेंट संचालक',
      'admin': 'प्लेटफ़ॉर्म एडमिन',
      'switch_language': 'भाषा बदलें',
      'english': 'English',
      'hindi': 'हिन्दी',
      'gujarati': 'ગુજરાતી',
      'today_menu': 'आज का प्रकाशित मेनू',
      'order_now': 'ऑर्डर करें',
      'no_menu_published': 'आज का मेनू अभी प्रकाशित नहीं हुआ है।',
      'choose_restaurant': 'अपनी टिफिन सेवा चुनें',
      'linked_restaurant': 'जुड़ी हुई टिफिन सेवा',
      'customize_thali': 'थाली अनुकूलित करें',
      'add_ons': 'अतिरिक्त सामान (ऐड-ऑन)',
      'cart': 'ऑर्डर कार्ट',
      'delivery_address': 'डिलीवरी का पता',
      'add_address': 'नया पता जोड़ें',
      'cash_on_delivery': 'कैश ऑन डिलीवरी (COD)',
      'online_upi': 'ऑनलाइन यूपीआई भुगतान',
      'place_order': 'ऑर्डर पक्का करें',
      'order_placed_success': 'आपका ऑर्डर सफलतापूर्वक दर्ज हो गया है!',
      'my_orders': 'ऑर्डर इतिहास',
      'status_pending': 'लंबित (Pending)',
      'status_delivered': 'डिलीवर हो गया',
      'status_cancelled': 'रद्द किया गया',
      'payment_pending': 'भुगतान लंबित',
      'payment_paid': 'भुगतान प्राप्त हुआ',
      'payment_verification_pending': 'भुगतान सत्यापन लंबित',
      'cancel_order_info': 'ऑर्डर रद्द करने के लिए कृपया सीधे रेस्टोरेंट से संपर्क करें:',
      'call_restaurant': 'रेस्टोरेंट को कॉल करें',
      'delivered_and_payment_received': 'डिलीवर हुआ और कैश प्राप्त हुआ',
      'mark_as_delivered': 'डिलीवर मार्क करें',
      'verify_upi': 'यूपीआई भुगतान सत्यापित करें',
      'cancel_order': 'ऑर्डर रद्द करें',
      'daily_reports': 'दैनिक बिक्री रिपोर्ट',
      'gross_value': 'कुल ऑर्डर मूल्य',
      'collected_sales': 'प्राप्त बिक्री (कैश/यूपीआई)',
      'publish_menu': 'आज का मेनू प्रकाशित करें',
      'create_draft': 'ड्राफ्ट मेनू बनाएं',
      'copy_previous_day': 'पिछले दिन का मेनू कॉपी करें',
      'thali_templates': 'थाली टेम्पलेट',
      'catalogue_items': 'कैटलॉग आइटम',
      'pending_restaurants': 'स्वीकृति के लिए लंबित रेस्टोरेंट',
      'approve_restaurant': 'रेस्टोरेंट स्वीकृत करें',
      'verify_restaurant_upi': 'यूपीआई आईडी सत्यापित करें',
      'platform_stats': 'प्लेटफ़ॉर्म सांख्यिकी',
      'logout': 'साइन आउट',
    },
    'gu': {
      'app_title': 'સ્નેપઓર્ડર ટિફિન',
      'login': 'સાઇન ઇન કરો',
      'register': 'નવું ખાતું બનાવો',
      'phone': 'ફોન નંબર',
      'password': 'પાસવર્ડ',
      'name': 'પૂરું નામ',
      'role': 'રોલ',
      'customer': 'ગ્રાહક',
      'owner': 'રેસ્ટોરન્ટ માલિક',
      'admin': 'પ્લેટફોર્મ એડમિન',
      'switch_language': 'ભાષા બદલો',
      'english': 'English',
      'hindi': 'हिन्दी',
      'gujarati': 'ગુજરાતી',
      'today_menu': 'આજનું મેનૂ',
      'order_now': 'ઓર્ડર કરો',
      'no_menu_published': 'આજનું મેનૂ હજી પ્રકાશિત થયું નથી.',
      'choose_restaurant': 'તમારી ટિફિન સેવા પસંદ કરો',
      'linked_restaurant': 'જોડાયેલ ટિફિન સર્વિસ',
      'customize_thali': 'થાળી કસ્ટમાઇઝ કરો',
      'add_ons': 'વધારાની વસ્તુઓ (એડ-ઓન)',
      'cart': 'ઓર્ડર કાર્ટ',
      'delivery_address': 'ડિલિવરી સરનામું',
      'add_address': 'નવું સરનામું ઉમેરો',
      'cash_on_delivery': 'કેશ ઓન ડિલિવરી (COD)',
      'online_upi': 'ઓનલાઇન યુપીઆઈ ચૂકવણી',
      'place_order': 'ઓર્ડર કન્ફર્મ કરો',
      'order_placed_success': 'તમારો ઓર્ડર સફળતાપૂર્વક નોંધાયો છે!',
      'my_orders': 'ઓર્ડર હિસ્ટ્રી',
      'status_pending': 'પેન્ડિંગ (બાકી)',
      'status_delivered': 'ડિલિવર થયેલ',
      'status_cancelled': 'રદ થયેલ',
      'payment_pending': 'ચૂકવણી બાકી',
      'payment_paid': 'ચૂકવણી મળી ગઈ',
      'payment_verification_pending': 'ચૂકવણી વેરિફિકેશન બાકી',
      'cancel_order_info': 'ઓર્ડર રદ કરવા માટે કૃપા કરીને રેસ્ટોરન્ટને સીધો ફોન કરો:',
      'call_restaurant': 'રેસ્ટોરન્ટને ફોન કરો',
      'delivered_and_payment_received': 'ડિલિવર થયું અને કેશ મળી ગઈ',
      'mark_as_delivered': 'ડિલિવર તરીકે માર્ક કરો',
      'verify_upi': 'યુપીઆઈ ચૂકવણી ચકાસો',
      'cancel_order': 'ઓર્ડર રદ કરો',
      'daily_reports': 'દૈનિક વેચાણ રિપોર્ટ',
      'gross_value': 'કુલ ઓર્ડર કિંમત',
      'collected_sales': 'મળેલી આવક',
      'publish_menu': 'આજનું મેનૂ પબ્લિશ કરો',
      'create_draft': 'ડ્રાફ્ટ મેનૂ બનાવો',
      'copy_previous_day': 'ગઈકાલનું મેનૂ કૉપી કરો',
      'thali_templates': 'થાળી ટેમ્પલેટ્સ',
      'catalogue_items': 'કેટલોગ આઇટમ્સ',
      'pending_restaurants': 'મંજૂરી માટે પેન્ડિંગ રેસ્ટોરન્ટ્સ',
      'approve_restaurant': 'રેસ્ટોરન્ટ મંજૂર કરો',
      'verify_restaurant_upi': 'યુપીઆઈ આઈડી વેરિફાય કરો',
      'platform_stats': 'પ્લેટફોર્મ આંકડા',
      'logout': 'સાઇન આઉટ',
    },
  };

  String translate(String key) {
    final langCode = locale.languageCode;
    return _localizedValues[langCode]?[key] ??
        _localizedValues['en']?[key] ??
        key;
  }
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => ['en', 'hi', 'gu'].contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async {
    return AppLocalizations(locale);
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
