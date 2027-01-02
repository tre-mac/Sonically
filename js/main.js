// ===== main.js — starts every feature once the page has loaded =====
import { initHamburgerMenu } from "./menu.js";
document.addEventListener("DOMContentLoaded", () => {
  Search.init();   // Feature 1 (+ Feature 2 renders through Results)
  Chatbot.init();  // Feature 4

  // Privacy control: wipes the local taste profile + anonymous ID, clears the chat
  document.getElementById("reset-profile").addEventListener("click", () => {
    if (!confirm("Reset your taste profile and start fresh?")) return; // Confirm before deleting
    Storage.reset();
    Chatbot.clear();
  });

  console.info("[MBSR] Mock data per feature (true = mock, false = live API):", CONFIG.MOCK);
});
async function startLogin() {
  console.warn("Cognito login not wired yet.");
}

async function resetProfile() {
  throw new Error("Reset profile endpoint not wired yet.");
}

async function deleteAccount() {
  throw new Error("Delete account endpoint not wired yet.");
}

initHamburgerMenu({
  onSignIn: () => startLogin(),
  onResetProfile: () => resetProfile(),
  onDeleteAccount: () => deleteAccount(),
});