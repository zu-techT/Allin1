'use strict';

const fs = require('fs');
const path = require('path');
const db = require('./db');

let LOCAL_CATALOG = [];
try {
  const catalogPath = path.join(__dirname, 'indian_localities.json');
  if (fs.existsSync(catalogPath)) {
    const parsed = JSON.parse(fs.readFileSync(catalogPath, 'utf8'));
    if (Array.isArray(parsed)) {
      LOCAL_CATALOG = parsed.map((item) => ({
        ...item,
        nameLower: String(item.name || '').toLowerCase(),
        aliasesLower: Array.isArray(item.aliases)
          ? item.aliases.map((a) => String(a || '').toLowerCase()).filter(Boolean)
          : [],
      }));
    }
  }
} catch (_) {
  LOCAL_CATALOG = [];
}

const OSM_USER_AGENT = 'RIDOVEXA-App/1.4 (support@zutech.online)';

const OVERPASS_ENDPOINTS = [
  'https://overpass-api.de/api/interpreter',
  'https://overpass.kumi.systems/api/interpreter',
  'https://maps.mail.ru/osm/tools/overpass/api/interpreter',
  'https://overpass.private.coffee/api/interpreter',
];

const PLACE_PRIORITY = {
  suburb: 1,
  neighbourhood: 2,
  quarter: 3,
  city_district: 4,
  locality: 5,
  town: 6,
  village: 7,
  city: 8,
  residential: 9,
  industrial: 10,
  commercial: 11,
};

function haversineKm(lat1, lon1, lat2, lon2) {
  const R = 6371;
  const toRad = (deg) => (deg * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLon = toRad(lon2 - lon1);
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLon / 2) * Math.sin(dLon / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return Math.round(R * c * 100) / 100;
}

function parseRadiusPresets(raw) {
  const nums = String(raw || '2,5,6,10')
    .split(',')
    .map((s) => Number.parseFloat(s.trim()))
    .filter((n) => Number.isFinite(n) && n >= 1 && n <= 25);
  const uniq = Array.from(new Set(nums.map((n) => Math.round(n * 10) / 10)));
  return (uniq.length > 0 ? uniq : [2, 5, 6, 10]).sort((a, b) => a - b);
}

const NOISY_OSM_KEYS = new Set([
  'amenity',
  'shop',
  'office',
  'healthcare',
  'leisure',
  'tourism',
  'building',
  'craft',
  'man_made',
  'water',
  'natural',
  'landuse',
  'emergency',
]);

const NOISY_POI_NAME_RE =
  /\b(?:police\s*station|inspector\s+of|excise|commissioner|magistrate|office\s+of|municipal\s+office|sub[- ]?registrar|tahsildar|court\s+complex|packers\s+and\s+movers|driving\s+school|medicals?|pharmacy|clinic|diagnostic|saloon|salon|beauty\s+parlou?r|pg\b|hostel|paying\s+guest|bar\s*&\s*restaurant|wine\s+shop|atm\b)\b/i;

const EXPLICIT_POI_QUERY_RE =
  /\b(?:police|excise|office|court|hospital|school|college|mall|metro|station|temple|bank|atm|park|lake)\b/i;

const CITY_SYNONYMS = {
  bengaluru: ['bengaluru', 'bangalore', 'bangalore urban', 'bangalore east', 'bangalore north', 'bangalore south', 'yelahanka', 'anekal'],
  bangalore: ['bengaluru', 'bangalore', 'bangalore urban', 'bangalore east', 'bangalore north', 'bangalore south'],
  mumbai: ['mumbai', 'bombay', 'mumbai suburban', 'thane', 'navi mumbai'],
  delhi: ['delhi', 'new delhi', 'ncr', 'central delhi', 'south delhi', 'east delhi', 'west delhi', 'north delhi'],
  gurugram: ['gurugram', 'gurgaon'],
  chennai: ['chennai', 'madras'],
  kolkata: ['kolkata', 'calcutta'],
};

const PHONETIC_AREA_CORRECTIONS = [
  [/\bmahadevpura\b/gi, 'mahadevapura'],
  [/\bmarathalli\b/gi, 'marathahalli'],
  [/\byeshwantpur\b/gi, 'yeshwanthpur'],
  [/\byesvantpur\b/gi, 'yeshwanthpur'],
  [/\bindranagar\b/gi, 'indiranagar'],
  [/\bk\s*\.?\s*r\s*\.?\s*puram\b/gi, 'krishnarajapuram'],
  [/\bkrpuram\b/gi, 'krishnarajapuram'],
  [/\becity\b/gi, 'electronic city'],
  [/\be\s+city\b/gi, 'electronic city'],
  [/\bhsr\b/gi, 'hsr layout'],
  [/\bbtm\b/gi, 'btm layout'],
  [/\bbsk\b/gi, 'banashankari'],
  [/\bsakinaka\b/gi, 'saki naka'],
];

function suggestFromLocalCatalog(cleanQ, cleanCity) {
  if (!LOCAL_CATALOG.length || cleanQ.length < 2) return [];
  const variants = expandPhoneticLocationQueries(cleanQ).map((v) =>
    v.toLowerCase().trim()
  );
  const scored = [];
  const seen = new Set();

  for (const entry of LOCAL_CATALOG) {
    const candidates = [entry.nameLower, ...entry.aliasesLower];
    let matchScore = 999;

    for (const cand of variants) {
      if (cand.length < 2) continue;
      for (const text of candidates) {
        if (!text) continue;
        if (text === cand) {
          matchScore = Math.min(matchScore, -60);
        } else if (text.startsWith(cand)) {
          matchScore = Math.min(matchScore, -40);
        } else if (text.split(/[\s,-]+/).some((w) => w.startsWith(cand))) {
          matchScore = Math.min(matchScore, -22);
        } else if (cand.length >= 4 && text.includes(cand)) {
          matchScore = Math.min(matchScore, -8);
        }
      }
    }

    if (matchScore >= 999) continue;

    const dedupeKey = `${entry.nameLower}|${String(entry.city || '').toLowerCase()}`;
    if (seen.has(dedupeKey)) continue;
    seen.add(dedupeKey);

    let rank = matchScore + (PLACE_PRIORITY[entry.type] || 12) + Math.min(entry.name.length, 30) * 0.1;
    if (matchesPreferredCity(`${entry.city} ${entry.state}`, cleanCity)) {
      rank -= 35;
    }

    const subtitle = [entry.city, entry.state, entry.postcode].filter(Boolean).join(', ');
    scored.push({
      rank,
      name: entry.name,
      displayName: subtitle ? `${entry.name}, ${subtitle}` : entry.name,
      city: entry.city || '',
      state: entry.state || '',
      postcode: entry.postcode || '',
      type: entry.type || 'suburb',
      lat: entry.lat,
      lng: entry.lng,
    });
  }

  scored.sort((a, b) => a.rank - b.rank);
  return scored.slice(0, 8).map(({ rank, ...rest }) => rest);
}

function isNoisyOsmFeature(osmKey, osmVal, name, rawQuery = '') {
  const key = String(osmKey || '').toLowerCase();
  const val = String(osmVal || '').toLowerCase();
  const title = String(name || '').trim();
  if (NOISY_OSM_KEYS.has(key)) {
    const allowedTransit = (key === 'amenity' && val === 'bus_station');
    if (!allowedTransit) return true;
  }
  if (!EXPLICIT_POI_QUERY_RE.test(String(rawQuery || '')) && NOISY_POI_NAME_RE.test(title)) {
    return true;
  }
  return false;
}

function matchesPreferredCity(haystack, preferredCity = '') {
  const cityLower = String(preferredCity || '').trim().toLowerCase();
  if (!cityLower) return false;
  const hay = String(haystack || '').toLowerCase();
  const terms = CITY_SYNONYMS[cityLower] || [cityLower];
  return terms.some((t) => hay.includes(t));
}

function finalizeLocationSuggestions(scored) {
  scored.sort((a, b) => a.rank - b.rank);
  const nonRoad = scored.filter((item) => item.osmKey !== 'highway');
  const pool = nonRoad.length > 0 ? nonRoad : scored;
  return pool.slice(0, 8).map(({ rank, osmKey, ...rest }) => rest);
}

function expandPhoneticLocationQueries(cleanQ) {
  const variants = new Set([cleanQ]);
  let corrected = cleanQ;
  for (const [re, rep] of PHONETIC_AREA_CORRECTIONS) {
    if (re.test(cleanQ)) {
      corrected = cleanQ.replace(re, rep);
      variants.add(corrected);
    }
  }
  // Common Indian locality vowel drop before "pura"/"puram" (e.g. mahadevpura -> mahadevapura)
  if (/pura\b/i.test(cleanQ) && !/apura\b/i.test(cleanQ)) {
    variants.add(cleanQ.replace(/([a-z]{4,})([bcdfghjklmnpqrstvwxyz])(puram?)\b/gi, '$1$2a$3'));
  }
  return Array.from(variants);
}

function normalizePhotonFeatures(features, preferredCity = '', rawQuery = '') {
  if (!Array.isArray(features)) return [];
  const seen = new Set();
  const scored = [];
  const rawLower = String(rawQuery || '').trim().toLowerCase();

  for (const f of features) {
    const props = f?.properties || {};
    const coords = f?.geometry?.coordinates;
    if (!Array.isArray(coords) || coords.length < 2) continue;
    const lng = Number(coords[0]);
    const lat = Number(coords[1]);
    if (!Number.isFinite(lat) || !Number.isFinite(lng)) continue;

    const country = String(props.country || '').toLowerCase();
    const countryCode = String(props.countrycode || '').toUpperCase();
    if (countryCode && countryCode !== 'IN' && !country.includes('india')) continue;

    const osmKey = String(props.osm_key || '').toLowerCase();
    const osmVal = String(props.osm_value || '').toLowerCase();
    const name = String(props.name || props.district || props.city || '').trim();
    if (name.length < 2) continue;
    if (isNoisyOsmFeature(osmKey, osmVal, name, rawQuery)) continue;

    // Require phonetic/token overlap with user's raw query so city-word matches (e.g. "Bengaluru") don't hijack area queries
    const nameLower = name.toLowerCase().replace(/[^a-z0-9]/g, '');
    const qAlpha = rawLower.replace(/[^a-z0-9]/g, '');
    const qPrefix = qAlpha.slice(0, Math.min(4, qAlpha.length));
    if (qPrefix.length >= 3 && !nameLower.includes(qPrefix) && !qAlpha.includes(nameLower.slice(0, 4))) {
      continue;
    }

    // Never return generic city node (e.g. "Bengaluru") for an inner-area query like "indranagar"
    if (
      osmKey === 'place' &&
      osmVal === 'city' &&
      preferredCity &&
      matchesPreferredCity(name, preferredCity) &&
      !matchesPreferredCity(rawLower, preferredCity)
    ) {
      continue;
    }

    const rawCity = String(props.city || props.state_district || '').trim();
    const county = String(props.county || '').trim();
    const state = String(props.state || '').trim();
    const postcode = String(props.postcode || '').trim();
    const city = rawCity || (matchesPreferredCity(`${county} ${state}`, preferredCity) ? preferredCity : county);

    const dedupeKey = `${name.toLowerCase()}|${city.toLowerCase()}|${county.toLowerCase()}`;
    if (seen.has(dedupeKey)) continue;
    seen.add(dedupeKey);

    let rank = 50;
    if (osmKey === 'place') rank = PLACE_PRIORITY[osmVal] || 15;
    else if (osmKey === 'boundary') rank = 12;
    else if (osmKey === 'railway') rank = 20;
    else if (osmKey === 'highway') rank = 75;

    if (matchesPreferredCity(`${rawCity} ${county} ${props.state_district || ''} ${state}`, preferredCity)) {
      rank -= 30;
    }
    if (name.toLowerCase() === rawLower || name.toLowerCase().startsWith(rawLower)) {
      rank -= 8;
    }

    const subtitle = [city, county && county !== city ? county : '', state, postcode].filter(Boolean).join(', ');
    scored.push({
      rank,
      osmKey,
      name,
      displayName: subtitle ? `${name}, ${subtitle}` : name,
      city,
      state,
      postcode,
      type: osmVal || osmKey || 'area',
      lat,
      lng,
    });
  }

  return finalizeLocationSuggestions(scored);
}

function normalizeNearbyOsmElements(elements, centerLat, centerLng, centerName = '', maxAreas = 20) {
  const result = [];
  const seenLower = new Set();

  const cleanCenter = String(centerName || '').trim();
  if (cleanCenter.length >= 2) {
    seenLower.add(cleanCenter.toLowerCase());
    result.push({
      name: cleanCenter,
      distanceKm: 0,
      type: 'center',
      lat: centerLat,
      lng: centerLng,
    });
  }

  const candidates = [];
  for (const el of Array.isArray(elements) ? elements : []) {
    const tags = el?.tags || {};
    const rawName = String(tags['name:en'] || tags.name || '').trim();
    if (rawName.length < 2 || rawName.length > 60) continue;
    if (/^\d+$/.test(rawName)) continue;

    const elLat = Number(el.lat ?? el.center?.lat);
    const elLng = Number(el.lon ?? el.center?.lon);
    if (!Number.isFinite(elLat) || !Number.isFinite(elLng)) continue;

    const placeType = String(tags.place || tags.railway || 'area').toLowerCase();
    const pri = PLACE_PRIORITY[placeType] || 20;
    const distanceKm = haversineKm(centerLat, centerLng, elLat, elLng);
    candidates.push({ name: rawName, distanceKm, type: placeType, pri, lat: elLat, lng: elLng });
  }

  // Prefer closer localities, breaking near ties by OSM place hierarchy
  candidates.sort((a, b) => {
    const distDiff = a.distanceKm - b.distanceKm;
    if (Math.abs(distDiff) > 0.35) return distDiff;
    return a.pri - b.pri;
  });

  for (const c of candidates) {
    const k = c.name.toLowerCase();
    if (seenLower.has(k)) continue;
    seenLower.add(k);
    result.push({
      name: c.name,
      distanceKm: c.distanceKm,
      type: c.type,
      lat: c.lat,
      lng: c.lng,
    });
    if (result.length >= maxAreas) break;
  }

  return result;
}

async function fetchJson(url, options = {}, timeoutMs = 8000) {
  const resp = await fetch(url, {
    ...options,
    headers: {
      'User-Agent': OSM_USER_AGENT,
      Accept: 'application/json, text/plain, */*',
      ...(options.headers || {}),
    },
    signal: AbortSignal.timeout(timeoutMs),
  });
  if (!resp.ok) {
    throw new Error(`HTTP ${resp.status}`);
  }
  return resp.json();
}

async function suggestLocations(queryText, city = '') {
  const cleanQ = String(queryText || '').trim();
  if (cleanQ.length < 2) return [];

  const cleanCity = String(city || '').trim();
  const localHits = suggestFromLocalCatalog(cleanQ, cleanCity);
  if (localHits.length >= 2 || (cleanQ.length <= 4 && localHits.length >= 1)) {
    return localHits;
  }

  const candidates = expandPhoneticLocationQueries(cleanQ);
  const buildFullQ = (cand) =>
    cleanCity && !cand.toLowerCase().includes(cleanCity.toLowerCase())
      ? `${cand} ${cleanCity}`
      : cand;

  // 1. Primary: Photon API across raw & phonetic locality spellings
  let citylessFallback = [];
  let roadFallback = [];
  for (const cand of candidates) {
    try {
      const params = new URLSearchParams({
        q: `${buildFullQ(cand)} India`,
        limit: '20',
        lang: 'en',
      });
      const data = await fetchJson(`https://photon.komoot.io/api/?${params.toString()}`, {}, 7500);
      const items = normalizePhotonFeatures(data?.features || [], cleanCity, cand);
      const hasLocality = items.some((it) => !['tertiary', 'secondary', 'primary', 'trunk', 'residential', 'service', 'unclassified', 'highway'].includes(it.type));
      if (hasLocality) {
        const matchesCity = !cleanCity || items.some((it) => matchesPreferredCity(it.displayName, cleanCity));
        if (matchesCity) return items;
        if (citylessFallback.length === 0) citylessFallback = items;
      }
      if (items.length > 0 && roadFallback.length === 0) roadFallback = items;
    } catch (_) {}
  }
  if (citylessFallback.length > 0) return citylessFallback;
  if (roadFallback.length > 0) return roadFallback;

  // 2. Fallback: OpenStreetMap Nominatim with strict POI noise filter & suburb ranking
  for (const cand of candidates) {
    try {
      const params = new URLSearchParams({
        q: buildFullQ(cand),
        format: 'jsonv2',
        addressdetails: '1',
        countrycodes: 'in',
        limit: '16',
        'accept-language': 'en',
      });
      const rows = await fetchJson(`https://nominatim.openstreetmap.org/search?${params.toString()}`, {}, 8000);
      if (Array.isArray(rows)) {
        const seen = new Set();
        const scored = [];
        for (const r of rows) {
          const addr = r.address || {};
          const osmKey = String(r.category || r.class || '').toLowerCase();
          const osmVal = String(r.type || '').toLowerCase();
          const name = String(
            r.name || addr.suburb || addr.neighbourhood || addr.city_district || addr.town || ''
          ).trim();
          if (name.length < 2) continue;
          if (isNoisyOsmFeature(osmKey, osmVal, name, cand)) continue;

          const rCity = String(addr.city || addr.town || addr.state_district || addr.county || '').trim();
          const rState = String(addr.state || '').trim();
          const lat = Number(r.lat);
          const lng = Number(r.lon);
          if (!Number.isFinite(lat) || !Number.isFinite(lng)) continue;

          const dedupeKey = `${name.toLowerCase()}|${rCity.toLowerCase()}`;
          if (seen.has(dedupeKey)) continue;
          seen.add(dedupeKey);

          let rank = 50;
          if (osmKey === 'place') rank = PLACE_PRIORITY[osmVal] || 15;
          else if (osmKey === 'boundary') rank = 12;
          else if (osmKey === 'railway') rank = 20;
          else if (osmKey === 'highway') rank = 75;
          if (matchesPreferredCity(`${rCity} ${addr.county || ''} ${rState}`, cleanCity)) {
            rank -= 30;
          }

          scored.push({
            rank,
            osmKey,
            name,
            displayName: [name, rCity, rState, addr.postcode].filter(Boolean).join(', '),
            city: rCity,
            state: rState,
            postcode: String(addr.postcode || '').trim(),
            type: osmVal || 'area',
            lat,
            lng,
          });
        }
        const items = finalizeLocationSuggestions(scored);
        if (items.length > 0) return items;
      }
    } catch (_) {}
  }

  return [];
}

async function expandNearbyLocations({ lat, lng, radiusKm, centerName = '', maxAreas = 20 }) {
  const cleanLat = Number(lat);
  const cleanLng = Number(lng);
  const cleanRadius = Math.max(1, Math.min(25, Math.round(Number(radiusKm || 5) * 10) / 10));
  const cleanMax = Math.max(5, Math.min(50, Number.parseInt(maxAreas || 20, 10) || 20));
  const radiusMeters = Math.round(cleanRadius * 1000);

  const cacheKey = `v4|${cleanLat.toFixed(3)},${cleanLng.toFixed(3)}|${cleanRadius}|${String(centerName || '').trim().toLowerCase()}`;

  if (db.isDbReady()) {
    try {
      const cached = await db.query(
        `SELECT areas FROM location_radius_cache
         WHERE cache_key = $1 AND created_at > NOW() - INTERVAL '14 days'
         LIMIT 1`,
        [cacheKey]
      );
      const rawCached = cached.rows[0]?.areas;
      if (Array.isArray(rawCached) && rawCached.length > 0) {
        return {
          areas: rawCached.slice(0, cleanMax),
          pincodes: [],
          aliases: extractAliasesForAreas(rawCached.slice(0, cleanMax), []),
          cached: true,
          source: 'cache',
        };
      }
      if (rawCached && typeof rawCached === 'object' && Array.isArray(rawCached.areas) && rawCached.areas.length > 0) {
        const slicedAreas = rawCached.areas.slice(0, cleanMax);
        return {
          areas: slicedAreas,
          pincodes: Array.isArray(rawCached.pincodes) ? rawCached.pincodes : [],
          aliases: Array.isArray(rawCached.aliases) ? rawCached.aliases : extractAliasesForAreas(slicedAreas, []),
          cached: true,
          source: 'cache',
        };
      }
    } catch (_) {}
  }

  // Run lightweight Overpass mirror race + 5-point Photon radial sampler IN PARALLEL (<= 3.8s worst case)
  const overpassQuery = `[out:json][timeout:3];
(
  node["place"~"^(suburb|neighbourhood|quarter|city_district|locality|town|village|residential|industrial|commercial)$"](around:${radiusMeters},${cleanLat},${cleanLng});
  node["railway"="station"](around:${radiusMeters},${cleanLat},${cleanLng});
);
out 120;`;

  const overpassPromise = Promise.any(
    OVERPASS_ENDPOINTS.map(async (endpoint) => {
      const data = await fetchJson(
        endpoint,
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
          body: `data=${encodeURIComponent(overpassQuery)}`,
        },
        3800
      );
      if (!Array.isArray(data?.elements) || data.elements.length === 0) {
        throw new Error('Empty elements');
      }
      return { endpoint, elements: data.elements };
    })
  );

  const degLat = cleanRadius / 111.0;
  const degLng = cleanRadius / (111.0 * Math.max(0.3, Math.cos((cleanLat * Math.PI) / 180)));
  const radialPoints = [
    [cleanLat, cleanLng],
    [cleanLat + degLat * 0.6, cleanLng],
    [cleanLat - degLat * 0.6, cleanLng],
    [cleanLat, cleanLng + degLng * 0.6],
    [cleanLat, cleanLng - degLng * 0.6],
  ];
  const photonRadialPromise = (async () => {
    const elems = [];
    const seenNames = new Set();
    await Promise.all(
      radialPoints.map(async ([pLat, pLng]) => {
        try {
          const d = await fetchJson(
            `https://photon.komoot.io/reverse?lat=${pLat.toFixed(5)}&lon=${pLng.toFixed(5)}&radius=2.5&limit=8&lang=en`,
            {},
            3000
          );
          for (const f of d?.features || []) {
            const pr = f?.properties || {};
            const c = f?.geometry?.coordinates || [];
            const pCity = String(pr.city || '').trim().toLowerCase();
            for (const cand of [
              { val: pr.locality, type: 'locality' },
              { val: pr.neighbourhood, type: 'neighbourhood' },
              { val: pr.suburb, type: 'suburb' },
              { val: pr.quarter, type: 'quarter' },
              { val: pr.district, type: 'suburb' },
            ]) {
              const nm = String(cand.val || '').trim();
              const lower = nm.toLowerCase();
              if (nm.length < 3 || lower === pCity || lower === 'india') continue;
              if (seenNames.has(lower)) continue;
              seenNames.add(lower);
              elems.push({
                lat: c.length >= 2 ? Number(c[1]) : pLat,
                lon: c.length >= 2 ? Number(c[0]) : pLng,
                tags: {
                  name: nm,
                  place: cand.type,
                  'addr:postcode': String(pr.postcode || '').trim(),
                },
              });
            }
            const rawPin = String(pr.postcode || '').trim();
            if (/^\d{6}$/.test(rawPin)) {
              elems.push({
                lat: c.length >= 2 ? Number(c[1]) : pLat,
                lon: c.length >= 2 ? Number(c[0]) : pLng,
                tags: { 'addr:postcode': rawPin },
              });
            }
          }
        } catch (_) {}
      })
    );
    return elems;
  })();

  const [overpassRes, photonRes] = await Promise.allSettled([overpassPromise, photonRadialPromise]);

  let usedSource = 'osm';
  let combinedElements = [];
  if (overpassRes.status === 'fulfilled' && Array.isArray(overpassRes.value?.elements)) {
    combinedElements = combinedElements.concat(overpassRes.value.elements);
    usedSource = overpassRes.value.endpoint.includes('mail.ru') ? 'osm-overpass-fast' : 'osm-overpass';
  }
  if (photonRes.status === 'fulfilled' && Array.isArray(photonRes.value) && photonRes.value.length > 0) {
    combinedElements = combinedElements.concat(photonRes.value);
    if (usedSource === 'osm') usedSource = 'osm-photon-radial';
  }

  let areas = normalizeNearbyOsmElements(combinedElements, cleanLat, cleanLng, centerName, cleanMax);

  // Clean geo-index supplement if OSM nodes returned < 8 areas
  if (areas.length < 8) {
    try {
      const gsRadius = Math.min(10000, radiusMeters);
      const wiki = await fetchJson(
        `https://en.wikipedia.org/w/api.php?action=query&list=geosearch&gscoord=${cleanLat}|${cleanLng}&gsradius=${gsRadius}&gslimit=35&format=json`,
        {},
        2600
      );
      const wikiNoiseRe =
        /(^\d{4}\b|\b(temple|church|mosque|math|ashram|school|college|university|institute|hospital|clinic|mall|marketcity|vr bengaluru|hotel|resort|palace|park|lake|constituency|inscriptions|road|street|group|club|academy|museum|complex|exhibition|convention|centre|center|terminal|halt|junction|depot|bombing|attack|incident|isro|beml|bengaluru|bangalore)\b)/i;
      const fuzzyKey = (s) =>
        s
          .toLowerCase()
          .replace(/([a-z])\1+/g, '$1')
          .replace(/[^a-z0-9]/g, '');
      const seenFuzzy = new Set(areas.map((a) => fuzzyKey(a.name)));
      for (const item of wiki?.query?.geosearch || []) {
        if (areas.length >= cleanMax) break;
        let nm = String(item?.title || '')
          .replace(/,\s*(Bengaluru|Bangalore|Mumbai|Delhi|Chennai|Hyderabad|Pune|Kolkata|India).*$/i, '')
          .replace(/\s*\([^)]*\)\s*/g, ' ')
          .replace(/\s+(metro|railway)\s+station$/i, '')
          .trim();
        if (nm.length < 3 || nm.length > 40 || wikiNoiseRe.test(nm)) continue;
        const fk = fuzzyKey(nm);
        if (!fk || seenFuzzy.has(fk)) continue;
        seenFuzzy.add(fk);
        areas.push({
          name: nm,
          distanceKm: Math.round((Number(item.dist || 0) / 1000) * 100) / 100,
          type: 'locality',
          lat: Number(item.lat),
          lng: Number(item.lon),
        });
      }
      if (usedSource === 'osm') usedSource = 'osm-hybrid';
    } catch (_) {}
  }

  if (extractPincodesFromElements(combinedElements).length === 0) {
    try {
      const nom = await fetchJson(
        `https://nominatim.openstreetmap.org/reverse?lat=${cleanLat}&lon=${cleanLng}&format=jsonv2&addressdetails=1`,
        {},
        2600
      );
      const pin = String(nom?.address?.postcode || '').trim();
      if (/^[1-8]\d{5}$/.test(pin)) {
        combinedElements.push({ lat: cleanLat, lon: cleanLng, tags: { 'addr:postcode': pin } });
      }
      const sub = String(nom?.address?.suburb || nom?.address?.neighbourhood || '').trim();
      if (sub.length >= 3) {
        combinedElements.push({ lat: cleanLat, lon: cleanLng, tags: { alt_name: sub } });
      }
    } catch (_) {}
  }

  const pincodes = extractPincodesFromElements(combinedElements);
  const aliases = extractAliasesForAreas(areas, combinedElements);

  if (db.isDbReady() && areas.length > 1) {
    db.query(
      `INSERT INTO location_radius_cache (cache_key, center_name, lat, lng, radius_km, areas, created_at)
       VALUES ($1, $2, $3, $4, $5, $6::jsonb, NOW())
       ON CONFLICT (cache_key) DO UPDATE SET
         areas = EXCLUDED.areas,
         created_at = NOW()`,
      [
        cacheKey,
        String(centerName || ''),
        cleanLat,
        cleanLng,
        cleanRadius,
        JSON.stringify({ areas, pincodes, aliases }),
      ]
    ).catch(() => {});
  }

  return {
    areas,
    pincodes,
    aliases,
    cached: false,
    source: usedSource,
  };
}

const CITY_CENTER_COORDS = {
  bengaluru: { lat: 12.9716, lng: 77.5946, name: 'Bengaluru' },
  bangalore: { lat: 12.9716, lng: 77.5946, name: 'Bengaluru' },
  mumbai: { lat: 19.076, lng: 72.8777, name: 'Mumbai' },
  delhi: { lat: 28.6139, lng: 77.209, name: 'Delhi' },
  hyderabad: { lat: 17.385, lng: 78.4867, name: 'Hyderabad' },
  chennai: { lat: 13.0827, lng: 80.2707, name: 'Chennai' },
  pune: { lat: 18.5204, lng: 73.8567, name: 'Pune' },
  kolkata: { lat: 22.5726, lng: 88.3639, name: 'Kolkata' },
  ahmedabad: { lat: 23.0225, lng: 72.5714, name: 'Ahmedabad' },
  jaipur: { lat: 26.9124, lng: 75.7873, name: 'Jaipur' },
};

const INDIAN_AREA_ALIAS_MAP = {
  halasuru: ['Ulsoor'],
  ulsoor: ['Halasuru'],
  krishnarajapuram: ['KR Puram', 'K R Puram'],
  'kr puram': ['Krishnarajapuram'],
  indiranagar: ['Indira Nagar'],
  'indira nagar': ['Indiranagar'],
  koramangala: ['Kormangala'],
  jayanagar: ['Jaya Nagar'],
  'cv raman nagar': ['C V Raman Nagar'],
  'hsr layout': ['HSR', 'H S R Layout'],
  'btm layout': ['BTM', 'B T M Layout'],
  'jp nagar': ['J P Nagar'],
  mahadevapura: ['Mahadevpura'],
  yeshwanthpur: ['Yeshwantpur'],
  majestic: ['Kempegowda', 'KSR Bengaluru'],
  whitefield: ['ITPL', 'Kadugodi'],
  'mg road': ['Mahatma Gandhi Road'],
  'bandra kurla complex': ['BKC'],
  'chhatrapati shivaji': ['CSMT', 'VT'],
  'connaught place': ['CP', 'Rajiv Chowk'],
  'hitec city': ['Hi-Tech City', 'Madhapur'],
  madhapur: ['HITEC City'],
  gachibowli: ['Financial District'],
  't nagar': ['Thyagaraya Nagar'],
};

function extractPincodesFromElements(elements) {
  const seen = new Set();
  for (const el of Array.isArray(elements) ? elements : []) {
    const t = el?.tags || {};
    const raw = String(t['addr:postcode'] || t.postal_code || t.postcode || '').trim();
    const matches = raw.match(/\b[1-8]\d{5}\b/g);
    if (matches) {
      for (const pin of matches) seen.add(pin);
    }
  }
  return Array.from(seen).sort().slice(0, 18);
}

function extractAliasesForAreas(areas, elements) {
  const areaLowerSet = new Set((areas || []).map((a) => String(a?.name || a || '').trim().toLowerCase()));
  const seen = new Set();
  const out = [];
  const pushAlias = (val) => {
    const clean = String(val || '').trim();
    const low = clean.toLowerCase();
    if (clean.length < 2 || clean.length > 42 || areaLowerSet.has(low) || seen.has(low)) return;
    seen.add(low);
    out.push(clean);
  };

  for (const a of areas || []) {
    const nm = String(a?.name || a || '').trim();
    const low = nm.toLowerCase();
    if (INDIAN_AREA_ALIAS_MAP[low]) {
      for (const al of INDIAN_AREA_ALIAS_MAP[low]) pushAlias(al);
    }
    for (const [k, list] of Object.entries(INDIAN_AREA_ALIAS_MAP)) {
      if (low.includes(k)) {
        for (const al of list) pushAlias(al);
      }
    }
    if (nm.includes(' ') && /nagar$/i.test(nm) && !/(station|park|road|layout|mall|hospital)/i.test(nm)) {
      pushAlias(nm.replace(/nagar/i, 'Nagar').replace(/\s+/g, ''));
    }
  }

  for (const el of Array.isArray(elements) ? elements : []) {
    const t = el?.tags || {};
    for (const key of ['alt_name', 'old_name', 'short_name']) {
      if (t[key]) {
        for (const part of String(t[key]).split(';')) pushAlias(part);
      }
    }
  }
  return out.slice(0, 24);
}

async function reverseGeocodePoint(lat, lng) {
  const nLat = Number(lat);
  const nLng = Number(lng);
  if (!Number.isFinite(nLat) || !Number.isFinite(nLng)) return null;

  try {
    const d = await fetchJson(
      `https://photon.komoot.io/reverse?lat=${nLat.toFixed(6)}&lon=${nLng.toFixed(6)}&lang=en`,
      {},
      2800
    );
    const props = d?.features?.[0]?.properties;
    if (props) {
      const name = String(props.locality || props.neighbourhood || props.suburb || props.district || props.name || '').trim();
      const city = String(props.city || props.county || props.state_district || '').trim();
      const state = String(props.state || '').trim();
      const postcode = String(props.postcode || '').trim();
      if (name) {
        return {
          name,
          displayName: [name, city, postcode].filter(Boolean).join(', '),
          city,
          state,
          postcode,
          lat: nLat,
          lng: nLng,
        };
      }
    }
  } catch (_) {}

  try {
    const nom = await fetchJson(
      `https://nominatim.openstreetmap.org/reverse?lat=${nLat.toFixed(6)}&lon=${nLng.toFixed(6)}&format=jsonv2&addressdetails=1&accept-language=en`,
      {},
      3200
    );
    const addr = nom?.address || {};
    const name = String(
      addr.neighbourhood || addr.suburb || addr.quarter || addr.city_district || addr.town || addr.village || nom?.name || ''
    ).trim();
    const city = String(addr.city || addr.town || addr.state_district || '').trim();
    const state = String(addr.state || '').trim();
    const postcode = String(addr.postcode || '').trim();
    if (name || city) {
      return {
        name: name || city,
        displayName: [name || city, city && city !== name ? city : '', postcode].filter(Boolean).join(', '),
        city,
        state,
        postcode,
        lat: nLat,
        lng: nLng,
      };
    }
  } catch (_) {}

  return {
    name: `${nLat.toFixed(3)}, ${nLng.toFixed(3)}`,
    displayName: `${nLat.toFixed(4)}, ${nLng.toFixed(4)}`,
    city: '',
    state: '',
    postcode: '',
    lat: nLat,
    lng: nLng,
  };
}

async function resolveCoords({ lat, lng, city = '', reverseIfEmpty = false }) {
  const nLat = Number(lat);
  const nLng = Number(lng);
  if (Number.isFinite(nLat) && Number.isFinite(nLng) && (Math.abs(nLat) > 0.1 || Math.abs(nLng) > 0.1)) {
    if (reverseIfEmpty) {
      const rev = await reverseGeocodePoint(nLat, nLng);
      if (rev && rev.name) {
        return { lat: nLat, lng: nLng, label: rev.name, postcode: rev.postcode || '', city: rev.city || city };
      }
    }
    return { lat: nLat, lng: nLng, label: city || 'Current Location' };
  }
  const cLow = String(city || '').trim().toLowerCase();
  for (const [k, coords] of Object.entries(CITY_CENTER_COORDS)) {
    if (cLow.includes(k)) return coords;
  }
  if (cLow.length >= 2) {
    const first = await suggestLocations(city);
    if (first.length > 0) {
      return { lat: first[0].lat, lng: first[0].lng, label: first[0].name };
    }
  }
  return CITY_CENTER_COORDS.bengaluru;
}

const HUB_CATEGORY_META = {
  tech_parks: {
    label: 'IT & Tech Parks',
    photonQueries: ['Tech Park', 'IT Park', 'Business Park'],
    overpassFilter:
      'node["name"~"Tech Park|IT Park|ITPL|SEZ|Business Park|Cyber",i](around:R,LAT,LNG);way["landuse"="industrial"](around:R,LAT,LNG);node["office"~"it|company"](around:R,LAT,LNG);',
    badge: '🏢 Tech Park',
  },
  metro: {
    label: 'Metro Stations',
    photonQueries: ['Metro Station'],
    overpassFilter:
      'node["station"="subway"](around:R,LAT,LNG);node["railway"="station"]["name"~"Metro",i](around:R,LAT,LNG);',
    badge: '🚇 Metro',
  },
  railway: {
    label: 'Railway & Bus Hubs',
    photonQueries: ['Railway Station', 'Bus Stand'],
    overpassFilter:
      'node["railway"~"station|halt"](around:R,LAT,LNG);node["amenity"="bus_station"](around:R,LAT,LNG);',
    badge: '🚆 Transit Hub',
  },
  hospitals: {
    label: 'Major Hospitals',
    photonQueries: ['Hospital'],
    overpassFilter:
      'node["amenity"="hospital"](around:R,LAT,LNG);way["amenity"="hospital"](around:R,LAT,LNG);',
    badge: '🏥 Hospital',
  },
  malls: {
    label: 'Shopping Malls',
    photonQueries: ['Mall', 'Marketcity'],
    overpassFilter:
      'node["shop"="mall"](around:R,LAT,LNG);way["shop"="mall"](around:R,LAT,LNG);',
    badge: '🛍️ Mall',
  },
};

async function getOsmHubs({ lat, lng, city = '', category = 'tech_parks', radiusKm = 12, maxItems = 25 }) {
  const catKey = HUB_CATEGORY_META[category] ? category : 'tech_parks';
  const meta = HUB_CATEGORY_META[catKey];
  const center = await resolveCoords({ lat, lng, city });
  const cleanRadius = Math.max(2, Math.min(25, Number(radiusKm || 12)));
  const cleanMax = Math.max(5, Math.min(40, Number(maxItems || 25)));
  const radiusMeters = Math.round(cleanRadius * 1000);
  const cacheKey = `hub2|${catKey}|${center.lat.toFixed(2)},${center.lng.toFixed(2)}|${cleanRadius}|${String(city || '').toLowerCase()}`;

  if (db.isDbReady()) {
    try {
      const c = await db.query(
        `SELECT areas FROM location_radius_cache WHERE cache_key = $1 AND created_at > NOW() - INTERVAL '14 days' LIMIT 1`,
        [cacheKey]
      );
      if (Array.isArray(c.rows[0]?.areas) && c.rows[0].areas.length > 0) {
        return { category: catKey, label: meta.label, center, hubs: c.rows[0].areas.slice(0, cleanMax), cached: true };
      }
    } catch (_) {}
  }

  const ovFilter = meta.overpassFilter
    .replace(/around:R,LAT,LNG/g, `around:${radiusMeters},${center.lat},${center.lng}`);
  const ovQuery = `[out:json][timeout:4];(${ovFilter});out center 80;`;

  const ovPromise = Promise.any(
    OVERPASS_ENDPOINTS.map(async (endpoint) => {
      const d = await fetchJson(
        endpoint,
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
          body: `data=${encodeURIComponent(ovQuery)}`,
        },
        3800
      );
      if (!Array.isArray(d?.elements) || d.elements.length === 0) throw new Error('empty');
      return d.elements;
    })
  );

  const cityPrefix = city && city.trim() ? `${city.trim()} ` : '';
  const photonPromise = (async () => {
    const items = [];
    for (const pq of meta.photonQueries.slice(0, 2)) {
      try {
        const params = new URLSearchParams({
          q: `${cityPrefix}${pq} India`,
          lat: center.lat.toFixed(4),
          lon: center.lng.toFixed(4),
          limit: '15',
          lang: 'en',
        });
        const d = await fetchJson(`https://photon.komoot.io/api/?${params.toString()}`, {}, 3200);
        for (const f of d?.features || []) {
          const p = f?.properties || {};
          const coords = f?.geometry?.coordinates || [];
          const nm = String(p.name || '').trim();
          if (nm.length < 3 || coords.length < 2) continue;
          const dist = haversineKm(center.lat, center.lng, Number(coords[1]), Number(coords[0]));
          if (dist <= cleanRadius * 1.6) {
            items.push({
              lat: Number(coords[1]),
              lon: Number(coords[0]),
              tags: { name: nm, 'addr:postcode': p.postcode || '' },
            });
          }
        }
      } catch (_) {}
    }
    return items;
  })();

  const [ovRes, phRes] = await Promise.allSettled([ovPromise, photonPromise]);
  const allElems = []
    .concat(ovRes.status === 'fulfilled' ? ovRes.value : [])
    .concat(phRes.status === 'fulfilled' ? phRes.value : []);

  // Nominatim viewbox + Wikimedia GeoSearch category fallback when Overpass/Photon return < 4
  if (allElems.length < 4) {
    const degLat = cleanRadius / 111.0;
    const degLng = cleanRadius / (111.0 * Math.max(0.3, Math.cos((center.lat * Math.PI) / 180)));
    const viewbox = `${(center.lng - degLng).toFixed(4)},${(center.lat + degLat).toFixed(4)},${(center.lng + degLng).toFixed(4)},${(center.lat - degLat).toFixed(4)}`;
    const nomTagQuery = {
      tech_parks: '[office=company]',
      metro: '[station=subway]',
      railway: '[railway=station]',
      hospitals: '[amenity=hospital]',
      malls: '[shop=mall]',
    }[catKey] || meta.photonQueries[0];
    const wikiCatRe = {
      tech_parks: /(tech park|it park|itpl|bagmane|manyata|ecospace|embassy|rmz|sez|business park|cyber|prestige)/i,
      metro: /(metro station|metro)\b/i,
      railway: /(railway station|terminal|bus station|junction)/i,
      hospitals: /(hospital|medical|clinic|manipal|apollo|fortis|narayana|nimhans|aiims)/i,
      malls: /(mall|marketcity|orion|forum|nexus|mantri|garuda|phoenix|ub city)/i,
    }[catKey];

    const [nomRes, wikiRes] = await Promise.allSettled([
      fetchJson(
        `https://nominatim.openstreetmap.org/search?q=${encodeURIComponent(nomTagQuery)}&format=jsonv2&addressdetails=1&countrycodes=in&viewbox=${viewbox}&bounded=1&limit=15&accept-language=en`,
        {},
        3200
      ),
      fetchJson(
        `https://en.wikipedia.org/w/api.php?action=query&list=geosearch&gscoord=${center.lat}|${center.lng}&gsradius=${Math.min(10000, radiusMeters)}&gslimit=50&format=json`,
        {},
        2800
      ),
    ]);

    if (nomRes.status === 'fulfilled' && Array.isArray(nomRes.value)) {
      for (const r of nomRes.value) {
        const nm = String(r.name || r.display_name?.split(',')[0] || '').trim();
        if (nm.length >= 3) {
          allElems.push({
            lat: Number(r.lat),
            lon: Number(r.lon),
            tags: { name: nm, 'addr:postcode': r.address?.postcode || '' },
          });
        }
      }
    }
    if (wikiRes.status === 'fulfilled' && wikiCatRe) {
      for (const item of wikiRes.value?.query?.geosearch || []) {
        const title = String(item?.title || '')
          .replace(/,\s*(Bengaluru|Bangalore|Mumbai|Delhi|Chennai|Hyderabad|Pune|Kolkata|India).*$/i, '')
          .replace(/\s*\([^)]*\)\s*/g, ' ')
          .trim();
        if (title.length >= 3 && wikiCatRe.test(title)) {
          allElems.push({ lat: Number(item.lat), lon: Number(item.lon), tags: { name: title } });
        }
      }
    }
  }

  const canonicalHubKey = (s) =>
    s
      .toLowerCase()
      .replace(/^\s*(inox|pvr|cinepolis|carnival|imax)\s+/i, '')
      .replace(/\s+(parking|junction|basement|annexe|gate|entrance|exit|stop|circle|extension|block)\s*$/i, '')
      .replace(/[^a-z0-9]/g, '');
  const noiseHubRe = /(\(u\/c\)|under construction|\bparking\b|\bbasement\b|\batm\b|\btoilet\b|\bpark road\b)/i;
  const cityNamesSkip = new Set([
    'bengaluru',
    'bangalore',
    'mumbai',
    'delhi',
    'new delhi',
    'hyderabad',
    'chennai',
    'pune',
    'kolkata',
    'ahmedabad',
    'jaipur',
    'india',
    String(city || '').trim().toLowerCase(),
  ]);

  const seen = new Set();
  const hubs = [];
  for (const el of allElems) {
    const t = el?.tags || {};
    const nm = String(t['name:en'] || t.name || '').trim();
    if (nm.length < 3 || nm.length > 65 || /^\d+$/.test(nm)) continue;
    const low = nm.toLowerCase();
    if (cityNamesSkip.has(low) || noiseHubRe.test(low)) continue;
    const cKey = canonicalHubKey(nm);
    if (!cKey || seen.has(cKey)) continue;
    const hLat = Number(el.lat ?? el.center?.lat);
    const hLng = Number(el.lon ?? el.center?.lon);
    if (!Number.isFinite(hLat) || !Number.isFinite(hLng)) continue;
    seen.add(cKey);
    const distanceKm = haversineKm(center.lat, center.lng, hLat, hLng);
    hubs.push({
      name: nm,
      category: catKey,
      badge: meta.badge,
      postcode: String(t['addr:postcode'] || '').trim(),
      distanceKm,
      lat: hLat,
      lng: hLng,
      mapsUrl: `https://www.google.com/maps/dir/?api=1&destination=${hLat},${hLng}`,
    });
  }

  hubs.sort((a, b) => a.distanceKm - b.distanceKm);
  const sliced = hubs.slice(0, cleanMax);

  if (db.isDbReady() && sliced.length > 0) {
    db.query(
      `INSERT INTO location_radius_cache (cache_key, center_name, lat, lng, radius_km, areas, created_at)
       VALUES ($1, $2, $3, $4, $5, $6::jsonb, NOW())
       ON CONFLICT (cache_key) DO UPDATE SET areas = EXCLUDED.areas, created_at = NOW()`,
      [cacheKey, `${city}:${catKey}`, center.lat, center.lng, cleanRadius, JSON.stringify(sliced)]
    ).catch(() => {});
  }

  return { category: catKey, label: meta.label, center, hubs: sliced, cached: false };
}

async function findDemandHotspots({ lat, lng, city = '', label = '', radiusKm = 8, maxItems = 15 }) {
  const center = await resolveCoords({
    lat,
    lng,
    city,
    reverseIfEmpty: !label || label.trim().toLowerCase() === String(city || '').trim().toLowerCase(),
  });
  if (label && label.trim()) center.label = label.trim();

  const cleanRadius = Math.max(2, Math.min(20, Number(radiusKm || 8)));
  const cleanMax = Math.max(5, Math.min(30, Number(maxItems || 15)));
  const cacheKey = `hot2|${center.lat.toFixed(2)},${center.lng.toFixed(2)}|${cleanRadius}|${String(city || '').toLowerCase()}`;

  if (db.isDbReady()) {
    try {
      const c = await db.query(
        `SELECT areas FROM location_radius_cache WHERE cache_key = $1 AND created_at > NOW() - INTERVAL '7 days' LIMIT 1`,
        [cacheKey]
      );
      if (Array.isArray(c.rows[0]?.areas) && c.rows[0].areas.length > 0) {
        return { center, hotspots: c.rows[0].areas.slice(0, cleanMax), cached: true };
      }
    } catch (_) {}
  }

  const [techRes, mallRes, transitRes, nearbyRes] = await Promise.allSettled([
    getOsmHubs({ lat: center.lat, lng: center.lng, city, category: 'tech_parks', radiusKm: cleanRadius, maxItems: 8 }),
    getOsmHubs({ lat: center.lat, lng: center.lng, city, category: 'malls', radiusKm: cleanRadius, maxItems: 8 }),
    getOsmHubs({ lat: center.lat, lng: center.lng, city, category: 'metro', radiusKm: cleanRadius, maxItems: 8 }),
    expandNearbyLocations({ lat: center.lat, lng: center.lng, radiusKm: Math.min(cleanRadius, 6), centerName: center.label || city, maxAreas: 10 }),
  ]);

  const combined = [];
  const seen = new Set();
  const canonicalHotKey = (s) =>
    s
      .toLowerCase()
      .replace(/^\s*(inox|pvr|cinepolis|carnival|imax)\s+/i, '')
      .replace(/\s+(parking|junction|basement|annexe|gate|entrance|exit|metro station|railway station)\s*$/i, '')
      .replace(/[^a-z0-9]/g, '');

  const addItems = (list, defaultIcon, categoryTag, demandLabel, scoreBase) => {
    for (const item of list || []) {
      const nm = String(item?.name || '').trim();
      if (!nm) continue;
      const cKey = canonicalHotKey(nm);
      if (!cKey || seen.has(cKey)) continue;
      seen.add(cKey);
      const dist = Number(item.distanceKm ?? haversineKm(center.lat, center.lng, item.lat, item.lng));
      const score = Math.round((scoreBase - Math.min(dist, 15) * 3) * 10) / 10;
      const iconOnly = String(item.badge || defaultIcon).split(' ')[0] || defaultIcon;
      combined.push({
        name: nm,
        badge: iconOnly,
        categoryTag,
        demandTag: demandLabel,
        postcode: item.postcode || '',
        distanceKm: dist,
        score,
        lat: Number(item.lat),
        lng: Number(item.lng),
        mapsUrl: item.mapsUrl || `https://www.google.com/maps/dir/?api=1&destination=${item.lat},${item.lng}`,
      });
    }
  };

  if (techRes.status === 'fulfilled') addItems(techRes.value.hubs, '🏢', 'Tech Park', 'High Parcel + Office Rides', 100);
  if (mallRes.status === 'fulfilled') addItems(mallRes.value.hubs, '🛍️', 'Mall', 'Evening + Weekend Surge', 95);
  if (transitRes.status === 'fulfilled') addItems(transitRes.value.hubs, '🚇', 'Metro Hub', 'Continuous Passenger Flow', 92);
  if (nearbyRes.status === 'fulfilled') addItems(nearbyRes.value.areas, '📍', 'Demand Zone', 'Local Order Zone', 80);

  combined.sort((a, b) => b.score - a.score);
  const hotspots = combined.slice(0, cleanMax);

  if (db.isDbReady() && hotspots.length > 0) {
    db.query(
      `INSERT INTO location_radius_cache (cache_key, center_name, lat, lng, radius_km, areas, created_at)
       VALUES ($1, $2, $3, $4, $5, $6::jsonb, NOW())
       ON CONFLICT (cache_key) DO UPDATE SET areas = EXCLUDED.areas, created_at = NOW()`,
      [cacheKey, `${city}:hotspots`, center.lat, center.lng, cleanRadius, JSON.stringify(hotspots)]
    ).catch(() => {});
  }

  return { center, hotspots, cached: false };
}

module.exports = {
  haversineKm,
  parseRadiusPresets,
  normalizePhotonFeatures,
  normalizeNearbyOsmElements,
  extractPincodesFromElements,
  extractAliasesForAreas,
  reverseGeocodePoint,
  suggestLocations,
  expandNearbyLocations,
  getOsmHubs,
  findDemandHotspots,
};
