# DoraHacks submission — PayeeProof (ready to paste)

Submit at: https://dorahacks.io/hackathon/qday
Deadline: 11 Dec 2026, 08:00 UTC (15:00 WIB). Do NOT file yet — main agent files with Mantri.

---

**Project name**

PayeeProof — Confirmation of Payee for Aevum

**Track**

Confirmation of Payee

**Tagline / one-liner**

Never send money to the wrong person again.

**GitHub repo**

https://github.com/margarinx2000/payeeproof
(push pending — local repo committed at ~/workspace/aevum/payeeproof; create the
empty public repo under margarinx2000, add it as origin, and push main)

**Description**

Wrong-recipient transfers and payment scams happen because a blockchain
address is 40 hex characters with no name attached, and the money settles
the instant you sign. PayeeProof brings Confirmation of Payee to Aevum and
goes one step further: the money does not move until the payee proves they
are the person you checked.

A payee registers their address once in the NameRegistry with a display
name and a secret payee code (only the hash is stored on-chain). Before
paying, the payer looks the address up and sees the registered name. For a
protected payment, the payer sends tUSD8 through the PayeeProof contract,
which holds it in a pending state. The payee confirms receipt on-chain by
submitting their payee code, which releases the funds. If the payee does
not confirm within the window the payer chose, the payer reclaims the full
amount. Unregistered addresses cannot receive protected payments at all.

Two contracts, 18 passing Foundry tests, a scripted on-chain demo, and a
static demo UI. Deployed and proven live on Aevum Testnet (chain 44005):
a payment was created and released by payee-code confirmation, and a
second payment was left unconfirmed past its window and reclaimed in full.

**Contracts (Aevum Testnet, chain 44005)**

- NameRegistry: 0x5c1f2d703f13b3eac068393653c7267ecd82effd
  https://explorer-test.qday.info/address/0x5c1f2d703f13b3eac068393653c7267ecd82effd
- PayeeProof: 0x78d31f944b9f0f3b4b3f9d0e7696672d544db1e5
  https://explorer-test.qday.info/address/0x78d31f944b9f0f3b4b3f9d0e7696672d544db1e5
- Token (tUSD8): 0x456569838f1d43009A91ebA4263147Afd7233483

**On-chain proof (demo run, 8 Dec 2026)**

- Payee registers name + code: https://explorer-test.qday.info/tx/0xf455e786ef2c323b5f16faec6410c4776279304d4e21b485eec440de7ace9a70
- Protected payment #0 created (0.25 tUSD8, 60 s window): https://explorer-test.qday.info/tx/0xb9ed954d0d85c3641398490a7b0e7eb3193db317a582bc934cb62ab136b42672
- #0 unconfirmed past its window, reclaimed in full: https://explorer-test.qday.info/tx/0xaee25c2f7d44d79746720544da4f18e91ee6a02f0d5ffa4ab3d5cb170bb20f2a
- Protected payment #1 created (0.25 tUSD8, 1 h window): https://explorer-test.qday.info/tx/0x2829449ed7308c9e3bde2ed06ac87625cf09e14b4700c8afe4f573e0cd3f4ec8
- Payee confirms with payee code, #1 released: https://explorer-test.qday.info/tx/0x3cd17a1955ad1247aa3cd34a7acfa40bdd935d25f92de8d36fb47d7dd9aaabff

**Demo**

- UI: the repo's app/ folder (static page, ethers.js via CDN). Serve it
  with any static host, connect a wallet on Aevum Testnet, and walk the
  four steps: look up, register, send protected payment, confirm/reclaim.
- Scripted: script/live-flow.sh runs the whole flow against the deployed
  contracts with two funded wallets.
- Tests: forge test (18 passing).

**Tech stack**

Solidity 0.8.24 (Shanghai EVM), Foundry, legacy transactions, vanilla JS +
ethers.js v6 for the UI. No backend, no admin keys, no upgrade path.

**What makes it different**

Other Aevum entries ship name lookups attached to instantly-settling
invoice payments. PayeeProof is the only flow where settlement itself is
gated on the payee's confirmation: the name check stops the mistake
before signing, the hold-and-confirm stops it after.
