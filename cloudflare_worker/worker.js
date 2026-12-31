/**
 * Link vault — Cloudflare Worker for Web Link Previews & CORS-Safe Thumbnails
 *
 * Endpoints:
 *   GET /preview?url=<encoded_target_url>
 *     Returns JSON: { normalizedUrl, title, description, imageUrl }
 *   GET /image?url=<encoded_image_url>
 *     Streams the remote thumbnail with CORS headers (Access-Control-Allow-Origin: *)
 */

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type',
};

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

function isPrivateHost(hostname) {
  const h = hostname.toLowerCase();
  if (
    h === 'localhost' ||
    h.endsWith('.local') ||
    h === '::1' ||
    h.startsWith('127.') ||
    h.startsWith('10.') ||
    h.startsWith('192.168.') ||
    h.startsWith('169.254.') ||
    h.startsWith('0.')
  ) {
    return true;
  }
  const match172 = h.match(/^172\.(\d+)\./);
  if (match172) {
    const second = parseInt(match172[1], 10);
    if (second >= 16 && second <= 31) return true;
  }
  return false;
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
    return new URL(raw, baseUrl).toString();
  } catch {
    return null;
  }
}

async function fetchWithHeaders(targetUrl, headers) {
  const res = await fetch(targetUrl, {
    headers,
    redirect: 'follow',
  });
  if (res.status >= 500) return null;
  const html = await res.text();
  if (!html || !html.trim()) return null;

  const finalUrl = res.url || targetUrl;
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
    const res = await fetch(embedUrl, { headers: BROWSER_HEADERS, redirect: 'follow' });
    const html = await res.text();
    if (!html) return null;

    const imgMatch = html.match(/class=["'][^"']*EmbeddedMediaImage[^"']*["'][^>]*src=["']([^"']+)["']/i) ||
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

async function handlePreview(rawUrl) {
  let targetUrl = (rawUrl || '').trim();
  if (!targetUrl) {
    return new Response(JSON.stringify({ error: 'Missing url parameter' }), {
      status: 400,
      headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
    });
  }

  let parsed;
  try {
    parsed = new URL(targetUrl);
  } catch {
    return new Response(JSON.stringify({ error: 'Invalid URL' }), {
      status: 400,
      headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
    });
  }

  if ((parsed.protocol !== 'http:' && parsed.protocol !== 'https:') || isPrivateHost(parsed.hostname)) {
    return new Response(JSON.stringify({ error: 'Disallowed URL' }), {
      status: 403,
      headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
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
      ...CORS_HEADERS,
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'public, max-age=3600',
    },
  });
}

async function handleImageProxy(rawUrl) {
  let parsed;
  try {
    parsed = new URL((rawUrl || '').trim());
  } catch {
    return new Response('Invalid image URL', { status: 400, headers: CORS_HEADERS });
  }

  if ((parsed.protocol !== 'http:' && parsed.protocol !== 'https:') || isPrivateHost(parsed.hostname)) {
    return new Response('Disallowed image URL', { status: 403, headers: CORS_HEADERS });
  }

  const res = await fetch(parsed.toString(), {
    headers: {
      'User-Agent': BROWSER_HEADERS['User-Agent'],
      Accept: 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
    },
    redirect: 'follow',
  });

  const contentType = res.headers.get('content-type') || 'image/jpeg';
  if (!res.ok || contentType.toLowerCase().includes('text/html')) {
    return new Response('Image unavailable', { status: 404, headers: CORS_HEADERS });
  }

  return new Response(res.body, {
    status: 200,
    headers: {
      ...CORS_HEADERS,
      'Content-Type': contentType,
      'Cache-Control': 'public, max-age=86400',
    },
  });
}

export default {
  async fetch(request) {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    const url = new URL(request.url);
    if (url.pathname === '/preview') {
      return handlePreview(url.searchParams.get('url'));
    }
    if (url.pathname === '/image') {
      return handleImageProxy(url.searchParams.get('url'));
    }

    return new Response(
      JSON.stringify({
        service: 'Link vault Preview Worker',
        endpoints: ['/preview?url=...', '/image?url=...'],
      }),
      {
        status: 200,
        headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
      }
    );
  },
};
