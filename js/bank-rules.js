// Which bank account a document may use. Russian business must be paid into
// the Sberbank account, and only Russian business may use it.
// Loaded as a plain <script> in the browser (exposes window.BankRules) and
// required by the unit tests in Node.
(function (root) {
  const RUSSIA_BANK = "sberbank";

  // Country names and Russian ports/cargo cities, in the normalised form made
  // by norm() below (lower-case, punctuation → single spaces), so "St.
  // Petersburg", "Ust-Luga" and "Rostov-on-Don" all match. Matched as whole
  // words: "Prussia", "Azovstal" or "Rostock" don't count.
  // The database checks the same list on save (invoice_mentions_russia() in
  // supabase/migrations): adding a name here needs a migration too.
  const RUSSIA_NAMES = [
    "russia", "russian federation", "россия", "российская федерация",
    // Black Sea / Azov / Caspian
    "novorossiysk", "novorossiisk", "novorossisk", "tuapse", "taganrog", "azov",
    "rostov", "kavkaz", "astrakhan", "makhachkala",
    // Baltic
    "st petersburg", "saint petersburg", "sankt peterburg", "ust luga",
    "primorsk", "vysotsk", "kronstadt", "bronka", "kaliningrad", "baltiysk",
    // Arctic
    "murmansk", "arkhangelsk", "archangelsk",
    // Far East
    "vladivostok", "vostochny", "vostochnyy", "kozmino", "nakhodka", "vanino",
    "korsakov", "magadan", "petropavlovsk kamchatsky", "petropavlovsk kamchatskiy",
    // Inland cargo destinations often written as the "port"
    "moscow", "moskva",
    // Cyrillic spellings of the main ones
    "владивосток", "новороссийск", "санкт петербург", "москва",
  ];

  function norm(text) {
    return " " + String(text || "").toLowerCase()
      .replace(/[^a-z0-9Ѐ-ӿ]+/g, " ").trim() + " ";
  }

  // UN/LOCODE for a Russian place typed on its own, e.g. "RUVVO" or "RU LED".
  // Upper-case only, so ordinary words like "rural" don't match.
  const RU_LOCODE_RE = /(^|[^A-Za-z0-9])RU ?[A-Z2-9]{3}($|[^A-Za-z0-9])/;

  function mentionsRussia(text) {
    const t = norm(text);
    return RUSSIA_NAMES.some((n) => t.includes(" " + n + " ")) || RU_LOCODE_RE.test(String(text || ""));
  }

  // podLabel: picker value, e.g. "Vladivostok Port, Russia".
  // podManual: free text typed instead of using the picker.
  // buyerCountry: quotation "Buyer Country" field.
  function isRussia({ podLabel = "", podManual = "", buyerCountry = "" } = {}) {
    // A typed destination replaces the picker one (same rule as getPort()).
    const pod = String(podManual || "").trim() || String(podLabel || "").trim();
    return mentionsRussia(pod) || mentionsRussia(buyerCountry);
  }

  // Bank keys allowed for this document, given every bank key on offer.
  function allowedBanks(russia, allKeys) {
    return russia ? [RUSSIA_BANK] : allKeys.filter((k) => k !== RUSSIA_BANK);
  }

  const api = { isRussia, allowedBanks, RUSSIA_BANK, RUSSIA_NAMES };
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  else root.BankRules = api;
})(this);
