# Polymarket CTF Vault

A vault contract for Polymarket condition tokens (ERC1155) that enables deposit, withdraw, merge, and split operations.

## Overview

This vault allows users to:
- **Deposit** YES or NO position tokens and receive 1:1 shares
- **Withdraw** their deposited tokens by burning shares
- **Merge** complete sets (YES + NO) into USDC
- **Split** USDC into YES + NO position tokens

## Architecture

```
src/
  CTFVault.sol                    # Main vault contract
  interfaces/
    IConditionalTokens.sol        # CTF interface
test/
  base/
    BaseTest.sol                  # Base test with CTF setup
  mocks/
    MockUSDC.sol                  # Mock USDC for testing
  CTFIntegration.t.sol            # CTF split/merge tests
  CTFVault.t.sol                  # Vault unit tests
script/
  DeployCTFVault.s.sol            # Deployment script
  deploy-ctf.sh                   # Deploy CTF to anvil
  test-with-anvil.sh              # Run tests with anvil
```

## Prerequisites

- [Foundry](https://book.getfoundry.sh/getting-started/installation)
- [Bun](https://bun.sh/) (for package management)
- jq (for JSON parsing in scripts)

## Installation

```bash
bun install
```

## Build

```bash
forge build
```

## Testing

Tests support three modes via the `MODE` environment variable:

| Mode | Description |
|------|-------------|
| `MODE=0` | Local Anvil with freshly deployed CTF (default) |
| `MODE=1` | Polygon mainnet fork with custom condition |
| `MODE=2` | Polygon mainnet fork with existing Polymarket condition |

### Run tests with the helper script:

```bash
# Mode 0: Local Anvil (default)
./script/test-with-anvil.sh -vvv

# Mode 1: Mainnet fork with custom condition
MODE=1 ./script/test-with-anvil.sh -vvv

# Mode 2: Mainnet fork with existing Polymarket condition
MODE=2 ./script/test-with-anvil.sh -vvv
```

### Manual testing:

#### Mode 0 (Local Anvil):
```bash
# Terminal 1: Start Anvil
anvil

# Terminal 2: Deploy CTF and run tests
CTF_ADDRESS=$(forge create \
    --rpc-url http://127.0.0.1:8545 \
    --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 \
    "@gnosis.pm/conditional-tokens-contracts/contracts/ConditionalTokens.sol:ConditionalTokens" \
    --json | jq -r '.deployedTo')

MODE=0 CTF_ADDRESS=$CTF_ADDRESS forge test --fork-url http://127.0.0.1:8545 -vvv
```

#### Mode 1 (Mainnet fork + custom condition):
```bash
MODE=1 forge test --fork-url $POLYGON_RPC_URL -vvv
```

#### Mode 2 (Mainnet fork + existing condition):
```bash
# Uses existing Polymarket condition:
# Condition ID: 0x2603d5576c488e4f2a4fa41677917044e796917b2ff251d639b635062fe6b068
# YES Token: 103177127930055330392441373349372732434896433945295434937281341249293735506094
# NO Token:  5607394821438033480329831490709557904290234461314111313418562435616991179510

MODE=2 forge test --fork-url $POLYGON_RPC_URL -vvv
```

## Deployment

### Local (Anvil)

```bash
# Set required environment variables
export CTF_ADDRESS=<ctf_address>
export USDC_ADDRESS=<usdc_address>
export CONDITION_ID=<condition_id>
export YES_TOKEN_ID=<yes_token_id>
export NO_TOKEN_ID=<no_token_id>

forge script script/DeployCTFVault.s.sol:DeployCTFVault \
    --rpc-url http://127.0.0.1:8545 \
    --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 \
    --broadcast
```

### Polygon Mainnet

```bash
export CONDITION_ID=<your_condition_id>
export YES_TOKEN_ID=<your_yes_token_id>
export NO_TOKEN_ID=<your_no_token_id>

forge script script/DeployCTFVault.s.sol:DeployCTFVault \
    --rpc-url $POLYGON_RPC_URL \
    --private-key $PRIVATE_KEY \
    --broadcast \
    --verify
```

## Contract Parameters

The vault is configured with:
- **CTF Address**: Polymarket ConditionalTokens contract
- **USDC Address**: Collateral token
- **Condition ID**: The market's condition identifier
- **YES Token ID**: ERC1155 token ID for YES outcome
- **NO Token ID**: ERC1155 token ID for NO outcome

### Polygon Mainnet Addresses
- CTF: `0x4D97DCd97eC945f40cF65F87097ACe5EA0476045`
- USDC: `0x2791Bca1f2de4661ED88A30C99A7a9449Aa84174`

## Workflow

1. **Deposit Phase**: Users deposit YES or NO tokens, receive shares
2. **Merge/Split Phase**: Merge complete sets to USDC, split USDC back to tokens
3. **Withdraw Phase**: Users burn shares to withdraw their tokens

## Limits

- Max deposit per user per token type: 10,000,000 (6 decimals)

## License

MIT
