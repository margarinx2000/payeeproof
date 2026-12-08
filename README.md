# PayeeProof — Confirmation of Payee for Aevum

**Never send money to the wrong person again.**

Built for the **Aevum Builder Challenge #1** (QDay), track: **Confirmation of Payee**.

## The problem

On a blockchain, an address is just 40 hex characters. One wrong character,
one lookalike address pasted from a scammer, one mistyped digit — and a
stablecoin payment is gone forever. Banks solved this years ago with
Confirmation of Payee: before you pay, the bank shows you the name attached
to the account and asks "is this who you mean?" On-chain payments have no
equivalent, and a name check alone still leaves a gap: nothing stops the
money from landing the instant you sign.

PayeeProof closes both gaps. The name check happens **before** you pay, and
the money only **moves** when the payee proves they are the person you
looked up.

## How it works

Two contracts on Aevum Testnet:

**`NameRegistry`** — a payee registers their address once with a display
name and a secret *payee code* (only the keccak256 hash of the code is
stored on-chain). Anyone can look an address up and see the registered
name before paying it.

**`PayeeProof`** — protected payments:

1. The payer looks the recipient's address up and sees the registered name.
   Wrong name, no payment.
2. The payer sends tUSD8 through `PayeeProof` instead of directly. The
   funds sit in a **pending** state inside the contract. An address that is
   not registered cannot receive a protected payment at all.
3. The payee confirms receipt on-chain by submitting their payee code. The
   contract checks it against the hash snapshotted from the registry when
   the payment was created, and only then releases the funds.
4. If the payee does not confirm inside the window the payer chose
   (60 seconds to 30 days), the payer reclaims **every unit** back.

The code snapshot matters: if a payee rotates their code after a payment
was created, the open payment still confirms with the original code, so a
rotation can never strand funds.

### How this differs from a plain name registry or escrow

- A name registry alone (including the merchant-name features shipped in
  other Aevum entries) tells you a name but still settles instantly to
  whatever address you signed for. PayeeProof holds the funds until the
  payee actively proves, with their secret code, that they are the
  registered person.
- An escrow releases on a third party's or a delivery condition's say-so.
  PayeeProof has no arbiter and no oracle: release is the payee's own
  cryptographic confirmation, and the failure path is a full automatic
  refund to the payer, not a dispute.

## Deployment & on-chain proof (Aevum Testnet, chain 44005)

| Item | Address / tx | Explorer |
|---|---|---|
| NameRegistry | `0x5c1f2d703f13b3eac068393653c7267ecd82effd` | [address](https://explorer-test.qday.info/address/0x5c1f2d703f13b3eac068393653c7267ecd82effd) · [deploy tx](https://explorer-test.qday.info/tx/0x32bef5955a841189cbc6f1b5772830baacc73ca11f23b38f5758db7ec3ca7f62) |
| PayeeProof | `0x78d31f944b9f0f3b4b3f9d0e7696672d544db1e5` | [address](https://explorer-test.qday.info/address/0x78d31f944b9f0f3b4b3f9d0e7696672d544db1e5) · [deploy tx](https://explorer-test.qday.info/tx/0x3f7f9110de1c17e100df5f319fb02c64ae6ada8a867b461db9890590a29d7839) |
| Token (tUSD8) | `0x456569838f1d43009A91ebA4263147Afd7233483` | [address](https://explorer-test.qday.info/address/0x456569838f1d43009A91ebA4263147Afd7233483) |

Demo wallets: payer `0x013db2E38722292dc0eb6FBDcE29aDf730785a79`,
payee `0x734F632DbBbF84C0516dcA85318FB633B7A983e4` (registered as
"Sari Wulandari", demo code `sari-secret-7`).

Live demo flow, executed on-chain 8 Dec 2026:

| Step | Tx |
|---|---|
| Payee registers name + code hash | [0xf455e786…](https://explorer-test.qday.info/tx/0xf455e786ef2c323b5f16faec6410c4776279304d4e21b485eec440de7ace9a70) |
| Payer approves tUSD8 | [0x5c7a1d43…](https://explorer-test.qday.info/tx/0x5c7a1d435f4b908c8d92a7f465fe265d4f6b1926171b8998fff2be74f205fbfd) |
| Protected payment #0 created — 0.25 tUSD8, 60 s window | [0xb9ed954d…](https://explorer-test.qday.info/tx/0xb9ed954d0d85c3641398490a7b0e7eb3193db317a582bc934cb62ab136b42672) |
| Window lapses unconfirmed → payer reclaims #0 in full | [0xaee25c2f…](https://explorer-test.qday.info/tx/0xaee25c2f7d44d79746720544da4f18e91ee6a02f0d5ffa4ab3d5cb170bb20f2a) |
| Protected payment #1 created — 0.25 tUSD8, 1 h window | [0x2829449e…](https://explorer-test.qday.info/tx/0x2829449ed7308c9e3bde2ed06ac87625cf09e14b4700c8afe4f573e0cd3f4ec8) |
| Payee confirms with the payee code → #1 released | [0x3cd17a19…](https://explorer-test.qday.info/tx/0x3cd17a1955ad1247aa3cd34a7acfa40bdd935d25f92de8d36fb47d7dd9aaabff) |

Final state check after the run: payment #0 `Reclaimed`, payment #1
`Released`, payee balance +0.25 tUSD8, contract pending balance 0.

## Run it yourself

```bash
# tests (18 passing)
forge test

# deploy to Aevum Testnet (legacy transactions, Shanghai EVM)
DEPLOYER_KEY=0x... ./script/deploy.sh

# full live demo: register -> lookup -> pay -> confirm-release,
# then pay -> let the window lapse -> reclaim
REGISTRY=0x... PROOF=0x... PAYEE_KEY=0x... BUYER_KEY=0x... ./script/live-flow.sh

# demo UI: serve the app/ folder statically and open it in a browser
# (MetaMask or any injected wallet; it adds Aevum Testnet for you)
npx serve app
```

## Layout

- `src/NameRegistry.sol` — payee directory: name + code-hash registration, lookup, deregister.
- `src/PayeeProof.sol` — protected payments: create (registered payees only), confirm-by-code release, expiry reclaim.
- `test/PayeeProof.t.sol` — 18 Foundry tests: lookup, unregistered-payee rejection, hold/release/reclaim paths, wrong-code and wrong-caller reverts, code-rotation snapshot behaviour, window bounds.
- `script/Deploy.s.sol`, `script/deploy.sh`, `script/live-flow.sh` — deployment and the scripted on-chain demo.
- `app/` — static demo UI (ethers.js via CDN, no build step).

## Tech notes

- Solidity 0.8.24, `evm_version = shanghai`, legacy transactions — the
  settings Aevum Testnet (chain 44005) expects.
- tUSD8 has 6 decimals; all amounts in this repo are base units.
- Safety: state is updated before any token transfer, all value-moving
  entry points are reentrancy-guarded, and transfers check the ERC-20
  return value. There is no admin key and no upgrade path: the contracts
  cannot be paused, redirected, or drained by anyone.

## License

MIT
