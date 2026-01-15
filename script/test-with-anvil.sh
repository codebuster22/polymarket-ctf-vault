#!/bin/bash
# Run tests with different modes
# Usage:
#   MODE=0 ./script/test-with-anvil.sh [test-args...]  # Local Anvil (default)
#   MODE=1 ./script/test-with-anvil.sh [test-args...]  # Mainnet fork + custom condition
#   MODE=2 ./script/test-with-anvil.sh [test-args...]  # Mainnet fork + existing condition

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Default values
MODE=${MODE:-0}
PRIVATE_KEY="0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"
ANVIL_PORT=8545
RPC_URL="http://127.0.0.1:$ANVIL_PORT"

# Polygon mainnet RPC (use your own or set POLYGON_RPC_URL env var)
POLYGON_RPC_URL=${POLYGON_RPC_URL:-"https://polygon-rpc.com"}

echo -e "${CYAN}========================================${NC}"
echo -e "${CYAN}  CTFVault Test Runner${NC}"
echo -e "${CYAN}========================================${NC}"

case $MODE in
    0)
        echo -e "${YELLOW}Mode 0: Local Anvil with deployed CTF${NC}"

        # Kill any existing anvil process
        pkill -f "anvil" 2>/dev/null || true
        sleep 1

        # Start anvil in background
        echo -e "${YELLOW}Starting Anvil...${NC}"
        anvil --port $ANVIL_PORT > /dev/null 2>&1 &
        ANVIL_PID=$!
        sleep 2

        # Check if anvil is running
        if ! kill -0 $ANVIL_PID 2>/dev/null; then
            echo -e "${RED}Failed to start Anvil${NC}"
            exit 1
        fi
        echo -e "${GREEN}Anvil started (PID: $ANVIL_PID)${NC}"

        # Cleanup function
        cleanup() {
            echo -e "${YELLOW}Stopping Anvil...${NC}"
            kill $ANVIL_PID 2>/dev/null || true
        }
        trap cleanup EXIT

        # Deploy CTF
        echo -e "${YELLOW}Deploying ConditionalTokens...${NC}"
        CTF_OUTPUT=$(forge create \
            --rpc-url "$RPC_URL" \
            --private-key "$PRIVATE_KEY" \
            "@gnosis.pm/conditional-tokens-contracts/contracts/ConditionalTokens.sol:ConditionalTokens" \
            --json 2>/dev/null)

        CTF_ADDRESS=$(echo "$CTF_OUTPUT" | jq -r '.deployedTo')

        if [ "$CTF_ADDRESS" = "null" ] || [ -z "$CTF_ADDRESS" ]; then
            echo -e "${RED}Failed to deploy ConditionalTokens${NC}"
            echo "$CTF_OUTPUT"
            exit 1
        fi
        echo -e "${GREEN}ConditionalTokens deployed at: $CTF_ADDRESS${NC}"

        # Run tests
        echo -e "${YELLOW}Running tests...${NC}"
        MODE=0 CTF_ADDRESS="$CTF_ADDRESS" forge test --fork-url "$RPC_URL" "$@"
        ;;

    1)
        echo -e "${YELLOW}Mode 1: Mainnet fork with custom condition${NC}"

        # Run tests with mainnet fork
        echo -e "${YELLOW}Running tests with Polygon mainnet fork...${NC}"
        MODE=1 forge test --fork-url "$POLYGON_RPC_URL" "$@"
        ;;

    2)
        echo -e "${YELLOW}Mode 2: Mainnet fork with existing Polymarket condition${NC}"
        echo -e "${CYAN}Condition ID: 0x2603d5576c488e4f2a4fa41677917044e796917b2ff251d639b635062fe6b068${NC}"
        echo -e "${CYAN}YES Token ID: 103177127930055330392441373349372732434896433945295434937281341249293735506094${NC}"
        echo -e "${CYAN}NO Token ID:  5607394821438033480329831490709557904290234461314111313418562435616991179510${NC}"

        # Run tests with mainnet fork
        echo -e "${YELLOW}Running tests with Polygon mainnet fork...${NC}"
        MODE=2 forge test --fork-url "$POLYGON_RPC_URL" "$@"
        ;;

    *)
        echo -e "${RED}Invalid MODE: $MODE${NC}"
        echo "Usage:"
        echo "  MODE=0 ./script/test-with-anvil.sh  # Local Anvil"
        echo "  MODE=1 ./script/test-with-anvil.sh  # Mainnet fork + custom condition"
        echo "  MODE=2 ./script/test-with-anvil.sh  # Mainnet fork + existing condition"
        exit 1
        ;;
esac

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  Tests completed!${NC}"
echo -e "${GREEN}========================================${NC}"
