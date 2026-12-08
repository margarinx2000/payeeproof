#!/usr/bin/env bash
# Live demo flow on Aevum Testnet:
#   1. the payee registers a name + payee code in NameRegistry
#   2. the payer looks the payee up (sees the registered name)
#   3. the payer sends a PROTECTED payment of 0.50 tUSD8 (1 hour window)
#   4. the payee confirms with the payee code -> funds released
#   5. the payer sends a second protected payment of 0.25 tUSD8 (60s window)
#   6. nobody confirms -> after expiry the payer reclaims it in full
#
# Usage: REGISTRY=0x... PROOF=0x... PAYEE_KEY=0x... BUYER_KEY=0x... ./script/live-flow.sh
# (PAYEE_KEY is the demo payee wallet, BUYER_KEY the demo payer wallet.)
set -euo pipefail
export PATH=~/workspace/tools:$PATH
RPC_URL="${RPC_URL:-https://rpc-test.qday.info}"
TUSD8=0x456569838f1d43009A91ebA4263147Afd7233483
: "${REGISTRY:?set REGISTRY}"
: "${PROOF:?set PROOF}"
: "${PAYEE_KEY:?set PAYEE_KEY}"
: "${BUYER_KEY:?set BUYER_KEY}"

PAYEE=$(cast wallet address --private-key "$PAYEE_KEY")
BUYER=$(cast wallet address --private-key "$BUYER_KEY")
CODE="sari-secret-7"
CODE_HASH=$(cast keccak "$CODE")

send() { # send <key> <to> <sig> [args...] -> prints tx hash
  local key=$1 to=$2 sig=$3; shift 3
  cast send "$to" "$sig" "$@" --rpc-url "$RPC_URL" --legacy --private-key "$key" --json | jq -r .transactionHash
}

echo "payee: $PAYEE   payer: $BUYER"
echo "1) register payee: $(send "$PAYEE_KEY" "$REGISTRY" 'register(string,bytes32)' 'Sari Wulandari' "$CODE_HASH")"
echo "   lookup: $(cast call "$REGISTRY" 'payeeOf(address)(string,bytes32,bool,uint64)' "$PAYEE" --rpc-url "$RPC_URL")"
echo "2) approve:        $(send "$BUYER_KEY" "$TUSD8" 'approve(address,uint256)' "$PROOF" 750000)"
echo "3) pay 0.50 (1h):  $(send "$BUYER_KEY" "$PROOF" 'payProtected(address,uint256,uint64)' "$PAYEE" 500000 3600)"
echo "4) confirm+release:$(send "$PAYEE_KEY" "$PROOF" 'confirmReceipt(uint256,string)' 0 "$CODE")"
echo "   payee tUSD8 balance now: $(cast call "$TUSD8" 'balanceOf(address)(uint256)' "$PAYEE" --rpc-url "$RPC_URL")"
echo "5) pay 0.25 (60s): $(send "$BUYER_KEY" "$PROOF" 'payProtected(address,uint256,uint64)' "$PAYEE" 250000 60)"
echo "   waiting 70s for the window to lapse..."
sleep 70
echo "6) reclaim:        $(send "$BUYER_KEY" "$PROOF" 'reclaim(uint256)' 1)"
echo "   payer tUSD8 balance now: $(cast call "$TUSD8" 'balanceOf(address)(uint256)' "$BUYER" --rpc-url "$RPC_URL")"
echo "   contract pending balance: $(cast call "$PROOF" 'pendingBalance()(uint256)' --rpc-url "$RPC_URL")"
