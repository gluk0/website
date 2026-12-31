(() => {
  const root = document.documentElement;
  const storageKey = "gluk0-theme";

  try {
    if (localStorage.getItem(storageKey) === "dark") {
      root.dataset.theme = "dark";
    }
  } catch (_) {
    // The theme can still be toggled when storage is unavailable.
  }

  document.addEventListener("DOMContentLoaded", () => {
    const toggle = document.querySelector(".theme-toggle");
    const updateButton = () => {
      toggle.setAttribute("aria-pressed", String(root.dataset.theme === "dark"));
    };

    updateButton();
    toggle.hidden = false;
    toggle.addEventListener("click", () => {
      const theme = root.dataset.theme === "dark" ? "light" : "dark";
      root.dataset.theme = theme;
      updateButton();
      try {
        localStorage.setItem(storageKey, theme);
      } catch (_) {
        // Keep the selected theme for the current page.
      }
    });
  });
})();
