# Token — Mintable ERC-20 with Dividend Distribution

A Solidity smart contract implementing a mintable ERC-20 token backed 1:1 by ETH, with a proportional dividend distribution system for token holders.

## Features

- **Mint / Burn** — Deposit ETH to mint tokens; burn tokens to reclaim the equivalent ETH
- **ERC-20 Transfers** — Full support for direct transfers and delegated transfers via `approve` / `transferFrom`
- **Dividend Distribution** — ETH dividends distributed proportionally to all current holders based on their share of total supply
- **Persistent Dividends** — Accrued dividends remain withdrawable even after the holder transfers or burns their tokens
- **Gas-Efficient Holder Tracking** — O(1) add/remove via swap-and-pop pattern, keeping the dividend loop minimal

## Getting Started

### Prerequisites

- [Node.js](https://nodejs.org/) v20+

### Install & Test

```bash
npm install
npx hardhat test
```

### Expected Output

```
Contract: Token
  ✔ has default values
  ✔ can be minted
  ✔ can be burnt
  once minted
    ✔ can be transferred directly
    ✔ can be transferred indirectly
    can record dividends
      ✔ and disallows empty dividend
      ✔ and keeps track of holders when minting and burning
      ✔ and keeps track of holders when transferring
      ✔ and compounds the payouts
      ✔ and allows for withdrawals in-between payouts
      ✔ and allows for withdrawals even after holder relinquishes tokens

11 passing
```

## Architecture

### Holder Tracking — Swap-and-Pop

Instead of iterating or shifting arrays, holders are tracked with:
- `address[] _holders` — compact array for iteration
- `mapping(address => uint256) _holderIndex` — 1-based index for O(1) lookup and removal

When a holder's balance reaches zero, they are swapped with the last element and popped — no gaps, no shifts, constant gas cost.

### Dividend Model

Dividends accrue to **addresses**, not token positions. `recordDividend()` loops through current holders and assigns each a proportional share based on `balance / totalSupply`. This separation means:

- Transferring tokens does **not** transfer previously accrued dividends
- Burning tokens does **not** forfeit accrued dividends
- Only current holders (non-zero balance) receive new dividends

### Security

All functions that send ETH follow the **Checks-Effects-Interactions** pattern — state is fully updated before any external call, preventing reentrancy exploits.

## Tech Stack

| Tool | Version |
|---|---|
| Solidity | 0.7.0 |
| Hardhat | ^2.28.4 |
| Truffle5 Plugin | ^2.0.0 |
| Web3.js | ^1.5.2 |
| Chai | ^4.3.4 |
