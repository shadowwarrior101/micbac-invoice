// Which bank account a document may use. Russian business must be paid into
// the Sberbank account, and only Russian business may use it.
// Loaded as a plain <script> in the browser (exposes window.BankRules) and
// required by the unit tests in Node.
(function (root) {
  const RUSSIA_BANK = "sberbank";

  // Matches "Russia", "Russian Federation", "RUSSIA", "Россия" as a word, so
  // "Prussia"-style substrings and unrelated names don't trigger it.
  const RUSSIA_RE = /(^|[^a-zЀ-ӿ])(russia|russian federation|россия|российская федерация)($|[^a-zЀ-ӿ])/i;

  // podLabel: picker value, e.g. "Vladivostok Port, Russia".
  // podManual: free text typed instead of using the picker.
  // buyerCountry: quotation "Buyer Country" field.
  function isRussia({ podLabel = "", podManual = "", buyerCountry = "" } = {}) {
    // A typed destination replaces the picker one (same rule as getPort()).
    const pod = String(podManual || "").trim() || String(podLabel || "").trim();
    return RUSSIA_RE.test(pod) || RUSSIA_RE.test(String(buyerCountry || "").trim());
  }

  // Bank keys allowed for this document, given every bank key on offer.
  function allowedBanks(russia, allKeys) {
    return russia ? [RUSSIA_BANK] : allKeys.filter((k) => k !== RUSSIA_BANK);
  }

  const api = { isRussia, allowedBanks, RUSSIA_BANK };
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  else root.BankRules = api;
})(this);
