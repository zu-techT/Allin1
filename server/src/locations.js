'use strict';

const db = require('./db');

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

function normalizePhotonFeatures(features, preferredCity = '') {
  if (!Array.isArray(features)) return [];
  const cityLower = String(preferredCity || '').trim().toLowerCase();
  const seen = new Set();
  const scored = [];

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
    // Skip noisy shops/buildings/restaurants when better area nodes exist
    if (
      ['amenity', 'shop', 'office', 'healthcare', 'leisure', 'tourism'].includes(osmKey) &&
      !['bus_station'].includes(osmVal)
    ) {
      continue;
    }

    const name = String(props.name || props.district || props.city || '').trim();
    if (name.length < 2) continue;
    const city = String(props.city || props.county || props.state_district || '').trim();
    const state = String(props.state || '').trim();
    const postcode = String(props.postcode || '').trim();

    const dedupeKey = `${name.toLowerCase()}|${city.toLowerCase()}`;
    if (seen.has(dedupeKey)) continue;
    seen.add(dedupeKey);

    let rank = 50;
    if (osmKey === 'place') rank = PLACE_PRIORITY[osmVal] || 15;
    else if (osmKey === 'boundary') rank = 12;
    else if (osmKey === 'railway') rank = 20;

    if (cityLower && (city.toLowerCase().includes(cityLower) || String(props.county || '').toLowerCase().includes(cityLower))) {
      rank -= 25;
    }

    const subtitle = [city, state, postcode].filter(Boolean).join(', ');
    scored.push({
      rank,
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

  scored.sort((a, b) => a.rank - b.rank);
  return scored.slice(0, 8).map(({ rank, ...rest }) => rest);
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
  const fullQ = cleanCity && !cleanQ.toLowerCase().includes(cleanCity.toLowerCase())
    ? `${cleanQ} ${cleanCity}`
    : cleanQ;

  // 1. Primary: Photon API (OpenStreetMap fast autocomplete)
  try {
    const params = new URLSearchParams({
      q: `${fullQ} India`,
      limit: '16',
      lang: 'en',
    });
    const data = await fetchJson(`https://photon.komoot.io/api/?${params.toString()}`, {}, 7000);
    const items = normalizePhotonFeatures(data?.features || [], cleanCity);
    if (items.length > 0) return items;
  } catch (_) {}

  // 2. Fallback: OpenStreetMap Nominatim
  try {
    const params = new URLSearchParams({
      q: fullQ,
      format: 'jsonv2',
      addressdetails: '1',
      countrycodes: 'in',
      limit: '8',
      'accept-language': 'en',
    });
    const rows = await fetchJson(`https://nominatim.openstreetmap.org/search?${params.toString()}`, {}, 8000);
    if (Array.isArray(rows)) {
      return rows
        .map((r) => {
          const addr = r.address || {};
          const name = String(
            r.name || addr.suburb || addr.neighbourhood || addr.city_district || addr.town || ''
          ).trim();
          const rCity = String(addr.city || addr.town || addr.state_district || '').trim();
          const rState = String(addr.state || '').trim();
          const lat = Number(r.lat);
          const lng = Number(r.lon);
          if (!name || !Number.isFinite(lat) || !Number.isFinite(lng)) return null;
          return {
            name,
            displayName: [name, rCity, rState].filter(Boolean).join(', '),
            city: rCity,
            state: rState,
            postcode: String(addr.postcode || '').trim(),
            type: String(r.type || 'area'),
            lat,
            lng,
          };
        })
        .filter(Boolean);
    }
  } catch (_) {}

  return [];
}

async function expandNearbyLocations({ lat, lng, radiusKm, centerName = '', maxAreas = 20 }) {
  const cleanLat = Number(lat);
  const cleanLng = Number(lng);
  const cleanRadius = Math.max(1, Math.min(25, Math.round(Number(radiusKm || 5) * 10) / 10));
  const cleanMax = Math.max(5, Math.min(50, Number.parseInt(maxAreas || 20, 10) || 20));
  const radiusMeters = Math.round(cleanRadius * 1000);

  const cacheKey = `v3|${cleanLat.toFixed(3)},${cleanLng.toFixed(3)}|${cleanRadius}|${String(centerName || '').trim().toLowerCase()}`;

  if (db.isDbReady()) {
    try {
      const cached = await db.query(
        `SELECT areas FROM location_radius_cache
         WHERE cache_key = $1 AND created_at > NOW() - INTERVAL '14 days'
         LIMIT 1`,
        [cacheKey]
      );
      if (cached.rows[0] && Array.isArray(cached.rows[0].areas) && cached.rows[0].areas.length > 0) {
        return {
          areas: cached.rows[0].areas.slice(0, cleanMax),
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
                tags: { name: nm, place: cand.type },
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

  if (db.isDbReady() && areas.length > 1) {
    db.query(
      `INSERT INTO location_radius_cache (cache_key, center_name, lat, lng, radius_km, areas, created_at)
       VALUES ($1, $2, $3, $4, $5, $6::jsonb, NOW())
       ON CONFLICT (cache_key) DO UPDATE SET
         areas = EXCLUDED.areas,
         created_at = NOW()`,
      [cacheKey, String(centerName || ''), cleanLat, cleanLng, cleanRadius, JSON.stringify(areas)]
    ).catch(() => {});
  }

  return {
    areas,
    cached: false,
    source: usedSource,
  };
}

module.exports = {
  haversineKm,
  parseRadiusPresets,
  normalizePhotonFeatures,
  normalizeNearbyOsmElements,
  suggestLocations,
  expandNearbyLocations,
};
