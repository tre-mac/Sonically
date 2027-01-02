// js/menu.js — Hamburger drawer + Sign In / Settings modal wiring
export function initHamburgerMenu({ onSignIn, onResetProfile, onDeleteAccount } = {}) {
  const toggleBtn = document.getElementById("menuToggle");
  const drawer = document.getElementById("navDrawer");
  const signInBtn = document.getElementById("signInBtn");
  const settingsBtn = document.getElementById("settingsBtn");
  const modal = document.getElementById("settingsModal");
  const closeBtn = document.getElementById("closeSettingsBtn");
  const resetBtn = document.getElementById("resetProfileBtn");
  const deleteInput = document.getElementById("deleteConfirmInput");
  const deleteBtn = document.getElementById("deleteAccountBtn");
  const statusEl = document.getElementById("settingsStatus");

  if (!toggleBtn || !drawer) return;

  const setOpen = (isOpen) => {
    drawer.classList.toggle("is-open", isOpen);
    drawer.hidden = !isOpen;
    toggleBtn.setAttribute("aria-expanded", String(isOpen));
    toggleBtn.setAttribute("aria-label", isOpen ? "Close menu" : "Open menu");
  };

  const setStatus = (msg) => {
    if (statusEl) statusEl.textContent = msg;
  };

  toggleBtn.addEventListener("click", () => {
    const isOpen = toggleBtn.getAttribute("aria-expanded") === "true";
    setOpen(!isOpen);
  });

  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape" && toggleBtn.getAttribute("aria-expanded") === "true") {
      setOpen(false);
      toggleBtn.focus();
    }
  });

  drawer.addEventListener("click", (e) => {
    if (e.target.closest("a")) setOpen(false);
  });

  signInBtn?.addEventListener("click", () => {
    setOpen(false);
    onSignIn?.();
  });

  settingsBtn?.addEventListener("click", () => {
    setOpen(false);
    if (deleteInput) deleteInput.value = "";
    if (deleteBtn) deleteBtn.disabled = true;
    setStatus("");
    modal?.showModal();
  });

  closeBtn?.addEventListener("click", () => modal?.close());

  deleteInput?.addEventListener("input", () => {
    if (deleteBtn) deleteBtn.disabled = deleteInput.value.trim() !== "DELETE";
  });

  resetBtn?.addEventListener("click", async () => {
    setStatus("Resetting profile...");
    try {
      await onResetProfile?.();
      setStatus("Profile reset.");
    } catch {
      setStatus("Could not reset profile. Try again.");
    }
  });

  deleteBtn?.addEventListener("click", async () => {
    setStatus("Deleting account...");
    try {
      await onDeleteAccount?.();
      modal?.close();
    } catch {
      setStatus("Could not delete account. Try again.");
    }
  });
}