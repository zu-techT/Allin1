'use strict';

const db = require('./db');

const OSM_USER_AGENT = 'RIDOVEXA-App/1.4 (support@zutech.online)';

const OVERPASS_ENDPOINTS = [
  'https://maps.mail.ru/osm/tools/overpass/api/interpreter',
  'https://overpass-api.de/api/interpreter',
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
      Accept: 'application/json',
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

  const cacheKey = `${cleanLat.toFixed(3)},${cleanLng.toFixed(3)}|${cleanRadius}|${String(centerName || '').trim().toLowerCase()}`;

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

  const overpassQuery = `[out:json][timeout:8];
(
  node["place"~"^(suburb|neighbourhood|quarter|city_district|locality|town|village|residential|industrial|commercial)$"](around:${radiusMeters},${cleanLat},${cleanLng});
  way["place"~"^(suburb|neighbourhood|quarter|locality|town|industrial)$"](around:${radiusMeters},${cleanLat},${cleanLng});
  node["railway"="station"](around:${radiusMeters},${cleanLat},${cleanLng});
);
out center tags 140;`;

  let elements = null;
  let usedSource = 'overpass';

  for (const endpoint of OVERPASS_ENDPOINTS) {
    try {
      const data = await fetchJson(
        endpoint,
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
          body: `data=${encodeURIComponent(overpassQuery)}`,
        },
        8500
      );
      if (Array.isArray(data?.elements)) {
        elements = data.elements;
        usedSource = endpoint.includes('mail.ru') ? 'osm-overpass-fast' : 'osm-overpass';
        break;
      }
    } catch (_) {}
  }

  let areas = normalizeNearbyOsmElements(elements || [], cleanLat, cleanLng, centerName, cleanMax);

  // Secondary fallback: sample ring points with Photon reverse if Overpass mirrors were unreachable
  if (areas.length <= 1) {
    try {
      const degLat = cleanRadius / 111.0;
      const degLng = cleanRadius / (111.0 * Math.max(0.3, Math.cos((cleanLat * Math.PI) / 180)));
      const samplePoints = [
        [cleanLat, cleanLng],
        [cleanLat + degLat * 0.65, cleanLng],
        [cleanLat - degLat * 0.65, cleanLng],
        [cleanLat, cleanLng + degLng * 0.65],
        [cleanLat, cleanLng - degLng * 0.65],
        [cleanLat + degLat * 0.45, cleanLng + degLng * 0.45],
        [cleanLat - degLat * 0.45, cleanLng - degLng * 0.45],
      ];
      const reverseElems = [];
      await Promise.all(
        samplePoints.map(async ([pLat, pLng]) => {
          try {
            const d = await fetchJson(
              `https://photon.komoot.io/reverse?lat=${pLat}&lon=${pLng}&lang=en`,
              {},
              5000
            );
            for (const f of d?.features || []) {
              const pr = f?.properties || {};
              const c = f?.geometry?.coordinates || [];
              const nm = String(pr.district || pr.suburb || pr.locality || pr.name || '').trim();
              if (nm && c.length >= 2) {
                reverseElems.push({
                  lat: Number(c[1]),
                  lon: Number(c[0]),
                  tags: { name: nm, place: pr.osm_value || 'locality' },
                });
              }
            }
          } catch (_) {}
        })
      );
      if (reverseElems.length > 0) {
        areas = normalizeNearbyOsmElements(reverseElems, cleanLat, cleanLng, centerName, cleanMax);
        usedSource = 'photon-reverse-fallback';
      }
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
