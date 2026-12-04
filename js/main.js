// ===== main.js — starts every feature once the page has loaded =====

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
