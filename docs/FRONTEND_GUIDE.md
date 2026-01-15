# CTFVault Front-End Guide

A comprehensive guide for front-end engineers building interfaces for the CTFVault contract.

## Table of Contents

1. [Introduction](#introduction)
2. [Core Concepts](#core-concepts)
3. [The 1:1:1 Ratio Invariant](#the-111-ratio-invariant)
4. [Operations Deep Dive](#operations-deep-dive)
5. [State Diagrams](#state-diagrams)
6. [UI Components](#ui-components)
7. [Contract Interface](#contract-interface)
8. [Common Q&A](#common-qa)

---

## Introduction

The CTFVault is a smart contract that allows users to deposit Polymarket conditional tokens (YES/NO position tokens) and perform merge/split operations on them. Users receive ERC20 shares representing their deposits.

### What Problem Does This Solve?

Polymarket uses the [Gnosis Conditional Tokens Framework (CTF)](https://docs.gnosis.io/conditionaltokens/) for prediction markets. Each market has:
- **YES tokens**: ERC1155 tokens representing a bet that the outcome will be YES
- **NO tokens**: ERC1155 tokens representing a bet that the outcome will be NO
- **USDC**: The collateral token backing all positions

The vault provides a way to:
1. Pool position tokens from multiple users
2. Merge complete sets (YES + NO) into USDC
3. Split USDC back into position tokens
4. Allow users to withdraw their original deposits

---

## Core Concepts

### Conditional Tokens

Conditional tokens are ERC1155 tokens that represent positions in prediction markets. For a binary market (YES/NO):

```
Market: "Will ETH reach $5000 by Dec 2024?"

Positions:
├─ YES token (ERC1155 tokenId: 1234...)
│  └─ Worth 1 USDC if outcome is YES, 0 if NO
│
└─ NO token (ERC1155 tokenId: 5678...)
   └─ Worth 1 USDC if outcome is NO, 0 if YES
```

### Complete Sets

A **complete set** is one YES token paired with one NO token. This is the fundamental unit for merge/split operations.

```
1 Complete Set = 1 YES + 1 NO

Why? Because exactly one outcome will win:
• If YES wins → 1 YES redeems for 1 USDC, 1 NO = worthless
• If NO wins  → 1 NO redeems for 1 USDC, 1 YES = worthless
• Either way  → 1 YES + 1 NO = 1 USDC worth of value
```

### Shares

When users deposit tokens into the vault, they receive **shares** (ERC20 tokens):
- 1 token deposited = 1 share minted
- Shares represent a claim on the deposited tokens
- Shares are separate from the underlying tokens

---

## The 1:1:1 Ratio Invariant

This is the most important concept for understanding the vault:

```
┌─────────────────────────────────────────────────────────┐
│                    THE 1:1:1 INVARIANT                  │
├─────────────────────────────────────────────────────────┤
│                                                         │
│   SPLIT: 1 USDC  →  1 YES + 1 NO                       │
│   MERGE: 1 YES + 1 NO  →  1 USDC                       │
│                                                         │
│   This ratio is ALWAYS 1:1:1. No exceptions.           │
│                                                         │
└─────────────────────────────────────────────────────────┘
```

### Why Does This Ratio Exist?

The CTF contract enforces this invariant because of how markets resolve:

```
Before Resolution:
┌─────────────────────────────────────────┐
│  1 YES + 1 NO = 1 USDC (always)        │
│                                         │
│  You can:                               │
│  • Split 1 USDC into 1 YES + 1 NO      │
│  • Merge 1 YES + 1 NO into 1 USDC      │
└─────────────────────────────────────────┘

After Resolution (YES wins):
┌─────────────────────────────────────────┐
│  1 YES = 1 USDC (redeemable)           │
│  1 NO  = 0 USDC (worthless)            │
│                                         │
│  Total: 1 YES + 1 NO = 1 USDC          │
└─────────────────────────────────────────┘

After Resolution (NO wins):
┌─────────────────────────────────────────┐
│  1 YES = 0 USDC (worthless)            │
│  1 NO  = 1 USDC (redeemable)           │
│                                         │
│  Total: 1 YES + 1 NO = 1 USDC          │
└─────────────────────────────────────────┘
```

The math always works out because one side wins and one side loses.

---

## Operations Deep Dive

### 1. Deposit

Users deposit YES or NO tokens and receive shares.

```
USER ACTION: deposit(yesTokenId, 1000)

Token Flow:
┌──────────┐                    ┌──────────┐
│   User   │  ──1000 YES───▶   │  Vault   │
│          │  ◀──1000 shares── │          │
└──────────┘                    └──────────┘

State Changes:
├─ totalYesInVault: +1000
├─ userYesDeposits[user]: +1000
├─ user's shares: +1000
└─ vault's YES balance: +1000 (ERC1155)
```

**Key Points:**
- Shares mint 1:1 with deposited amount
- User can deposit YES and NO separately
- Per-user limit: 10,000,000 tokens per type

### 2. Withdraw

Users burn shares to receive their tokens back.

```
USER ACTION: withdraw(1000, yesTokenId)

Token Flow:
┌──────────┐                    ┌──────────┐
│   User   │  ──1000 shares──▶ │  Vault   │
│          │  ◀──1000 YES───── │          │
└──────────┘                    └──────────┘

State Changes:
├─ totalYesInVault: -1000
├─ userYesDeposits[user]: -1000
├─ user's shares: -1000 (burned)
└─ vault's YES balance: -1000 (ERC1155)
```

**Key Points:**
- Can only withdraw token types you deposited
- Amount limited by your deposit for that token type
- Shares burned 1:1 with withdrawal

### 3. Merge

Converts complete sets (YES + NO pairs) into USDC.

```
OPERATION: merge()

Before:
┌─────────────────────────────────┐
│  Vault holds:                   │
│  ├─ 1000 YES                    │
│  ├─ 600 NO                      │
│  └─ 0 USDC                      │
│                                 │
│  Complete sets available: 600   │
│  (limited by lower amount)      │
└─────────────────────────────────┘

Token Flow:
┌─────┐   ┌─────┐
│ YES │   │ NO  │
│(600)│   │(600)│      CTF Contract
└──┬──┘   └──┬──┘      ┌──────────┐
   │         │         │  Burns   │
   └────┬────┘    ──▶  │  tokens  │
        │              │  Returns │
   ┌────▼────┐         │  USDC    │
   │  USDC   │    ◀──  └──────────┘
   │  (600)  │
   └─────────┘

After:
┌─────────────────────────────────┐
│  Vault holds:                   │
│  ├─ 400 YES (orphaned)          │
│  ├─ 0 NO                        │
│  └─ 600 USDC                    │
└─────────────────────────────────┘
```

**Key Points:**
- Merges `min(YES, NO)` - the number of complete sets
- Anyone can call this function
- User shares do NOT change
- Remaining tokens cannot be merged alone

### 4. Split

Converts USDC into YES and NO tokens.

```
OPERATION: split(500)

Before:
┌─────────────────────────────────┐
│  Vault holds:                   │
│  ├─ 400 YES                     │
│  ├─ 0 NO                        │
│  └─ 600 USDC                    │
└─────────────────────────────────┘

Token Flow:
   ┌─────────┐
   │  USDC   │
   │  (500)  │         CTF Contract
   └────┬────┘         ┌──────────┐
        │              │  Takes   │
        │         ──▶  │  USDC    │
   ┌────┴────┐         │  Mints   │
   │         │    ◀──  │  tokens  │
┌──▼──┐   ┌──▼──┐      └──────────┘
│ YES │   │ NO  │
│(500)│   │(500)│
└─────┘   └─────┘

After:
┌─────────────────────────────────┐
│  Vault holds:                   │
│  ├─ 900 YES (400 + 500)         │
│  ├─ 500 NO                      │
│  └─ 100 USDC                    │
└─────────────────────────────────┘
```

**Key Points:**
- Creates 1:1 ratio of YES:NO from USDC
- Amount limited by `totalUsdcInVault`
- Anyone can call this function
- User shares do NOT change

---

## State Diagrams

### Full Cycle Example

Follow Alice through a complete deposit → merge → split → withdraw cycle:

```
═══════════════════════════════════════════════════════════
INITIAL STATE
═══════════════════════════════════════════════════════════
Vault State          │ Alice's Wallet        │ Alice's Claims
─────────────────────┼───────────────────────┼──────────────
YES: 0               │ YES: 1000             │ Shares: 0
NO:  0               │ NO:  1000             │ YES deposits: 0
USDC: 0              │                       │ NO deposits: 0
═══════════════════════════════════════════════════════════

═══════════════════════════════════════════════════════════
AFTER DEPOSITS (Alice deposits 1000 YES + 1000 NO)
═══════════════════════════════════════════════════════════
Vault State          │ Alice's Wallet        │ Alice's Claims
─────────────────────┼───────────────────────┼──────────────
YES: 1000            │ YES: 0                │ Shares: 2000
NO:  1000            │ NO:  0                │ YES deposits: 1000
USDC: 0              │                       │ NO deposits: 1000
═══════════════════════════════════════════════════════════

═══════════════════════════════════════════════════════════
AFTER MERGE (All 1000 complete sets merged)
═══════════════════════════════════════════════════════════
Vault State          │ Alice's Wallet        │ Alice's Claims
─────────────────────┼───────────────────────┼──────────────
YES: 0               │ YES: 0                │ Shares: 2000 ✓
NO:  0               │ NO:  0                │ YES deposits: 1000
USDC: 1000           │                       │ NO deposits: 1000

Note: Alice's shares are UNCHANGED! Merge doesn't affect shares.
═══════════════════════════════════════════════════════════

═══════════════════════════════════════════════════════════
AFTER SPLIT (Split 1000 USDC back to tokens)
═══════════════════════════════════════════════════════════
Vault State          │ Alice's Wallet        │ Alice's Claims
─────────────────────┼───────────────────────┼──────────────
YES: 1000            │ YES: 0                │ Shares: 2000 ✓
NO:  1000            │ NO:  0                │ YES deposits: 1000
USDC: 0              │                       │ NO deposits: 1000

Note: Still unchanged! Split doesn't affect shares either.
═══════════════════════════════════════════════════════════

═══════════════════════════════════════════════════════════
AFTER WITHDRAWALS (Alice withdraws all)
═══════════════════════════════════════════════════════════
Vault State          │ Alice's Wallet        │ Alice's Claims
─────────────────────┼───────────────────────┼──────────────
YES: 0               │ YES: 1000             │ Shares: 0
NO:  0               │ NO:  1000             │ YES deposits: 0
USDC: 0              │                       │ NO deposits: 0

Alice got back exactly what she deposited!
═══════════════════════════════════════════════════════════
```

### Multi-User Scenario

```
═══════════════════════════════════════════════════════════
SCENARIO: Alice deposits YES, Bob deposits NO
═══════════════════════════════════════════════════════════

Alice deposits 1000 YES:
├─ Vault: 1000 YES, 0 NO
├─ Alice shares: 1000
└─ Alice YES deposits: 1000

Bob deposits 1000 NO:
├─ Vault: 1000 YES, 1000 NO
├─ Bob shares: 1000
└─ Bob NO deposits: 1000

merge() called:
├─ Vault: 0 YES, 0 NO, 1000 USDC
├─ Alice shares: 1000 (unchanged)
└─ Bob shares: 1000 (unchanged)

split(1000) called:
├─ Vault: 1000 YES, 1000 NO, 0 USDC
├─ All shares unchanged

Alice withdraws:
├─ Can ONLY withdraw YES (that's what she deposited)
├─ Gets 1000 YES tokens
└─ Burns 1000 shares

Bob withdraws:
├─ Can ONLY withdraw NO (that's what he deposited)
├─ Gets 1000 NO tokens
└─ Burns 1000 shares
═══════════════════════════════════════════════════════════
```

---

## UI Components

### 6.1 Vault Status Dashboard

Display the current state of the vault:

```typescript
// Data to fetch and display
type VaultDashboard = {
  yesTokens: bigint;      // totalYesInVault
  noTokens: bigint;       // totalNoInVault
  usdc: bigint;           // totalUsdcInVault
  completeSets: bigint;   // min(yes, no) - mergeable pairs
  totalShares: bigint;    // totalSupply()
};
```

**Suggested UI:**
```
┌─────────────────────────────────────────────────────────┐
│                    VAULT STATUS                         │
├─────────────────────────────────────────────────────────┤
│  YES Tokens        │  NO Tokens         │  USDC         │
│  ████████ 1,000    │  ████████ 1,000    │  ░░░░ 0       │
├─────────────────────────────────────────────────────────┤
│  Complete Sets: 1,000    │    Total Shares: 2,500       │
└─────────────────────────────────────────────────────────┘
```

### 6.2 User Status Panel

Display the connected user's position:

```typescript
type UserStatus = {
  shares: bigint;         // balanceOf(user)
  yesDeposits: bigint;    // userYesDeposits[user]
  noDeposits: bigint;     // userNoDeposits[user]
  canWithdrawYes: boolean;
  canWithdrawNo: boolean;
};
```

**Suggested UI:**
```
┌─────────────────────────────────────────────────────────┐
│                    YOUR POSITION                        │
├─────────────────────────────────────────────────────────┤
│  Your Shares: 2,000                                     │
│                                                         │
│  YES Deposits: 1,000  [Withdraw YES]                    │
│  NO Deposits:  1,000  [Withdraw NO]                     │
└─────────────────────────────────────────────────────────┘
```

### 6.3 Deposit Form

```
┌─────────────────────────────────────────────────────────┐
│                      DEPOSIT                            │
├─────────────────────────────────────────────────────────┤
│  Token Type: [YES ▼]                                    │
│                                                         │
│  Amount: [________] (Max: 10,000,000)                   │
│                                                         │
│  Your YES Balance: 5,000                                │
│                                                         │
│  [Approve CTF] → [Deposit]                              │
│                                                         │
│  Note: You'll receive 1 share per token deposited      │
└─────────────────────────────────────────────────────────┘
```

**Deposit Flow:**
1. Check if user has approved vault for ERC1155 transfers
2. If not approved, show "Approve" button first
3. After approval, enable "Deposit" button
4. On deposit, show transaction status

### 6.4 Withdraw Form

```
┌─────────────────────────────────────────────────────────┐
│                     WITHDRAW                            │
├─────────────────────────────────────────────────────────┤
│  Token Type: [YES ▼]                                    │
│                                                         │
│  Amount: [________] (Max: 1,000)                        │
│                                                         │
│  Your YES Deposits: 1,000                               │
│  Vault YES Balance: 1,500                               │
│                                                         │
│  [Withdraw]                                             │
│                                                         │
│  Note: Burns shares 1:1 with withdrawal amount          │
└─────────────────────────────────────────────────────────┘
```

**Validation:**
- Max = min(userDeposits[tokenType], vaultBalance[tokenType])
- Only show token types the user has deposited

### 6.5 Merge Panel

```
┌─────────────────────────────────────────────────────────┐
│                       MERGE                             │
├─────────────────────────────────────────────────────────┤
│  Available Complete Sets: 1,000                         │
│                                                         │
│  ┌─────────────────────────────────────────────────┐   │
│  │  1,000 YES + 1,000 NO  →  1,000 USDC            │   │
│  └─────────────────────────────────────────────────┘   │
│                                                         │
│  [Merge All]                                            │
│                                                         │
│  Note: Converts all complete sets to USDC               │
│        Your shares remain unchanged                     │
└─────────────────────────────────────────────────────────┘
```

**Validation:**
- Disable if `completeSets == 0`
- Show helpful message if imbalanced (e.g., "400 YES tokens cannot be merged without matching NO tokens")

### 6.6 Split Form

```
┌─────────────────────────────────────────────────────────┐
│                       SPLIT                             │
├─────────────────────────────────────────────────────────┤
│  USDC Available: 1,000                                  │
│                                                         │
│  Amount to Split: [________] (Max: 1,000)               │
│                                                         │
│  ┌─────────────────────────────────────────────────┐   │
│  │  500 USDC  →  500 YES + 500 NO                  │   │
│  └─────────────────────────────────────────────────┘   │
│                                                         │
│  [Split]                                                │
│                                                         │
│  Note: Converts USDC to equal YES and NO tokens         │
│        Your shares remain unchanged                     │
└─────────────────────────────────────────────────────────┘
```

**Validation:**
- Max = totalUsdcInVault
- Disable if USDC == 0

---

## Contract Interface

### Key Addresses (Polygon Mainnet)

```typescript
const ADDRESSES = {
  CTF: '0x4D97DCd97eC945f40cF65F87097ACe5EA0476045' as const,
  USDC: '0x2791Bca1f2de4661ED88A30C99A7a9449Aa84174' as const,
  // VAULT: Deploy and add your vault address here
};
```

### TypeScript Types

```typescript
// Core types for the vault interface
type VaultBalances = {
  yesBalance: bigint;
  noBalance: bigint;
  usdcBalance: bigint;
};

type UserState = {
  shares: bigint;
  yesDeposits: bigint;
  noDeposits: bigint;
};

// Token IDs are uint256 (bigint in TypeScript)
type TokenId = bigint;

// Events the vault emits
type VaultEvents = {
  Deposit: { user: Address; tokenId: bigint; amount: bigint };
  Withdraw: { user: Address; tokenId: bigint; amount: bigint };
  Merge: { amount: bigint };
  Split: { amount: bigint };
};
```

### Read Functions (viem)

```typescript
import { createPublicClient, http } from 'viem';
import { polygon } from 'viem/chains';

const publicClient = createPublicClient({
  chain: polygon,
  transport: http(),
});

// Get vault balances
const [yesBalance, noBalance, usdcBalance] = await publicClient.readContract({
  address: vaultAddress,
  abi: ctfVaultAbi,
  functionName: 'getVaultBalances',
});

// Get complete sets (mergeable pairs)
const completeSets = await publicClient.readContract({
  address: vaultAddress,
  abi: ctfVaultAbi,
  functionName: 'getCompleteSets',
});

// Get total shares
const totalShares = await publicClient.readContract({
  address: vaultAddress,
  abi: ctfVaultAbi,
  functionName: 'totalSupply',
});

// Get user shares
const userShares = await publicClient.readContract({
  address: vaultAddress,
  abi: ctfVaultAbi,
  functionName: 'balanceOf',
  args: [userAddress],
});

// Get user deposits
const userYesDeposits = await publicClient.readContract({
  address: vaultAddress,
  abi: ctfVaultAbi,
  functionName: 'userYesDeposits',
  args: [userAddress],
});

const userNoDeposits = await publicClient.readContract({
  address: vaultAddress,
  abi: ctfVaultAbi,
  functionName: 'userNoDeposits',
  args: [userAddress],
});
```

### Write Functions (wagmi)

```typescript
import { useWriteContract, useWaitForTransactionReceipt } from 'wagmi';

// Deposit flow
function useDeposit() {
  const { writeContract, data: hash } = useWriteContract();
  const { isLoading, isSuccess } = useWaitForTransactionReceipt({ hash });

  // Step 1: Approve vault for ERC1155 (if needed)
  const approve = () => {
    writeContract({
      address: ctfAddress,
      abi: erc1155Abi,
      functionName: 'setApprovalForAll',
      args: [vaultAddress, true],
    });
  };

  // Step 2: Deposit tokens
  const deposit = (tokenId: bigint, amount: bigint) => {
    writeContract({
      address: vaultAddress,
      abi: ctfVaultAbi,
      functionName: 'deposit',
      args: [tokenId, amount],
    });
  };

  return { approve, deposit, isLoading, isSuccess };
}

// Withdraw
function useWithdraw() {
  const { writeContract } = useWriteContract();

  const withdraw = (shares: bigint, tokenId: bigint) => {
    writeContract({
      address: vaultAddress,
      abi: ctfVaultAbi,
      functionName: 'withdraw',
      args: [shares, tokenId],
    });
  };

  return { withdraw };
}

// Merge
function useMerge() {
  const { writeContract } = useWriteContract();

  const merge = () => {
    writeContract({
      address: vaultAddress,
      abi: ctfVaultAbi,
      functionName: 'merge',
    });
  };

  return { merge };
}

// Split
function useSplit() {
  const { writeContract } = useWriteContract();

  const split = (amount: bigint) => {
    writeContract({
      address: vaultAddress,
      abi: ctfVaultAbi,
      functionName: 'split',
      args: [amount],
    });
  };

  return { split };
}
```

### Checking ERC1155 Approval

```typescript
// Check if vault is approved for ERC1155 transfers
const isApproved = await publicClient.readContract({
  address: ctfAddress,
  abi: erc1155Abi,
  functionName: 'isApprovedForAll',
  args: [userAddress, vaultAddress],
});
```

---

## Common Q&A

### Q: Why can't I merge all my tokens?

**A:** Merge requires complete sets (pairs of YES + NO). If you have 1000 YES and 600 NO, you can only merge 600 complete sets. The remaining 400 YES tokens are "orphaned" until more NO tokens are available.

```
┌─────────────────────────────────────────┐
│  YES tokens: ████████████████████ 1000  │
│  NO tokens:  ████████████         600   │
├─────────────────────────────────────────┤
│  Mergeable: 600 complete sets           │
│  Orphaned:  400 YES tokens              │
└─────────────────────────────────────────┘
```

### Q: Why didn't my shares change after merge/split?

**A:** Shares represent your **deposits**, not the current composition of the vault. When you deposit 1000 YES tokens, you get 1000 shares. Those shares are your claim to withdraw 1000 YES tokens. Merge and split operations change how the vault holds assets internally, but don't affect individual user claims.

### Q: Can I withdraw NO tokens if I only deposited YES?

**A:** No. The vault tracks what each user deposited separately. You can only withdraw the token type you originally deposited. This prevents one user from claiming another user's deposits.

### Q: Who can call merge() and split()?

**A:** Anyone can call these functions. They're public operations that affect the vault's internal composition but don't impact individual user shares or claims.

### Q: What happens to my tokens during merge?

**A:** During merge:
1. The vault's YES and NO tokens are burned in the CTF contract
2. The CTF sends USDC back to the vault
3. Your shares remain unchanged
4. You can still withdraw your deposited amount (after a split)

### Q: Is there a maximum deposit?

**A:** Yes, 10,000,000 tokens (with 6 decimals) per user per token type. You can deposit up to 10M YES and 10M NO tokens separately.

### Q: What's the relationship between USDC decimals and token amounts?

**A:** USDC uses 6 decimals, and the CTF tokens use the same decimal scale. So:
- 1 USDC = 1,000,000 (1e6) base units
- 1 YES token = 1,000,000 (1e6) base units
- 1 NO token = 1,000,000 (1e6) base units

The 1:1:1 ratio is maintained in base units.

---

## Visual Summary

```
┌─────────────────────────────────────────────────────────┐
│                  CTFVault Operations                    │
├─────────────────────────────────────────────────────────┤
│                                                         │
│  DEPOSIT                    WITHDRAW                    │
│  ────────                   ─────────                   │
│  User → Vault               Vault → User                │
│  Tokens in, shares out      Shares in, tokens out       │
│                                                         │
│  ┌─────┐    ┌─────┐        ┌─────┐    ┌─────┐          │
│  │Token│ ─▶ │Vault│        │Share│ ─▶ │Vault│ ─▶ Token │
│  └─────┘    └─────┘        └─────┘    └─────┘          │
│       └─▶ Shares                                        │
│                                                         │
├─────────────────────────────────────────────────────────┤
│                                                         │
│  MERGE                      SPLIT                       │
│  ─────                      ─────                       │
│  Complete sets → USDC       USDC → Token pairs          │
│                                                         │
│  ┌───┐ ┌───┐               ┌────┐                       │
│  │YES│+│NO │ ─▶ USDC       │USDC│ ─▶ YES + NO           │
│  └───┘ └───┘               └────┘                       │
│                                                         │
│  (Shares unchanged)         (Shares unchanged)          │
│                                                         │
└─────────────────────────────────────────────────────────┘
```

---

## Additional Resources

- [Gnosis Conditional Tokens Docs](https://docs.gnosis.io/conditionaltokens/)
- [Polymarket Documentation](https://docs.polymarket.com/)
- [ERC1155 Standard](https://eips.ethereum.org/EIPS/eip-1155)
