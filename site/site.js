(function () {
  var STORAGE_KEY = "dawam_site_lang";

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
    try {
      window.localStorage.setItem(STORAGE_KEY, lang);
    } catch (_) {}
  }

  document.addEventListener("DOMContentLoaded", function () {
    applyLang(resolveInitialLang());

    var toggle = document.getElementById("lang-toggle");
    if (toggle) {
      toggle.addEventListener("click", function () {
        var current = document.documentElement.getAttribute("data-lang") || "ar";
        applyLang(current === "ar" ? "en" : "ar");
      });
    }

    var lightbox = document.getElementById("lightbox");
    var lightboxImg = document.getElementById("lightbox-img");
    if (lightbox && lightboxImg) {
      document.querySelectorAll(".shot-card img").forEach(function (img) {
        img.addEventListener("click", function () {
          lightboxImg.src = img.src;
          lightboxImg.alt = img.alt;
          lightbox.classList.add("open");
        });
      });
      lightbox.addEventListener("click", function () {
        lightbox.classList.remove("open");
      });
      document.addEventListener("keydown", function (e) {
        if (e.key === "Escape") lightbox.classList.remove("open");
      });
    }
  });
})();
