import 'dart:typed_data';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Shared multi-layer ad, popunder, tracker, VAST/preroll and redirect blocker
/// used across all WebView players and extractor dialogs.
class AdBlocker {
  static const List<String> _adDomainFragments = [
    'doubleclick.net',
    'googlesyndication.com',
    'googleadservices.com',
    'googletagservices.com',
    'google-analytics.com',
    'googletagmanager.com',
    'adservice.google.',
    'popads.net',
    'popcash.net',
    'propellerads.com',
    'propellerclick.com',
    'exoclick.com',
    'exosrv.com',
    'adsterra.com',
    'clickadu.com',
    'hilltopads.net',
    'hilltopads.com',
    'monetag.com',
    'trafficjunky.com',
    'trafficjunky.net',
    'juicyads.com',
    'admaven.com',
    'ad-maven.com',
    'onclkds.com',
    'onclickalgo.com',
    'onclickperformance.com',
    'highrevenuegate.com',
    'highperformanceformat.com',
    'effectivegatecpm.com',
    'profitabledisplaynetwork.com',
    'profitablecpmrate.com',
    'hipulteriorfarm.com',
    'bancadeltempoidea.org',
    'histats.com',
    'mc.yandex.ru',
    'acint.net',
    'realsrv.com',
    'tsyndicate.com',
    'magsrv.com',
    'a-ads.com',
    'adnxs.com',
    'criteo.com',
    'outbrain.com',
    'taboola.com',
    'mgid.com',
    'revcontent.com',
    'pushwoosh.com',
    'onesignal.com',
    'syndication.realsrv.com',
    'syndication.exdynsrv.com',
    'syndication.exosrv.com',
    'exdynsrv.com',
    'bidgear.com',
    'galaksion.com',
    'evadav.com',
    'richads.com',
    'pushground.com',
    'bidvertiser.com',
    'adskeeper.com',
    'bet365.',
    '1xbet.',
    'parimatch.',
    'ggbet.',
    'totalcasino.',
    'sts.pl/bonus',
    'fortuna.pl/bonus',
    'vulcanvegas',
    'vulkanvegas',
    'vulkanspiele',
    'lemoncasino',
    'icecasino',
    'mostbet.',
    'melbet.',
    'pin-up.',
    'plarium.',
    'ww1.vidsrc',
    'whos.amung.us',
    'amung.us',
    'yandex.ru/metrika',
    'clarity.ms',
    'hotjar.com',
    'disable-devtool',
    'sbx.js',
    'imasdk.googleapis.com',
    'adsco.re',
    'poperblocker',
    'alwingulla.com',
    'upskittyan.com',
    'wpadmngr.com',
    'bvtpk.com',
    'dtscout.com',
    'acscdn.com',
    'rtmark.net',
    'nap5k.com',
    'dolohen.com',
    'lzadserving',
    'tizerclik',
    'clkmon.com',
    'clksite.com',
    'clkrev.com',
    'go.oclasrv.com',
    'oclasrv.com',
    'adcash.com',
    'a.magsrv.com',
    'a.realsrv.com',
    's.magsrv.com',
  ];

  static final RegExp _adPathRegex = RegExp(
    r'(?:[/?&=._-])(?:vast|vpaid|preroll|midroll|postroll|popunder|popup|clickunder|adserver|adsystem|adtag|adsense|adsbygoogle|popads|adsterra|invoke\.js)(?:[/?&=._-]|$)|/ads/|_ads\.js|/ad\.js|/pop\.js|/banner|/promo/',
    caseSensitive: false,
  );

  /// Hosts that must never be blocked during Cloudflare/captcha/login flows.
  static const List<String> _captchaAndAuthFragments = [
    'challenges.cloudflare.com',
    'cloudflare.com',
    'hcaptcha.com',
    'recaptcha.net',
    'google.com/recaptcha',
    'gstatic.com/recaptcha',
    'turnstile',
  ];

  /// Whitelisted streaming/embed host fragments allowed for main-frame navigation.
  static const List<String> _allowedVideoHostFragments = [
    'vidsrc.',
    'vidneo.',
    'cda.pl',
    'vider.',
    'filemoon.',
    'streamlyplayero.',
    'dood',
    'd000d',
    'ds2play',
    'dsvplay',
    'streamtape.',
    'strtape.',
    'voe.',
    'voe-unblock',
    'luluvdo.',
    'lulustream.',
    'streamwish.',
    'wishembed.',
    'awish.',
    'vidhide.',
    'vidhidepro.',
    'vidhidefast.',
    'byse.',
    'mixdrop.',
    'mxdrop.',
    'ok.ru',
    'vk.com',
    'vkvideo.ru',
    'dailymotion.',
    'dai.ly',
    'vidoza.',
    'videzz.',
    'uqload.',
    'supervideo.',
    'mp4upload.',
    'sibnet.',
    'netu.',
    'hqq.',
    'waaw.',
    'filman.',
    'ekino.',
    'obejrzyj.',
    'docchi.',
    'bajeczki.',
    'streamup.',
    'vidmoly.',
    'filelions.',
    'fembed.',
    'embed.',
    'cloudnestra.',
    'rcp.vidsrc',
    'prorcp',
    'tmstr',
    'megacloud.',
    'rabbitstream.',
    'dokicloud.',
    'upcloud.',
    'vidplay.',
    'mycloud.',
  ];

  static bool isCaptchaOrAuthUrl(String rawUrl) {
    final lower = rawUrl.toLowerCase();
    for (final frag in _captchaAndAuthFragments) {
      if (lower.contains(frag)) return true;
    }
    return false;
  }

  /// Returns true when [rawUrl] belongs to a known ad network, tracker,
  /// popunder, casino redirect, or VAST/preroll stream.
  static bool isAdOrTrackerUrl(String rawUrl) {
    if (rawUrl.isEmpty) return false;
    final lower = rawUrl.toLowerCase();

    // Never block Cloudflare / reCAPTCHA / hCaptcha challenge requests.
    if (isCaptchaOrAuthUrl(lower)) return false;

    final uri = Uri.tryParse(rawUrl);
    final host = uri?.host.toLowerCase() ?? '';

    for (final frag in _adDomainFragments) {
      if (host.contains(frag) || lower.contains('//$frag') || lower.contains('.$frag')) {
        return true;
      }
    }

    if (_adPathRegex.hasMatch(lower)) {
      return true;
    }

    return false;
  }

  /// Checks whether a main-frame navigation to [targetUrl] should be allowed
  /// while playing [initialUrl]. Prevents ad/phishing redirects away from the player.
  static bool isAllowedVideoHost(String targetUrl, String initialUrl) {
    if (!targetUrl.startsWith('http://') && !targetUrl.startsWith('https://')) {
      return false;
    }
    if (isAdOrTrackerUrl(targetUrl)) return false;
    if (isCaptchaOrAuthUrl(targetUrl)) return true;

    final initHost =
        Uri.tryParse(initialUrl)?.host.toLowerCase().replaceFirst('www.', '') ??
            '';
    final targetUri = Uri.tryParse(targetUrl);
    final targetHost =
        targetUri?.host.toLowerCase().replaceFirst('www.', '') ?? '';

    if (targetHost.isEmpty) return false;
    if (initHost.isNotEmpty &&
        (targetHost == initHost || targetHost.endsWith('.$initHost'))) {
      return true;
    }

    for (final frag in _allowedVideoHostFragments) {
      if (targetHost.contains(frag)) {
        return true;
      }
    }

    final path = targetUri?.path.toLowerCase() ?? '';
    if (path.startsWith('/embed/') || path.startsWith('/e/')) {
      return true;
    }

    return false;
  }

  /// Builds native WebView [ContentBlocker] rules for ad networks and overlays.
  static List<ContentBlocker> buildContentBlockers() {
    final blockers = <ContentBlocker>[
      ContentBlocker(
        trigger: ContentBlockerTrigger(urlFilter: '.*'),
        action: ContentBlockerAction(
          type: ContentBlockerActionType.CSS_DISPLAY_NONE,
          selector:
              '.vidsrc-bottom-ad, .msam-ad, ins.adsbygoogle, [class*="popunder"], [id*="popunder"], [class*="ad-banner"], [id*="ad-banner"], [data-ad-slot], [data-ad-client], iframe[src*="doubleclick"], iframe[src*="googlesyndication"], iframe[src*="exoclick"], iframe[src*="adsterra"], iframe[src*="popads"]',
        ),
      ),
    ];

    for (final domain in _adDomainFragments) {
      final escaped = RegExp.escape(domain);
      blockers.add(
        ContentBlocker(
          trigger: ContentBlockerTrigger(
            urlFilter: '.*$escaped.*',
            resourceType: [
              ContentBlockerTriggerResourceType.SCRIPT,
              ContentBlockerTriggerResourceType.IMAGE,
              ContentBlockerTriggerResourceType.STYLE_SHEET,
              ContentBlockerTriggerResourceType.DOCUMENT,
              ContentBlockerTriggerResourceType.RAW,
              ContentBlockerTriggerResourceType.POPUP,
              ContentBlockerTriggerResourceType.MEDIA,
            ],
          ),
          action: ContentBlockerAction(
            type: ContentBlockerActionType.BLOCK,
          ),
        ),
      );
    }

    return blockers;
  }

  /// Empty HTTP 204 response used by `shouldInterceptRequest` to kill ad calls.
  static WebResourceResponse emptyBlockedResponse() {
    return WebResourceResponse(
      contentType: 'text/plain',
      contentEncoding: 'utf-8',
      statusCode: 204,
      reasonPhrase: 'Blocked',
      data: Uint8List(0),
    );
  }

  /// Anti-ad / anti-popunder / anti-click-hijack script injected at document start
  /// and re-run on load stop.
  static const String antiAdJs = r'''
(function() {
  if (!window.__pvAdBlockerInstalled) {
    window.__pvAdBlockerInstalled = true;

    const adRe = /(doubleclick|googlesyndication|googleadservices|popads|popcash|propellerads|propellerclick|exoclick|exosrv|adsterra|clickadu|hilltopads|monetag|trafficjunky|juicyads|admaven|onclkds|highrevenuegate|effectivegatecpm|profitabledisplaynetwork|profitablecpmrate|hipulteriorfarm|bancadeltempoidea|histats|mc\.yandex|acint|realsrv|tsyndicate|magsrv|bet365|1xbet|parimatch|ggbet|totalcasino|vulcanvegas|vulkanvegas|vulkanspiele|mostbet|melbet|popunder|vast|preroll|adsco\.re|alwingulla|acscdn|rtmark|nap5k|dolohen|oclasrv|adcash)/i;

    // 1. Permanently lock window.open so popunders cannot spawn.
    try {
      const noopOpen = function() { return null; };
      Object.defineProperty(window, 'open', {
        value: noopOpen,
        writable: false,
        configurable: false
      });
    } catch (_) {
      try { window.open = function() { return null; }; } catch (__) {}
    }

    // 2. Suppress annoying alert/confirm/prompt ad traps.
    try { window.alert = function() {}; } catch (_) {}
    try { window.confirm = function() { return false; }; } catch (_) {}
    try { window.prompt = function() { return null; }; } catch (_) {}

    // 3. Intercept programmatic anchor clicks opening new tabs or ad URLs.
    try {
      const origClick = HTMLAnchorElement.prototype.click;
      HTMLAnchorElement.prototype.click = function() {
        const href = (this.getAttribute('href') || this.href || '').toString();
        const target = (this.getAttribute('target') || '').toLowerCase();
        if (target === '_blank' || (href && adRe.test(href))) {
          return;
        }
        return origClick.apply(this, arguments);
      };
    } catch (_) {}

    // 4. Block capture-phase click/touch hijacks on invisible overlays & _blank ad links.
    function isHijackTarget(target) {
      let el = target;
      let depth = 0;
      while (el && el !== document.body && depth < 6) {
        if (el.tagName === 'A') {
          const href = (el.getAttribute('href') || el.href || '').toString();
          const targetAttr = (el.getAttribute('target') || '').toLowerCase();
          if (targetAttr === '_blank' && href && !href.startsWith('#')) {
            return true;
          }
          if (href && adRe.test(href)) {
            return true;
          }
        }
        try {
          const style = window.getComputedStyle(el);
          const pos = style.position;
          const z = parseInt(style.zIndex || '0', 10);
          const opacity = parseFloat(style.opacity || '1');
          const bg = style.backgroundColor || '';
          const isTransparentBg = bg === 'transparent' || bg === 'rgba(0, 0, 0, 0)';
          if ((pos === 'fixed' || pos === 'absolute') && z >= 999) {
            const rect = el.getBoundingClientRect();
            const coversBig =
              rect.width >= window.innerWidth * 0.65 &&
              rect.height >= window.innerHeight * 0.55;
            const hasVideo = el.querySelector && el.querySelector('video, iframe');
            if (coversBig && !hasVideo && (opacity < 0.08 || isTransparentBg)) {
              el.style.pointerEvents = 'none';
              el.style.display = 'none';
              return true;
            }
          }
        } catch (_) {}
        el = el.parentElement;
        depth++;
      }
      return false;
    }

    ['click', 'pointerdown', 'touchstart'].forEach(function(evtName) {
      document.addEventListener(evtName, function(e) {
        try {
          if (isHijackTarget(e.target)) {
            e.preventDefault();
            e.stopPropagation();
            e.stopImmediatePropagation();
          }
        } catch (_) {}
      }, true);
    });

    // 5. Lightweight removal of injected ad containers, scripts, and iframes.
    // No repeating setInterval and no full-DOM getComputedStyle scans.
    function cleanAds(root) {
      try {
        const scope = root && root.querySelectorAll ? root : document;
        scope.querySelectorAll(
          '.vidsrc-bottom-ad, .msam-ad, ins.adsbygoogle, [class*="popunder"], [id*="popunder"], [data-ad-slot], [data-ad-client], a[target="_blank"]'
        ).forEach(function(el) {
          if (el.tagName === 'A') {
            const href = (el.getAttribute('href') || '').toString();
            if (!href || adRe.test(href) || el.children.length === 0) {
              el.style.pointerEvents = 'none';
              el.style.display = 'none';
              el.removeAttribute('href');
              el.removeAttribute('target');
            }
          } else {
            el.remove();
          }
        });

        scope.querySelectorAll('iframe[src], script[src]').forEach(function(el) {
          const src = (el.getAttribute('src') || '').toString();
          if (src && adRe.test(src)) {
            el.remove();
          }
        });
      } catch (_) {}
    }

    function cleanAddedNodes(mutations) {
      for (let i = 0; i < mutations.length; i++) {
        const added = mutations[i].addedNodes;
        for (let j = 0; j < added.length; j++) {
          const node = added[j];
          if (node && node.nodeType === 1) {
            const tag = node.tagName;
            if (tag === 'IFRAME' || tag === 'SCRIPT') {
              const src = (node.getAttribute('src') || '').toString();
              if (src && adRe.test(src)) {
                node.remove();
                continue;
              }
            }
            if (node.matches && node.matches('.vidsrc-bottom-ad, .msam-ad, ins.adsbygoogle, [class*="popunder"], [id*="popunder"], [data-ad-slot], [data-ad-client]')) {
              node.remove();
              continue;
            }
            if (node.children && node.children.length > 0) {
              cleanAds(node);
            }
          }
        }
      }
    }

    cleanAds(document);
    if (document.documentElement) {
      try {
        const pending = [];
        let timer = null;
        const obs = new MutationObserver(function(muts) {
          for (let i = 0; i < muts.length; i++) pending.push(muts[i]);
          if (timer !== null) return;
          timer = setTimeout(function() {
            const batch = pending.splice(0, pending.length);
            timer = null;
            cleanAddedNodes(batch);
          }, 800);
        });
        obs.observe(document.documentElement, { childList: true, subtree: true });
      } catch (_) {}
    }
    setTimeout(function() { cleanAds(document); }, 2500);
  }
})();
''';

  static UserScript buildAntiAdUserScript() {
    return UserScript(
      source: antiAdJs,
      injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
    );
  }
}
