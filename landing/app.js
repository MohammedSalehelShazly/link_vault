/* Link vault Landing Page — Bilingual Copy, Real Links, Scroll Reveals & Tagline Reveal */

(function () {
  var PROTOCOL = 'https:';
  var LINKS = {
    webApp: [PROTOCOL, '', 'mohammedsalehelshazly.github.io', 'link_vault', ''].join('/'),
    releases: [PROTOCOL, '', 'github.com', 'MohammedSalehelShazly', 'link_vault', 'releases', 'latest'].join('/'),
    repo: [PROTOCOL, '', 'github.com', 'MohammedSalehelShazly', 'link_vault'].join('/')
  };

  /* Load single approved typeface (Manrope) */
  var fontLink = document.createElement('link');
  fontLink.rel = 'stylesheet';
  fontLink.href = [PROTOCOL, '', 'fonts.googleapis.com', 'css2?family=Manrope:wght@400;500;600;700&display=swap'].join('/');
  document.head.appendChild(fontLink);

  var COPY = {
    ar: {
      metaTitle: 'Link vault | احفظ كل روابطك في مكان واحد بدون فوضى',
      metaDesc: 'احفظ روابط إنستغرام ويوتيوب والمقالات بمعاينة تلقائية، وتصنيفات ذكية، ومزامنة مباشرة على Google Drive الخاص بك عبر 5 منصات.',
      skip: 'تخطي إلى المحتوى',
      navBenefits: 'المزايا',
      navHow: 'كيف يعمل',
      navDownloads: 'التحميل',
      navFaq: 'الأسئلة الشائعة',
      navCta: 'افتح نسخة الويب',
      langLabel: 'EN',
      langAria: 'Switch language to English',

      heroEyebrow: 'مجاني ويعمل بدون إنترنت على 5 منصات',
      heroHeadline1: 'احفظ كل روابطك المهمة',
      heroHeadline2: 'واعثر عليها في ثوانٍ بدون فوضى',
      heroSub: 'بدل ما تضيع روابط الريلز والمقالات والأدوات بين محادثات واتساب والملاحظات، يجمعها Link vault في خزنة مرتبة بالصور والتصنيفات مع مزامنة مباشرة على Google Drive الخاص بك.',
      heroPrimaryCta: 'افتح نسخة الويب الآن',
      heroSecondaryCta: 'أو حمّل التطبيق لجهازك (Windows وmacOS وAndroid وLinux)',
      proof1: 'يعمل بدون إنترنت فورًا',
      proof2: 'مزامنة مباشرة على Google Drive الخاص بك',
      proof3: 'عربي وإنجليزي بالكامل',
      proof4: 'مجاني بدون اشتراك',

      problemEyebrow: 'المشكلة والحل',
      problemTitle: 'ليش الروابط اللي بتحفظها بتضيع دايمًا؟',
      problemSub: 'حفظ الروابط في محادثة مع نفسك أو مئات التبويبات المفتوحة بيخلي الرجوع ليها أصعب من البحث عنها من جديد.',
      beforeTitle: 'قبل Link vault',
      before1: 'روابط متفرقة بين واتساب وتيليجرام والملاحظات والمتصفح بدون شكل واضح.',
      before2: 'روابط السوشيال ميديا تظهر كنص طويل بدون صورة أو وصف يفكرك بمحتواها.',
      before3: 'عند تغيير الهاتف أو فتح اللابتوب لا تجد الروابط التي حفظتها سابقًا.',
      afterTitle: 'مع Link vault',
      after1: 'خزنة مرئية موحدة تجلب العنوان والوصف والصورة تلقائيًا لكل رابط.',
      after2: 'تصنيفات ووسوم ذكية وبحث فوري وترتيب مخصص بالسحب والإفلات.',
      after3: 'ملفك محفوظ على جهازك أولًا ومزامن تلقائيًا مع Google Drive الخاص بك.',

      benefitsEyebrow: 'ماذا ستحصل عليه فعليًا',
      benefitsTitle: 'مبني للاستخدام اليومي السريع بدون تعقيد',
      benefitsSub: 'كل ميزة مصممة لتقلل الوقت بين حفظ الرابط والوصول إليه مرة ثانية.',
      ben1Title: 'معاينة مرئية تلقائية حتى لروابط السوشيال ميديا',
      ben1Desc: 'الصق أي رابط من إنستغرام أو فيسبوك أو يوتيوب أو أي مقال ليظهر بالصورة والعنوان والوصف تلقائيًا، مع إمكانية التعديل أو رفع صورة مخصصة.',
      ben2Title: 'سرعة فورية حتى بدون اتصال بالإنترنت',
      ben2Desc: 'الروابط والصور المصغرة تُخزّن محليًا على جهازك مع ملف نسخ احتياطي تلقائي، فتتصفح خزنتك فورًا في أي وقت.',
      ben3Title: 'خصوصية كاملة ومزامنة على Google Drive الخاص بك',
      ben3Desc: 'لا يوجد سيرفر وسيط يحتفظ ببياناتك. المزامنة تتم مباشرة داخل مجلد LinkVault في حساب Google Drive الخاص بك فقط.',
      ben4Title: 'تنظيم مرن يناسب طريقتك في التفكير',
      ben4Desc: 'أضف تصنيفات ووسوم ذكية، عدّل أسماءها أو احذفها بأمان، ورتّب روابطك المهمة بالضغط المطوّل والسحب والإفلات.',

      tagline: 'روابطك وأفكارك ومصادرك اليومية تستحق مكانًا واضحًا وسريعًا يخصك وحدك ويعمل معك على كل أجهزتك.',

      howEyebrow: 'ثلاث خطوات فقط',
      howTitle: 'ابدأ في أقل من دقيقة بدون إنشاء حساب',
      howSub: 'افتح التطبيق وابدأ بحفظ روابطك مباشرة، واربط Google Drive وقتما تحب.',
      step1Title: 'الصق أي رابط',
      step1Desc: 'اضغط إضافة رابط والصق العنوان، وسيجلب التطبيق الصورة والعنوان والوصف تلقائيًا.',
      step2Title: 'رتّبه بالتصنيف والوسوم',
      step2Desc: 'اختر التصنيف وأضف الوسوم باقتراحات فورية، أو اسحب البطاقات لترتيبها بالأولوية التي تريدها.',
      step3Title: 'زامن عبر كل أجهزتك',
      step3Desc: 'سجّل الدخول بحساب Google Drive بضغطة واحدة لتبقى روابطك متطابقة على الويب والكمبيوتر والموبايل.',

      dlEyebrow: 'اختر منصتك',
      dlTitle: 'افتحه من المتصفح أو حمّله على جهازك',
      dlSub: 'كل الإصدارات مجانية ومتوافقة مع نفس ملف المزامنة على Google Drive.',
      webName: 'نسخة الويب',
      webTag: 'بدون تحميل',
      webDesc: 'افتح Link vault مباشرة من أي متصفح مع مزامنة Google Drive فورًا.',
      webBtn: 'افتح نسخة الويب الآن',
      winName: 'Windows',
      winTag: 'حزمة ZIP',
      winDesc: 'تطبيق سطح مكتب سريع لنظام Windows مع حفظ محلي تلقائي في SQLite وملف JSON.',
      winBtn: 'تحميل لنظام Windows',
      macName: 'macOS',
      macTag: 'تطبيق macOS',
      macDesc: 'تجربة أصلية لنظام macOS مع تخزين محلي للصور والروابط ومزامنة فورية.',
      macBtn: 'تحميل لنظام macOS',
      andName: 'Android',
      andTag: 'ملف APK',
      andDesc: 'واجهة مخصصة للهواتف مع بحث سريع وترتيب مخصص وتخزين يعمل بدون إنترنت.',
      andBtn: 'تحميل لنظام Android',
      linName: 'Linux',
      linTag: 'حزمة TAR.GZ',
      linDesc: 'نسخة سطح مكتب خفيفة لأنظمة Linux x64 بكافة مزايا التنظيم والمزامنة.',
      linBtn: 'تحميل لنظام Linux',
      srcName: 'ملف الإصدارات',
      srcTag: 'GitHub Releases',
      srcDesc: 'استعرض جميع الإصدارات السابقة وسجل التحديثات لكل المنصات في مكان واحد.',
      srcBtn: 'عرض كل الإصدارات',

      faqEyebrow: 'الأسئلة الشائعة',
      faqTitle: 'إجابات واضحة قبل ما تبدأ',
      faqSub: 'كل ما تحتاج معرفته حول الخصوصية والمزامنة والتشغيل بدون إنترنت.',
      faqs: [
        {
          q: 'هل Link vault مجاني بالكامل؟',
          a: 'نعم، التطبيق مجاني بالكامل على الويب وWindows وmacOS وAndroid وLinux بدون اشتراكات أو إعلانات.'
        },
        {
          q: 'أين تُحفظ روابطي وبياناتي؟',
          a: 'تُحفظ بياناتك محليًا على جهازك أولًا. وعند تفعيل المزامنة الاختيارية، يُرفع ملف واحد فقط إلى مجلد LinkVault داخل حساب Google Drive الخاص بك.'
        },
        {
          q: 'هل يحتاج التطبيق صلاحية الوصول لكل ملفاتي في Google Drive؟',
          a: 'لا. يستخدم التطبيق أقل صلاحية ممكنة (drive.file)، مما يعني أنه لا يستطيع رؤية أو قراءة أي ملف آخر في حسابك سوى ملف المزامنة الذي ينشئه بنفسه.'
        },
        {
          q: 'هل يعمل التطبيق بدون اتصال بالإنترنت؟',
          a: 'نعم. جميع الروابط والصور المصغرة المخزنة متاحة فورًا بدون إنترنت، وتتم المزامنة تلقائيًا بمجرد عودة الاتصال.'
        },
        {
          q: 'هل يدعم التطبيق اللغة العربية والترتيب من اليمين لليسار؟',
          a: 'نعم، الواجهة مترجمة بالكامل للعربية والإنجليزية مع زر تبديل فوري، واكتشاف تلقائي لاتجاه النص داخل كل بطاقة.'
        },
        {
          q: 'كيف أنقل بياناتي أو أحتفظ بنسخة احتياطية؟',
          a: 'يمكنك تصدير واستيراد خزنتك بالكامل كملف JSON في أي وقت، كما يحفظ التطبيق نسخة محلية تلقائيًا على أجهزة الكمبيوتر والهاتف.'
        },
        {
          q: 'هل أحتاج إنشاء حساب جديد لاستخدام التطبيق؟',
          a: 'لا تحتاج أي حساب للبدء. افتح نسخة الويب أو التطبيق وابدأ فورًا، واستخدم حساب Google فقط إذا أردت المزامنة بين أكثر من جهاز.'
        }
      ],

      ctaTitle: 'جاهز ترتّب روابطك وتلاقيها في ثوانٍ؟',
      ctaSub: 'ابدأ الآن مباشرة من المتصفح بدون تسجيل إجباري، أو حمّل النسخة المناسبة لجهازك.',
      ctaBtn: 'افتح نسخة الويب الآن',
      risk1: 'مجاني بالكامل',
      risk2: 'بدون إنشاء حساب',
      risk3: 'بياناتك على جهازك وDrive الخاص بك',

      footerNote: 'Link vault. خزنة روابطك الشخصية على كل أجهزتك.',
      footerPrivacy: 'سياسة الخصوصية',
      footerTerms: 'شروط الاستخدام',
      footerReleases: 'الإصدارات',
      footerGithub: 'GitHub'
    },
    en: {
      metaTitle: 'Link vault | Save every important link in one calm place',
      metaDesc: 'Save Instagram reels, articles, and tools with automatic visual previews, smart categories, offline storage, and direct Google Drive sync across 5 platforms.',
      skip: 'Skip to content',
      navBenefits: 'Benefits',
      navHow: 'How it works',
      navDownloads: 'Downloads',
      navFaq: 'FAQ',
      navCta: 'Open web app',
      langLabel: 'عربي',
      langAria: 'التبديل إلى اللغة العربية',

      heroEyebrow: 'Free and offline ready across 5 platforms',
      heroHeadline1: 'Save every important link',
      heroHeadline2: 'and find it in seconds without clutter',
      heroSub: 'Stop losing reels, articles, and tools inside chat threads and browser tabs. Link vault organizes everything with visual previews, smart tags, and direct sync to your own Google Drive.',
      heroPrimaryCta: 'Open web app now',
      heroSecondaryCta: 'Or download for Windows, macOS, Android, and Linux',
      proof1: 'Works offline instantly',
      proof2: 'Direct sync to your own Google Drive',
      proof3: 'Full Arabic and English support',
      proof4: 'Free with no subscription',

      problemEyebrow: 'Problem and solution',
      problemTitle: 'Why saved links disappear the moment you need them',
      problemSub: 'Dropping URLs into self chats or dozens of open tabs makes finding them harder than searching all over again.',
      beforeTitle: 'Before Link vault',
      before1: 'Links scattered across chats, notes, and browser bookmarks with zero structure.',
      before2: 'Social links show up as raw text with no image or summary to remind you why you saved them.',
      before3: 'Switching from phone to laptop leaves your saved references stuck on one device.',
      afterTitle: 'With Link vault',
      after1: 'One visual vault that fetches titles, descriptions, and thumbnails automatically.',
      after2: 'Smart categories, inline tags, instant search, and custom drag and drop ordering.',
      after3: 'Stored on your device first and synced directly to your own Google Drive.',

      benefitsEyebrow: 'What you actually get',
      benefitsTitle: 'Built for everyday speed without noise',
      benefitsSub: 'Every detail reduces the gap between saving a link and finding it when it matters.',
      ben1Title: 'Automatic visual previews for web and social links',
      ben1Desc: 'Paste any Instagram, Facebook, YouTube, or article link to pull its preview image, title, and summary automatically, or customize it anytime.',
      ben2Title: 'Instant speed even when you are offline',
      ben2Desc: 'Links and thumbnails are cached locally on your device with automatic local JSON backup, so your vault opens immediately anywhere.',
      ben3Title: 'Private by design with your own Google Drive',
      ben3Desc: 'No middleman database holds your bookmarks. Sync writes directly to a single LinkVault folder inside your personal Google Drive.',
      ben4Title: 'Flexible organization that matches your habits',
      ben4Desc: 'Filter by categories and tags, rename or clean them up safely, and long press any card to reorder your priorities.',

      tagline: 'Your daily links, ideas, and references deserve one clear home that belongs only to you across every device.',

      howEyebrow: 'Three simple steps',
      howTitle: 'Start in under a minute with no account required',
      howSub: 'Open the app and save your first link right away, then connect Google Drive whenever you want multi device sync.',
      step1Title: 'Paste any link',
      step1Desc: 'Tap Add Link and paste the URL. Link vault fetches the page title, summary, and thumbnail automatically.',
      step2Title: 'Organize with categories and tags',
      step2Desc: 'Pick a category, add tags with instant suggestions, or drag cards into your own custom order.',
      step3Title: 'Sync across all your devices',
      step3Desc: 'Sign in with Google Drive in one tap to keep your web, desktop, and mobile vaults seamlessly aligned.',

      dlEyebrow: 'Choose your platform',
      dlTitle: 'Use it in your browser or install it natively',
      dlSub: 'Every edition is free and shares the exact same Google Drive sync format.',
      webName: 'Web app',
      webTag: 'No install',
      webDesc: 'Launch Link vault directly in any modern browser with instant Google Drive sync.',
      webBtn: 'Open web app now',
      winName: 'Windows',
      winTag: 'ZIP package',
      winDesc: 'Fast desktop app for Windows with local SQLite storage and automatic JSON backup.',
      winBtn: 'Download for Windows',
      macName: 'macOS',
      macTag: 'macOS app',
      macDesc: 'Native desktop experience for macOS with local thumbnail caching and instant sync.',
      macBtn: 'Download for macOS',
      andName: 'Android',
      andTag: 'APK installer',
      andDesc: 'Mobile layout with fast search, custom reordering, and full offline access.',
      andBtn: 'Download for Android',
      linName: 'Linux',
      linTag: 'TAR.GZ bundle',
      linDesc: 'Lightweight desktop build for Linux x64 with full organization and sync tools.',
      linBtn: 'Download for Linux',
      srcName: 'All releases',
      srcTag: 'GitHub Releases',
      srcDesc: 'Browse every release build and changelog across all platforms in one place.',
      srcBtn: 'View all releases',

      faqEyebrow: 'Frequently asked questions',
      faqTitle: 'Clear answers before you start',
      faqSub: 'Everything you need to know about privacy, syncing, and offline access.',
      faqs: [
        {
          q: 'Is Link vault completely free?',
          a: 'Yes. Link vault is free across Web, Windows, macOS, Android, and Linux with no subscriptions or ads.'
        },
        {
          q: 'Where are my links and thumbnails stored?',
          a: 'Your data is stored locally on your device first. When you enable optional sync, a single file is saved inside the LinkVault folder in your own Google Drive.'
        },
        {
          q: 'Can Link vault read my other Google Drive files?',
          a: 'No. It requests only the minimal drive.file scope, so it can only access the LinkVault sync file it creates itself.'
        },
        {
          q: 'Does it work without an internet connection?',
          a: 'Yes. Saved links and cached thumbnails load immediately offline and sync automatically once you reconnect.'
        },
        {
          q: 'Does it support both Arabic and English?',
          a: 'Yes. The entire interface switches instantly between Arabic and English, with automatic text direction detection per link card.'
        },
        {
          q: 'Can I export a portable backup of my links?',
          a: 'Yes. You can export and import your full vault as a single JSON file anytime, and native apps also keep an automatic local backup file.'
        },
        {
          q: 'Do I need to create an account to use it?',
          a: 'No account is required. Open the web app or desktop build and start saving links immediately, then connect Google Drive only if you want sync.'
        }
      ],

      ctaTitle: 'Ready to keep every link within reach?',
      ctaSub: 'Start directly in your browser with no signup required, or download the native app for your device.',
      ctaBtn: 'Open web app now',
      risk1: 'Completely free',
      risk2: 'No signup required',
      risk3: 'Your data stays on your device and Google Drive',

      footerNote: 'Link vault. Your personal link vault across every device.',
      footerPrivacy: 'Privacy policy',
      footerTerms: 'Terms of use',
      footerReleases: 'Releases',
      footerGithub: 'GitHub'
    }
  };

  var currentLang = 'ar';
  try {
    var saved = window.localStorage.getItem('lv_landing_lang');
    if (saved === 'en' || saved === 'ar') currentLang = saved;
  } catch (_) {}

  function bindExternalLinks() {
    document.querySelectorAll('[data-link]').forEach(function (el) {
      var key = el.getAttribute('data-link');
      if (LINKS[key]) {
        el.setAttribute('href', LINKS[key]);
      }
    });
  }

  function renderTaglineWords(text) {
    var container = document.getElementById('tagline-text');
    if (!container) return;
    container.innerHTML = '';
    var words = text.split(/\s+/).filter(Boolean);
    words.forEach(function (word, idx) {
      var span = document.createElement('span');
      span.className = 'tagline-word';
      span.textContent = word;
      container.appendChild(span);
      if (idx < words.length - 1) {
        container.appendChild(document.createTextNode(' '));
      }
    });
    updateTaglineReveal();
  }

  function renderFaqs(faqs) {
    var list = document.getElementById('faq-list');
    if (!list) return;
    list.innerHTML = '';
    faqs.forEach(function (item, index) {
      var article = document.createElement('article');
      article.className = 'faq-item' + (index === 0 ? ' is-open' : '');

      var btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'faq-trigger title-3';
      btn.setAttribute('aria-expanded', index === 0 ? 'true' : 'false');
      btn.setAttribute('aria-controls', 'faq-panel-' + index);

      var qSpan = document.createElement('span');
      qSpan.textContent = item.q;

      var icon = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
      icon.setAttribute('class', 'icon faq-chevron');
      icon.setAttribute('viewBox', '0 0 256 256');
      icon.setAttribute('aria-hidden', 'true');
      var path = document.createElementNS('http://www.w3.org/2000/svg', 'polyline');
      path.setAttribute('points', '208 96 128 176 48 96');
      path.setAttribute('stroke-width', '20');
      icon.appendChild(path);

      btn.appendChild(qSpan);
      btn.appendChild(icon);

      var panel = document.createElement('div');
      panel.className = 'faq-panel';
      panel.id = 'faq-panel-' + index;

      var answerWrap = document.createElement('div');
      answerWrap.className = 'faq-answer';

      var answerInner = document.createElement('p');
      answerInner.className = 'faq-answer-inner body-6';
      answerInner.textContent = item.a;

      answerWrap.appendChild(answerInner);
      panel.appendChild(answerWrap);
      article.appendChild(btn);
      article.appendChild(panel);
      list.appendChild(article);

      btn.addEventListener('click', function () {
        var open = article.classList.toggle('is-open');
        btn.setAttribute('aria-expanded', open ? 'true' : 'false');
      });
    });
  }

  function applyLanguage(lang) {
    currentLang = lang;
    var dict = COPY[lang] || COPY.ar;
    document.documentElement.lang = lang;
    document.documentElement.dir = lang === 'ar' ? 'rtl' : 'ltr';
    document.title = dict.metaTitle;

    var metaDesc = document.querySelector('meta[name="description"]');
    if (metaDesc) metaDesc.setAttribute('content', dict.metaDesc);

    document.querySelectorAll('[data-i18n]').forEach(function (el) {
      var key = el.getAttribute('data-i18n');
      if (typeof dict[key] === 'string') {
        el.textContent = dict[key];
      }
    });

    var langBtn = document.getElementById('lang-toggle');
    if (langBtn) {
      langBtn.setAttribute('aria-label', dict.langAria);
    }

    renderTaglineWords(dict.tagline);
    renderFaqs(dict.faqs);

    try {
      window.localStorage.setItem('lv_landing_lang', lang);
    } catch (_) {}
  }

  /* Scroll Reveals via IntersectionObserver (B7) */
  function setupScrollReveals() {
    var items = document.querySelectorAll('.reveal');
    if (!('IntersectionObserver' in window)) {
      items.forEach(function (el) { el.classList.add('is-visible'); });
      return;
    }
    var observer = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (entry.isIntersecting) {
          entry.target.classList.add('is-visible');
          observer.unobserve(entry.target);
        }
      });
    }, { threshold: 0.14 });

    items.forEach(function (el) { observer.observe(el); });
  }

  /* Active Nav Indicator (B9) */
  function setupNavHighlight() {
    var navLinks = Array.from(document.querySelectorAll('.nav-link[href^="#"]'));
    var sections = navLinks
      .map(function (link) { return document.querySelector(link.getAttribute('href')); })
      .filter(Boolean);

    if (!('IntersectionObserver' in window) || !sections.length) return;
    var observer = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (entry.isIntersecting) {
          var id = '#' + entry.target.id;
          navLinks.forEach(function (l) {
            if (l.getAttribute('href') === id) {
              l.setAttribute('aria-current', 'true');
            } else {
              l.removeAttribute('aria-current');
            }
          });
        }
      });
    }, { rootMargin: '-35% 0px -55% 0px' });

    sections.forEach(function (sec) { observer.observe(sec); });
  }

  /* B11 Tagline Reveal — word by word activation throttled via requestAnimationFrame */
  var taglineTicking = false;
  var prefersReducedMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  function updateTaglineReveal() {
    taglineTicking = false;
    var section = document.getElementById('tagline');
    if (!section) return;
    var words = section.querySelectorAll('.tagline-word');
    if (!words.length) return;

    if (prefersReducedMotion) {
      words.forEach(function (w) { w.classList.add('is-lit'); });
      return;
    }

    var rect = section.getBoundingClientRect();
    var vh = window.innerHeight || 800;
    var start = vh * 0.86;
    var end = vh * 0.28;
    var progress = (start - rect.top) / (start - end + rect.height * 0.45);
    progress = Math.max(0, Math.min(1, progress));
    var litCount = Math.floor(progress * (words.length + 1));

    words.forEach(function (w, i) {
      if (i < litCount) {
        w.classList.add('is-lit');
      } else {
        w.classList.remove('is-lit');
      }
    });
  }

  function onScrollTagline() {
    if (!taglineTicking) {
      taglineTicking = true;
      window.requestAnimationFrame(updateTaglineReveal);
    }
  }

  /* Mobile Full-Height Menu (B7) */
  function setupMobileMenu() {
    var toggle = document.getElementById('menu-toggle');
    var menu = document.getElementById('mobile-menu');
    if (!toggle || !menu) return;

    function setOpen(open) {
      toggle.setAttribute('aria-expanded', open ? 'true' : 'false');
      menu.classList.toggle('is-open', open);
      document.body.style.overflow = open ? 'hidden' : '';
    }

    toggle.addEventListener('click', function () {
      var isOpen = toggle.getAttribute('aria-expanded') === 'true';
      setOpen(!isOpen);
    });

    menu.querySelectorAll('a').forEach(function (link) {
      link.addEventListener('click', function () { setOpen(false); });
    });

    document.addEventListener('keydown', function (e) {
      if (e.key === 'Escape' && menu.classList.contains('is-open')) {
        setOpen(false);
        toggle.focus();
      }
    });
  }

  document.addEventListener('DOMContentLoaded', function () {
    bindExternalLinks();
    applyLanguage(currentLang);
    setupScrollReveals();
    setupNavHighlight();
    setupMobileMenu();

    var langBtn = document.getElementById('lang-toggle');
    if (langBtn) {
      langBtn.addEventListener('click', function () {
        applyLanguage(currentLang === 'ar' ? 'en' : 'ar');
      });
    }

    window.addEventListener('scroll', onScrollTagline, { passive: true });
    window.addEventListener('resize', onScrollTagline, { passive: true });
    updateTaglineReveal();
  });
})();
