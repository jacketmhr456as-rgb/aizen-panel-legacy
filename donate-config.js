/* ===================================================================
   AIZEN · Donation page config  (the ONLY place addresses live)
   - Each address is checked with its network's real checksum before it
     is shown (EIP-55 / Bech32 / Base58Check / TON CRC16).
   - A wrong or mistyped address is hidden automatically, never shown.
   - kind: evm | btc | tron | ton      color: #RRGGBB
   =================================================================== */
var AIZEN_DONATE = {
  brand: "AIZEN",
  channel: "",
  intro: "اگر این پروژه برای شما مفید بوده، می‌توانید با حمایت مالی به ادامه توسعه و بهبود آن کمک کنید.",
  intro_en: "If this project has been useful to you, you can help its development and improvement continue with a donation.",
  coins: [
    { id: "bnb",  name: "BNB",      symbol: "BNB",  network: "BNB Smart Chain", standard: "BEP20", kind: "evm",  color: "#F3BA2F", address: "" },
    { id: "btc",  name: "Bitcoin",  symbol: "BTC",  network: "Bitcoin",         standard: "SegWit", kind: "btc", color: "#F7931A", address: "" },
    { id: "trx",  name: "TRON",     symbol: "TRX",  network: "TRON",            standard: "TRC20", kind: "tron", color: "#EB0029", address: "" },
    { id: "gram", name: "Gram",     symbol: "GRAM", network: "TON",             standard: "TON",   kind: "ton",  color: "#0098EA", address: "" },
    { id: "usdt", name: "Tether",   symbol: "USDT", network: "BNB Smart Chain", standard: "BEP20", kind: "evm",  color: "#26A17B", address: "" },
    { id: "eth",  name: "Ethereum", symbol: "ETH",  network: "Ethereum",        standard: "ERC20", kind: "evm",  color: "#627EEA", address: "" }
  ]
};
