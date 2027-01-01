/**
 * Link vault — Hardened Cloudflare Worker for Web Link Previews & CORS-Safe Thumbnails
 *
 * Optional Environment Variable (recommended in Cloudflare Dashboard -> Settings -> Variables):
 *   ALLOWED_ORIGINS = comma-separated list of allowed origins (e.g. your GitHub Pages origin)
 *   When unset, falls back to '*' for backwards compatibility.
 *
 * Endpoints:
 *   GET /preview?url=<encoded_target_url>
 *   GET /image?url=<encoded_image_url>
 */

const MAX_REDIRECTS = 5;
const MAX_HTML_BYTES = 2 * 1024 * 1024; // 2 MB cap for HTML preview pages
const MAX_IMAGE_BYTES = 5 * 1024 * 1024; // 5 MB cap for proxied thumbnails

const ALLOWED_IMAGE_MIME_TYPES = new Set([
  'image/jpeg',
  'image/jpg',
  'image/png',
  'image/webp',
  'image/gif',
  'image/avif',
  'image/x-icon',
  'image/vnd.microsoft.icon',
]);

const WHATSAPP_HEADERS = {
  'User-Agent': 'WhatsApp/2.23.20.0',
  Accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
  'Accept-Language': 'ar,en-US;q=0.9,en;q=0.8',
};

const FACEBOOK_BOT_HEADERS = {
  'User-Agent': 'facebookexternalhit/1.1',
  Accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
  'Accept-Language': 'ar,en-US;q=0.9,en;q=0.8',
};

const TWITTER_BOT_HEADERS = {
  'User-Agent': 'Twitterbot/1.0',
  Accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
};

const BROWSER_HEADERS = {
  'User-Agent':
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36',
  Accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
  'Accept-Language': 'ar,en-US;q=0.9,en;q=0.8',
};

function buildCorsHeaders(request, env) {
  const configured = (env && env.ALLOWED_ORIGINS ? String(env.ALLOWED_ORIGINS) : '').trim();
  const base = {
    'Access-Control-Allow-Methods': 'GET, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type',
    'X-Content-Type-Options': 'nosniff',
    'Referrer-Policy': 'no-referrer',
  };

  if (!configured) {
    return { ...base, 'Access-Control-Allow-Origin': '*' };
  }

  const allowedList = configured
    .split(',')
    .map((s) => s.trim().replace(/\/+$/, ''))
    .filter(Boolean);
  const reqOrigin = (request.headers.get('Origin') || '').replace(/\/+$/, '');
  if (reqOrigin && allowedList.includes(reqOrigin)) {
    return { ...base, 'Access-Control-Allow-Origin': reqOrigin, Vary: 'Origin' };
  }
  return { ...base, Vary: 'Origin' };
}

function isOriginAllowed(request, env) {
  const configured = (env && env.ALLOWED_ORIGINS ? String(env.ALLOWED_ORIGINS) : '').trim();
  if (!configured) return true;
  const allowedList = configured
    .split(',')
    .map((s) => s.trim().replace(/\/+$/, ''))
    .filter(Boolean);
  const reqOrigin = (request.headers.get('Origin') || '').replace(/\/+$/, '');
  // Allow browser <img> requests with matching Referer origin or direct Origin header
  if (reqOrigin && allowedList.includes(reqOrigin)) return true;
  const referer = request.headers.get('Referer') || '';
  if (referer) {
    try {
      const refOrigin = new URL(referer).origin.replace(/\/+$/, '');
      if (allowedList.includes(refOrigin)) return true;
    } catch {
      return false;
    }
  }
  return false;
}

function isPrivateHost(hostname) {
  const h = hostname.toLowerCase().replace(/^\[|\]$/g, '');
  if (
    !h ||
    h === 'localhost' ||
    h === 'metadata.google.internal' ||
    h === 'metadata' ||
    h.endsWith('.local') ||
    h.endsWith('.internal') ||
    h === '::1' ||
    h === '::' ||
    h.startsWith('fc') ||
    h.startsWith('fd') ||
    h.startsWith('fe80') ||
    h.startsWith('::ffff:') ||
    h.startsWith('127.') ||
    h.startsWith('10.') ||
    h.startsWith('192.168.') ||
    h.startsWith('169.254.') ||
    h.startsWith('0.')
  ) {
    return true;
  }

  // 172.16.0.0/12
  const match172 = h.match(/^172\.(\d+)\./);
  if (match172) {
    const second = parseInt(match172[1], 10);
    if (second >= 16 && second <= 31) return true;
  }

  // 100.64.0.0/10 (CGNAT)
  const match100 = h.match(/^100\.(\d+)\./);
  if (match100) {
    const second = parseInt(match100[1], 10);
    if (second >= 64 && second <= 127) return true;
  }

  return false;
}

function isSafeExternalUrl(rawUrl) {
  let parsed;
  try {
    parsed = new URL((rawUrl || '').trim());
  } catch {
    return null;
  }
  if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') return null;
  if (isPrivateHost(parsed.hostname)) return null;
  return parsed;
}

/**
 * Fetches an external URL while manually following redirects and re-validating
 * every redirect hop against private/internal hosts (SSRF-safe redirect follower).
 */
async function safeFetch(initialUrl, headers) {
  let currentUrl = initialUrl;
  for (let hop = 0; hop <= MAX_REDIRECTS; hop++) {
    const parsed = isSafeExternalUrl(currentUrl);
    if (!parsed) {
      throw new Error('Disallowed target or redirect URL');
    }
    const res = await fetch(parsed.toString(), {
      headers,
      redirect: 'manual',
    });

    if (res.status >= 300 && res.status < 400) {
      const location = res.headers.get('location');
      if (!location) return { res, finalUrl: parsed.toString() };
      currentUrl = new URL(location, parsed.toString()).toString();
      continue;
    }
    return { res, finalUrl: parsed.toString() };
  }
  throw new Error('Too many redirects');
}

async function readTextWithLimit(res, maxBytes) {
  const contentLength = parseInt(res.headers.get('content-length') || '0', 10);
  if (contentLength > maxBytes) {
    return '';
  }
  const reader = res.body?.getReader();
  if (!reader) return '';
  const chunks = [];
  let collected = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    const remaining = maxBytes - collected;
    if (value.byteLength >= remaining) {
      chunks.push(value.subarray(0, remaining));
      collected += remaining;
      await reader.cancel();
      break;
    }
    chunks.push(value);
    collected += value.byteLength;
  }
  const merged = new Uint8Array(collected);
  let offset = 0;
  for (const chunk of chunks) {
    merged.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return new TextDecoder('utf-8', { fatal: false }).decode(merged);
}

function isSocialPlatform(host) {
  const h = host.toLowerCase();
  return (
    h.includes('instagram') ||
    h.includes('instagr') ||
    h.includes('facebook') ||
    h.startsWith('fb.') ||
    h.includes('.fb.') ||
    h.includes('threads') ||
    h.includes('tiktok') ||
    h === 'x.com' ||
    h.endsWith('.x.com') ||
    h.includes('twitter') ||
    h.includes('linkedin')
  );
}

function isGenericLogo(imageUrl) {
  try {
    const p = new URL(imageUrl).pathname.toLowerCase();
    return (
      p.includes('/rsrc') ||
      p.includes('rsrc.php') ||
      p.includes('/static/') ||
      p.includes('fb_icon') ||
      p.endsWith('.ico') ||
      p.includes('favicon')
    );
  } catch {
    return false;
  }
}

function decodeHtmlEntities(str) {
  if (!str) return '';
  return str
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&#x27;/g, "'")
    .replace(/&#x2F;/g, '/')
    .replace(/&#(\d+);/g, (_, num) => String.fromCharCode(parseInt(num, 10)))
    .replace(/&#x([0-9a-fA-F]+);/g, (_, hex) => String.fromCharCode(parseInt(hex, 16)))
    .replace(/\s+/g, ' ')
    .trim();
}

function extractMeta(html, attrName, attrValue) {
  const escaped = attrValue.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const re1 = new RegExp(
    `<meta[^>]*\\b${attrName}\\s*=\\s*["']${escaped}["'][^>]*\\bcontent\\s*=\\s*["']([^"']*)["'][^>]*>`,
    'i'
  );
  const m1 = html.match(re1);
  if (m1 && m1[1]) return decodeHtmlEntities(m1[1]);

  const re2 = new RegExp(
    `<meta[^>]*\\bcontent\\s*=\\s*["']([^"']*)["'][^>]*\\b${attrName}\\s*=\\s*["']${escaped}["'][^>]*>`,
    'i'
  );
  const m2 = html.match(re2);
  if (m2 && m2[1]) return decodeHtmlEntities(m2[1]);
  return '';
}

function extractLinkHref(html, relContains) {
  const re = new RegExp(
    `<link[^>]*\\brel\\s*=\\s*["'][^"']*${relContains}[^"']*["'][^>]*\\bhref\\s*=\\s*["']([^"']+)["'][^>]*>`,
    'i'
  );
  const m = html.match(re);
  return m && m[1] ? decodeHtmlEntities(m[1]) : '';
}

function extractTitleTag(html) {
  const m = html.match(/<title[^>]*>([\s\S]*?)<\/title>/i);
  return m && m[1] ? decodeHtmlEntities(m[1]) : '';
}

function resolveUrl(baseUrl, raw) {
  if (!raw || raw.startsWith('data:')) return null;
  try {
    const resolved = new URL(raw, baseUrl);
    if (resolved.protocol !== 'http:' && resolved.protocol !== 'https:') return null;
    return resolved.toString();
  } catch {
    return null;
  }
}

async function fetchWithHeaders(targetUrl, headers) {
  const { res, finalUrl } = await safeFetch(targetUrl, headers);
  if (res.status >= 500) return null;
  const html = await readTextWithLimit(res, MAX_HTML_BYTES);
  if (!html || !html.trim()) return null;

  const hostLabel = new URL(finalUrl).hostname.replace(/^www\./, '');

  const title =
    extractMeta(html, 'property', 'og:title') ||
    extractMeta(html, 'name', 'twitter:title') ||
    extractTitleTag(html) ||
    hostLabel;

  const description =
    extractMeta(html, 'property', 'og:description') ||
    extractMeta(html, 'name', 'twitter:description') ||
    extractMeta(html, 'name', 'description') ||
    '';

  const candidates = [
    extractMeta(html, 'property', 'og:image:secure_url'),
    extractMeta(html, 'property', 'og:image'),
    extractMeta(html, 'name', 'twitter:image'),
    extractMeta(html, 'name', 'twitter:image:src'),
    extractLinkHref(html, 'image_src'),
    extractLinkHref(html, 'apple-touch-icon'),
    extractLinkHref(html, 'icon'),
  ];

  let imageUrl = null;
  for (const raw of candidates) {
    const resolved = resolveUrl(finalUrl, raw);
    if (!resolved) continue;
    if (!isGenericLogo(resolved)) {
      imageUrl = resolved;
      break;
    }
    if (!imageUrl) imageUrl = resolved;
  }

  return { normalizedUrl: targetUrl, title, description, imageUrl };
}

async function fetchInstagramEmbedFallback(targetUrl, parsedUrl) {
  try {
    const segments = parsedUrl.pathname.split('/').filter(Boolean);
    if (segments.length < 2) return null;
    const [type, code] = segments;
    if (!['reel', 'reels', 'p', 'tv'].includes(type)) return null;

    const embedUrl = `${parsedUrl.origin}/${type}/${code}/embed/captioned/`;
    const { res } = await safeFetch(embedUrl, BROWSER_HEADERS);
    const html = await readTextWithLimit(res, MAX_HTML_BYTES);
    if (!html) return null;

    const imgMatch =
      html.match(/class=["'][^"']*EmbeddedMediaImage[^"']*["'][^>]*src=["']([^"']+)["']/i) ||
      html.match(/src=["']([^"']+)["'][^>]*class=["'][^"']*EmbeddedMediaImage[^"']*["']/i);
    const imageUrl = imgMatch && imgMatch[1] ? decodeHtmlEntities(imgMatch[1]) : null;

    const userMatch = html.match(/class=["'][^"']*UsernameText[^"']*["'][^>]*>([^<]+)</i);
    const username = userMatch && userMatch[1] ? decodeHtmlEntities(userMatch[1]) : '';

    return {
      normalizedUrl: targetUrl,
      title: username ? `${username} on Instagram` : '',
      description: '',
      imageUrl,
    };
  } catch {
    return null;
  }
}

async function handlePreview(rawUrl, corsHeaders) {
  const targetUrl = (rawUrl || '').trim();
  if (!targetUrl) {
    return new Response(JSON.stringify({ error: 'Missing url parameter' }), {
      status: 400,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }

  const parsed = isSafeExternalUrl(targetUrl);
  if (!parsed) {
    return new Response(JSON.stringify({ error: 'Disallowed URL' }), {
      status: 403,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }

  const headerSequence = isSocialPlatform(parsed.hostname)
    ? [WHATSAPP_HEADERS, FACEBOOK_BOT_HEADERS, TWITTER_BOT_HEADERS, BROWSER_HEADERS]
    : [BROWSER_HEADERS, WHATSAPP_HEADERS, FACEBOOK_BOT_HEADERS];

  let best = null;
  for (const headers of headerSequence) {
    try {
      const result = await fetchWithHeaders(targetUrl, headers);
      if (!result) continue;
      const hasRealImage = result.imageUrl && !isGenericLogo(result.imageUrl);
      const lowerTitle = (result.title || '').toLowerCase();
      const hasRichText =
        result.description.length > 0 ||
        (result.title.length > 0 && lowerTitle !== 'instagram' && lowerTitle !== 'facebook');

      if (!best) {
        best = result;
      } else {
        const bestHasRealImage = best.imageUrl && !isGenericLogo(best.imageUrl);
        if (
          (hasRealImage && !bestHasRealImage) ||
          (hasRealImage === bestHasRealImage && result.description.length > best.description.length)
        ) {
          best = result;
        }
      }

      if (hasRealImage && hasRichText) {
        break;
      }
    } catch {
      // Try next UA
    }
  }

  if (
    parsed.hostname.toLowerCase().includes('instagram') &&
    (!best || !best.imageUrl || isGenericLogo(best.imageUrl))
  ) {
    const ig = await fetchInstagramEmbedFallback(targetUrl, parsed);
    if (ig) {
      best = {
        normalizedUrl: targetUrl,
        title: ig.title || best?.title || parsed.hostname,
        description: ig.description || best?.description || '',
        imageUrl: ig.imageUrl || best?.imageUrl || null,
      };
    }
  }

  const payload = best || {
    normalizedUrl: targetUrl,
    title: parsed.hostname.replace(/^www\./, ''),
    description: '',
    imageUrl: null,
  };

  return new Response(JSON.stringify(payload), {
    status: 200,
    headers: {
      ...corsHeaders,
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'public, max-age=3600',
    },
  });
}

async function handleImageProxy(rawUrl, corsHeaders) {
  const parsed = isSafeExternalUrl(rawUrl);
  if (!parsed) {
    return new Response('Disallowed image URL', { status: 403, headers: corsHeaders });
  }

  let res;
  try {
    ({ res } = await safeFetch(parsed.toString(), {
      'User-Agent': BROWSER_HEADERS['User-Agent'],
      Accept: 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
    }));
  } catch {
    return new Response('Disallowed image redirect', { status: 403, headers: corsHeaders });
  }

  const rawContentType = (res.headers.get('content-type') || '').toLowerCase();
  const mimeType = rawContentType.split(';')[0].trim();
  const contentLength = parseInt(res.headers.get('content-length') || '0', 10);

  if (!res.ok || !ALLOWED_IMAGE_MIME_TYPES.has(mimeType) || contentLength > MAX_IMAGE_BYTES) {
    return new Response('Image unavailable', { status: 404, headers: corsHeaders });
  }

  return new Response(res.body, {
    status: 200,
    headers: {
      ...corsHeaders,
      'Content-Type': mimeType,
      'Content-Security-Policy': "default-src 'none'; sandbox",
      'Cache-Control': 'public, max-age=86400',
    },
  });
}

export default {
  async fetch(request, env) {
    const corsHeaders = buildCorsHeaders(request, env);

    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders });
    }

    if (request.method !== 'GET') {
      return new Response('Method Not Allowed', { status: 405, headers: corsHeaders });
    }

    if (!isOriginAllowed(request, env)) {
      return new Response('Forbidden Origin', { status: 403, headers: corsHeaders });
    }


    const url = new URL(request.url);
    const ip = request.headers.get('CF-Connecting-IP') || 'unknown';

    if (url.pathname === '/preview' && env && env.PREVIEW_RATE_LIMITER) {
      const { success } = await env.PREVIEW_RATE_LIMITER.limit({ key: `preview:${ip}` });
      if (!success) {
        return new Response('Too Many Requests', {
          status: 429,
          headers: { ...corsHeaders, 'Retry-After': '60' },
        });
      }
    } else if (url.pathname === '/image' && env && env.IMAGE_RATE_LIMITER) {
      const { success } = await env.IMAGE_RATE_LIMITER.limit({ key: `image:${ip}` });
      if (!success) {
        return new Response('Too Many Requests', {
          status: 429,
          headers: { ...corsHeaders, 'Retry-After': '60' },
        });
      }
    }

    if (url.pathname === '/preview') {
      return handlePreview(url.searchParams.get('url'), corsHeaders);
    }
    if (url.pathname === '/image') {
      return handleImageProxy(url.searchParams.get('url'), corsHeaders);
    }

    return new Response(
      JSON.stringify({
        service: 'Link vault Preview Worker',
        status: 'ok',
      }),
      {
        status: 200,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      }
    );
  },
};
