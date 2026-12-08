#!/usr/bin/env bash
# Deploy NameRegistry + PayeeProof to Aevum Testnet (chain 44005).
# Usage: DEPLOYER_KEY=0x... ./script/deploy.sh
# Aevum uses legacy transactions, hence --legacy.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH=~/workspace/tools:$PATH
RPC_URL="${RPC_URL:-https://rpc-test.qday.info}"
: "${DEPLOYER_KEY:?set DEPLOYER_KEY to the deployer private key}"

forge script script/Deploy.s.sol \
  --rpc-url "$RPC_URL" \
  --broadcast --legacy \
  --private-key "$DEPLOYER_KEY"

echo
echo "Addresses are in broadcast/Deploy.s.sol/44005/run-latest.json"
