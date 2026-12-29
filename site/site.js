(function () {
  var STORAGE_KEY = "dawam_site_lang";

  function currentLang() {
    return document.documentElement.getAttribute("data-lang") || "ar";
  }

  function resolveInitialLang() {
    try {
      var params = new URLSearchParams(window.location.search);
      var q = params.get("lang");
      if (q === "ar" || q === "en") return q;
      var saved = window.localStorage.getItem(STORAGE_KEY);
      if (saved === "ar" || saved === "en") return saved;
    } catch (_) {}
    return "ar";
  }

  function applyLang(lang) {
    var html = document.documentElement;
    html.setAttribute("data-lang", lang);
    html.setAttribute("lang", lang);
    html.setAttribute("dir", lang === "ar" ? "rtl" : "ltr");
    var titleAttr = lang === "ar" ? "data-title-ar" : "data-title-en";
    var nextTitle = html.getAttribute(titleAttr);
    if (nextTitle) document.title = nextTitle;
    var toggle = document.getElementById("lang-toggle");
    if (toggle) {
      toggle.textContent = lang === "ar" ? "English" : "العربية";
      toggle.setAttribute(
        "aria-label",
        lang === "ar" ? "Switch language to English" : "التبديل إلى العربية"
      );
    }
    refreshGalleryLabels(lang);
    try {
      window.localStorage.setItem(STORAGE_KEY, lang);
    } catch (_) {}
  }

  function refreshGalleryLabels(lang) {
    document.querySelectorAll("[data-shot-open]").forEach(function (btn) {
      var label =
        lang === "en"
          ? btn.getAttribute("data-label-en")
          : btn.getAttribute("data-label-ar");
      if (label) btn.setAttribute("aria-label", label);
    });
    var closeBtn = document.getElementById("lightbox-close");
    if (closeBtn) {
      closeBtn.setAttribute(
        "aria-label",
        lang === "en" ? "Close screenshot preview" : "إغلاق معاينة اللقطة"
      );
    }
    var title = document.getElementById("lightbox-title");
    if (title) {
      title.textContent =
        lang === "en" ? "Screenshot preview" : "معاينة لقطة الشاشة";
    }
    var lightbox = document.getElementById("lightbox");
    if (lightbox) {
      lightbox.setAttribute(
        "aria-label",
        lang === "en" ? "Screenshot preview" : "معاينة لقطة الشاشة"
      );
    }
  }

  document.addEventListener("DOMContentLoaded", function () {
    applyLang(resolveInitialLang());

    var toggle = document.getElementById("lang-toggle");
    if (toggle) {
      toggle.addEventListener("click", function () {
        var current = currentLang();
        applyLang(current === "ar" ? "en" : "ar");
      });
    }

    var lightbox = document.getElementById("lightbox");
    var lightboxImg = document.getElementById("lightbox-img");
    var closeBtn = document.getElementById("lightbox-close");
    var lastFocus = null;

    function isOpen() {
      return lightbox && lightbox.classList.contains("open");
    }

    function openLightbox(trigger) {
      if (!lightbox || !lightboxImg || !trigger) return;
      var img = trigger.querySelector("img");
      if (!img) return;
      lastFocus = trigger;
      lightboxImg.src = img.currentSrc || img.src;
      lightboxImg.alt = img.alt || "";
      lightbox.hidden = false;
      lightbox.classList.add("open");
      document.body.classList.add("lightbox-open");
      if (closeBtn) closeBtn.focus();
    }

    function closeLightbox() {
      if (!lightbox || !isOpen()) return;
      lightbox.classList.remove("open");
      lightbox.hidden = true;
      document.body.classList.remove("lightbox-open");
      if (lightboxImg) {
        lightboxImg.removeAttribute("src");
        lightboxImg.alt = "";
      }
      if (lastFocus && typeof lastFocus.focus === "function") {
        lastFocus.focus();
      }
    }

    if (lightbox && lightboxImg && closeBtn) {
      document.querySelectorAll("[data-shot-open]").forEach(function (btn) {
        btn.addEventListener("click", function () {
          openLightbox(btn);
        });
        btn.addEventListener("keydown", function (e) {
          if (e.key === "Enter" || e.key === " ") {
            e.preventDefault();
            openLightbox(btn);
          }
        });
      });

      closeBtn.addEventListener("click", function (e) {
        e.stopPropagation();
        closeLightbox();
      });

      lightbox.addEventListener("click", function (e) {
        if (e.target === lightbox) closeLightbox();
      });

      document.addEventListener("keydown", function (e) {
        if (!isOpen()) return;
        if (e.key === "Escape") {
          e.preventDefault();
          closeLightbox();
          return;
        }
        if (e.key === "Tab") {
          e.preventDefault();
          closeBtn.focus();
        }
      });
    }
  });
})();
