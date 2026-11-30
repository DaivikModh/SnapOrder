/**
 * Dream Thali Culinary Translation Service
 * Built-in domain-specific translation dictionary and rule-based pipeline
 * for English -> Hindi ('hi') and Gujarati ('gu') menu items, thalis, and add-ons.
 */

const EXACT_PHRASES = {
  "special kathiyawadi thali": {
    hi: "स्पेशल काठियावाड़ी थाली",
    gu: "સ્પેશિયલ કાઠિયાવાડી થાળી",
  },
  "executive punjabi thali": {
    hi: "एग्जीक्यूटिव पंजाबी थाली",
    gu: "એક્ઝિક્યુટિવ પંજાબી થાળી",
  },
  "lite diet thali": {
    hi: "लाइट डाइट थाली",
    gu: "લાઇટ ડાયેટ થાળી",
  },
  "premium royal punjabi thali": {
    hi: "प्रीमियम रॉयल पंजाबी थाली",
    gu: "પ્રીમિયમ રોયલ પંજાબી થાળી",
  },
  "phulka roti": {
    hi: "फुल्का रोटी",
    gu: "ફુલકા રોટલી",
  },
  "extra ghee phulka roti": {
    hi: "अतिरिक्त घी फुल्का रोटी",
    gu: "વધારાની ઘી વાળી ફુલકા રોટલી",
  },
  "sev tameta": {
    hi: "सेव टमाटर",
    gu: "સેવ ટામેટા",
  },
  "sev tameta nu shaak": {
    hi: "सेव टमाटर की सब्ज़ी",
    gu: "સેવ ટામેટાનું શાક",
  },
  "dal fry": {
    hi: "दाल फ्राई",
    gu: "દાળ ફ્રાય",
  },
  "steamed jeera rice": {
    hi: "जीरा राइस",
    gu: "જીરા રાઇસ",
  },
  "masala chaas": {
    hi: "मसाला छाछ",
    gu: "મસાલા છાશ",
  },
  "gulab jamun": {
    hi: "गुलाब जामुन",
    gu: "ગુલાબ જાંબુ",
  },
  "gulab jamun (2 pcs)": {
    hi: "गुलाब जामुन (2 नग)",
    gu: "ગુલાબ જાંબુ (2 નંગ)",
  },
  "butter paneer": {
    hi: "बटर पनीर",
    gu: "બટર પનીર",
  },
  "paneer butter masala": {
    hi: "पनीर बटर मसाला",
    gu: "પનીર બટર મસાલા",
  },
  "dal makhani": {
    hi: "दाल मखनी",
    gu: "દાળ મખની",
  },
  "butter naan": {
    hi: "बटर नान",
    gu: "બટર નાન",
  },
  "green salad": {
    hi: "हरा सलाद",
    gu: "લીલું સલાડ",
  },
  "roasted papad": {
    hi: "सिका हुआ पापड़",
    gu: "શેકેલો પાપડ",
  },
  "daily thali": {
    hi: "दैनिक थाली",
    gu: "દૈનિક થાળી",
  },
  "standard lunch thali": {
    hi: "मानक दोपहर की थाली",
    gu: "સ્ટાન્ડર્ડ બપોરની થાળી",
  },
};

const WORD_DICTIONARY = {
  thali: { hi: "थाली", gu: "થાળી" },
  thalis: { hi: "थालियां", gu: "થાળીઓ" },
  special: { hi: "स्पेशल", gu: "સ્પેશિયલ" },
  kathiyawadi: { hi: "काठियावाड़ी", gu: "કાઠિયાવાડી" },
  gujarati: { hi: "गुजराती", gu: "ગુજરાતી" },
  punjabi: { hi: "पंजाबी", gu: "પંજાબી" },
  executive: { hi: "एग्जीक्यूटिव", gu: "એક્ઝિક્યુટિવ" },
  premium: { hi: "प्रीमियम", gu: "પ્રીમિયમ" },
  royal: { hi: "शाही", gu: "શાહી" },
  lite: { hi: "लाइट", gu: "લાઇટ" },
  diet: { hi: "डाइट", gu: "ડાયેટ" },
  daily: { hi: "दैनिक", gu: "દૈનિક" },
  standard: { hi: "मानक", gu: "સ્ટાન્ડર્ડ" },
  unlimited: { hi: "अनलिमिटेड", gu: "અનલિમિટેડ" },
  lunch: { hi: "दोपहर का भोजन", gu: "બપોરનું ભોજન" },
  dinner: { hi: "रात का भोजन", gu: "સાંજનું ભોજન" },
  pack: { hi: "पैक", gu: "પેક" },
  meal: { hi: "भोजन", gu: "ભોજન" },

  roti: { hi: "रोटी", gu: "રોટલી" },
  rotis: { hi: "रोटियां", gu: "રોટલીઓ" },
  phulka: { hi: "फुल्का", gu: "ફુલકા" },
  chapati: { hi: "चपाती", gu: "ચપાતી" },
  bhakri: { hi: "भाखरी", gu: "ભાખરી" },
  thepla: { hi: "थेपला", gu: "થેપલા" },
  paratha: { hi: "पराठा", gu: "પરોઠા" },
  puri: { hi: "पूरी", gu: "પૂરી" },
  naan: { hi: "नान", gu: "નાન" },
  butter: { hi: "बटर", gu: "બટર" },
  ghee: { hi: "घी", gu: "ઘી" },

  dal: { hi: "दाल", gu: "દાળ" },
  kadhi: { hi: "कढ़ी", gu: "કઢી" },
  makhani: { hi: "मखनी", gu: "મખની" },
  fry: { hi: "फ्राई", gu: "ફ્રાય" },
  tadka: { hi: "तड़का", gu: "તડકા" },
  sambhar: { hi: "सांभर", gu: "સંભાર" },

  sabzi: { hi: "सब्ज़ी", gu: "શાક" },
  shaak: { hi: "सब्ज़ी", gu: "શાક" },
  curry: { hi: "करी", gu: "કરી" },
  paneer: { hi: "पनीर", gu: "પનીર" },
  tikka: { hi: "टिक्का", gu: "ટિક્કા" },
  masala: { hi: "मसाला", gu: "મસાલા" },
  sev: { hi: "सेव", gu: "સેવ" },
  tameta: { hi: "टमाटर", gu: "ટામેટા" },
  tomato: { hi: "टमाटर", gu: "ટામેટા" },
  aloo: { hi: "आलू", gu: "બટાકા" },
  potato: { hi: "आलू", gu: "બટાકા" },
  gobi: { hi: "गोभी", gu: "ફ્લાવર" },
  matar: { hi: "मटर", gu: "વટાણા" },
  peas: { hi: "मटर", gu: "વટાણા" },
  chana: { hi: "चना", gu: "ચણા" },
  chole: { hi: "छोले", gu: "છોલે" },
  rajma: { hi: "राजमा", gu: "રાજમા" },
  palak: { hi: "पालक", gu: "પાલક" },
  methi: { hi: "मेथी", gu: "મેથી" },
  bhindi: { hi: "भिंडी", gu: "ભીંડા" },
  baingan: { hi: "बैंगन", gu: "રીંગણ" },
  ringna: { hi: "बैंगन", gu: "રીંગણ" },
  bhartha: { hi: "भर्ता", gu: "ઓળો" },
  olo: { hi: "भर्ता", gu: "ઓળો" },
  undhiyu: { hi: "उंधियू", gu: "ઉંધીયું" },
  mix: { hi: "मिक्स", gu: "મિક્સ" },
  veg: { hi: "वेजिटेबल", gu: "વેજ" },
  vegetable: { hi: "सब्ज़ी", gu: "શાકભાજી" },

  rice: { hi: "चावल", gu: "ભાત" },
  jeera: { hi: "जीरा", gu: "જીરું" },
  steamed: { hi: "सादा", gu: "સાદો" },
  pulao: { hi: "पुलाव", gu: "પુલાવ" },
  biryani: { hi: "बिरयानी", gu: "બિરયાની" },
  khichdi: { hi: "खिचड़ी", gu: "ખીચડી" },

  chaas: { hi: "छाछ", gu: "છાશ" },
  buttermilk: { hi: "छाछ", gu: "છાશ" },
  curd: { hi: "दही", gu: "દહીં" },
  dahi: { hi: "दही", gu: "દહીં" },
  raita: { hi: "रायता", gu: "રાયતું" },
  salad: { hi: "सलाद", gu: "સલાડ" },
  papad: { hi: "पापड़", gu: "પાપડ" },
  pickle: { hi: "अचार", gu: "અથાણું" },
  achar: { hi: "अचार", gu: "અથાણું" },
  chutney: { hi: "चटनी", gu: "ચટણી" },

  gulab: { hi: "गुलाब", gu: "ગુલાબ" },
  jamun: { hi: "जामुन", gu: "જાંબુ" },
  sweet: { hi: "मिठाई", gu: "મીઠાઈ" },
  shrikhand: { hi: "श्रीखंड", gu: "શ્રીખંડ" },
  kheer: { hi: "खीर", gu: "ખીર" },
  halwa: { hi: "हलवा", gu: "શીરો" },
  shiro: { hi: "हलवा", gu: "શીરો" },
  laddoo: { hi: "लड्डू", gu: "લાડુ" },
  lassi: { hi: "लस्सी", gu: "લસ્સી" },
  water: { hi: "पानी", gu: "પાણી" },

  extra: { hi: "अतिरिक्त", gu: "વધારાની" },
  fresh: { hi: "ताज़ा", gu: "તાજું" },
  hot: { hi: "गरम", gu: "ગરમ" },
  cold: { hi: "ठंडा", gu: "ઠંડું" },
  rich: { hi: "स्वादिष्ट", gu: "સ્વાદિષ્ટ" },
  with: { hi: "के साथ", gu: "સાથે" },
  and: { hi: "और", gu: "અને" },
};

function translateText(text, lang) {
  if (!text || typeof text !== "string") return text;
  if (!["hi", "gu"].includes(lang)) return text;

  const normalized = text.trim().toLowerCase();

  // Check exact phrases first
  if (EXACT_PHRASES[normalized] && EXACT_PHRASES[normalized][lang]) {
    return EXACT_PHRASES[normalized][lang];
  }

  // Word-by-word compound translation
  const tokens = text.split(/(\s+|[(),\-/])/);
  let translatedTokens = tokens.map((token) => {
    const clean = token.toLowerCase();
    if (WORD_DICTIONARY[clean] && WORD_DICTIONARY[clean][lang]) {
      return WORD_DICTIONARY[clean][lang];
    }
    return token;
  });

  const result = translatedTokens.join("");
  return result.trim() ? result : text;
}

function translateDish(nameEn, descEn = "") {
  return {
    hi: {
      name: translateText(nameEn, "hi"),
      description: descEn ? translateText(descEn, "hi") : null,
    },
    gu: {
      name: translateText(nameEn, "gu"),
      description: descEn ? translateText(descEn, "gu") : null,
    },
  };
}

async function ensureTranslations(client, contentType, contentId, nameEn, descEn = "") {
  if (!contentId || !nameEn) return;

  const translations = translateDish(nameEn, descEn);

  for (const lang of ["hi", "gu"]) {
    const t = translations[lang];
    if (t && t.name) {
      await client.query(
        `INSERT INTO content_translations 
          (content_type, content_id, language_code, translated_name, translated_description, translation_source, is_reviewed)
         VALUES ($1, $2, $3, $4, $5, 'machine', TRUE)
         ON CONFLICT (content_type, content_id, language_code)
         DO UPDATE SET 
           translated_name = EXCLUDED.translated_name,
           translated_description = EXCLUDED.translated_description,
           updated_at = NOW()`,
        [contentType, contentId, lang, t.name, t.description]
      );
    }
  }
}

async function backfillTranslations(pool) {
  try {
    const client = pool.getClient ? await pool.getClient() : (pool.connect ? await pool.connect() : pool);
    try {
      // 1. Food items
      const foodItems = await client.query("SELECT id, name_en, description_en FROM food_items");
      for (const item of foodItems.rows) {
        await ensureTranslations(client, "food_item", item.id, item.name_en, item.description_en);
      }

      // 2. Thali templates
      const templates = await client.query("SELECT id, name_en, description FROM thali_templates");
      for (const t of templates.rows) {
        await ensureTranslations(client, "thali_template", t.id, t.name_en, t.description);
      }

      // 3. Daily menu items
      const dmis = await client.query("SELECT id, name_en_snapshot FROM daily_menu_items");
      for (const dmi of dmis.rows) {
        await ensureTranslations(client, "daily_menu_item", dmi.id, dmi.name_en_snapshot);
      }

      // 4. Daily menu item components
      const dmcs = await client.query("SELECT id, component_name_snapshot FROM daily_menu_item_components");
      for (const dmc of dmcs.rows) {
        await ensureTranslations(client, "daily_menu_item_component", dmc.id, dmc.component_name_snapshot);
      }
    } finally {
      client.release();
    }
  } catch (err) {
    console.error("Error backfilling translations:", err);
  }
}

module.exports = {
  translateText,
  translateDish,
  ensureTranslations,
  backfillTranslations,
};
