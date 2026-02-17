# RoadmapDAO

Product roadmap governance with stake-weighted voting and token-incentivized feature prioritization.

RoadmapDAO enables communities and product teams to govern their roadmap on-chain. Token holders stake RDAO governance tokens to gain proportional voting power. Anyone with sufficient stake can propose features. Proposals are decided by weighted vote tallies, and both proposers and active voters earn RDAO rewards for participating.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Project Structure](#project-structure)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Features

- **RDAO Governance Token**: A native fungible token (`rdao-token`) is defined and minted at initialization. It serves as the unit of staking, voting power, and rewards.
- **Stake-Weighted Voting**: Voting power is proportional to a participant's share of the total staked supply, scaled to six decimal places of precision. One token of stake does not equal one vote; weight is relative to all stakers.
- **Feature Proposal Submission**: Any address that has staked at least 100 RDAO tokens can submit a feature proposal with a title, description, and a custom voting duration.
- **Configurable Voting Periods**: Proposers set the voting window in blocks. The minimum period is 144 blocks (approximately one day at a 10-minute block time) and the maximum is 4,320 blocks (approximately 30 days).
- **Double-Vote Prevention**: The contract records each vote per proposal and per voter. Any attempt to vote twice on the same proposal is rejected.
- **Proposal Lifecycle Management**: Proposals move through explicit statuses: `active` during voting, then `passed` or `rejected` once closed, based on whether YES weight exceeds NO weight.
- **Treasury-Funded Rewards**: At initialization, 10% of the minted supply is transferred to the contract treasury to fund participation rewards. Additional funding can be added by the contract owner at any time.
- **Proposer Rewards**: When a proposal passes and the treasury has sufficient balance, the proposer receives 50 RDAO tokens credited to their reward ledger.
- **Voter Rewards**: Each voter can claim 10 RDAO tokens per finalized proposal they voted on, drawn from the per-proposal reward pool allocated at proposal creation time.
- **Reward Withdrawal**: Accumulated rewards are held in an on-chain ledger and can be withdrawn to the caller's wallet in a single transaction at any time.
- **Read-Only State Queries**: A full set of read-only functions exposes individual proposals, vote records, stake balances, voting power, unclaimed rewards, token balances, and a top-level DAO summary.

---

## Technical Specifications

| Parameter | Value |
|---|---|
| Blockchain | Stacks |
| Language | Clarity 3 |
| Epoch | Latest (at deployment) |
| Token Name | `rdao-token` (fungible) |
| Minimum Stake to Propose | 100 RDAO |
| Minimum Voting Period | 144 blocks (~1 day) |
| Maximum Voting Period | 4,320 blocks (~30 days) |
| Proposal Reward (on pass) | 50 RDAO |
| Voter Reward per Vote | 10 RDAO |
| Weight Precision | 1,000,000 (6 decimal places) |
| Treasury Seed | 10% of initial supply |
| Toolchain | Clarinet |
| Test Framework | Vitest with Clarinet JS SDK |

### Error Codes

| Code | Constant | Meaning |
|---|---|---|
| u100 | `ERR-NOT-AUTHORIZED` | Caller is not the contract owner |
| u101 | `ERR-ALREADY-INITIALIZED` | `initialize` has already been called |
| u102 | `ERR-NOT-INITIALIZED` | Contract has not been initialized yet |
| u103 | `ERR-INVALID-AMOUNT` | Amount is zero or otherwise invalid |
| u104 | `ERR-INSUFFICIENT-STAKE` | Requested unstake exceeds current stake balance |
| u105 | `ERR-PROPOSAL-NOT-FOUND` | No proposal exists at the given ID |
| u106 | `ERR-PROPOSAL-CLOSED` | Proposal is no longer active |
| u107 | `ERR-PROPOSAL-ACTIVE` | Operation requires a finalized proposal |
| u108 | `ERR-ALREADY-VOTED` | Caller has already voted on this proposal |
| u109 | `ERR-NO-STAKE` | Caller has no staked tokens (cannot vote or propose) |
| u110 | `ERR-TRANSFER-FAILED` | An internal token transfer failed |
| u111 | `ERR-REWARD-ALREADY-CLAIMED` | Voter reward for this proposal was already claimed |
| u112 | `ERR-VOTING-PERIOD-NOT-ENDED` | Voting period has not yet elapsed |
| u113 | `ERR-ZERO-SUPPLY` | Reserved for zero supply checks |
| u114 | `ERR-INVALID-TITLE` | Proposal title is empty |
| u115 | `ERR-INVALID-DESCRIPTION` | Proposal description is empty |
| u116 | `ERR-INVALID-DURATION` | Duration is outside the allowed block range |

---

## Project Structure

```
RoadmapDAO/
├── README.md
├── .gitignore
└── RoadmapDAO_contract/
    ├── Clarinet.toml                  # Clarinet project configuration
    ├── package.json
    ├── tsconfig.json
    ├── vitest.config.js
    ├── contracts/
    │   └── RoadmapDAO.clar            # Main governance contract
    ├── tests/
    │   └── RoadmapDAO.test.ts         # Vitest test suite
    └── settings/
        ├── Devnet.toml                # Local devnet configuration
        ├── Testnet.toml               # Stacks testnet configuration
        └── Mainnet.toml               # Stacks mainnet configuration
```

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2 or later
- [Node.js](https://nodejs.org/) v18 or later (for tests)
- [npm](https://www.npmjs.com/) or compatible package manager

### Setup

1. Clone the repository:

   ```bash
   git clone <repository-url>
   cd RoadmapDAO/RoadmapDAO_contract
   ```

2. Install Node.js dependencies for the test suite:

   ```bash
   npm install
   ```

3. Verify the Clarinet configuration:

   ```bash
   clarinet check
   ```

4. Start a local devnet console:

   ```bash
   clarinet console
   ```

5. Run the test suite:

   ```bash
   npm test
   ```

---

## Usage Examples

All examples below use the Clarinet console. Replace principal literals with real addresses when interacting on testnet or mainnet.

### Initialize the Contract

The contract owner must call `initialize` exactly once, providing the total token supply. Ten percent is automatically transferred to the contract treasury to fund rewards.

```clarity
(contract-call? .RoadmapDAO initialize u1000000)
```

### Stake Tokens

Stake RDAO tokens to gain voting power. Voting weight is computed as your proportion of the total staked pool.

```clarity
(contract-call? .RoadmapDAO stake u5000)
```

### Check Voting Power

Retrieve the stake-weighted voting power of any address. The value is scaled by 1,000,000.

```clarity
(contract-call? .RoadmapDAO get-voting-power tx-sender)
```

### Submit a Feature Proposal

Any address with at least 100 staked RDAO tokens can propose a feature. Duration is in blocks.

```clarity
(contract-call? .RoadmapDAO submit-proposal
  "Add Dark Mode"
  u"Allow users to switch the UI to a dark color scheme for improved accessibility."
  u288)
```

This call returns `(ok <proposal-id>)` on success.

### Vote on a Proposal

Cast a vote for (`true`) or against (`false`) an active proposal using the proposal ID returned from `submit-proposal`.

```clarity
;; Vote in favor of proposal 1
(contract-call? .RoadmapDAO vote u1 true)

;; Vote against proposal 2
(contract-call? .RoadmapDAO vote u2 false)
```

### Close a Proposal

Anyone can close a proposal after its voting period ends. This finalizes the outcome and, if the proposal passed, credits the proposer reward from the treasury.

```clarity
(contract-call? .RoadmapDAO close-proposal u1)
```

Returns `(ok "passed")` or `(ok "rejected")`.

### Claim a Voter Reward

After a proposal is finalized, each voter who participated can claim their per-vote reward. This must be called once per proposal.

```clarity
(contract-call? .RoadmapDAO claim-voter-reward u1)
```

### Withdraw Accumulated Rewards

Move all accumulated rewards from the on-chain ledger to your wallet in one transaction.

```clarity
(contract-call? .RoadmapDAO withdraw-rewards)
```

Returns `(ok <amount-transferred>)`.

### Unstake Tokens

Withdraw some or all staked tokens. Unstaking reduces your voting power proportionally.

```clarity
(contract-call? .RoadmapDAO unstake u1000)
```

### Query DAO State

Get a snapshot of the top-level DAO metrics.

```clarity
(contract-call? .RoadmapDAO get-dao-info)
```

Returns:
```
{
  initialized: true,
  total-staked: <uint>,
  proposal-count: <uint>,
  treasury: <uint>,
  token-supply: <uint>
}
```

---

## Contract Functions

### Public Functions

#### `initialize (initial-supply uint)`

Mints `initial-supply` RDAO tokens to the contract owner and seeds the treasury with 10% of that supply. Can only be called once by the contract owner.

| Parameter | Type | Description |
|---|---|---|
| `initial-supply` | `uint` | Total RDAO tokens to mint. Must be greater than zero. |

Returns `(ok true)` or an error response.

---

#### `stake (amount uint)`

Transfers `amount` RDAO tokens from the caller to the contract and records them in the staking ledger. Increases the caller's voting weight in all subsequent proposals.

| Parameter | Type | Description |
|---|---|---|
| `amount` | `uint` | Number of RDAO tokens to stake. Must be greater than zero. |

Returns `(ok true)` or an error response.

---

#### `unstake (amount uint)`

Returns `amount` staked RDAO tokens to the caller. If the resulting balance is zero, the staking record is deleted. Reduces the caller's voting power proportionally.

| Parameter | Type | Description |
|---|---|---|
| `amount` | `uint` | Number of RDAO tokens to unstake. Must not exceed current stake. |

Returns `(ok true)` or an error response.

---

#### `submit-proposal (title string-ascii 80) (description string-utf8 500) (duration uint)`

Creates a new feature proposal. The caller must have at least 100 RDAO tokens staked. A reward pool of 50 RDAO is reserved from the treasury at creation time (if the treasury has sufficient balance).

| Parameter | Type | Description |
|---|---|---|
| `title` | `(string-ascii 80)` | Short feature name. Must be non-empty. Maximum 80 ASCII characters. |
| `description` | `(string-utf8 500)` | Detailed description. Must be non-empty. Maximum 500 UTF-8 characters. |
| `duration` | `uint` | Voting period length in blocks. Must be between 144 and 4,320 inclusive. |

Returns `(ok <proposal-id>)` where the ID is a monotonically increasing `uint`.

---

#### `vote (proposal-id uint) (support bool)`

Casts the caller's vote on an active proposal. Vote weight is the caller's proportion of total staked tokens at the time of voting. Each address may vote only once per proposal.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | ID of the target proposal. |
| `support` | `bool` | `true` for YES, `false` for NO. |

Returns `(ok true)` or an error response.

---

#### `close-proposal (proposal-id uint)`

Finalizes an expired proposal. Updates the status to `"passed"` if YES weight exceeds NO weight, or `"rejected"` otherwise. Credits the proposer reward from the treasury if the proposal passed.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | ID of the proposal to close. Voting period must have already ended. |

Returns `(ok "passed")` or `(ok "rejected")`.

---

#### `claim-voter-reward (proposal-id uint)`

Credits the caller with the voter reward (10 RDAO) for a finalized proposal they voted on. Draws from the per-proposal reward pool. Can only be called once per voter per proposal.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | ID of the finalized proposal. |

Returns `(ok true)` or an error response.

---

#### `withdraw-rewards`

Transfers the caller's entire accumulated reward balance from the on-chain ledger to their wallet. Clears the ledger balance before executing the transfer (checks-effects-interactions pattern).

Takes no parameters. Returns `(ok <amount>)` where `amount` is the number of RDAO tokens transferred.

---

#### `fund-treasury (amount uint)`

Allows the contract owner to deposit additional RDAO tokens into the treasury reward pool.

| Parameter | Type | Description |
|---|---|---|
| `amount` | `uint` | Number of RDAO tokens to transfer to the treasury. Must be greater than zero. |

Returns `(ok true)` or an error response. Restricted to the contract owner.

---

### Read-Only Functions

#### `get-dao-info`

Returns a map containing the overall DAO state: `initialized`, `total-staked`, `proposal-count`, `treasury`, and `token-supply`.

---

#### `get-proposal (id uint)`

Returns the full proposal record for the given ID, or `none` if it does not exist. Fields include: `proposer`, `title`, `description`, `created-at`, `end-block`, `yes-weight`, `no-weight`, `total-voters`, `status`, and `reward-pool`.

---

#### `get-vote (proposal-id uint) (voter principal)`

Returns the vote record for a specific voter on a specific proposal, or `none`. Fields: `support` (bool), `weight` (uint), `rewarded` (bool).

---

#### `get-stake-info (who principal)`

Returns the staking record for the given address, or `none`. Fields: `amount` (uint), `staked-at-block` (uint).

---

#### `get-voting-power (who principal)`

Returns the current stake-weighted voting power of the given address as a `uint` scaled by 1,000,000. Returns `u0` if the address has no stake or total staked is zero.

---

#### `get-unclaimed-rewards (who principal)`

Returns the accumulated but unwithdrown RDAO reward balance for the given address as a `uint`.

---

#### `get-total-staked`

Returns the total amount of RDAO tokens currently staked across all participants.

---

#### `get-proposal-count`

Returns the total number of proposals ever created (the current highest proposal ID).

---

#### `get-treasury-balance`

Returns the current RDAO token balance held by the contract for reward distribution.

---

#### `get-token-balance (who principal)`

Returns the RDAO fungible token balance of the given principal from the `ft-get-balance` built-in.

---

#### `get-total-token-supply`

Returns the total circulating supply of `rdao-token` from the `ft-get-supply` built-in.

---

## Deployment Guide

### Local Development (Devnet)

1. Start a local Clarinet devnet:

   ```bash
   cd RoadmapDAO_contract
   clarinet devnet start
   ```

2. In a separate terminal, open the console and initialize:

   ```bash
   clarinet console
   ```

   ```clarity
   (contract-call? .RoadmapDAO initialize u1000000)
   ```

### Testnet Deployment

1. Edit `settings/Testnet.toml` and add your testnet account mnemonic under `[accounts.deployer]`.

2. Deploy the contract:

   ```bash
   clarinet deployments apply --testnet
   ```

3. Verify the deployment on the [Hiro Explorer (Testnet)](https://explorer.hiro.so/?chain=testnet).

4. Call `initialize` with your desired supply using a Stacks wallet or `stacks.js`.

### Mainnet Deployment

1. Edit `settings/Mainnet.toml` and add your mainnet account mnemonic under `[accounts.deployer]`.

   The RPC endpoint is pre-configured to `https://api.hiro.so`. The deployment fee rate is set to `10`.

2. Deploy:

   ```bash
   clarinet deployments apply --mainnet
   ```

3. After confirming the contract transaction, call `initialize` with the final token supply. This step is irreversible; the contract can only be initialized once.

4. Optionally call `fund-treasury` to top up the reward pool before directing community members to stake and propose.

### Post-Deployment Checklist

- Confirm `get-dao-info` returns `initialized: true`.
- Confirm `get-treasury-balance` reflects 10% of the minted supply.
- Transfer RDAO tokens to early community members so they can stake and participate.
- Announce the minimum stake threshold (100 RDAO) required for submitting proposals.

---

## Security Notes

**Checks-Effects-Interactions**: The `withdraw-rewards` function sets the caller's reward balance to zero before executing the token transfer. This ordering prevents reentrancy-style exploits where a recursive call could drain rewards multiple times.

**Single Initialization**: The `contract-initialized` data variable gates every public function. `initialize` can only be called once, preventing supply re-minting or treasury re-seeding by the owner after deployment.

**Stake-at-Vote-Time Weights**: Voting weight is computed using the caller's stake and total staked supply at the moment the `vote` function is called. There is no snapshot mechanism. Users who stake more tokens between proposal creation and the end of the voting period will have higher weight for subsequent votes. This design is intentional and documented.

**No Unstake Lock**: Tokens can be unstaked at any time, including while proposals are active. If a large holder unstakes after voting, their recorded weight in the proposal is not recalculated. The weight used is the value captured at vote-cast time and stored in the `votes` map.

**Owner Privileges**: The contract owner can call `fund-treasury`. No other privileged functions exist post-initialization. The owner cannot cancel proposals, confiscate stakes, or alter vote records.

**Treasury Depletion**: Voter rewards are drawn from a per-proposal pool allocated at proposal creation. If the treasury is empty when a proposal is created, the reward pool for that proposal will be zero and voters will receive no reward for participating in it.

**Integer Arithmetic**: All arithmetic is performed with Clarity's unsigned integer type. Division truncates toward zero. Voting weight calculations use a precision multiplier of 1,000,000 to preserve proportional accuracy at the cost of the last few decimal places.

**Clarity Version**: The contract targets Clarity 3 with the `latest` epoch. It uses `stacks-block-height` for block references, which is the correct builtin for Clarity 3 on Stacks. Deploying to a node or epoch that does not support Clarity 3 will fail.

**Audit Recommendation**: This contract has not been independently audited. Before deploying to mainnet with a real community, a formal security review by a qualified Clarity auditor is strongly recommended.
