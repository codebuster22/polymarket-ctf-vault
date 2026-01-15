#!/bin/bash
# Deploy ConditionalTokens contract to local Anvil node
# Usage: ./script/deploy-ctf.sh

set -e

# Default Anvil private key (first account)
PRIVATE_KEY=${PRIVATE_KEY:-"0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"}
RPC_URL=${RPC_URL:-"http://127.0.0.1:8545"}

echo "Deploying ConditionalTokens to $RPC_URL..."

# Deploy using forge create
CTF_ADDRESS=$(forge create \
    --rpc-url "$RPC_URL" \
    --private-key "$PRIVATE_KEY" \
    "@gnosis.pm/conditional-tokens-contracts/contracts/ConditionalTokens.sol:ConditionalTokens" \
    --json | jq -r '.deployedTo')

echo "ConditionalTokens deployed at: $CTF_ADDRESS"
echo "$CTF_ADDRESS"
